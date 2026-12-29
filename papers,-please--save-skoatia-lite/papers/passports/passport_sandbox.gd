extends Control

const PASSPORT_SCENE: PackedScene = preload("res://papers/passports/passport.tscn")

@export var open_threshold_y: float = 180.0 # если у тебя низкое разрешение (например 270p), поставь ~100
@export var violation_chance: float = 0.18
@export var passenger_scene: PackedScene

var name_loader := NameLoader.new()
var passport_gen := PassportGenerator.new()

var current_doc: PassportDoc = null
var surname_first: bool = false
var current_sex: String = "M"
var last_country: String = ""
var seed_counter: int = 100
var info_label: Label = null
var _src_passenger: Node2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	name_loader.load_for_language("ru")
	print("NameLoader загрузил локаль: ", name_loader.loaded_from_lang)

	if not passport_gen.load_layouts():
		push_error("Не удалось загрузить " + PassportGenerator.LAYOUTS_PATH)
		return

	_create_debug_helpers()
	_init_portrait_generator()
	spawn_passport("")


func _create_debug_helpers() -> void:
	# Красная линия порога: выше — закрытый (30×40), ниже — открытый (130×162)
	var line := ColorRect.new()
	line.color = Color(1.0, 0.3, 0.3, 0.55)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.offset_top = open_threshold_y
	line.offset_bottom = open_threshold_y + 1.0
	add_child(line)

	info_label = Label.new()
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_label.position = Vector2(8, 6)
	info_label.add_theme_font_size_override("font_size", 10)
	add_child(info_label)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return

	match key_event.physical_keycode:
		KEY_SPACE:
			spawn_passport(last_country)
		KEY_1, KEY_KP_1:
			spawn_passport("antegria")
		KEY_2, KEY_KP_2:
			spawn_passport("arstotzka")
		KEY_3, KEY_KP_3:
			spawn_passport("kolechia")
		KEY_4, KEY_KP_4:
			spawn_passport("tailon")
		KEY_5, KEY_KP_5:
			spawn_passport("unitedFed")
		KEY_6, KEY_KP_6:
			spawn_passport("obristan")
		KEY_7, KEY_KP_7:
			spawn_passport("semistan")
		KEY_8, KEY_KP_8:
			spawn_passport("juntoria")
		KEY_9, KEY_KP_9:
			spawn_passport("democria")
		KEY_0, KEY_KP_0:
			spawn_passport("skoatia")
		KEY_V:
			if is_instance_valid(current_doc):
				current_doc.clear_stamps()
		KEY_QUOTELEFT: # клавиша ~ / Ё слева от 1
			spawn_passport("")
		KEY_O:
			if is_instance_valid(current_doc):
				current_doc.set_open(not current_doc.is_open, false)
		KEY_F:
			surname_first = not surname_first
			if is_instance_valid(current_doc):
				current_doc.set_surname_first(surname_first)
			_update_hud_text()
		KEY_S:
			current_sex = "F" if current_sex == "M" else "M"
			spawn_passport(last_country)
		KEY_R:
			if passport_gen.load_layouts():
				seed_counter -= 1
				spawn_passport(last_country)


func spawn_passport(forced_country: String) -> void:
	last_country = forced_country
	seed_counter += 1

	var keep_open: bool = false
	var spawn_pos: Vector2 = Vector2(40, 40)
	if is_instance_valid(current_doc):
		keep_open = current_doc.is_open
		spawn_pos = current_doc.position
		current_doc.queue_free()

	var flow: String = PassportGenerator.get_flow_for_weekday(1) # 1 = Пн (прилёт), 2 = Вт (вылет)
	var doc_data: Dictionary = passport_gen.generate(
		name_loader,
		seed_counter,
		current_sex,
		{"year": 1987, "month": 11, "day": 8},
		forced_country,
		violation_chance,
		flow
	)
	if doc_data.is_empty():
		return

	var country_id: String = str(doc_data.get("country_id", ""))
	var layout: Dictionary = passport_gen.get_layout(country_id)

	var outer_path: String = str(layout.get("outer", ""))
	var inner_path: String = str(layout.get("inner", ""))
	if not ResourceLoader.exists(outer_path):
		push_warning("Нет outer PNG для %s: %s" % [country_id, outer_path])
	if not ResourceLoader.exists(inner_path):
		push_warning("Нет inner PNG для %s: %s" % [country_id, inner_path])

	var doc: PassportDoc = PASSPORT_SCENE.instantiate()
	doc.open_threshold_y = open_threshold_y
	add_child(doc)
	doc.setup(doc_data, layout, null, surname_first)

	_apply_generated_portrait(doc, doc_data)

	doc.set_open(keep_open, false)
	doc.position = spawn_pos
	current_doc = doc

	print("--- Паспорт #%d ---" % seed_counter)
	print("Страна: %s | Поток: %s | Пол: %s" % [country_id, flow, current_sex])
	print("Имя: %s | Город: %s | Срок: %s | Номер: %s" % [
		NameLoader.format_name(doc_data.get("name_parts", {}), surname_first),
		str(doc_data.get("issuing_city", "")),
		str(doc_data.get("exp_date", "")),
		str(doc_data.get("passport_number", ""))
	])
	print("Нарушения: ", doc_data.get("discrepancies", []))
	_update_hud_text()


func _init_portrait_generator() -> void:
	if passenger_scene == null:
		return
	var inst := passenger_scene.instantiate()
	if not (inst is Node2D):
		inst.queue_free()
		push_warning("PassportSandbox: корневой узел passenger_scene должен быть Node2D")
		return
	_src_passenger = inst as Node2D
	_src_passenger.visible = false
	_src_passenger.scale = Vector2.ONE
	add_child(_src_passenger)
	if _src_passenger.has_method("load_all_discovered_sheets"):
		_src_passenger.load_all_discovered_sheets()


func _apply_generated_portrait(doc: PassportDoc, doc_data: Dictionary) -> void:
	if not is_instance_valid(_src_passenger):
		return

	var is_wrong_photo: bool = bool(doc_data.get("wrong_photo", false))
	var p_sex: String = "f" if current_sex.to_upper() == "F" else "m"
	var p_seed: int = seed_counter

	if is_wrong_photo:
		var opp_sex: String = "m" if p_sex == "f" else "f"
		if not _src_passenger.get_enabled_sheets(opp_sex).is_empty():
			p_sex = opp_sex
		p_seed = seed_counter + 777

	var sheets: Array[int] = _src_passenger.get_enabled_sheets(p_sex)
	if sheets.is_empty():
		sheets = _src_passenger.get_available_sheets(p_sex)
	if sheets.is_empty():
		return

	var appearance: Dictionary = _src_passenger.generate_random(p_sex, p_seed, "", sheets, -1)
	if appearance.is_empty():
		return

	_src_passenger.apply_appearance(appearance)
	doc.set_portrait_from_passenger(_src_passenger, true)


func _update_hud_text() -> void:
	if info_label == null:
		return
	var fmt: String = "Фамилия, Имя" if surname_first else "Имя Фамилия"
	var sex_text: String = "ЖЕН" if current_sex == "F" else "МУЖ"
	var c: String = last_country if not last_country.is_empty() else "рандом"
	info_label.text = "[Space] новый | [~] рандом | [O] откр/закр | [F] %s | [S] %s | [R] JSON (%s)\n1:ant 2:ars 3:kol 4:tai 5:uni 6:obr 7:sem 8:jun 9:dem 0:sko" % [
		fmt, sex_text, c
	]
