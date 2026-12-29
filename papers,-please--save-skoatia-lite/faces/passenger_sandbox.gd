extends Node2D

const PANEL_WIDTH := 255.0
const DOC_PHOTO_SCRIPT := preload("res://faces/document_photo.gd")

enum RandomMode {
	ENABLED_ONLY = 0,     # Только листы, включённые в main.tscn
	ALL_SHEETS = 1,       # Все листы из res://faces (включая черновики)
	MIX_FOCUS_SHEET = 2,  # Обязательно с участием выбранного листа + активные
	FOCUS_SHEET_ONLY = 3, # Только детали с выбранного листа
}

@onready var passenger: Node2D = $Passenger

var _gender: String = "m"
var _focus_sheet: int = 0
var _random_mode: int = RandomMode.ENABLED_ONLY
var _section_sheet_filter: Dictionary = {"head": -1, "body": -1, "eyes": -1, "mouth": -1} # -1 = Все

var _head_key: String = "0_0"
var _body_key: String = "0_0"
var _eyes_key: String = "0_0"
var _mouth_key: String = "0_0"
var _colors: Dictionary = {}
var _zoom: float = 3.0
var _space_count: int = 0
var _excl_pal_idx: int = -1 # -1 = обычные палитры, >= 0 = индекс эксклюзивной

var _lbl_counter: Label
var _btn_m: Button
var _btn_f: Button
var _sheet_bar: GridContainer
var _sheet_buttons: Dictionary = {}
var _chk_sheet_enabled: CheckBox
var _opt_random_mode: OptionButton

var _part_filters: Dictionary = {}
var _part_grids: Dictionary = {}
var _part_buttons: Dictionary = {"head": {}, "body": {}, "eyes": {}, "mouth": {}}
var _chk_body_allow: CheckBox
var _chk_body_excl: CheckBox
var _chk_head_own_body: CheckBox
var _chk_eyes_allow: CheckBox
var _chk_mouth_allow: CheckBox
var _chk_recolor: CheckBox
var _chk_mix: CheckBox
var _lbl_combo_status: Label
var _lbl_palette_status: Label
var _lbl_offsets: Dictionary = {}
var _lbl_save_status: Label

var _doc_panel: PanelContainer
var _btn_show_doc: Button
var _doc_photo: Control
var _lbl_doc_size: Label
var _btn_doc_passport: Button
var _btn_doc_id: Button
var _chk_doc_paper: CheckBox
var _chk_preview_flip: CheckBox

func _ready() -> void:
	passenger.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	get_viewport().size_changed.connect(_update_passenger_transform)

	passenger.load_all_discovered_sheets()
	_ensure_valid_focus_sheet()
	_build_ui()
	_rebuild_sheet_controls()
	_rebuild_all_part_grids()
	_colors = passenger.roll_colors()
	_select_random_valid()
	_update_passenger_transform()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	if event.ctrl_pressed and event.keycode == KEY_S:
		_on_save_pressed()
		get_viewport().set_input_as_handled()
		return

	match event.keycode:
		KEY_SPACE:
			_space_count += 1
			if _lbl_counter:
				_lbl_counter.text = "Отработано (пробелов): %d" % _space_count
			_select_random_valid()
		KEY_M:
			_set_gender("m")
		KEY_F:
			_set_gender("f")
		KEY_P:
			_toggle_doc_panel()
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
			var delta := Vector2.ZERO
			if event.keycode == KEY_UP:      delta.y = -1
			elif event.keycode == KEY_DOWN:  delta.y = 1
			elif event.keycode == KEY_LEFT:  delta.x = -1
			elif event.keycode == KEY_RIGHT: delta.x = 1

			if event.ctrl_pressed:
				_nudge_offset("body", delta)
			elif event.shift_pressed:
				_nudge_offset("mouth", delta)
			else:
				_nudge_offset("eyes", delta)

# --- СБОРКА ИНТЕРФЕЙСА ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var panel := PanelContainer.new()
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.offset_right = PANEL_WIDTH
	var compact_theme := Theme.new()
	compact_theme.default_font_size = 11
	panel.theme = compact_theme
	layer.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "РЕДАКТОР ПАССАЖИРОВ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	_lbl_counter = Label.new()
	_lbl_counter.text = "Отработано (пробелов): 0"
	_lbl_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_counter.modulate = Color(0.75, 0.95, 1.0)
	vbox.add_child(_lbl_counter)

	var gender_row := HBoxContainer.new()
	_btn_m = _make_btn("Мужчины (M)", _set_gender.bind("m"))
	_btn_f = _make_btn("Женщины (F)", _set_gender.bind("f"))
	var btn_rand := _make_btn("Рандом (Space)", _select_random_valid)
	gender_row.add_child(_btn_m)
	gender_row.add_child(_btn_f)
	gender_row.add_child(btn_rand)
	vbox.add_child(gender_row)

	# БЛОК ЛИСТОВ
	var sheet_hdr := HBoxContainer.new()
	var lbl_sh := Label.new()
	lbl_sh.text = "Листы в res://faces (✓ = в игре):"
	lbl_sh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_sh.modulate = Color(0.9, 0.9, 0.75)
	sheet_hdr.add_child(lbl_sh)
	var btn_rescan := _make_btn("↻", _on_rescan_sheets)
	btn_rescan.size_flags_horizontal = Control.SIZE_SHRINK_END
	btn_rescan.custom_minimum_size.x = 30
	sheet_hdr.add_child(btn_rescan)
	vbox.add_child(sheet_hdr)

	_sheet_bar = GridContainer.new()
	_sheet_bar.columns = 7
	_sheet_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_sheet_bar)

	_chk_sheet_enabled = _make_check("Лист включён в игре (main)", _on_toggle_sheet_enabled)
	vbox.add_child(_chk_sheet_enabled)

	var mode_row := HBoxContainer.new()
	var lbl_mode := Label.new()
	lbl_mode.text = "Space:"
	mode_row.add_child(lbl_mode)
	_opt_random_mode = OptionButton.new()
	_opt_random_mode.focus_mode = Control.FOCUS_NONE
	_opt_random_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_random_mode.add_item("Только включённые в игре", RandomMode.ENABLED_ONLY)
	_opt_random_mode.add_item("Все листы (с черновиками)", RandomMode.ALL_SHEETS)
	_opt_random_mode.add_item("Тест фокус-листа + активные", RandomMode.MIX_FOCUS_SHEET)
	_opt_random_mode.add_item("Только фокус-лист", RandomMode.FOCUS_SHEET_ONLY)
	_opt_random_mode.item_selected.connect(_on_random_mode_changed)
	mode_row.add_child(_opt_random_mode)
	vbox.add_child(mode_row)

	_lbl_combo_status = Label.new()
	_lbl_combo_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_lbl_combo_status)

	vbox.add_child(HSeparator.new())

	# 1. ГОЛОВА
	vbox.add_child(_make_section_header("1. Голова (лист:ячейка):", "head"))
	_part_grids["head"] = _make_part_grid()
	vbox.add_child(_part_grids["head"])

	# 2. ТЕЛО
	vbox.add_child(_make_section_header("2. Тело / одежда:", "body"))
	_part_grids["body"] = _make_part_grid()
	vbox.add_child(_part_grids["body"])
	_chk_body_allow = _make_check("Разрешить это тело для головы", _on_toggle_allowed.bind("body"))
	_chk_body_excl = _make_check("Эксклюзив тела (только своему донору)", _on_toggle_body_exclusive)
	_chk_head_own_body = _make_check("Голова носит только своё родное тело", _on_toggle_head_only_own_body)
	vbox.add_child(_chk_body_allow)
	vbox.add_child(_chk_body_excl)
	vbox.add_child(_chk_head_own_body)

	# 3. ГЛАЗА
	vbox.add_child(_make_section_header("3. Глаза:", "eyes"))
	_part_grids["eyes"] = _make_part_grid()
	vbox.add_child(_part_grids["eyes"])
	_chk_eyes_allow = _make_check("Разрешить эти глаза для головы", _on_toggle_allowed.bind("eyes"))
	vbox.add_child(_chk_eyes_allow)

	# 4. РОТ / НОС
	vbox.add_child(_make_section_header("4. Рот и нос:", "mouth"))
	_part_grids["mouth"] = _make_part_grid()
	vbox.add_child(_part_grids["mouth"])
	_chk_mouth_allow = _make_check("Разрешить этот рот для головы", _on_toggle_allowed.bind("mouth"))
	vbox.add_child(_chk_mouth_allow)

	vbox.add_child(HSeparator.new())

	# СДВИГИ ДЛЯ ТЕКУЩЕЙ ПАРЫ
	var lbl_off := Label.new()
	lbl_off.text = "Сдвиги для текущей пары (px):"
	lbl_off.modulate = Color(0.9, 0.9, 0.75)
	vbox.add_child(lbl_off)
	vbox.add_child(_make_offset_row("body",  "Голова:"))
	vbox.add_child(_make_offset_row("eyes",  "Глаза:"))
	vbox.add_child(_make_offset_row("mouth", "Рот:"))

	var hint := Label.new()
	hint.text = "Стрелки: глаза | Shift: рот | Ctrl: голова"
	hint.modulate = Color(0.75, 0.75, 0.75)
	hint.add_theme_font_size_override("font_size", 11)
	vbox.add_child(hint)

	vbox.add_child(HSeparator.new())

	# ВИД И ПАЛИТРЫ
	var zoom_row := HBoxContainer.new()
	for z in [1, 2, 3, 4]:
		zoom_row.add_child(_make_btn("%dx" % z, _set_zoom.bind(float(z))))
	vbox.add_child(zoom_row)

	var pal_row := HBoxContainer.new()
	pal_row.add_child(_make_btn("Общая палитра", _on_roll_common_palette))
	pal_row.add_child(_make_btn("Эксклюзивная →", _on_cycle_exclusive_palette))
	vbox.add_child(pal_row)
	vbox.add_child(_make_btn("Вывести для .tres → Output", _on_print_for_tres))

	_lbl_palette_status = Label.new()
	_lbl_palette_status.add_theme_font_size_override("font_size", 12)
	_lbl_palette_status.modulate = Color(0.85, 0.9, 1.0)
	vbox.add_child(_lbl_palette_status)

	_chk_recolor = _make_check("Перекраска (Use Recolor)", func(on: bool):
		passenger.use_recolor = on
		_apply_current()
	)
	_chk_recolor.set_pressed_no_signal(passenger.use_recolor)
	vbox.add_child(_chk_recolor)

	_chk_mix = _make_check("Микс лица и одежды", func(on: bool):
		passenger.mix_face_and_clothes = on
		_on_roll_common_palette()
	)
	_chk_mix.set_pressed_no_signal(passenger.mix_face_and_clothes)
	vbox.add_child(_chk_mix)

	vbox.add_child(HSeparator.new())

	# СОХРАНЕНИЕ
	var save_row := HBoxContainer.new()
	var btn_save := _make_btn("Сохранить JSON (Ctrl+S)", _on_save_pressed)
	btn_save.modulate = Color(0.75, 1.0, 0.75)
	var btn_reload := _make_btn("Откатить", _on_reload_pressed)
	save_row.add_child(btn_save)
	save_row.add_child(btn_reload)
	vbox.add_child(save_row)

	_lbl_save_status = Label.new()
	_lbl_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_lbl_save_status.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_lbl_save_status)

	# КНОПКА ВОЗВРАТА ОКОШКА ФОТО (видна, когда карточка свёрнута)
	_btn_show_doc = _make_btn("Фото [P]", _toggle_doc_panel)
	_btn_show_doc.theme = compact_theme
	_btn_show_doc.anchor_left = 1.0
	_btn_show_doc.anchor_right = 1.0
	_btn_show_doc.offset_left = -74.0
	_btn_show_doc.offset_right = -8.0
	_btn_show_doc.offset_top = 8.0
	_btn_show_doc.visible = false
	layer.add_child(_btn_show_doc)

	# КОМПАКТНОЕ ПРЕВЬЮ ФОТО (правый верхний угол)
	_doc_panel = PanelContainer.new()
	_doc_panel.theme = compact_theme
	_doc_panel.anchor_left = 1.0
	_doc_panel.anchor_right = 1.0
	_doc_panel.anchor_top = 0.0
	_doc_panel.anchor_bottom = 0.0
	_doc_panel.offset_left = -116.0
	_doc_panel.offset_right = -8.0
	_doc_panel.offset_top = 8.0
	layer.add_child(_doc_panel)

	var doc_margin := MarginContainer.new()
	doc_margin.add_theme_constant_override("margin_left", 6)
	doc_margin.add_theme_constant_override("margin_right", 6)
	doc_margin.add_theme_constant_override("margin_top", 5)
	doc_margin.add_theme_constant_override("margin_bottom", 6)
	_doc_panel.add_child(doc_margin)

	var doc_vbox := VBoxContainer.new()
	doc_vbox.add_theme_constant_override("separation", 4)
	doc_margin.add_child(doc_vbox)

	var doc_hdr := HBoxContainer.new()
	_lbl_doc_size = Label.new()
	_lbl_doc_size.text = "Паспорт 40×48"
	_lbl_doc_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_doc_size.modulate = Color(0.9, 0.9, 0.75)
	doc_hdr.add_child(_lbl_doc_size)

	var btn_hide_doc := _make_btn("×", _toggle_doc_panel)
	btn_hide_doc.size_flags_horizontal = Control.SIZE_SHRINK_END
	btn_hide_doc.custom_minimum_size = Vector2(20, 18)
	doc_hdr.add_child(btn_hide_doc)
	doc_vbox.add_child(doc_hdr)

	var photo_center := CenterContainer.new()
	photo_center.custom_minimum_size = Vector2(80, 96)
	doc_vbox.add_child(photo_center)

	_doc_photo = DOC_PHOTO_SCRIPT.new()
	_doc_photo.preview_zoom = 2
	photo_center.add_child(_doc_photo)

	var doc_btn_row := HBoxContainer.new()
	_btn_doc_passport = _make_btn("40×48", func():
		_doc_photo.set_preset_passport()
		_lbl_doc_size.text = "Паспорт 40×48"
		_btn_doc_passport.modulate = Color(0.65, 1.0, 0.75)
		_btn_doc_id.modulate = Color.WHITE
	)
	_btn_doc_passport.modulate = Color(0.65, 1.0, 0.75)

	_btn_doc_id = _make_btn("32×38", func():
		_doc_photo.set_preset_id()
		_lbl_doc_size.text = "ID 32×38"
		_btn_doc_id.modulate = Color(0.65, 1.0, 0.75)
		_btn_doc_passport.modulate = Color.WHITE
	)
	doc_btn_row.add_child(_btn_doc_passport)
	doc_btn_row.add_child(_btn_doc_id)
	doc_vbox.add_child(doc_btn_row)

	_chk_doc_paper = _make_check("Растр бумаги", func(on: bool):
		_doc_photo.use_paper_filter = on
	)
	_chk_doc_paper.set_pressed_no_signal(true)
	doc_vbox.add_child(_chk_doc_paper)

	_chk_preview_flip = _make_check("Флип ↔", func(_on: bool):
		_update_passenger_transform()
		_sync_doc_photo()
	)
	doc_vbox.add_child(_chk_preview_flip)

func _make_section_header(text: String, part_type: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.modulate = Color(0.9, 0.9, 0.75)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	opt.custom_minimum_size.x = 92
	opt.item_selected.connect(_on_section_filter_changed.bind(part_type))
	row.add_child(opt)
	_part_filters[part_type] = opt
	return row

func _make_btn(text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(callback)
	return btn

func _make_check(text: String, callback: Callable) -> CheckBox:
	var chk := CheckBox.new()
	chk.text = text
	chk.focus_mode = Control.FOCUS_NONE
	chk.toggled.connect(callback)
	return chk

func _make_part_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return grid

func _make_offset_row(part_type: String, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var lbl_name := Label.new()
	lbl_name.text = title
	lbl_name.custom_minimum_size.x = 56
	row.add_child(lbl_name)

	row.add_child(_make_btn("←", _nudge_offset.bind(part_type, Vector2(-1, 0))))
	row.add_child(_make_btn("↑", _nudge_offset.bind(part_type, Vector2(0, -1))))
	row.add_child(_make_btn("↓", _nudge_offset.bind(part_type, Vector2(0, 1))))
	row.add_child(_make_btn("→", _nudge_offset.bind(part_type, Vector2(1, 0))))

	var lbl_val := Label.new()
	lbl_val.custom_minimum_size.x = 46
	lbl_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(lbl_val)
	_lbl_offsets[part_type] = lbl_val

	row.add_child(_make_btn("0", _reset_offset.bind(part_type)))
	return row

# --- ПЕРЕСБОРКА СПИСКОВ ЛИСТОВ И КНОПОК ---

func _ensure_valid_focus_sheet() -> void:
	var avail: Array[int] = passenger.get_available_sheets(_gender)
	if avail.is_empty():
		_focus_sheet = 0
		return
	if not (_focus_sheet in avail):
		_focus_sheet = avail[0]

func _rebuild_sheet_controls() -> void:
	_ensure_valid_focus_sheet()
	var avail: Array[int] = passenger.get_available_sheets(_gender)

	for child in _sheet_bar.get_children():
		child.queue_free()
	_sheet_buttons.clear()

	for s_idx in avail:
		var btn := _make_btn(str(s_idx), _on_select_focus_sheet.bind(s_idx))
		_sheet_bar.add_child(btn)
		_sheet_buttons[s_idx] = btn

	var default_filter := -1 if avail.size() <= 3 else _focus_sheet
	for ptype in ["head", "body", "eyes", "mouth"]:
		var opt: OptionButton = _part_filters[ptype]
		var cur_filter: int = int(_section_sheet_filter.get(ptype, default_filter))
		if cur_filter != -1 and not (cur_filter in avail):
			cur_filter = default_filter
		_section_sheet_filter[ptype] = cur_filter

		opt.clear()
		opt.add_item("Все (%d)" % avail.size(), 9999)
		var select_idx := 0
		for i in range(avail.size()):
			var s_idx := avail[i]
			opt.add_item("Лист %d" % s_idx, s_idx)
			if cur_filter == s_idx:
				select_idx = i + 1
		opt.select(select_idx)

func _rebuild_all_part_grids() -> void:
	var all_keys: Array[String] = passenger.get_donor_keys(_gender)
	if not all_keys.is_empty():
		if not (_head_key in all_keys):  _head_key = all_keys[0]
		if not (_body_key in all_keys):  _body_key = all_keys[0]
		if not (_eyes_key in all_keys):  _eyes_key = all_keys[0]
		if not (_mouth_key in all_keys): _mouth_key = all_keys[0]

	for ptype in ["head", "body", "eyes", "mouth"]:
		_rebuild_single_part_grid(ptype)

func _rebuild_single_part_grid(ptype: String) -> void:
	var grid: GridContainer = _part_grids[ptype]
	for child in grid.get_children():
		child.queue_free()
	_part_buttons[ptype].clear()

	var f_sheet: int = int(_section_sheet_filter.get(ptype, -1))
	var filter_arr: Array[int] = []
	if f_sheet >= 0:
		filter_arr.append(f_sheet)
	var keys: Array[String] = passenger.get_donor_keys(_gender, filter_arr)

	for d_key in keys:
		var btn := _make_btn(d_key.replace("_", ":"), _select_part.bind(ptype, d_key))
		grid.add_child(btn)
		_part_buttons[ptype][d_key] = btn

# --- ЛОГИКА РЕДАКТИРОВАНИЯ ---

func _set_gender(g: String) -> void:
	_gender = g
	_rebuild_sheet_controls()
	_rebuild_all_part_grids()
	_apply_current()
	_refresh_ui()

func _on_rescan_sheets() -> void:
	passenger.rescan_sheets()
	passenger.load_all_discovered_sheets()
	_rebuild_sheet_controls()
	_rebuild_all_part_grids()
	_apply_current()
	_refresh_ui()
	_lbl_save_status.text = "Папка res://faces пересканирована."
	_lbl_save_status.modulate = Color(0.8, 0.9, 1.0)

func _on_select_focus_sheet(sheet_idx: int) -> void:
	_focus_sheet = sheet_idx
	if passenger.get_available_sheets(_gender).size() > 3:
		_section_sheet_filter["head"] = sheet_idx
		_rebuild_sheet_controls()
		_rebuild_single_part_grid("head")
	_refresh_ui()

func _on_toggle_sheet_enabled(enabled: bool) -> void:
	passenger.set_sheet_enabled(_gender, _focus_sheet, enabled)
	_mark_dirty()
	_refresh_ui()

func _on_random_mode_changed(index: int) -> void:
	_random_mode = _opt_random_mode.get_item_id(index)
	_refresh_ui()

func _on_section_filter_changed(index: int, ptype: String) -> void:
	var opt: OptionButton = _part_filters[ptype]
	var item_id := opt.get_item_id(index)
	_section_sheet_filter[ptype] = -1 if item_id == 9999 else item_id
	_rebuild_single_part_grid(ptype)
	_refresh_ui()

func _select_part(part_type: String, d_key: String) -> void:
	match part_type:
		"head":  _head_key = d_key
		"body":  _body_key = d_key
		"eyes":  _eyes_key = d_key
		"mouth": _mouth_key = d_key
	_apply_current()
	_refresh_ui()

func _select_random_valid() -> void:
	var excl_name := ""
	var excl_names: Array[String] = passenger.get_exclusive_palette_names()
	if _excl_pal_idx >= 0 and _excl_pal_idx < excl_names.size():
		excl_name = excl_names[_excl_pal_idx]

	var sheets_override: Array[int] = []
	var force_sheet: int = -1

	match _random_mode:
		RandomMode.ENABLED_ONLY:
			sheets_override = passenger.get_enabled_sheets(_gender)
		RandomMode.ALL_SHEETS:
			sheets_override = passenger.get_available_sheets(_gender)
		RandomMode.MIX_FOCUS_SHEET:
			sheets_override = passenger.get_enabled_sheets(_gender)
			if not (_focus_sheet in sheets_override):
				sheets_override.append(_focus_sheet)
			force_sheet = _focus_sheet
		RandomMode.FOCUS_SHEET_ONLY:
			sheets_override = [_focus_sheet]

	var used_seed: int = randi()
	var data: Dictionary = passenger.generate_random(_gender, used_seed, excl_name, sheets_override, force_sheet)
	if data.is_empty():
		return
	print("SEED: ", used_seed, " | gender: ", _gender, " | excl: ", excl_name)

	var parts: Dictionary = data["parts"]
	_head_key  = str(parts["head"])
	_body_key  = str(parts["body"])
	_eyes_key  = str(parts["eyes"])
	_mouth_key = str(parts["mouth"])
	_colors    = data["colors"]

	var need_filter_sync := false
	for ptype in ["head", "body", "eyes", "mouth"]:
		var f_val: int = int(_section_sheet_filter[ptype])
		if f_val >= 0:
			var part_sheet := int(_current_part_key(ptype).split("_")[0])
			if f_val != part_sheet:
				_section_sheet_filter[ptype] = part_sheet
				need_filter_sync = true
	if need_filter_sync:
		_rebuild_sheet_controls()
		_rebuild_all_part_grids()

	_sync_doc_photo()
	_refresh_ui()

func _on_toggle_allowed(allowed: bool, part_type: String) -> void:
	passenger.set_part_allowed(_gender, _head_key, part_type, _current_part_key(part_type), allowed)
	_mark_dirty()
	_refresh_ui()

func _on_toggle_body_exclusive(exclusive: bool) -> void:
	passenger.set_body_exclusive(_gender, _body_key, exclusive)
	_mark_dirty()
	_refresh_ui()

func _on_toggle_head_only_own_body(only_own: bool) -> void:
	passenger.set_head_only_own_body(_gender, _head_key, only_own)
	_mark_dirty()
	_refresh_ui()

func _nudge_offset(part_type: String, delta: Vector2) -> void:
	var p_key := _current_part_key(part_type)
	var cur: Vector2 = passenger.get_pair_offset(_gender, _head_key, part_type, p_key)
	passenger.set_pair_offset(_gender, _head_key, part_type, p_key, cur + delta)
	_mark_dirty()
	_apply_current()
	_refresh_ui()

func _reset_offset(part_type: String) -> void:
	var p_key := _current_part_key(part_type)
	passenger.set_pair_offset(_gender, _head_key, part_type, p_key, Vector2.ZERO)
	_mark_dirty()
	_apply_current()
	_refresh_ui()

func _on_roll_common_palette() -> void:
	_excl_pal_idx = -1
	_colors = passenger.roll_colors(null, "")
	_apply_current()
	_refresh_ui()

func _on_cycle_exclusive_palette() -> void:
	var names: Array[String] = passenger.get_exclusive_palette_names()
	if names.is_empty():
		return
	_excl_pal_idx = (_excl_pal_idx + 1) % names.size()
	_colors = passenger.roll_colors(null, names[_excl_pal_idx])
	_apply_current()
	_refresh_ui()

func _set_zoom(z: float) -> void:
	_zoom = z
	_update_passenger_transform()

func _on_save_pressed() -> void:
	if passenger.save_rules():
		_lbl_save_status.text = "Сохранено в %s (+ бэкап .bak)" % passenger.rules_file_path
		_lbl_save_status.modulate = Color(0.55, 1.0, 0.55)
	else:
		_lbl_save_status.text = "Ошибка сохранения! См. Output."
		_lbl_save_status.modulate = Color(1.0, 0.45, 0.45)

func _on_reload_pressed() -> void:
	passenger.load_rules()
	_apply_current()
	_refresh_ui()
	_lbl_save_status.text = "Правила загружены из файла."
	_lbl_save_status.modulate = Color(0.8, 0.85, 1.0)

func _mark_dirty() -> void:
	_lbl_save_status.text = "Есть несохранённые правки * (Ctrl+S)"
	_lbl_save_status.modulate = Color(1.0, 0.85, 0.45)

func _current_part_key(part_type: String) -> String:
	match part_type:
		"body":  return _body_key
		"eyes":  return _eyes_key
		"mouth": return _mouth_key
	return _head_key

func _apply_current() -> void:
	var data := {
		"gender": _gender,
		"parts": {
			"body":  _body_key,
			"head":  _head_key,
			"eyes":  _eyes_key,
			"mouth": _mouth_key,
		},
		"colors": _colors,
	}
	passenger.apply_appearance(data)
	_sync_doc_photo()

func _sync_doc_photo() -> void:
	if _doc_photo != null:
		_doc_photo.sync_from_passenger(passenger)

func _toggle_doc_panel() -> void:
	if _doc_panel == null:
		return
	_doc_panel.visible = not _doc_panel.visible
	if _btn_show_doc != null:
		_btn_show_doc.visible = not _doc_panel.visible
	_update_passenger_transform()

func _update_passenger_transform() -> void:
	var vp := get_viewport_rect().size
	var right_pad: float = 112.0 if (_doc_panel != null and _doc_panel.visible) else 0.0
	var preview_center := Vector2(PANEL_WIDTH + (vp.x - PANEL_WIDTH - right_pad) * 0.5, vp.y * 0.5)
	var mirrored: bool = _chk_preview_flip != null and _chk_preview_flip.button_pressed
	var sign_x: float = -1.0 if mirrored else 1.0
	passenger.scale = Vector2(_zoom * sign_x, _zoom)
	passenger.position = (preview_center - Vector2(75.0 * sign_x, 60.0) * _zoom).round()

func _refresh_ui() -> void:
	_btn_m.modulate = Color(0.7, 0.9, 1.0) if _gender == "m" else Color.WHITE
	_btn_f.modulate = Color(0.7, 0.9, 1.0) if _gender == "f" else Color.WHITE

	var prefix := "M" if _gender == "m" else "F"
	for s_idx in _sheet_buttons.keys():
		var btn: Button = _sheet_buttons[s_idx]
		var enabled: bool = passenger.is_sheet_enabled(_gender, int(s_idx))
		var label := ("✓%d" % int(s_idx)) if enabled else str(int(s_idx))
		if int(s_idx) == _focus_sheet:
			btn.text = "[%s]" % label
			btn.modulate = Color(0.65, 1.0, 0.75) if enabled else Color(1.0, 0.9, 0.55)
		else:
			btn.text = label
			btn.modulate = Color(0.85, 1.0, 0.85) if enabled else Color(0.65, 0.65, 0.65)

	var focus_enabled: bool = passenger.is_sheet_enabled(_gender, _focus_sheet)
	_chk_sheet_enabled.text = "Лист %s%d включён в игре (main)" % [prefix, _focus_sheet]
	_chk_sheet_enabled.set_pressed_no_signal(focus_enabled)

	for d_key in _part_buttons["head"].keys():
		var b: Button = _part_buttons["head"][d_key]
		var short_name := str(d_key).replace("_", ":")
		b.text = "[%s]" % short_name if str(d_key) == _head_key else short_name
		b.modulate = Color(0.65, 0.9, 1.0) if str(d_key) == _head_key else Color.WHITE

	var head_only_own: bool = passenger.is_head_only_own_body(_gender, _head_key)

	for ptype in ["body", "eyes", "mouth"]:
		var cur_key := _current_part_key(ptype)
		for d_key in _part_buttons[ptype].keys():
			var key_str := str(d_key)
			var btn: Button = _part_buttons[ptype][key_str]
			var allowed: bool = passenger.is_part_allowed(_gender, _head_key, ptype, key_str)
			var blocked_excl: bool = (ptype == "body") and passenger.is_body_exclusive(_gender, key_str) and key_str != _head_key
			var blocked_own: bool = (ptype == "body") and head_only_own and key_str != _head_key
			var is_own_excl: bool = (ptype == "body") and passenger.is_body_exclusive(_gender, key_str) and key_str == _head_key

			var blocked_total := (not allowed) or blocked_excl or blocked_own
			var tag := key_str.replace("_", ":")
			if blocked_total:
				tag = "×" + tag
			elif is_own_excl:
				tag = "*" + tag
			if key_str == cur_key:
				tag = "[" + tag + "]"
			btn.text = tag

			if key_str == cur_key:
				btn.modulate = Color(1.0, 0.65, 0.65) if blocked_total else Color(0.65, 1.0, 0.75)
			elif blocked_total:
				btn.modulate = Color(0.65, 0.5, 0.5)
			else:
				btn.modulate = Color.WHITE

	var body_allowed: bool = passenger.is_part_allowed(_gender, _head_key, "body", _body_key)
	var body_excl: bool = passenger.is_body_exclusive(_gender, _body_key)
	var eyes_allowed: bool = passenger.is_part_allowed(_gender, _head_key, "eyes", _eyes_key)
	var mouth_allowed: bool = passenger.is_part_allowed(_gender, _head_key, "mouth", _mouth_key)

	_chk_body_allow.set_pressed_no_signal(body_allowed)
	_chk_body_excl.set_pressed_no_signal(body_excl)
	_chk_head_own_body.set_pressed_no_signal(head_only_own)
	_chk_eyes_allow.set_pressed_no_signal(eyes_allowed)
	_chk_mouth_allow.set_pressed_no_signal(mouth_allowed)

	var body_ok := body_allowed and (not body_excl or _body_key == _head_key) and (not head_only_own or _body_key == _head_key)
	if body_ok and eyes_allowed and mouth_allowed:
		_lbl_combo_status.text = "Комбинация РАЗРЕШЕНА (%s / %s / %s / %s)" % [
			_head_key.replace("_", ":"),
			_body_key.replace("_", ":"),
			_eyes_key.replace("_", ":"),
			_mouth_key.replace("_", ":"),
		]
		_lbl_combo_status.modulate = Color(0.55, 1.0, 0.55)
	else:
		var reasons: Array[String] = []
		if head_only_own and _body_key != _head_key:
			reasons.append("голова носит только своё тело")
		elif body_excl and _body_key != _head_key:
			reasons.append("тело эксклюзивно")
		elif not body_allowed:
			reasons.append("тело")
		if not eyes_allowed:
			reasons.append("глаза")
		if not mouth_allowed:
			reasons.append("рот")
		_lbl_combo_status.text = "ЗАПРЕЩЕНО: " + ", ".join(reasons)
		_lbl_combo_status.modulate = Color(1.0, 0.55, 0.55)

	if _excl_pal_idx >= 0:
		_lbl_palette_status.text = "Эксклюзив: %s" % _colors.get("palette_tag", "—")
	elif passenger.mix_face_and_clothes:
		_lbl_palette_status.text = "Лицо: %s | Одежда: %s" % [_colors.get("palette_tag", "—"), _colors.get("cloth_palette_tag", "—")]
	else:
		_lbl_palette_status.text = "Единая: %s" % _colors.get("palette_tag", "—")

	for ptype in ["body", "eyes", "mouth"]:
		var off: Vector2 = passenger.get_pair_offset(_gender, _head_key, ptype, _current_part_key(ptype))
		_lbl_offsets[ptype].text = "%d, %d" % [int(off.x), int(off.y)]

func _on_print_for_tres() -> void:
	var mir: String = "mirrored" if (_chk_preview_flip != null and _chk_preview_flip.button_pressed) else "normal"
	var pal: String = str(_colors.get("palette_tag", "—"))
	print("===== ДЛЯ UniquePassengerData =====")
	print("gender: %s | mirror_mode: %s | palette: %s" % [_gender, mir, pal])
	print("head_key: %s | body_key: %s | eyes_key: %s | mouth_key: %s" % [_head_key, _body_key, _eyes_key, _mouth_key])
	_lbl_save_status.text = "Внешность выведена в Output!"
	_lbl_save_status.modulate = Color(0.65, 1.0, 0.75)
