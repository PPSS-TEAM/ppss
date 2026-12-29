extends Control
class_name PassportDesk

signal passport_issued(doc: PassportDoc, doc_data: Dictionary)
signal verdict_pending(decision: String)
signal passport_resolved(result: Dictionary)

const PASSPORT_SCENE: PackedScene = preload("res://papers/passports/passport.tscn")
const PASSENGER_SCENE: PackedScene = preload("res://faces/Passenger.tscn")
const DEFAULT_DATE: Dictionary = {"year": 1987, "month": 11, "day": 8}
const SFX_GIVE_PATH: String = "res://sounds/paper-spit.wav"
const SFX_TAKE_PATH: String = "res://sounds/givetake-swish.wav"

@export var booth_person: Node2D
@export var floor_manager: Node2D

@export_group("Зона стола и выдача")
@export var open_on_x: bool = true
@export var open_threshold_x: float = 214.0
@export var drag_bounds: Rect2 = Rect2(0.0, 120.0, 640.0, 240.0)
@export var left_desk_top_y: float = 228.0 # Верхняя кромка стойки, на которую падает паспорт
@export var passport_spawn_pos: Vector2 = Vector2(88.0, 152.0)
@export var passport_rest_pos: Vector2 = Vector2(168.0, 238.0)
@export var spawn_marker: Marker2D
@export var rest_marker: Marker2D
@export var return_zone_rect: Rect2 = Rect2(0.0, 120.0, 214.0, 106.0) # Окно будки (BoothWindowClip)
@export var require_manual_return: bool = true
@export var spawn_rotation_min_deg: float = -30.0
@export var spawn_rotation_max_deg: float = 30.0
@export var animate_spawn_rotation: bool = true # Доворачивается прямо во время выезда на стойку

@export_group("Тени и интроскоп")
@export var introscope_node: CanvasItem
@export var no_shadow_rects: Array[Rect2] = []

@export_group("Звуки")
@export var passport_give_sound: AudioStream
@export var passport_take_sound: AudioStream

@export_group("Правила по умолчанию")
@export var surname_first: bool = false
@export_range(0.0, 1.0, 0.01) var default_violation_chance: float = 0.2
@export var include_stamp_violations: bool = true

var name_loader := NameLoader.new()
var passport_gen := PassportGenerator.new()

var current_doc: PassportDoc = null
var current_data: Dictionary = {}

var _photo_dummy: Node2D = null
var _slide_tween: Tween = null
var _sfx_player: AudioStreamPlayer = null
var _current_floor_npc: Node2D = null
var _seed_counter: int = 1000
var _awaiting_return: bool = false
var _pending_decision: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	name_loader.load_for_language("ru")
	if not passport_gen.load_layouts():
		push_error("PassportDesk: не удалось загрузить " + PassportGenerator.LAYOUTS_PATH)

	_photo_dummy = PASSENGER_SCENE.instantiate() as Node2D
	_photo_dummy.visible = false
	_photo_dummy.scale = Vector2.ONE
	add_child(_photo_dummy)
	_sync_dummy_palettes()
	if _photo_dummy.has_method("load_all_discovered_sheets"):
		_photo_dummy.load_all_discovered_sheets()

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = &"Sounds" if AudioServer.get_bus_index("Sounds") != -1 else &"Master"
	add_child(_sfx_player)

	if is_instance_valid(booth_person):
		if booth_person.has_signal("documents_ready") and not booth_person.documents_ready.is_connected(_on_booth_documents_ready):
			booth_person.documents_ready.connect(_on_booth_documents_ready)
		if booth_person.has_signal("passenger_exited") and not booth_person.passenger_exited.is_connected(_on_booth_passenger_exited):
			booth_person.passenger_exited.connect(_on_booth_passenger_exited)

	if is_instance_valid(floor_manager):
		if floor_manager.has_signal("passenger_arrived_at_booth") and not floor_manager.passenger_arrived_at_booth.is_connected(_on_floor_passenger_arrived):
			floor_manager.passenger_arrived_at_booth.connect(_on_floor_passenger_arrived)


func _get_spawn_pos() -> Vector2:
	if is_instance_valid(spawn_marker):
		return get_global_transform().affine_inverse() * spawn_marker.global_position
	return passport_spawn_pos


func _get_rest_pos() -> Vector2:
	if is_instance_valid(rest_marker):
		return get_global_transform().affine_inverse() * rest_marker.global_position
	return passport_rest_pos


func _sync_dummy_palettes() -> void:
	if not is_instance_valid(_photo_dummy) or not is_instance_valid(booth_person):
		return
	var cp: Variant = booth_person.get("common_palettes")
	if cp is Array and not cp.is_empty():
		_photo_dummy.common_palettes = cp
	var ep: Variant = booth_person.get("exclusive_palettes")
	if ep is Array and not ep.is_empty():
		_photo_dummy.exclusive_palettes = ep
	var mix_val: Variant = booth_person.get("mix_face_and_clothes")
	if mix_val is bool:
		_photo_dummy.mix_face_and_clothes = mix_val


func _on_floor_passenger_arrived(npc: Node2D) -> void:
	_current_floor_npc = npc

func _on_booth_documents_ready() -> void:
	if not is_instance_valid(booth_person):
		return

	var appearance: Dictionary = booth_person.get("current_appearance") if booth_person.get("current_appearance") is Dictionary else {}
	var visitor_gender: String = str(appearance.get("gender", "m"))

	_seed_counter += 1
	var visitor_seed: int = int(appearance.get("seed", -1))
	if visitor_seed < 0:
		visitor_seed = int(Time.get_ticks_usec() % 2147483647) + _seed_counter

	var current_date: Dictionary = GameState.get_day_date() if GameState.has_method("get_day_date") else DEFAULT_DATE.duplicate()
	var weekday: int = GameState.get_day_weekday() if GameState.has_method("get_day_weekday") else 1
	var violation_chance: float = GameState.get_day_violation_chance() if GameState.has_method("get_day_violation_chance") else default_violation_chance
	var day_violations: Array = GameState.get_day_enabled_violations() if GameState.has_method("get_day_enabled_violations") else []
	var forced_country: String = ""

	var unique_char: UniquePassengerData = null
	if is_instance_valid(_current_floor_npc) and _current_floor_npc.has_meta("unique_character"):
		var u: Variant = _current_floor_npc.get_meta("unique_character")
		if u is UniquePassengerData:
			unique_char = u as UniquePassengerData
	if unique_char == null and booth_person.has_meta("unique_character"):
		var ub: Variant = booth_person.get_meta("unique_character")
		if ub is UniquePassengerData:
			unique_char = ub as UniquePassengerData

	if is_instance_valid(_current_floor_npc):
		if _current_floor_npc.has_meta("passport_seed"):
			visitor_seed = int(_current_floor_npc.get_meta("passport_seed"))
		if _current_floor_npc.has_meta("forced_country"):
			forced_country = str(_current_floor_npc.get_meta("forced_country"))
		elif _current_floor_npc.has_meta("country_id"):
			forced_country = str(_current_floor_npc.get_meta("country_id"))
		if _current_floor_npc.has_meta("violation_chance"):
			violation_chance = float(_current_floor_npc.get_meta("violation_chance"))
		if _current_floor_npc.has_meta("enabled_violations"):
			var meta_v: Variant = _current_floor_npc.get_meta("enabled_violations")
			if meta_v is Array:
				day_violations = meta_v
		if bool(_current_floor_npc.get_meta("force_clean", false)):
			violation_chance = 0.0
		if _current_floor_npc.has_meta("forced_violations"):
			var fv: Variant = _current_floor_npc.get_meta("forced_violations")
			if fv is Array and not (fv as Array).is_empty():
				violation_chance = 1.0
				day_violations = (fv as Array).duplicate()

	if unique_char != null:
		if not unique_char.country_id.strip_edges().is_empty():
			forced_country = unique_char.country_id
		if unique_char.force_clean_passport:
			violation_chance = 0.0
		if not unique_char.forced_violations.is_empty():
			violation_chance = 1.0
			day_violations = unique_char.forced_violations.duplicate()

	forced_country = forced_country.strip_edges().to_lower()
	if not forced_country.is_empty() and passport_gen.get_layout(forced_country).is_empty():
		push_warning("PassportDesk: неизвестный country_id '%s', используется случайная страна." % forced_country)
		forced_country = ""

	give_passport_from_visitor(
		visitor_seed,
		visitor_gender,
		current_date,
		weekday,
		violation_chance,
		forced_country,
		day_violations,
		appearance,
		unique_char
	)

func _on_booth_passenger_exited(_outcome: String) -> void:
	_current_floor_npc = null
	_awaiting_return = false
	_pending_decision = ""
	if is_instance_valid(current_doc):
		clear_passport(true)

func give_passport_from_visitor(
	visitor_seed: int,
	visitor_gender: String,
	current_date: Dictionary = {},
	weekday: int = 1,
	violation_chance: float = -1.0,
	forced_country: String = "",
	enabled_violations_override: Array = [],
	visitor_appearance: Dictionary = {},
	unique_char: UniquePassengerData = null
) -> void:
	clear_passport(false)

	var effective_date: Dictionary = DEFAULT_DATE.duplicate() if current_date.is_empty() else current_date
	var effective_chance: float = default_violation_chance if violation_chance < 0.0 else clampf(violation_chance, 0.0, 1.0)
	var pass_sex: String = "F" if visitor_gender.to_lower() == "f" else "M"
	var flow: String = PassportGenerator.get_flow_for_weekday(weekday)

	var enabled_violations: Array[String] = []
	if not enabled_violations_override.is_empty():
		for item in enabled_violations_override:
			enabled_violations.append(str(item))
	else:
		enabled_violations = ["expired", "invalid_city", "wrong_photo"]
		if include_stamp_violations:
			enabled_violations.append_array(["missing_stamp", "unexpected_stamp"])

	var doc_data: Dictionary = passport_gen.generate(
		name_loader,
		visitor_seed,
		pass_sex,
		effective_date,
		forced_country,
		effective_chance,
		flow,
		"skoatia",
		enabled_violations
	)

	if doc_data.is_empty():
		return

	_apply_unique_overrides_to_doc(doc_data, unique_char)

	var country_id: String = str(doc_data.get("country_id", ""))
	var layout: Dictionary = passport_gen.get_layout(country_id)

	var doc: PassportDoc = PASSPORT_SCENE.instantiate() as PassportDoc
	doc.open_on_x = open_on_x
	doc.open_threshold_x = open_threshold_x
	doc.drag_bounds = drag_bounds
	doc.left_desk_top_y = left_desk_top_y
	if introscope_node != null:
		doc.introscope_node = introscope_node
	if not no_shadow_rects.is_empty():
		doc.no_shadow_rects = no_shadow_rects
	add_child(doc)
	doc.setup(doc_data, layout, null, surname_first)
	doc.set_open(false, false)
	doc.picked_up.connect(_on_passport_picked_up)
	doc.dropped.connect(_on_passport_dropped)

	_apply_passport_portrait(doc, doc_data, visitor_gender, visitor_seed, visitor_appearance)

	doc.position = _get_spawn_pos().round()
	doc.mouse_filter = Control.MOUSE_FILTER_STOP # Можно перехватить сразу, не дожидаясь конца анимации

	current_doc = doc
	current_data = doc_data

	if passport_give_sound != null:
		_play_audio_stream(passport_give_sound)
	elif not is_instance_valid(booth_person) or booth_person.get("paper_sound") == null:
		_play_sfx_path(SFX_GIVE_PATH)

	var lo_deg: float = minf(spawn_rotation_min_deg, spawn_rotation_max_deg)
	var hi_deg: float = maxf(spawn_rotation_min_deg, spawn_rotation_max_deg)
	var target_angle: float = randf_range(lo_deg, hi_deg)
	var start_angle: float = 0.0 if animate_spawn_rotation else target_angle
	doc.set_closed_rotation_deg(start_angle)

	_slide_tween = doc.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_property(doc, "position", _get_rest_pos().round(), 0.28)
	if animate_spawn_rotation:
		_slide_tween.tween_method(doc.set_closed_rotation_deg, start_angle, target_angle, 0.28)

	passport_issued.emit(doc, doc_data)
	print("[Паспорт] %s | %s | Нарушения: %s" % [
		country_id,
		NameLoader.format_name(doc_data.get("name_parts", {}), surname_first),
		str(doc_data.get("discrepancies", []))
	])


func _apply_unique_overrides_to_doc(doc_data: Dictionary, unique_char: UniquePassengerData) -> void:
	if unique_char == null:
		return

	var custom_name: String = unique_char.display_name.strip_edges()
	if not custom_name.is_empty():
		var split_idx: int = custom_name.find(" ")
		var first_part: String = custom_name.substr(0, split_idx).strip_edges() if split_idx != -1 else custom_name
		var last_part: String = custom_name.substr(split_idx + 1).strip_edges() if split_idx != -1 else ""

		var np_var: Variant = doc_data.get("name_parts", {})
		var np: Dictionary = (np_var as Dictionary).duplicate() if np_var is Dictionary else {}
		if np.has("first") or np.has("last"):
			np["first"] = first_part
			np["last"] = last_part
		elif np.has("first_name") or np.has("last_name"):
			np["first_name"] = first_part
			np["last_name"] = last_part
		elif np.has("given") or np.has("surname"):
			np["given"] = first_part
			np["surname"] = last_part
		elif np.has("name") or np.has("surname"):
			np["name"] = first_part
			np["surname"] = last_part
		else:
			if not np.is_empty():
				print("[PassportDesk] Нестандартные ключи name_parts: ", np.keys())
			np["first"] = first_part
			np["last"] = last_part
		doc_data["name_parts"] = np

		if doc_data.has("full_name"):
			doc_data["full_name"] = custom_name
		if doc_data.has("name"):
			doc_data["name"] = custom_name

	var custom_city: String = unique_char.issuing_city.strip_edges()
	if not custom_city.is_empty():
		if doc_data.has("issuing_city"):
			doc_data["issuing_city"] = custom_city
		elif doc_data.has("city"):
			doc_data["city"] = custom_city
		elif doc_data.has("iss"):
			doc_data["iss"] = custom_city
		else:
			doc_data["issuing_city"] = custom_city

func _on_passport_picked_up(doc: PassportDoc) -> void:
	if doc == current_doc and _slide_tween != null and _slide_tween.is_running():
		_slide_tween.kill()
		_slide_tween = null


func is_awaiting_return() -> bool:
	return _awaiting_return


func request_verdict(decision: String) -> bool:
	if not require_manual_return or decision == "detained":
		_awaiting_return = false
		_pending_decision = ""
		return false

	if not is_instance_valid(current_doc) or current_data.is_empty():
		return false

	_awaiting_return = true
	_pending_decision = decision
	verdict_pending.emit(decision)
	print("[Вердикт] Выбрано: %s — перетащите паспорт обратно в окно" % decision)
	return true

func _on_passport_dropped(doc: PassportDoc) -> void:
	var doc_center: Vector2 = doc.position + doc.size * 0.5
	var mouse_pos: Vector2 = get_local_mouse_position()
	print("[DROP] awaiting=%s same=%s open=%s center=%s mouse=%s in_center=%s in_mouse=%s zone=%s" % [
		_awaiting_return,
		doc == current_doc,
		doc.is_open,
		doc_center,
		mouse_pos,
		return_zone_rect.has_point(doc_center),
		return_zone_rect.has_point(mouse_pos),
		return_zone_rect,
	])
	if not _awaiting_return or doc != current_doc:
		return

	if not return_zone_rect.has_point(doc_center) and not return_zone_rect.has_point(mouse_pos):
		return

	doc.consume_drop() # Отменяем гравитацию/отскок — паспорт уходит пассажиру
	var decision: String = _pending_decision
	_awaiting_return = false
	_pending_decision = ""

	resolve_current_passport(decision)
	if is_instance_valid(floor_manager) and floor_manager.has_method("complete_player_resolution"):
		floor_manager.complete_player_resolution(decision)


func resolve_current_passport(decision: String) -> Dictionary:
	_awaiting_return = false
	_pending_decision = ""

	if current_data.is_empty():
		clear_passport(true)
		return {}

	var discrepancies: Array = current_data.get("discrepancies", [])
	var expected: String = "approved" if discrepancies.is_empty() else "denied"
	var is_correct: bool = (decision == expected) or (decision == "detained" and not discrepancies.is_empty())

	var result := {
		"decision": decision,
		"expected": expected,
		"is_correct": is_correct,
		"discrepancies": discrepancies.duplicate(),
		"data": current_data.duplicate(true),
	}

	print("[Вердикт] Игрок: %s | Ожидалось: %s | Верно: %s | Нарушения: %s" % [
		decision, expected, str(is_correct), str(discrepancies)
	])

	clear_passport(true)
	passport_resolved.emit(result)
	return result


func resolve_from_pc(decision: String) -> void:
	if is_instance_valid(floor_manager) and floor_manager.has_method("resolve_player_passenger"):
		floor_manager.resolve_player_passenger(decision)
	else:
		resolve_current_passport(decision)


func _apply_passport_portrait(
	doc: PassportDoc,
	doc_data: Dictionary,
	visitor_gender: String,
	visitor_seed: int,
	visitor_appearance: Dictionary
) -> void:
	if not is_instance_valid(_photo_dummy):
		return
	_sync_dummy_palettes()

	var is_wrong_photo: bool = bool(doc_data.get("wrong_photo", false))

	if not is_wrong_photo:
		if not visitor_appearance.is_empty():
			_photo_dummy.apply_appearance(visitor_appearance)
			doc.set_portrait_from_passenger(_photo_dummy, true)
			return
		var p_node := booth_person.get("passenger") as Node2D if is_instance_valid(booth_person) else null
		if is_instance_valid(p_node):
			doc.set_portrait_from_passenger(p_node, true)
		return

	var p_sex: String = "f" if visitor_gender.to_lower() == "f" else "m"
	var opp_sex: String = "m" if p_sex == "f" else "f"
	if not _photo_dummy.get_enabled_sheets(opp_sex).is_empty():
		p_sex = opp_sex

	var sheets: Array[int] = _photo_dummy.get_enabled_sheets(p_sex)
	if sheets.is_empty():
		sheets = _photo_dummy.get_available_sheets(p_sex)
	if not sheets.is_empty():
		var fake_appearance: Dictionary = _photo_dummy.generate_random(p_sex, visitor_seed + 777, "", sheets, -1)
		if not fake_appearance.is_empty():
			_photo_dummy.apply_appearance(fake_appearance)
			doc.set_portrait_from_passenger(_photo_dummy, true)
			return

	doc_data["wrong_photo"] = false
	var discs: Array = doc_data.get("discrepancies", [])
	discs.erase("wrong_photo")
	doc_data["discrepancies"] = discs
	if not visitor_appearance.is_empty():
		_photo_dummy.apply_appearance(visitor_appearance)
		doc.set_portrait_from_passenger(_photo_dummy, true)


func clear_passport(animate: bool = true) -> void:
	if _slide_tween != null and _slide_tween.is_running():
		_slide_tween.kill()
		_slide_tween = null

	_awaiting_return = false
	_pending_decision = ""

	var old_doc := current_doc
	current_doc = null
	current_data = {}

	if not is_instance_valid(old_doc):
		return

	old_doc.consume_drop()
	if not animate:
		old_doc.queue_free()
		return

	if passport_take_sound != null:
		_play_audio_stream(passport_take_sound)
	else:
		_play_sfx_path(SFX_TAKE_PATH)

	old_doc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	old_doc.set_open(false, false)
	old_doc.pivot_offset = old_doc.size * 0.5
	var tw := old_doc.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(old_doc, "position", (old_doc.position + Vector2(0.0, 10.0)).round(), 0.18)
	tw.tween_property(old_doc, "scale", Vector2(0.75, 0.75), 0.18)
	tw.tween_property(old_doc, "modulate:a", 0.0, 0.18)
	tw.tween_method(old_doc.set_closed_rotation_deg, old_doc.get_closed_rotation_deg(), 0.0, 0.18)
	tw.finished.connect(old_doc.queue_free)


func _play_audio_stream(stream: AudioStream) -> void:
	if _sfx_player == null or stream == null:
		return
	_sfx_player.stream = stream
	_sfx_player.pitch_scale = randf_range(0.97, 1.03)
	_sfx_player.play()


func _play_sfx_path(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	_play_audio_stream(load(path) as AudioStream)
