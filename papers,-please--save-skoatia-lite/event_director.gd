extends Node

signal event_started(event_id: String)
signal event_finished(event_id: String)

const DEFAULT_TYPE_SOUND_PATH: String = "res://sounds/text-reveal2.wav"

@export var shift_clock: Node
@export var floor_manager: Node2D
@export var auto_play_shift_start: bool = true

@export_group("UI и переходы")
@export var speech_button: BaseButton
@export var day_intro_overlay: Control
@export var day_title_label: Label
@export var music_fade_duration: float = 7.0
@export var shift_end_delay: float = 1.4
@export_file("*.tscn") var newspaper_scene: String = "res://Newspapers/newspaper.tscn"
@export_file("*.tscn") var main_menu_scene: String = "res://main_menu/main_menu.tscn"

@export_group("Скип катсцены")
@export var allow_skip_cutscene: bool = true
@export var skip_on_click: bool = true
@export var skip_fade_duration: float = 0.18 # 0.0 — убрать мгновенно, >0 — короткий фейд уже на финальной точке

@export_group("Печать текста и звук")
@export var type_start_delay: float = 0.45 # Пауза перед началом печати
@export var char_interval: float = 0.055   # Интервал между буквами
@export var newline_pause: float = 0.35    # Пауза перед строкой «ДЕНЬ X»
@export var type_sound: AudioStream        # Звук печати (если пусто — ищет AudioStreamPlayer в DayTitleLabel или text-reveal2.wav)

@export_group("Падение плашки дня")
@export_range(0.15, 0.85, 0.01) var first_drop_ratio: float = 0.42 # На какую часть высоты срывается в 1-й фазе (↓)
@export var first_drop_duration: float = 0.16                      # Длительность 1-го падения (↓)
@export var bounce_up_pixels: float = 18.0                         # Высота отскока вверх (↑)
@export var bounce_duration: float = 0.11                          # Длительность отскока (↑)
@export var final_drop_duration: float = 0.24                      # Длительность финального падения (↓)
@export var drop_sound: AudioStream                                # Основной звук падения (или дочерний AudioStreamPlayer в DayIntroOverlay)
@export var drop_impact_sound: AudioStream                         # Опционально: отдельный стук в момент отскока

@export_group("Иград и коллеги")
@export var staff_anim_prefix: String = "Man0"
@export var colleague_speed: float = 42.0
@export var igrad_speed: float = 42.0
@export var igrad_delay: float = 0.7
@export var igrad_entry: Marker2D
@export var igrad_booth: Marker2D
@export var igrad_custom_path: Array[Marker2D] = []

@export_group("Уникальные пассажиры")
@export var unique_passengers: Array[UniquePassengerData] = []

var _pending_staff: int = 0
var _is_typing: bool = false
var _controls_unlocked: bool = false
var _type_player: Node
var _drop_player: Node
var _drop_impact_player: AudioStreamPlayer

var _cutscene_active: bool = false
var _cutscene_skipped: bool = false
var _cutscene_token: int = 0
var _shift_start_finished: bool = false
var _active_staff: Array[Dictionary] = [] # [{ "actor": Node2D, "final_pos": Vector2 }]

func _ready() -> void:
	if BackgroundMusic.has_method("fade_out"):
		BackgroundMusic.fade_out(music_fade_duration)

	_setup_audio_players()

	var day_data: Dictionary = GameState.get_day_data()

	if floor_manager:
		if floor_manager.has_method("configure_shift"):
			var quota: int = int(day_data.get("passenger_quota", 0))
			var scripted: Array = []
			if GameState.has_method("get_day_scripted_passengers"):
				scripted = GameState.get_day_scripted_passengers().duplicate()
			for ch: UniquePassengerData in unique_passengers:
				if ch == null:
					continue
				if ch.appear_day != GameState.current_day:
					print("[UNIQUE] пропущен %s: appear_day=%d != current_day=%d" % [ch.id, ch.appear_day, GameState.current_day])
					continue
				if ch.appear_slot > 0:
					scripted.append({"slot": ch.appear_slot, "profile": ch.to_profile_dict()})
				else:
					scripted.append(ch.to_profile_dict())
			print("[UNIQUE] day=%d | in_inspector=%d | sent_to_floor=%d" % [GameState.current_day, unique_passengers.size(), scripted.size()])
			floor_manager.configure_shift(quota, scripted)
		if floor_manager.has_signal("shift_completed") and not floor_manager.shift_completed.is_connected(_on_shift_completed):
			floor_manager.shift_completed.connect(_on_shift_completed)

	if shift_clock:
		var dur: float = float(day_data.get("shift_duration_sec", 300.0))
		if shift_clock.has_method("configure_and_reset"):
			shift_clock.configure_and_reset(dur)
		if shift_clock.has_signal("shift_time_up") and not shift_clock.shift_time_up.is_connected(_on_shift_time_up):
			shift_clock.shift_time_up.connect(_on_shift_time_up)
		if floor_manager and "shift_clock" in floor_manager and floor_manager.get("shift_clock") == null:
			floor_manager.set("shift_clock", shift_clock)

	if day_title_label:
		day_title_label.text = String(day_data.get("date_title", "ДЕНЬ %d" % GameState.current_day))

	if day_intro_overlay:
		day_intro_overlay.visible = auto_play_shift_start
		day_intro_overlay.modulate.a = 1.0

	if auto_play_shift_start:
		var start_event: String = String(day_data.get("start_event", "shift_start_colleagues"))
		_cutscene_token += 1
		_cutscene_skipped = false
		_shift_start_finished = false
		_cutscene_active = (start_event == "shift_start_colleagues")

		_set_speech_locked(true)
		if day_title_label:
			day_title_label.visible_characters = 0
			_type_day_title(_cutscene_token)

		call_deferred("_start_initial_event", start_event, _cutscene_token)

func _start_initial_event(event_id: String, token: int) -> void:
	if token != _cutscene_token or _cutscene_skipped:
		return
	play_event(event_id)

func _input(event: InputEvent) -> void:
	if not allow_skip_cutscene or not _cutscene_active or _cutscene_skipped:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_BRACKETLEFT]:
			get_viewport().set_input_as_handled()
			skip_shift_start()
	elif skip_on_click and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		skip_shift_start()

func skip_shift_start() -> void:
	if not _cutscene_active or _cutscene_skipped:
		return

	_cutscene_skipped = true
	_cutscene_active = false
	_cutscene_token += 1 # Отменяет все ожидающие таймеры спавна и печать текста
	_is_typing = false
	_pending_staff = 0

	var staff_snapshot: Array[Dictionary] = _active_staff.duplicate()
	_active_staff.clear()

	for entry in staff_snapshot:
		var actor := entry.get("actor") as Node2D
		if not is_instance_valid(actor):
			continue
		var final_pos: Vector2 = entry.get("final_pos", actor.position)

		if actor.path_finished.is_connected(_on_actor_path_finished):
			actor.path_finished.disconnect(_on_actor_path_finished)
		actor.set_process(false)
		actor.set_physics_process(false)
		actor.position = final_pos.round()

		if skip_fade_duration <= 0.0:
			actor.queue_free()
		else:
			var tw := create_tween()
			tw.tween_property(actor, "modulate:a", 0.0, skip_fade_duration)
			tw.tween_callback(func() -> void:
				if is_instance_valid(actor):
					actor.queue_free()
			)

	_unlock_controls()
	_emit_shift_start_finished()

func _setup_audio_players() -> void:
	var sounds_bus: StringName = &"Sounds" if AudioServer.get_bus_index("Sounds") != -1 else &"Master"

	# 1. Звук печати DayTitleLabel
	if type_sound:
		_type_player = _create_player(type_sound, sounds_bus)
	else:
		var label_player: Node = _find_child_audio_player(day_title_label)
		if label_player:
			_type_player = label_player
		elif ResourceLoader.exists(DEFAULT_TYPE_SOUND_PATH):
			_type_player = _create_player(load(DEFAULT_TYPE_SOUND_PATH) as AudioStream, sounds_bus)

	# 2. Основной звук падения DayIntroOverlay
	if drop_sound:
		_drop_player = _create_player(drop_sound, sounds_bus)
	else:
		var overlay_player: Node = _find_child_audio_player(day_intro_overlay)
		if overlay_player:
			_drop_player = overlay_player

	# 3. Опциональный звук удара/отскока
	if drop_impact_sound:
		_drop_impact_player = _create_player(drop_impact_sound, sounds_bus)

func _create_player(stream: AudioStream, bus_name: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus_name
	player.stream = stream
	add_child(player)
	return player

func _find_child_audio_player(owner_node: Node) -> Node:
	if not owner_node:
		return null
	for child in owner_node.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer2D:
			return child
	return null

func _play_audio(player: Node) -> void:
	if player and player.get("stream") != null:
		player.call("play")

func _type_day_title(token: int) -> void:
	if not day_title_label:
		return

	_is_typing = true

	if type_start_delay > 0.0:
		await get_tree().create_timer(type_start_delay).timeout
	else:
		await get_tree().process_frame

	if token != _cutscene_token or not _is_typing or not is_instance_valid(day_title_label):
		return

	var full_text: String = day_title_label.text
	var total_chars: int = day_title_label.get_total_character_count()
	var count_spaces: bool = total_chars >= full_text.replace("\n", "").length()
	var count_newlines: bool = total_chars >= full_text.length()

	var shown: int = 0
	for i: int in range(full_text.length()):
		if token != _cutscene_token or not _is_typing or not is_instance_valid(day_title_label):
			return

		var ch: String = full_text[i]

		if ch == "\n":
			if count_newlines:
				shown += 1
				day_title_label.visible_characters = shown
			await get_tree().create_timer(newline_pause).timeout
			if token != _cutscene_token or not _is_typing or not is_instance_valid(day_title_label):
				return
			continue

		if ch == " " or ch == "\t":
			if count_spaces:
				shown += 1
				day_title_label.visible_characters = shown
			await get_tree().create_timer(char_interval).timeout
			if token != _cutscene_token or not _is_typing or not is_instance_valid(day_title_label):
				return
			continue

		shown += 1
		day_title_label.visible_characters = shown
		_play_audio(_type_player)

		await get_tree().create_timer(char_interval).timeout

	if token != _cutscene_token:
		return
	if is_instance_valid(day_title_label):
		day_title_label.visible_characters = -1
	_is_typing = false

func play_event(event_id: String) -> void:
	if not floor_manager:
		push_warning("EventDirector: не назначен Floor Manager в Inspector!")
		_cutscene_active = false
		_unlock_controls()
		return

	event_started.emit(event_id)
	match event_id:
		"shift_start_colleagues":
			if not _cutscene_active:
				_cutscene_token += 1
				_cutscene_skipped = false
				_shift_start_finished = false
				_cutscene_active = true
			_run_shift_start()
		_:
			push_warning("EventDirector: неизвестное событие '%s'" % event_id)

func finish_current_day() -> void:
	if GameState.advance_day():
		SceneTransition.change_scene(newspaper_scene, 0.8, 0.4)
	else:
		SceneTransition.change_scene(main_menu_scene, 1.0, 0.5)

func _on_shift_time_up() -> void:
	if floor_manager and floor_manager.has_method("end_shift_intake"):
		floor_manager.end_shift_intake()

func _on_shift_completed(stats: Dictionary) -> void:
	_set_speech_locked(true)
	print("Смена завершена: ", stats)
	if GameState.has_method("set_last_shift_stats"):
		GameState.set_last_shift_stats(stats)
	if shift_end_delay > 0.0:
		await get_tree().create_timer(shift_end_delay).timeout
	finish_current_day()

# --- СПАВНЕР СОТРУДНИКА ТАМОЖНИ ---

func _spawn_staff(start_marker: Marker2D, speed_val: float) -> Node2D:
	if not floor_manager.npc_scene or not start_marker:
		return null

	var actor: Node2D = floor_manager.npc_scene.instantiate()
	actor.anim_prefix = staff_anim_prefix
	actor.is_customs_staff = true
	actor.speed = speed_val
	actor.modulate = Color.WHITE
	actor.position = floor_manager.get_marker_pos(start_marker)
	actor.path_finished.connect(_on_actor_path_finished)
	floor_manager.get_characters_parent().add_child(actor)
	return actor

func _remove_active_staff(actor: Node2D) -> void:
	for i in range(_active_staff.size() - 1, -1, -1):
		if _active_staff[i].get("actor") == actor:
			_active_staff.remove_at(i)

func _emit_shift_start_finished() -> void:
	if _shift_start_finished:
		return
	_shift_start_finished = true
	event_finished.emit("shift_start_colleagues")

# --- ВСТУПЛЕНИЕ: ВЫХОД КОЛЛЕГ И ИГРАДА НА СМЕНУ ---

func _run_shift_start() -> void:
	if not floor_manager.entrance_point:
		_cutscene_active = false
		_unlock_controls()
		_emit_shift_start_finished()
		return

	var token: int = _cutscene_token
	_active_staff.clear()

	var lanes: Array[Dictionary] = []
	if floor_manager.top_entry and floor_manager.top_booth:
		lanes.append({"entry": floor_manager.top_entry, "booth": floor_manager.top_booth, "delay": 0.25})
	if floor_manager.bot_entry and floor_manager.bot_booth:
		lanes.append({"entry": floor_manager.bot_entry, "booth": floor_manager.bot_booth, "delay": 1.15})

	var mid_entry_m: Marker2D = igrad_entry if igrad_entry else floor_manager.get("mid_entry") as Marker2D
	var mid_booth_m: Marker2D = igrad_booth if igrad_booth else floor_manager.get("mid_booth") as Marker2D
	var has_igrad: bool = mid_booth_m != null

	_pending_staff = lanes.size() + (1 if has_igrad else 0)
	if _pending_staff == 0:
		_cutscene_active = false
		_unlock_controls()
		_emit_shift_start_finished()
		return

	for lane in lanes:
		var entry_m: Marker2D = lane["entry"]
		var booth_m: Marker2D = lane["booth"]
		var delay: float = lane["delay"]

		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if token != _cutscene_token or _cutscene_skipped or not is_instance_valid(self):
				return

			var colleague: Node2D = _spawn_staff(floor_manager.entrance_point, colleague_speed)
			if not colleague:
				_pending_staff -= 1
				if _pending_staff <= 0:
					_emit_shift_start_finished()
				return

			var start_pos: Vector2 = colleague.position
			var entry_pos: Vector2 = floor_manager.get_marker_pos(entry_m)
			var booth_pos: Vector2 = floor_manager.get_marker_pos(booth_m)
			var final_pos: Vector2 = booth_pos + Vector2(floor_manager.booth_enter_offset_x, 0)

			_active_staff.append({"actor": colleague, "final_pos": final_pos})

			var path: Array[Vector2] = floor_manager.build_path(start_pos, entry_pos)
			path.append(final_pos)
			colleague.walk_to(path, "colleague_enter")
		)

	if has_igrad:
		get_tree().create_timer(igrad_delay).timeout.connect(func() -> void:
			if token != _cutscene_token or _cutscene_skipped or not is_instance_valid(self):
				return

			var igrad: Node2D = _spawn_staff(floor_manager.entrance_point, igrad_speed)
			if not igrad:
				_cutscene_active = false
				_unlock_controls()
				_pending_staff -= 1
				if _pending_staff <= 0:
					_emit_shift_start_finished()
				return

			var path: Array[Vector2] = []
			var current_pos: Vector2 = igrad.position

			if not igrad_custom_path.is_empty():
				for waypoint_marker in igrad_custom_path:
					if waypoint_marker:
						var wp_pos: Vector2 = floor_manager.get_marker_pos(waypoint_marker)
						path.append_array(floor_manager.build_path(current_pos, wp_pos))
						current_pos = wp_pos
			elif mid_entry_m:
				var entry_pos: Vector2 = floor_manager.get_marker_pos(mid_entry_m)
				path.append_array(floor_manager.build_path(current_pos, entry_pos))
				current_pos = entry_pos

			var booth_pos: Vector2 = floor_manager.get_marker_pos(mid_booth_m)
			var final_pos: Vector2 = booth_pos + Vector2(floor_manager.booth_enter_offset_x, 0)
			path.append(final_pos)

			_active_staff.append({"actor": igrad, "final_pos": final_pos})
			igrad.walk_to(path, "igrad_enter")
		)

# --- РЕАКЦИИ ПО ЗАВЕРШЕНИЮ МАРШРУТА ---

func _on_actor_path_finished(actor: Node2D) -> void:
	match actor.role:
		"colleague_enter", "igrad_enter":
			_remove_active_staff(actor)
			var is_igrad: bool = actor.role == "igrad_enter"
			var tween := create_tween()
			tween.tween_property(actor, "modulate:a", 0.0, 0.2)
			tween.tween_callback(func() -> void:
				if is_instance_valid(actor):
					actor.queue_free()
				if is_igrad:
					_unlock_controls()
			)

			_pending_staff -= 1
			if _pending_staff <= 0:
				_emit_shift_start_finished()

func _set_speech_locked(locked: bool) -> void:
	if not speech_button:
		return
	if "is_locked" in speech_button:
		speech_button.set("is_locked", locked)
	else:
		speech_button.disabled = locked

func _unlock_controls() -> void:
	if _controls_unlocked:
		return
	_controls_unlocked = true
	_cutscene_active = false

	_is_typing = false
	if _type_player and _type_player.has_method("stop"):
		_type_player.call("stop")
	if day_title_label:
		day_title_label.visible_characters = -1
	_set_speech_locked(false)

	if day_intro_overlay and day_intro_overlay.visible:
		_play_audio(_drop_player)

		var start_y: float = day_intro_overlay.position.y
		var panel_height: float = maxf(day_intro_overlay.size.y, 245.0)
		var first_stop_y: float = start_y + panel_height * first_drop_ratio
		var bounce_y: float = first_stop_y - bounce_up_pixels
		var end_y: float = start_y + panel_height + 40.0

		var tween := create_tween()
		# Фаза 1: резкий срыв вниз (↓)
		tween.tween_property(day_intro_overlay, "position:y", first_stop_y, first_drop_duration)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_IN)
		# Опциональный стук в момент зацепа/отскока
		if _drop_impact_player:
			tween.tween_callback(func() -> void: _play_audio(_drop_impact_player))
		# Фаза 2: короткий отскок вверх (↑)
		tween.tween_property(day_intro_overlay, "position:y", bounce_y, bounce_duration)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)
		# Фаза 3: окончательное падение за нижний край (↓)
		tween.tween_property(day_intro_overlay, "position:y", end_y, final_drop_duration)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_IN)
		tween.tween_callback(func() -> void:
			day_intro_overlay.visible = false
		)
