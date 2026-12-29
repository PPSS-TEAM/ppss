extends Control

const CONFIG_PATH: String = "res://papers/doc_editor_config.json"
const SIDEBAR_WIDTH: float = 225.0
const DOC_PHOTO_SCRIPT := preload("res://faces/document_photo.gd")

@export var passenger_scene: PackedScene

var config: Dictionary = {}
var doc_defs: Array = []
var current_doc_idx: int = 0
var current_doc_def: Dictionary = {}
var layout_data: Dictionary = {}
var current_variant_id: String = ""
var selected_field_id: String = ""

var hidden_fields: Dictionary = {}
var locked_fields: Dictionary = {}
var custom_texts: Dictionary = {}

var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
var is_dirty: bool = false

# Canvas / viewport
var zoom: int = 2
var pan_offset: Vector2 = Vector2.ZERO
var show_grid: bool = true
var show_guides: bool = true
var show_outer: bool = false
var doc_size: Vector2 = Vector2(130, 162)
var hover_doc_px: Vector2i = Vector2i(-1, -1)

# Drag state
var drag_mode: String = "" # "", "move", "resize", "pan"
var drag_start_mouse: Vector2 = Vector2.ZERO
var drag_start_pos: Vector2 = Vector2.ZERO
var drag_start_size: Vector2 = Vector2.ZERO
var drag_start_pan: Vector2 = Vector2.ZERO
var drag_before_snapshot: Dictionary = {}

# Test data state
var test_mode: int = 0 # 0=Random, 1=Worst, 2=Custom
var current_sex: String = "M"
var surname_first: bool = false
var enable_violations: bool = false
var seed_counter: int = 100

var name_loader: NameLoader = NameLoader.new()
var passport_gen: PassportGenerator = PassportGenerator.new()
var generated_passport_data: Dictionary = {}

# Extracted base theme & portrait from preview_scene
var base_font: Font = null
var base_font_size: int = 8
var base_font_color: Color = Color(0.22, 0.19, 0.17, 1.0)
var fallback_portrait_tex: Texture2D = null

# SubViewport render tree (1:1 native pixel fidelity)
var preview_viewport: SubViewport = null
var vp_bg: TextureRect = null
var vp_rect_nodes: Dictionary = {}
var vp_label_nodes: Dictionary = {}
var field_visual_rects: Dictionary = {}
var field_anchor_points: Dictionary = {}

# UI references
var _ui_updating: bool = false
var ui_theme: Theme = null
var left_panel: PanelContainer = null
var toggle_panel_btn: Button = null
var doc_type_opt: OptionButton = null
var variant_opt: OptionButton = null
var layers_grid: GridContainer = null
var btn_vis_sel: Button = null
var btn_lock_sel: Button = null
var canvas_area: Control = null
var status_label: Label = null
var zoom_label: Label = null

var sel_title_label: Label = null
var spin_x: SpinBox = null
var spin_y: SpinBox = null
var size_row: HBoxContainer = null
var spin_w: SpinBox = null
var spin_h: SpinBox = null
var align_row: HBoxContainer = null
var align_opt: OptionButton = null
var custom_text_row: HBoxContainer = null
var custom_text_edit: LineEdit = null

var field_color_row: HBoxContainer = null
var field_color_btn: ColorPickerButton = null
var field_color_edit: LineEdit = null

var inner_opt: OptionButton = null
var outer_opt: OptionButton = null
var outer_row: HBoxContainer = null
var font_path_edit: LineEdit = null
var font_size_spin: SpinBox = null
var font_color_btn: ColorPickerButton = null
var font_color_edit: LineEdit = null

var test_mode_opt: OptionButton = null
var sex_btn: Button = null
var name_order_btn: Button = null
var violations_chk: CheckBox = null
var save_btn: Button = null

var file_dialog: FileDialog = null
var _file_dialog_target: String = ""
var new_doc_dialog: AcceptDialog = null
var new_variant_dialog: AcceptDialog = null
var new_field_dialog: AcceptDialog = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_loader.load_for_language("ru")
	_load_or_create_config()
	_build_preview_viewport()
	_build_ui()
	_select_doc_type(0)
	get_viewport().size_changed.connect(func() -> void: canvas_area.queue_redraw())
	call_deferred("_auto_fit_zoom")


# ==============================================================================
# CONFIG & SCHEMAS
# ==============================================================================

func _load_or_create_config() -> void:
	if FileAccess.file_exists(CONFIG_PATH):
		var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
		if f != null:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.data is Dictionary and j.data.has("documents"):
				config = j.data
				doc_defs = config["documents"]
				if not doc_defs.is_empty():
					return

	config = {
		"documents": [
			{
				"id": "passport",
				"label": "Паспорт",
				"json_path": "res://papers/passports/passports_layout.json",
				"assets_dir": "res://papers/passports",
				"preview_scene": "res://papers/passports/passport.tscn",
				"default_size": [130, 162],
				"has_outer": true,
				"fields": [
					{"id": "photo", "label": "Фото", "kind": "rect", "pos_key": "photo_pos", "size_key": "photo_size", "default_pos": [8, 97], "default_size": [40, 48], "color": "#44ccff"},
					{"id": "stamp", "label": "Штампы", "kind": "rect", "pos_key": "stamp_pos", "size_key": "stamp_size", "default_pos": [18, 16], "default_size": [94, 52], "color": "#ffaa22"},
					{"id": "name", "label": "Имя", "kind": "text", "pos_key": "name_pos", "align_key": "name_align", "default_pos": [8, 86], "sample": "Сид Вишес", "worst": "Александр Константинович", "color": "#55ff88"},
					{"id": "dob", "label": "ДР", "kind": "text", "pos_key": "dob_pos", "align_key": "dob_align", "default_pos": [70, 99], "sample": "14.07.1959", "worst": "28.12.1988", "color": "#55ff88"},
					{"id": "sex", "label": "Пол", "kind": "text", "pos_key": "sex_pos", "align_key": "sex_align", "default_pos": [70, 108], "sample": "МУЖ", "worst": "ЖЕН", "color": "#55ff88"},
					{"id": "iss", "label": "Город", "kind": "text", "pos_key": "iss_pos", "align_key": "iss_align", "default_pos": [70, 117], "sample": "Грандшкент", "worst": "Вост. Грештин", "color": "#55ff88"},
					{"id": "exp", "label": "Срок", "kind": "text", "pos_key": "exp_pos", "align_key": "exp_align", "default_pos": [70, 126], "sample": "08.02.1985", "worst": "28.12.1988", "color": "#55ff88"},
					{"id": "number", "label": "Номер", "kind": "text", "pos_key": "number_pos", "align_key": "number_align", "default_pos": [70, 149], "sample": "NHYFX-ZU75F", "worst": "WWWWW-WWWWW", "color": "#55ff88"}
				]
			}
		]
	}
	doc_defs = config["documents"]
	_save_config()


func _save_config() -> void:
	_ensure_parent_dir(CONFIG_PATH)
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(_format_json(config, 0) + "\n")


# ==============================================================================
# SUBVIEWPORT (EXACT 1:1 PIXEL RENDER)
# ==============================================================================

func _build_preview_viewport() -> void:
	preview_viewport = SubViewport.new()
	preview_viewport.transparent_bg = true
	preview_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview_viewport.size = Vector2i(130, 162)
	add_child(preview_viewport)

	vp_bg = TextureRect.new()
	vp_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vp_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vp_bg.stretch_mode = TextureRect.STRETCH_SCALE
	preview_viewport.add_child(vp_bg)


func _rebuild_viewport_field_nodes() -> void:
	for n in vp_rect_nodes.values():
		if is_instance_valid(n):
			n.queue_free()
	for n in vp_label_nodes.values():
		if is_instance_valid(n):
			n.queue_free()
	vp_rect_nodes.clear()
	vp_label_nodes.clear()

	for field_raw in current_doc_def.get("fields", []):
		var fd: Dictionary = field_raw
		var fid: String = str(fd["id"])
		var kind: String = str(fd.get("kind", "text"))
		if kind == "rect":
			if fid == "photo":
				var tex_rect := TextureRect.new()
				tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
				preview_viewport.add_child(tex_rect)
				vp_rect_nodes[fid] = tex_rect
			else:
				var cr := ColorRect.new()
				cr.color = Color(1.0, 0.65, 0.15, 0.16)
				preview_viewport.add_child(cr)
				vp_rect_nodes[fid] = cr
		else:
			var lbl := Label.new()
			lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			lbl.clip_text = false
			lbl.text_direction = Control.TEXT_DIRECTION_LTR
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			preview_viewport.add_child(lbl)
			vp_label_nodes[fid] = lbl


func _extract_defaults_from_scene(scene_path: String) -> void:
	base_font = null
	base_font_size = 8
	base_font_color = Color(0.22, 0.19, 0.17, 1.0)
	fallback_portrait_tex = null

	if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
		var packed := load(scene_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			# Временно добавляем в SceneTree, чтобы сработало наследование Theme от InnerView
			add_child(inst)
			var sample_lbl: Label = inst.find_child("NameLabel", true, false) as Label
			if sample_lbl == null:
				sample_lbl = _find_first_label(inst)
			if sample_lbl != null:
				if sample_lbl.label_settings != null:
					base_font = sample_lbl.label_settings.font
					base_font_size = sample_lbl.label_settings.font_size
					base_font_color = sample_lbl.label_settings.font_color
				else:
					base_font = sample_lbl.get_theme_font("font")
					base_font_size = sample_lbl.get_theme_font_size("font_size")
					base_font_color = sample_lbl.get_theme_color("font_color")
			var photo_node: TextureRect = inst.find_child("Photo", true, false) as TextureRect
			if photo_node != null and photo_node.texture != null:
				fallback_portrait_tex = photo_node.texture
			remove_child(inst)
			inst.queue_free()

	if fallback_portrait_tex == null:
		fallback_portrait_tex = _make_placeholder_portrait()


func _find_first_label(node: Node) -> Label:
	if node is Label:
		return node as Label
	for child in node.get_children():
		var found := _find_first_label(child)
		if found != null:
			return found
	return null


func _make_placeholder_portrait() -> ImageTexture:
	var img := Image.create(40, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.56, 0.53, 0.50, 1.0))
	for y in range(10, 30):
		for x in range(12, 28):
			img.set_pixel(x, y, Color(0.32, 0.30, 0.29, 1.0))
	for y in range(32, 48):
		for x in range(6, 34):
			img.set_pixel(x, y, Color(0.25, 0.24, 0.23, 1.0))
	return ImageTexture.create_from_image(img)


# ХУК ПОД ГЕНЕРАТОР ПАССАЖИРОВ (из PassengersSandbox + document_photo.gd)
func _generate_preview_portrait(_seed_val: int, _sex: String) -> Texture2D:
	return fallback_portrait_tex


# ==============================================================================
# COMPACT UI CONSTRUCTION (FITS LOW-RES PIXEL VIEWPORTS)
# ==============================================================================

func _make_compact_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10

	var btn_norm := StyleBoxFlat.new()
	btn_norm.bg_color = Color(0.22, 0.23, 0.26, 1.0)
	btn_norm.set_corner_radius_all(2)
	btn_norm.content_margin_left = 4
	btn_norm.content_margin_right = 4
	btn_norm.content_margin_top = 2
	btn_norm.content_margin_bottom = 2

	var btn_hover := btn_norm.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.29, 0.31, 0.36, 1.0)

	var btn_press := btn_norm.duplicate() as StyleBoxFlat
	btn_press.bg_color = Color(0.18, 0.35, 0.45, 1.0)

	for cls in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, btn_norm)
		t.set_stylebox("hover", cls, btn_hover)
		t.set_stylebox("pressed", cls, btn_press)
		t.set_stylebox("focus", cls, btn_norm)

	var le_box := StyleBoxFlat.new()
	le_box.bg_color = Color(0.13, 0.14, 0.16, 1.0)
	le_box.border_color = Color(0.3, 0.32, 0.36, 1.0)
	le_box.set_border_width_all(1)
	le_box.content_margin_left = 4
	le_box.content_margin_right = 4
	le_box.content_margin_top = 1
	le_box.content_margin_bottom = 1
	t.set_stylebox("normal", "LineEdit", le_box)

	var panel_box := StyleBoxFlat.new()
	panel_box.bg_color = Color(0.16, 0.17, 0.19, 1.0)
	panel_box.content_margin_left = 4
	panel_box.content_margin_right = 4
	panel_box.content_margin_top = 3
	panel_box.content_margin_bottom = 3
	t.set_stylebox("panel", "PanelContainer", panel_box)

	return t


func _build_ui() -> void:
	ui_theme = _make_compact_theme()

	var ui_root := HBoxContainer.new()
	ui_root.theme = ui_theme
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.add_theme_constant_override("separation", 2)
	add_child(ui_root)

	# --- LEFT SCROLLABLE SIDEBAR ---
	left_panel = PanelContainer.new()
	left_panel.custom_minimum_size.x = SIDEBAR_WIDTH
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui_root.add_child(left_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(scroll)

	var sb := VBoxContainer.new()
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb.add_theme_constant_override("separation", 4)
	scroll.add_child(sb)

	# 1. Document & variant
	var doc_row := HBoxContainer.new()
	doc_row.add_theme_constant_override("separation", 3)
	sb.add_child(doc_row)
	doc_row.add_child(_make_lbl("Док:"))
	doc_type_opt = OptionButton.new()
	doc_type_opt.focus_mode = Control.FOCUS_NONE
	doc_type_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	doc_type_opt.clip_text = true
	doc_type_opt.item_selected.connect(_select_doc_type)
	doc_row.add_child(doc_type_opt)
	doc_row.add_child(_make_btn("+", _open_new_doc_dialog, 22))

	var var_row := HBoxContainer.new()
	var_row.add_theme_constant_override("separation", 3)
	sb.add_child(var_row)
	var_row.add_child(_make_lbl("Вар:"))
	variant_opt = OptionButton.new()
	variant_opt.focus_mode = Control.FOCUS_NONE
	variant_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	variant_opt.clip_text = true
	variant_opt.item_selected.connect(_on_variant_selected)
	var_row.add_child(variant_opt)
	var_row.add_child(_make_btn("+", _open_new_variant_dialog, 22))

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 3)
	sb.add_child(save_row)
	save_btn = _make_btn("Сохранить", _save_current_json)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(save_btn)
	save_row.add_child(_make_btn("JSON", _copy_variant_json))
	save_row.add_child(_make_btn("Сброс", _reload_current_json))

	sb.add_child(HSeparator.new())

	# 2. Fields grid (compact 2-column)
	var fhdr := HBoxContainer.new()
	fhdr.add_theme_constant_override("separation", 3)
	sb.add_child(fhdr)
	var flbl := _make_lbl("Поля:")
	flbl.modulate = Color(0.9, 0.9, 0.72)
	flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fhdr.add_child(flbl)
	btn_vis_sel = _make_btn("В", _toggle_selected_visible, 22)
	btn_vis_sel.tooltip_text = "Скрыть/показать выбранное поле"
	fhdr.add_child(btn_vis_sel)
	btn_lock_sel = _make_btn("·", _toggle_selected_lock, 22)
	btn_lock_sel.tooltip_text = "Заблокировать выбранное поле"
	fhdr.add_child(btn_lock_sel)
	fhdr.add_child(_make_btn("+", _open_new_field_dialog, 22))
	fhdr.add_child(_make_btn("-", _delete_selected_field, 22))

	layers_grid = GridContainer.new()
	layers_grid.columns = 2
	layers_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layers_grid.add_theme_constant_override("h_separation", 3)
	layers_grid.add_theme_constant_override("v_separation", 3)
	sb.add_child(layers_grid)

	sb.add_child(HSeparator.new())

	# 3. Selected field inspector
	sel_title_label = _make_lbl("Поле: —")
	sel_title_label.modulate = Color(0.75, 0.95, 1.0)
	sel_title_label.clip_text = true
	sb.add_child(sel_title_label)

	var pos_row := HBoxContainer.new()
	pos_row.add_theme_constant_override("separation", 3)
	sb.add_child(pos_row)
	pos_row.add_child(_make_lbl("X:"))
	spin_x = _make_spin(-500, 1000, _on_pos_spin_changed)
	pos_row.add_child(spin_x)
	pos_row.add_child(_make_lbl("Y:"))
	spin_y = _make_spin(-500, 1000, _on_pos_spin_changed)
	pos_row.add_child(spin_y)

	size_row = HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 3)
	sb.add_child(size_row)
	size_row.add_child(_make_lbl("W:"))
	spin_w = _make_spin(1, 1000, _on_size_spin_changed)
	size_row.add_child(spin_w)
	size_row.add_child(_make_lbl("H:"))
	spin_h = _make_spin(1, 1000, _on_size_spin_changed)
	size_row.add_child(spin_h)

	align_row = HBoxContainer.new()
	align_row.add_theme_constant_override("separation", 3)
	sb.add_child(align_row)
	align_row.add_child(_make_lbl("Край:"))
	align_opt = OptionButton.new()
	align_opt.focus_mode = Control.FOCUS_NONE
	align_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	align_opt.add_item("Слева (→)", 0)
	align_opt.set_item_metadata(0, "left")
	align_opt.add_item("Справа (←)", 1)
	align_opt.set_item_metadata(1, "right")
	align_opt.add_item("По центру", 2)
	align_opt.set_item_metadata(2, "center")
	align_opt.item_selected.connect(_on_align_changed)
	align_row.add_child(align_opt)

	custom_text_row = HBoxContainer.new()
	custom_text_row.add_theme_constant_override("separation", 3)
	sb.add_child(custom_text_row)
	custom_text_row.add_child(_make_lbl("Текст:"))
	custom_text_edit = LineEdit.new()
	custom_text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_text_edit.placeholder_text = "свой тест-текст"
	custom_text_edit.text_changed.connect(_on_custom_text_changed)
	custom_text_row.add_child(custom_text_edit)

	field_color_row = HBoxContainer.new()
	field_color_row.add_theme_constant_override("separation", 3)
	sb.add_child(field_color_row)
	field_color_row.add_child(_make_lbl("Цвет:"))
	field_color_btn = ColorPickerButton.new()
	field_color_btn.focus_mode = Control.FOCUS_NONE
	field_color_btn.edit_alpha = false
	field_color_btn.custom_minimum_size = Vector2(24, 20)
	field_color_btn.color_changed.connect(_on_field_color_picked)
	field_color_row.add_child(field_color_btn)
	field_color_edit = LineEdit.new()
	field_color_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_color_edit.placeholder_text = "как общий"
	field_color_edit.text_submitted.connect(_on_field_color_text)
	field_color_row.add_child(field_color_edit)
	field_color_row.add_child(_make_btn("×", _clear_field_color, 20))

	sb.add_child(HSeparator.new())

	# 4. Textures & font overrides
	var tx_lbl := _make_lbl("Текстуры и шрифт:")
	tx_lbl.modulate = Color(0.9, 0.9, 0.72)
	sb.add_child(tx_lbl)

	var inner_row := HBoxContainer.new()
	inner_row.add_theme_constant_override("separation", 3)
	sb.add_child(inner_row)
	inner_row.add_child(_make_lbl("In:"))
	inner_opt = OptionButton.new()
	inner_opt.focus_mode = Control.FOCUS_NONE
	inner_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner_opt.clip_text = true
	inner_opt.item_selected.connect(func(idx: int) -> void: _on_tex_opt_selected("inner", inner_opt, idx))
	inner_row.add_child(inner_opt)
	inner_row.add_child(_make_btn("...", func() -> void: _open_file_picker("inner", PackedStringArray(["*.png ; PNG"])), 24))

	outer_row = HBoxContainer.new()
	outer_row.add_theme_constant_override("separation", 3)
	sb.add_child(outer_row)
	outer_row.add_child(_make_lbl("Out:"))
	outer_opt = OptionButton.new()
	outer_opt.focus_mode = Control.FOCUS_NONE
	outer_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_opt.clip_text = true
	outer_opt.item_selected.connect(func(idx: int) -> void: _on_tex_opt_selected("outer", outer_opt, idx))
	outer_row.add_child(outer_opt)
	outer_row.add_child(_make_btn("...", func() -> void: _open_file_picker("outer", PackedStringArray(["*.png ; PNG"])), 24))

	var fp_row := HBoxContainer.new()
	fp_row.add_theme_constant_override("separation", 3)
	sb.add_child(fp_row)
	font_path_edit = LineEdit.new()
	font_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_path_edit.placeholder_text = "шрифт (авто)"
	font_path_edit.text_submitted.connect(func(t: String) -> void: _set_variant_prop("font_path", t.strip_edges()))
	fp_row.add_child(font_path_edit)
	fp_row.add_child(_make_btn("...", func() -> void: _open_file_picker("font", PackedStringArray(["*.ttf, *.otf, *.fnt, *.tres ; Шрифты"])), 24))
	fp_row.add_child(_make_btn("×", func() -> void: _set_variant_prop("font_path", ""), 20))

	var fsc_row := HBoxContainer.new()
	fsc_row.add_theme_constant_override("separation", 3)
	sb.add_child(fsc_row)
	fsc_row.add_child(_make_lbl("px:"))
	font_size_spin = _make_spin(0, 64, _on_font_size_changed)
	fsc_row.add_child(font_size_spin)
	font_color_btn = ColorPickerButton.new()
	font_color_btn.focus_mode = Control.FOCUS_NONE
	font_color_btn.edit_alpha = false
	font_color_btn.custom_minimum_size = Vector2(24, 20)
	font_color_btn.color_changed.connect(_on_font_color_picked)
	fsc_row.add_child(font_color_btn)
	font_color_edit = LineEdit.new()
	font_color_edit.custom_minimum_size.x = 58
	font_color_edit.placeholder_text = "#3a322a"
	font_color_edit.text_submitted.connect(_on_font_color_text)
	fsc_row.add_child(font_color_edit)
	fsc_row.add_child(_make_btn("×", func() -> void: _set_variant_prop("font_color", ""), 20))

	sb.add_child(HSeparator.new())

	# 5. Test data
	var td_lbl := _make_lbl("Тестовые данные:")
	td_lbl.modulate = Color(0.9, 0.9, 0.72)
	sb.add_child(td_lbl)

	test_mode_opt = OptionButton.new()
	test_mode_opt.focus_mode = Control.FOCUS_NONE
	test_mode_opt.add_item("Рандом (генератор)", 0)
	test_mode_opt.add_item("Худший случай (макс.)", 1)
	test_mode_opt.add_item("Свой текст", 2)
	test_mode_opt.item_selected.connect(func(i: int) -> void: test_mode = i; _update_preview())
	sb.add_child(test_mode_opt)

	var test_btns := HBoxContainer.new()
	test_btns.add_theme_constant_override("separation", 3)
	sb.add_child(test_btns)
	var b_roll := _make_btn("Новый", _reroll_test_data)
	b_roll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_btns.add_child(b_roll)
	sex_btn = _make_btn("МУЖ", _toggle_sex)
	sex_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_btns.add_child(sex_btn)
	name_order_btn = _make_btn("Имя Фам", _toggle_name_order)
	name_order_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_btns.add_child(name_order_btn)

	violations_chk = CheckBox.new()
	violations_chk.focus_mode = Control.FOCUS_NONE
	violations_chk.text = "Опечатки / нарушения"
	violations_chk.button_pressed = enable_violations
	violations_chk.toggled.connect(func(v: bool) -> void: enable_violations = v; _reroll_test_data())
	sb.add_child(violations_chk)

	# --- RIGHT AREA (TOOLBAR + CANVAS + STATUS) ---
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.custom_minimum_size = Vector2.ZERO
	right_vbox.add_theme_constant_override("separation", 2)
	ui_root.add_child(right_vbox)

	var top_panel := PanelContainer.new()
	top_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(top_panel)

	var top_flow := HFlowContainer.new()
	top_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_flow.add_theme_constant_override("h_separation", 4)
	top_flow.add_theme_constant_override("v_separation", 2)
	top_panel.add_child(top_flow)

	toggle_panel_btn = _make_btn("◀", _toggle_sidebar, 22)
	toggle_panel_btn.tooltip_text = "Свернуть/развернуть панель [Tab]"
	top_flow.add_child(toggle_panel_btn)

	var grid_chk := CheckBox.new()
	grid_chk.focus_mode = Control.FOCUS_NONE
	grid_chk.text = "Сетка"
	grid_chk.button_pressed = show_grid
	grid_chk.toggled.connect(func(v: bool) -> void: show_grid = v; canvas_area.queue_redraw())
	top_flow.add_child(grid_chk)

	var guides_chk := CheckBox.new()
	guides_chk.focus_mode = Control.FOCUS_NONE
	guides_chk.text = "Рамки"
	guides_chk.button_pressed = show_guides
	guides_chk.toggled.connect(func(v: bool) -> void: show_guides = v; canvas_area.queue_redraw())
	top_flow.add_child(guides_chk)

	var outer_chk := CheckBox.new()
	outer_chk.focus_mode = Control.FOCUS_NONE
	outer_chk.text = "Обложка"
	outer_chk.button_pressed = show_outer
	outer_chk.toggled.connect(func(v: bool) -> void: show_outer = v; _update_preview(); call_deferred("_auto_fit_zoom"))
	top_flow.add_child(outer_chk)

	top_flow.add_child(_make_btn("-", func() -> void: _set_zoom(zoom - 1), 20))
	zoom_label = _make_lbl("2x")
	top_flow.add_child(zoom_label)
	top_flow.add_child(_make_btn("+", func() -> void: _set_zoom(zoom + 1), 20))
	top_flow.add_child(_make_btn("Авто", _auto_fit_zoom))
	top_flow.add_child(_make_btn("Отмена", _undo))

	canvas_area = Control.new()
	canvas_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_area.clip_contents = true
	canvas_area.focus_mode = Control.FOCUS_CLICK
	canvas_area.draw.connect(_on_canvas_draw)
	canvas_area.gui_input.connect(_on_canvas_gui_input)
	right_vbox.add_child(canvas_area)

	var bot_panel := PanelContainer.new()
	bot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(bot_panel)

	status_label = Label.new()
	status_label.custom_minimum_size.x = 0
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.text = "ПКМ/СКМ: двигать холст | Колесо: зум | ЛКМ: тащить поле | Стрелки: ±1px"
	bot_panel.add_child(status_label)

	# --- FILE DIALOG ---
	file_dialog = FileDialog.new()
	file_dialog.theme = ui_theme
	file_dialog.access = FileDialog.ACCESS_RESOURCES
	file_dialog.file_selected.connect(_on_file_selected)
	file_dialog.dir_selected.connect(_on_dir_selected)
	add_child(file_dialog)

	_refresh_doc_type_dropdown()


# ==============================================================================
# DOCUMENT TYPE & VARIANT LOADING
# ==============================================================================

func _refresh_doc_type_dropdown() -> void:
	_ui_updating = true
	doc_type_opt.clear()
	for i in range(doc_defs.size()):
		var d: Dictionary = doc_defs[i]
		doc_type_opt.add_item(str(d.get("label", d.get("id", "doc"))), i)
	if current_doc_idx < doc_defs.size():
		doc_type_opt.select(current_doc_idx)
	_ui_updating = false


func _select_doc_type(idx: int) -> void:
	if idx < 0 or idx >= doc_defs.size():
		return
	current_doc_idx = idx
	current_doc_def = doc_defs[idx]
	undo_stack.clear()
	redo_stack.clear()
	hidden_fields.clear()
	locked_fields.clear()
	is_dirty = false
	pan_offset = Vector2.ZERO

	_extract_defaults_from_scene(str(current_doc_def.get("preview_scene", "")))
	_rebuild_viewport_field_nodes()
	_load_layout_json()
	_populate_texture_dropdowns()
	outer_row.visible = bool(current_doc_def.get("has_outer", false))

	var fields: Array = current_doc_def.get("fields", [])
	selected_field_id = str(fields[0]["id"]) if not fields.is_empty() else ""

	_refresh_variants_dropdown()
	_rebuild_layers_list()
	_reroll_test_data()
	_sync_inspector_from_data()
	_update_save_btn()
	call_deferred("_auto_fit_zoom")


func _load_layout_json() -> void:
	layout_data.clear()
	var json_path: String = str(current_doc_def.get("json_path", ""))
	if FileAccess.file_exists(json_path):
		var f := FileAccess.open(json_path, FileAccess.READ)
		if f != null:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.data is Dictionary:
				layout_data = j.data
			else:
				_set_status("Ошибка JSON в %s (строка %d)" % [json_path, j.get_error_line()])
	if layout_data.is_empty():
		layout_data["default"] = _make_default_variant_dict()
	if str(current_doc_def.get("id", "")) == "passport":
		passport_gen.layouts = layout_data


func _make_default_variant_dict() -> Dictionary:
	var d: Dictionary = {"inner": ""}
	if bool(current_doc_def.get("has_outer", false)):
		d["outer"] = ""
	for field_raw in current_doc_def.get("fields", []):
		var fd: Dictionary = field_raw
		d[str(fd["pos_key"])] = fd.get("default_pos", [10, 10]).duplicate()
		if str(fd.get("kind", "text")) == "rect" and fd.has("size_key"):
			d[str(fd["size_key"])] = fd.get("default_size", [40, 40]).duplicate()
	return d


func _refresh_variants_dropdown() -> void:
	_ui_updating = true
	variant_opt.clear()
	var keys: Array = layout_data.keys()
	for i in range(keys.size()):
		variant_opt.add_item(str(keys[i]), i)
		variant_opt.set_item_metadata(i, str(keys[i]))
	if not keys.is_empty():
		if not layout_data.has(current_variant_id):
			current_variant_id = str(keys[0])
		var sel_i: int = keys.find(current_variant_id)
		variant_opt.select(maxi(sel_i, 0))
	else:
		current_variant_id = ""
	_ui_updating = false


func _on_variant_selected(idx: int) -> void:
	if _ui_updating or idx < 0:
		return
	current_variant_id = str(variant_opt.get_item_metadata(idx))
	undo_stack.clear()
	redo_stack.clear()
	_reroll_test_data()
	_sync_inspector_from_data()


func _populate_texture_dropdowns() -> void:
	_ui_updating = true
	inner_opt.clear()
	outer_opt.clear()
	inner_opt.add_item("(нет)", 0)
	inner_opt.set_item_metadata(0, "")
	outer_opt.add_item("(нет)", 0)
	outer_opt.set_item_metadata(0, "")

	var dir_path: String = str(current_doc_def.get("assets_dir", ""))
	if not dir_path.is_empty():
		var files: PackedStringArray = ResourceLoader.list_directory(dir_path)
		var idx: int = 1
		for fn in files:
			if fn.to_lower().ends_with(".png"):
				var full: String = dir_path.path_join(fn)
				inner_opt.add_item(fn, idx)
				inner_opt.set_item_metadata(idx, full)
				outer_opt.add_item(fn, idx)
				outer_opt.set_item_metadata(idx, full)
				idx += 1
	_ui_updating = false


func _rebuild_layers_list() -> void:
	for c in layers_grid.get_children():
		c.queue_free()

	for field_raw in current_doc_def.get("fields", []):
		var fd: Dictionary = field_raw
		var fid: String = str(fd["id"])
		var is_sel: bool = (fid == selected_field_id)
		var is_hid: bool = hidden_fields.get(fid, false)
		var is_lck: bool = locked_fields.get(fid, false)

		var prefix: String = ""
		if is_hid:
			prefix += "—"
		if is_lck:
			prefix += "*"

		var sel_btn := Button.new()
		sel_btn.focus_mode = Control.FOCUS_NONE
		sel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_btn.clip_text = true
		var title: String = prefix + str(fd.get("label", fid))
		sel_btn.text = "[%s]" % title if is_sel else title
		if is_sel:
			sel_btn.modulate = Color(0.65, 0.95, 1.0)
		elif is_hid:
			sel_btn.modulate = Color(0.6, 0.6, 0.6)
		sel_btn.pressed.connect(func() -> void:
			selected_field_id = fid
			_rebuild_layers_list()
			_sync_inspector_from_data()
			canvas_area.queue_redraw()
		)
		layers_grid.add_child(sel_btn)

	if btn_vis_sel != null:
		btn_vis_sel.text = "—" if hidden_fields.get(selected_field_id, false) else "В"
	if btn_lock_sel != null:
		btn_lock_sel.text = "З" if locked_fields.get(selected_field_id, false) else "·"


func _toggle_selected_visible() -> void:
	if selected_field_id.is_empty():
		return
	hidden_fields[selected_field_id] = not hidden_fields.get(selected_field_id, false)
	_rebuild_layers_list()
	_update_preview()


func _toggle_selected_lock() -> void:
	if selected_field_id.is_empty():
		return
	locked_fields[selected_field_id] = not locked_fields.get(selected_field_id, false)
	_rebuild_layers_list()


func _toggle_sidebar() -> void:
	left_panel.visible = not left_panel.visible
	toggle_panel_btn.text = "◀" if left_panel.visible else "▶"
	call_deferred("_auto_fit_zoom")


# ==============================================================================
# PREVIEW RENDERING
# ==============================================================================

func _reroll_test_data() -> void:
	seed_counter += 1
	if str(current_doc_def.get("id", "")) == "passport" and not current_variant_id.is_empty():
		passport_gen.layouts = layout_data
		var v_chance: float = 0.5 if enable_violations else 0.0
		generated_passport_data = passport_gen.generate(
			name_loader,
			seed_counter,
			current_sex,
			{"year": 1982, "month": 11, "day": 23},
			current_variant_id,
			v_chance,
			"arrival"
		)
	else:
		generated_passport_data = {}
	_update_preview()


func _get_sample_text_for_field(fd: Dictionary, v: Dictionary) -> String:
	var fid: String = str(fd["id"])
	if test_mode == 2:
		var ct: String = str(custom_texts.get(fid, ""))
		if not ct.is_empty():
			return ct
		return str(fd.get("sample", fid))

	if test_mode == 1:
		if fid == "iss":
			var longest: String = str(fd.get("worst", "Вост. Грештин"))
			var cities: Variant = v.get("valid_cities", [])
			if cities is Array:
				for c in cities:
					if str(c).length() > longest.length():
						longest = str(c)
			return longest
		return str(fd.get("worst", fd.get("sample", fid)))

	if not generated_passport_data.is_empty():
		match fid:
			"name":
				return NameLoader.format_name(generated_passport_data.get("name_parts", {}), surname_first)
			"dob":
				return str(generated_passport_data.get("dob", ""))
			"sex":
				return "ЖЕН" if str(generated_passport_data.get("sex", "M")) == "F" else "МУЖ"
			"iss":
				return str(generated_passport_data.get("issuing_city", ""))
			"exp":
				return str(generated_passport_data.get("exp_date", ""))
			"number":
				return str(generated_passport_data.get("passport_number", ""))

	return str(fd.get("sample", fid))


func _update_preview() -> void:
	var v: Dictionary = _get_variant_dict()
	field_visual_rects.clear()
	field_anchor_points.clear()

	if show_outer and bool(current_doc_def.get("has_outer", false)):
		var outer_path: String = str(v.get("outer", ""))
		var tex: Texture2D = load(outer_path) as Texture2D if (not outer_path.is_empty() and ResourceLoader.exists(outer_path)) else null
		doc_size = tex.get_size() if tex != null else Vector2(30, 40)
		preview_viewport.size = Vector2i(maxi(1, int(doc_size.x)), maxi(1, int(doc_size.y)))
		vp_bg.texture = tex
		vp_bg.size = doc_size
		for n in vp_rect_nodes.values():
			n.visible = false
		for n in vp_label_nodes.values():
			n.visible = false
		canvas_area.queue_redraw()
		return

	var inner_path: String = str(v.get("inner", ""))
	var inner_tex: Texture2D = load(inner_path) as Texture2D if (not inner_path.is_empty() and ResourceLoader.exists(inner_path)) else null
	var def_sz: Vector2 = _to_vec2(current_doc_def.get("default_size", [130, 162]))
	doc_size = inner_tex.get_size() if inner_tex != null else def_sz
	preview_viewport.size = Vector2i(maxi(1, int(doc_size.x)), maxi(1, int(doc_size.y)))
	vp_bg.texture = inner_tex
	vp_bg.size = doc_size

	var font_path: String = str(v.get("font_path", ""))
	var active_font: Font = load(font_path) as Font if (not font_path.is_empty() and ResourceLoader.exists(font_path)) else base_font
	var active_size: int = int(v.get("font_size", 0))
	if active_size <= 0:
		active_size = base_font_size
	var col_hex: String = str(v.get("font_color", ""))
	var active_color: Color = Color(col_hex) if (not col_hex.is_empty() and Color.html_is_valid(col_hex)) else base_font_color

	var portrait_tex: Texture2D = _generate_preview_portrait(seed_counter, current_sex)

	for field_raw in current_doc_def.get("fields", []):
		var fd: Dictionary = field_raw
		var fid: String = str(fd["id"])
		var kind: String = str(fd.get("kind", "text"))
		var is_vis: bool = not hidden_fields.get(fid, false)

		if kind == "rect":
			var node: Control = vp_rect_nodes.get(fid)
			if node == null:
				continue
			var pos: Vector2 = _to_vec2(v.get(str(fd["pos_key"]), fd.get("default_pos", [0, 0])))
			var sz: Vector2 = _to_vec2(v.get(str(fd["size_key"]), fd.get("default_size", [40, 40])))
			node.position = pos
			node.size = sz
			node.visible = is_vis
			if fid == "photo" and node is TextureRect:
				(node as TextureRect).texture = portrait_tex
			field_visual_rects[fid] = Rect2(pos, sz)
			field_anchor_points[fid] = pos
		else:
			var lbl: Label = vp_label_nodes.get(fid)
			if lbl == null:
				continue
			if active_font != null:
				lbl.add_theme_font_override("font", active_font)
			else:
				lbl.remove_theme_font_override("font")
			lbl.add_theme_font_size_override("font_size", active_size)
			var f_col_key: String = _get_field_color_key(fd)
			var f_col_hex: String = str(v.get(f_col_key, "")) if not f_col_key.is_empty() else ""
			var final_color: Color = Color(f_col_hex) if (not f_col_hex.is_empty() and Color.html_is_valid(f_col_hex)) else active_color
			lbl.add_theme_color_override("font_color", final_color)

			var txt: String = _get_sample_text_for_field(fd, v)
			lbl.text = txt
			lbl.reset_size()
			var sz: Vector2 = lbl.get_minimum_size()
			lbl.size = sz

			var anchor_pos: Vector2 = _to_vec2(v.get(str(fd["pos_key"]), fd.get("default_pos", [0, 0])))
			var align_key: String = str(fd.get("align_key", ""))
			var align_mode: String = str(v.get(align_key, "left")) if not align_key.is_empty() else "left"

			var draw_pos: Vector2 = anchor_pos
			match align_mode:
				"right":
					draw_pos = Vector2(roundf(anchor_pos.x - sz.x), anchor_pos.y)
				"center":
					draw_pos = Vector2(roundf(anchor_pos.x - sz.x * 0.5), anchor_pos.y)

			lbl.position = draw_pos
			lbl.visible = is_vis
			field_visual_rects[fid] = Rect2(draw_pos, Vector2(maxf(sz.x, 8.0), maxf(sz.y, 6.0)))
			field_anchor_points[fid] = anchor_pos

	canvas_area.queue_redraw()


# ==============================================================================
# CANVAS DRAWING & MOUSE INTERACTION
# ==============================================================================

func _get_canvas_origin() -> Vector2:
	var scaled: Vector2 = doc_size * float(zoom)
	return ((canvas_area.size - scaled) * 0.5 + pan_offset).floor()


func _auto_fit_zoom() -> void:
	if canvas_area == null:
		return
	var avail: Vector2 = canvas_area.size - Vector2(12.0, 12.0)
	if avail.x > 16.0 and avail.y > 16.0 and doc_size.x > 0.0 and doc_size.y > 0.0:
		var zx: int = int(floor(avail.x / doc_size.x))
		var zy: int = int(floor(avail.y / doc_size.y))
		_set_zoom(clampi(mini(zx, zy), 1, 8))
	pan_offset = Vector2.ZERO
	canvas_area.queue_redraw()


func _on_canvas_draw() -> void:
	var origin: Vector2 = _get_canvas_origin()
	var scaled: Vector2 = doc_size * float(zoom)
	var doc_rect := Rect2(origin, scaled)

	canvas_area.draw_rect(Rect2(Vector2.ZERO, canvas_area.size), Color(0.11, 0.11, 0.13, 1.0), true)
	canvas_area.draw_rect(doc_rect, Color(0.18, 0.18, 0.20, 1.0), true)

	var vp_tex: Texture2D = preview_viewport.get_texture()
	if vp_tex != null:
		canvas_area.draw_texture_rect(vp_tex, doc_rect, false)

	if show_grid and zoom >= 2:
		var grid_col := Color(1.0, 1.0, 1.0, 0.08)
		for x in range(1, int(doc_size.x)):
			var sx: float = origin.x + float(x * zoom)
			canvas_area.draw_line(Vector2(sx, origin.y), Vector2(sx, origin.y + scaled.y), grid_col, 1.0)
		for y in range(1, int(doc_size.y)):
			var sy: float = origin.y + float(y * zoom)
			canvas_area.draw_line(Vector2(origin.x, sy), Vector2(origin.x + scaled.x, sy), grid_col, 1.0)

	canvas_area.draw_rect(doc_rect, Color(0.65, 0.65, 0.70, 0.7), false, 1.0)

	if not show_guides or show_outer:
		return

	var v: Dictionary = _get_variant_dict()
	for field_raw in current_doc_def.get("fields", []):
		var fd: Dictionary = field_raw
		var fid: String = str(fd["id"])
		if hidden_fields.get(fid, false) or not field_visual_rects.has(fid):
			continue
		var r: Rect2 = field_visual_rects[fid]
		var sr := Rect2(origin + r.position * float(zoom), r.size * float(zoom))
		var is_sel: bool = (fid == selected_field_id)
		var base_col := Color(str(fd.get("color", "#55ff88")))
		var draw_col: Color = Color(1.0, 1.0, 0.25, 0.95) if is_sel else Color(base_col.r, base_col.g, base_col.b, 0.45)

		canvas_area.draw_rect(sr, draw_col, false, 1.5 if is_sel else 1.0)

		if field_anchor_points.has(fid) and is_sel:
			var ap: Vector2 = origin + (field_anchor_points[fid] as Vector2) * float(zoom)
			var align_key: String = str(fd.get("align_key", ""))
			var align_mode: String = str(v.get(align_key, "left")) if not align_key.is_empty() else "left"
			var cross_col := Color(1.0, 0.45, 0.2, 1.0) if align_mode == "right" else (Color(0.95, 0.35, 0.95, 1.0) if align_mode == "center" else Color(0.25, 0.95, 1.0, 1.0))
			canvas_area.draw_line(ap + Vector2(-4, 0), ap + Vector2(4, 0), cross_col, 1.5)
			canvas_area.draw_line(ap + Vector2(0, -4), ap + Vector2(0, 4), cross_col, 1.5)

		if is_sel and str(fd.get("kind", "text")) == "rect" and not locked_fields.get(fid, false):
			var br: Vector2 = sr.position + sr.size
			canvas_area.draw_rect(Rect2(br - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.9, 0.2, 1.0), true)


func _on_canvas_gui_input(event: InputEvent) -> void:
	var origin: Vector2 = _get_canvas_origin()

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_set_zoom(zoom + 1)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_set_zoom(zoom - 1)
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				drag_mode = "pan"
				drag_start_mouse = mb.position
				drag_start_pan = pan_offset
			elif drag_mode == "pan":
				drag_mode = ""
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				canvas_area.grab_focus()
				if show_outer:
					return
				_begin_canvas_left_drag(mb.position, origin)
			else:
				_end_canvas_drag()

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		var dpx := ((mm.position - origin) / float(zoom)).floor()
		hover_doc_px = Vector2i(int(dpx.x), int(dpx.y))
		_update_status_line()

		if drag_mode == "pan":
			pan_offset = drag_start_pan + (mm.position - drag_start_mouse)
			canvas_area.queue_redraw()
		elif drag_mode == "move":
			var delta_px: Vector2 = ((mm.position - drag_start_mouse) / float(zoom)).round()
			var fd: Dictionary = _get_field_def(selected_field_id)
			if not fd.is_empty():
				var new_pos: Vector2 = drag_start_pos + delta_px
				_get_variant_dict()[str(fd["pos_key"])] = [int(new_pos.x), int(new_pos.y)]
				_sync_inspector_from_data()
				_update_preview()
		elif drag_mode == "resize":
			var delta_px: Vector2 = ((mm.position - drag_start_mouse) / float(zoom)).round()
			var fd: Dictionary = _get_field_def(selected_field_id)
			if not fd.is_empty() and fd.has("size_key"):
				var new_sz := Vector2(maxf(4.0, drag_start_size.x + delta_px.x), maxf(4.0, drag_start_size.y + delta_px.y))
				_get_variant_dict()[str(fd["size_key"])] = [int(new_sz.x), int(new_sz.y)]
				_sync_inspector_from_data()
				_update_preview()


func _begin_canvas_left_drag(mouse_pos: Vector2, origin: Vector2) -> void:
	var sel_fd: Dictionary = _get_field_def(selected_field_id)
	if not sel_fd.is_empty() and str(sel_fd.get("kind", "text")) == "rect" and not locked_fields.get(selected_field_id, false):
		if field_visual_rects.has(selected_field_id):
			var r: Rect2 = field_visual_rects[selected_field_id]
			var br: Vector2 = origin + (r.position + r.size) * float(zoom)
			if mouse_pos.distance_to(br) <= 8.0:
				drag_mode = "resize"
				drag_start_mouse = mouse_pos
				drag_start_size = r.size
				drag_before_snapshot = _get_variant_dict().duplicate(true)
				return

	var doc_pos: Vector2 = (mouse_pos - origin) / float(zoom)
	var hit_id: String = _pick_field_at(doc_pos)
	if hit_id.is_empty():
		return

	selected_field_id = hit_id
	_rebuild_layers_list()
	_sync_inspector_from_data()

	if not locked_fields.get(hit_id, false):
		var fd: Dictionary = _get_field_def(hit_id)
		drag_mode = "move"
		drag_start_mouse = mouse_pos
		drag_start_pos = _to_vec2(_get_variant_dict().get(str(fd["pos_key"]), fd.get("default_pos", [0, 0])))
		drag_before_snapshot = _get_variant_dict().duplicate(true)
	canvas_area.queue_redraw()


func _pick_field_at(doc_pos: Vector2) -> String:
	var fields: Array = current_doc_def.get("fields", [])
	for pass_kind in ["text", "rect"]:
		for i in range(fields.size() - 1, -1, -1):
			var fd: Dictionary = fields[i]
			if str(fd.get("kind", "text")) != pass_kind:
				continue
			var fid: String = str(fd["id"])
			if hidden_fields.get(fid, false) or not field_visual_rects.has(fid):
				continue
			var r: Rect2 = field_visual_rects[fid]
			if pass_kind == "text":
				r = r.grow(2.0)
			if r.has_point(doc_pos):
				return fid
	return ""


func _end_canvas_drag() -> void:
	if drag_mode == "move" or drag_mode == "resize":
		if drag_before_snapshot != _get_variant_dict():
			_push_undo(drag_before_snapshot)
	drag_mode = ""


# ==============================================================================
# KEYBOARD SHORTCUTS
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event
	if not ke.pressed:
		return

	if ke.ctrl_pressed and ke.physical_keycode == KEY_S:
		_save_current_json()
		get_viewport().set_input_as_handled()
		return

	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit or focused is SpinBox:
		return

	if ke.ctrl_pressed and ke.physical_keycode == KEY_Z:
		_undo()
		get_viewport().set_input_as_handled()
		return
	if ke.ctrl_pressed and ke.physical_keycode == KEY_Y:
		_redo()
		get_viewport().set_input_as_handled()
		return

	var step: int = 5 if ke.shift_pressed else 1
	match ke.physical_keycode:
		KEY_TAB:
			if not ke.echo:
				_toggle_sidebar()
				get_viewport().set_input_as_handled()
		KEY_LEFT:
			_nudge_selected(Vector2i(-step, 0))
			get_viewport().set_input_as_handled()
		KEY_RIGHT:
			_nudge_selected(Vector2i(step, 0))
			get_viewport().set_input_as_handled()
		KEY_UP:
			_nudge_selected(Vector2i(0, -step))
			get_viewport().set_input_as_handled()
		KEY_DOWN:
			_nudge_selected(Vector2i(0, step))
			get_viewport().set_input_as_handled()
		KEY_SPACE:
			if not ke.echo:
				_reroll_test_data()
				get_viewport().set_input_as_handled()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0:
			if not ke.echo:
				var idx: int = 9 if ke.physical_keycode == KEY_0 else (ke.physical_keycode - KEY_1)
				if idx < variant_opt.item_count:
					variant_opt.select(idx)
					_on_variant_selected(idx)
					get_viewport().set_input_as_handled()


func _nudge_selected(delta: Vector2i) -> void:
	if selected_field_id.is_empty() or locked_fields.get(selected_field_id, false):
		return
	var fd: Dictionary = _get_field_def(selected_field_id)
	if fd.is_empty():
		return
	var v: Dictionary = _get_variant_dict()
	var before: Dictionary = v.duplicate(true)
	var cur: Vector2 = _to_vec2(v.get(str(fd["pos_key"]), fd.get("default_pos", [0, 0])))
	v[str(fd["pos_key"])] = [int(cur.x) + delta.x, int(cur.y) + delta.y]
	_push_undo(before)
	_sync_inspector_from_data()
	_update_preview()


# ==============================================================================
# INSPECTOR SYNC & CALLBACKS
# ==============================================================================

func _sync_inspector_from_data() -> void:
	_ui_updating = true
	var v: Dictionary = _get_variant_dict()
	var fd: Dictionary = _get_field_def(selected_field_id)

	if not fd.is_empty():
		var is_rect: bool = (str(fd.get("kind", "text")) == "rect")
		sel_title_label.text = "%s (%s)" % [str(fd.get("label", "")), str(fd["pos_key"])]
		var pos: Vector2 = _to_vec2(v.get(str(fd["pos_key"]), fd.get("default_pos", [0, 0])))
		spin_x.value = pos.x
		spin_y.value = pos.y

		size_row.visible = is_rect
		if is_rect and fd.has("size_key"):
			var sz: Vector2 = _to_vec2(v.get(str(fd["size_key"]), fd.get("default_size", [40, 40])))
			spin_w.value = sz.x
			spin_h.value = sz.y

		align_row.visible = not is_rect and not str(fd.get("align_key", "")).is_empty()
		if align_row.visible:
			var align_mode: String = str(v.get(str(fd["align_key"]), "left"))
			align_opt.select(1 if align_mode == "right" else (2 if align_mode == "center" else 0))

		custom_text_row.visible = not is_rect
		if custom_text_row.visible:
			custom_text_edit.text = str(custom_texts.get(selected_field_id, ""))

		field_color_row.visible = not is_rect
		if field_color_row.visible:
			var f_col_key: String = _get_field_color_key(fd)
			var f_col_hex: String = str(v.get(f_col_key, "")) if not f_col_key.is_empty() else ""
			field_color_edit.text = f_col_hex
			var v_col_hex: String = str(v.get("font_color", ""))
			var fallback_col: Color = Color(v_col_hex) if (not v_col_hex.is_empty() and Color.html_is_valid(v_col_hex)) else base_font_color
			field_color_btn.color = Color(f_col_hex) if (not f_col_hex.is_empty() and Color.html_is_valid(f_col_hex)) else fallback_col
	else:
		sel_title_label.text = "Поле: —"
		field_color_row.visible = false

	_select_option_by_meta(inner_opt, str(v.get("inner", "")))
	_select_option_by_meta(outer_opt, str(v.get("outer", "")))

	font_path_edit.text = str(v.get("font_path", ""))
	font_size_spin.value = int(v.get("font_size", 0))
	var col_hex: String = str(v.get("font_color", ""))
	font_color_edit.text = col_hex
	font_color_btn.color = Color(col_hex) if (not col_hex.is_empty() and Color.html_is_valid(col_hex)) else base_font_color

	_ui_updating = false

func _on_pos_spin_changed(_val: float) -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	var fd: Dictionary = _get_field_def(selected_field_id)
	if fd.is_empty():
		return
	var v: Dictionary = _get_variant_dict()
	var before: Dictionary = v.duplicate(true)
	v[str(fd["pos_key"])] = [int(spin_x.value), int(spin_y.value)]
	_push_undo(before)
	_update_preview()


func _on_size_spin_changed(_val: float) -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	var fd: Dictionary = _get_field_def(selected_field_id)
	if fd.is_empty() or not fd.has("size_key"):
		return
	var v: Dictionary = _get_variant_dict()
	var before: Dictionary = v.duplicate(true)
	v[str(fd["size_key"])] = [int(spin_w.value), int(spin_h.value)]
	_push_undo(before)
	_update_preview()


func _on_align_changed(idx: int) -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	var fd: Dictionary = _get_field_def(selected_field_id)
	var align_key: String = str(fd.get("align_key", ""))
	if fd.is_empty() or align_key.is_empty():
		return

	var v: Dictionary = _get_variant_dict()
	var before: Dictionary = v.duplicate(true)
	var new_mode: String = str(align_opt.get_item_metadata(idx))

	if field_visual_rects.has(selected_field_id):
		var r: Rect2 = field_visual_rects[selected_field_id]
		var new_x: float = r.position.x
		if new_mode == "right":
			new_x = roundf(r.position.x + r.size.x)
		elif new_mode == "center":
			new_x = roundf(r.position.x + r.size.x * 0.5)
		v[str(fd["pos_key"])] = [int(new_x), int(r.position.y)]

	if new_mode == "left":
		v.erase(align_key)
	else:
		v[align_key] = new_mode

	_push_undo(before)
	_sync_inspector_from_data()
	_update_preview()


func _on_custom_text_changed(new_text: String) -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	custom_texts[selected_field_id] = new_text
	if test_mode != 2:
		test_mode = 2
		test_mode_opt.select(2)
	_update_preview()


func _on_tex_opt_selected(key: String, opt: OptionButton, idx: int) -> void:
	if _ui_updating:
		return
	_set_variant_prop(key, str(opt.get_item_metadata(idx)))


func _on_font_size_changed(val: float) -> void:
	if _ui_updating:
		return
	_set_variant_prop("font_size", int(val))


func _on_font_color_picked(col: Color) -> void:
	if _ui_updating:
		return
	_set_variant_prop("font_color", "#" + col.to_html(false))


func _on_font_color_text(text: String) -> void:
	var s: String = text.strip_edges()
	if s.is_empty() or Color.html_is_valid(s):
		_set_variant_prop("font_color", s)


func _set_variant_prop(key: String, value: Variant) -> void:
	var v: Dictionary = _get_variant_dict()
	var before: Dictionary = v.duplicate(true)
	var is_empty_opt: bool = (
		(key in ["font_path", "font_color"] and str(value).is_empty())
		or (key == "font_size" and int(value) <= 0)
	)
	if is_empty_opt:
		v.erase(key)
	else:
		v[key] = value
	_push_undo(before)
	_sync_inspector_from_data()
	_update_preview()


func _toggle_sex() -> void:
	current_sex = "F" if current_sex == "M" else "M"
	sex_btn.text = "ЖЕН" if current_sex == "F" else "МУЖ"
	_reroll_test_data()


func _toggle_name_order() -> void:
	surname_first = not surname_first
	name_order_btn.text = "Фам, Имя" if surname_first else "Имя Фам"
	_update_preview()


# ==============================================================================
# FILE PICKER & ADD DIALOGS (NEW DOC / VARIANT / FIELD)
# ==============================================================================

func _fit_dialog_size(dlg: Window, max_w: int, max_h: int) -> void:
	var vp: Vector2 = get_viewport_rect().size
	dlg.size = Vector2i(mini(max_w, int(vp.x * 0.92)), mini(max_h, int(vp.y * 0.88)))


func _open_file_picker(target: String, filters: PackedStringArray, mode: FileDialog.FileMode = FileDialog.FILE_MODE_OPEN_FILE) -> void:
	_file_dialog_target = target
	file_dialog.file_mode = mode
	file_dialog.filters = filters
	var start_dir: String = str(current_doc_def.get("assets_dir", "res://"))
	if not start_dir.is_empty():
		file_dialog.current_dir = start_dir
	_fit_dialog_size(file_dialog, 560, 340)
	file_dialog.popup_centered()


func _on_file_selected(path: String) -> void:
	match _file_dialog_target:
		"inner":
			_set_variant_prop("inner", path)
		"outer":
			_set_variant_prop("outer", path)
		"font":
			_set_variant_prop("font_path", path)
		"new_doc_json":
			if new_doc_dialog != null:
				var le := new_doc_dialog.find_child("JsonPathEdit", true, false) as LineEdit
				if le != null:
					le.text = path


func _on_dir_selected(dir: String) -> void:
	if _file_dialog_target == "new_doc_dir" and new_doc_dialog != null:
		var le := new_doc_dialog.find_child("AssetsDirEdit", true, false) as LineEdit
		if le != null:
			le.text = dir


func _open_new_doc_dialog() -> void:
	if new_doc_dialog != null:
		new_doc_dialog.queue_free()
	new_doc_dialog = AcceptDialog.new()
	new_doc_dialog.theme = ui_theme
	new_doc_dialog.title = "Новый тип документа"
	_fit_dialog_size(new_doc_dialog, 400, 230)

	var vb := VBoxContainer.new()
	new_doc_dialog.add_child(vb)

	var id_edit := LineEdit.new()
	id_edit.placeholder_text = "например: ticket"
	vb.add_child(_labeled_row("ID:", id_edit))

	var lbl_edit := LineEdit.new()
	lbl_edit.placeholder_text = "например: Авиабилет"
	vb.add_child(_labeled_row("Название:", lbl_edit))

	var json_edit := LineEdit.new()
	json_edit.name = "JsonPathEdit"
	json_edit.text = "res://papers/tickets/tickets_layout.json"
	var json_row := _labeled_row("JSON:", json_edit)
	json_row.add_child(_make_btn("...", func() -> void: _open_file_picker("new_doc_json", PackedStringArray(["*.json ; JSON"]), FileDialog.FILE_MODE_SAVE_FILE), 24))
	vb.add_child(json_row)

	var dir_edit := LineEdit.new()
	dir_edit.name = "AssetsDirEdit"
	dir_edit.text = "res://papers/tickets"
	var dir_row := _labeled_row("Папка PNG:", dir_edit)
	dir_row.add_child(_make_btn("...", func() -> void: _open_file_picker("new_doc_dir", PackedStringArray(), FileDialog.FILE_MODE_OPEN_DIR), 24))
	vb.add_child(dir_row)

	var sz_row := HBoxContainer.new()
	sz_row.add_child(_make_lbl("W / H:"))
	var w_spin := _make_spin(16, 1024, func(_x: float) -> void: pass)
	w_spin.value = 140
	var h_spin := _make_spin(16, 1024, func(_x: float) -> void: pass)
	h_spin.value = 80
	sz_row.add_child(w_spin)
	sz_row.add_child(h_spin)
	vb.add_child(sz_row)

	var outer_chk := CheckBox.new()
	outer_chk.text = "Есть обложка (outer)"
	vb.add_child(outer_chk)

	new_doc_dialog.confirmed.connect(func() -> void:
		var did: String = id_edit.text.strip_edges().to_lower().replace(" ", "_")
		if did.is_empty():
			return
		var new_def: Dictionary = {
			"id": did,
			"label": lbl_edit.text.strip_edges() if not lbl_edit.text.strip_edges().is_empty() else did,
			"json_path": json_edit.text.strip_edges(),
			"assets_dir": dir_edit.text.strip_edges(),
			"preview_scene": "res://papers/passports/passport.tscn",
			"default_size": [int(w_spin.value), int(h_spin.value)],
			"has_outer": outer_chk.button_pressed,
			"fields": [
				{"id": "title", "label": "Поле 1", "kind": "text", "pos_key": "title_pos", "align_key": "title_align", "default_pos": [10, 10], "sample": "ТЕСТ", "worst": "ДЛИННОЕ ЗНАЧЕНИЕ", "color": "#55ff88"}
			]
		}
		doc_defs.append(new_def)
		_save_config()
		_refresh_doc_type_dropdown()
		_select_doc_type(doc_defs.size() - 1)
		_save_current_json()
	)
	add_child(new_doc_dialog)
	new_doc_dialog.popup_centered()


func _open_new_variant_dialog() -> void:
	if new_variant_dialog != null:
		new_variant_dialog.queue_free()
	new_variant_dialog = AcceptDialog.new()
	new_variant_dialog.theme = ui_theme
	new_variant_dialog.title = "Новый вариант"
	_fit_dialog_size(new_variant_dialog, 300, 130)

	var vb := VBoxContainer.new()
	new_variant_dialog.add_child(vb)

	var id_edit := LineEdit.new()
	id_edit.placeholder_text = "например: skoatia_vip"
	vb.add_child(_labeled_row("Ключ:", id_edit))

	var clone_chk := CheckBox.new()
	clone_chk.text = "Скопировать текущий"
	clone_chk.button_pressed = true
	vb.add_child(clone_chk)

	new_variant_dialog.confirmed.connect(func() -> void:
		var vid: String = id_edit.text.strip_edges().to_lower().replace(" ", "_")
		if vid.is_empty() or layout_data.has(vid):
			return
		layout_data[vid] = _get_variant_dict().duplicate(true) if clone_chk.button_pressed else _make_default_variant_dict()
		current_variant_id = vid
		is_dirty = true
		_refresh_variants_dropdown()
		_reroll_test_data()
		_sync_inspector_from_data()
		_update_save_btn()
	)
	add_child(new_variant_dialog)
	new_variant_dialog.popup_centered()


func _open_new_field_dialog() -> void:
	if new_field_dialog != null:
		new_field_dialog.queue_free()
	new_field_dialog = AcceptDialog.new()
	new_field_dialog.theme = ui_theme
	new_field_dialog.title = "Новое поле"
	_fit_dialog_size(new_field_dialog, 320, 190)

	var vb := VBoxContainer.new()
	new_field_dialog.add_child(vb)

	var id_edit := LineEdit.new()
	id_edit.placeholder_text = "flight, gate, barcode"
	vb.add_child(_labeled_row("ID:", id_edit))

	var lbl_edit := LineEdit.new()
	lbl_edit.placeholder_text = "Рейс"
	vb.add_child(_labeled_row("Имя:", lbl_edit))

	var kind_opt := OptionButton.new()
	kind_opt.add_item("Текст (Label)", 0)
	kind_opt.add_item("Зона (Rect)", 1)
	vb.add_child(_labeled_row("Тип:", kind_opt))

	var sample_edit := LineEdit.new()
	sample_edit.text = "SK-104"
	vb.add_child(_labeled_row("Пример:", sample_edit))

	new_field_dialog.confirmed.connect(func() -> void:
		var fid: String = id_edit.text.strip_edges().to_lower().replace(" ", "_")
		if fid.is_empty() or not _get_field_def(fid).is_empty():
			return
		var is_rect: bool = (kind_opt.selected == 1)
		var fd: Dictionary = {
			"id": fid,
			"label": lbl_edit.text.strip_edges() if not lbl_edit.text.strip_edges().is_empty() else fid,
			"kind": "rect" if is_rect else "text",
			"pos_key": fid + "_pos",
			"default_pos": [12, 12],
			"color": "#44ccff" if is_rect else "#55ff88"
		}
		if is_rect:
			fd["size_key"] = fid + "_size"
			fd["default_size"] = [40, 24]
		else:
			fd["align_key"] = fid + "_align"
			fd["sample"] = sample_edit.text
			fd["worst"] = sample_edit.text + " (МАКС)"

		(current_doc_def["fields"] as Array).append(fd)
		_save_config()
		_rebuild_viewport_field_nodes()
		selected_field_id = fid
		_rebuild_layers_list()
		_sync_inspector_from_data()
		_update_preview()
	)
	add_child(new_field_dialog)
	new_field_dialog.popup_centered()


func _delete_selected_field() -> void:
	if selected_field_id.is_empty():
		return
	var fields: Array = current_doc_def.get("fields", [])
	for i in range(fields.size()):
		if str(fields[i]["id"]) == selected_field_id:
			fields.remove_at(i)
			break
	_save_config()
	_rebuild_viewport_field_nodes()
	selected_field_id = str(fields[0]["id"]) if not fields.is_empty() else ""
	_rebuild_layers_list()
	_sync_inspector_from_data()
	_update_preview()


# ==============================================================================
# UNDO / REDO / SAVE / JSON FORMATTER
# ==============================================================================

func _push_undo(before_snapshot: Dictionary) -> void:
	undo_stack.append(before_snapshot)
	if undo_stack.size() > 60:
		undo_stack.pop_front()
	redo_stack.clear()
	is_dirty = true
	_update_save_btn()


func _undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(_get_variant_dict().duplicate(true))
	layout_data[current_variant_id] = undo_stack.pop_back()
	is_dirty = true
	_sync_inspector_from_data()
	_update_preview()
	_update_save_btn()


func _redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(_get_variant_dict().duplicate(true))
	layout_data[current_variant_id] = redo_stack.pop_back()
	is_dirty = true
	_sync_inspector_from_data()
	_update_preview()
	_update_save_btn()


func _save_current_json() -> void:
	var json_path: String = str(current_doc_def.get("json_path", ""))
	if json_path.is_empty():
		return
	_ensure_parent_dir(json_path)

	if FileAccess.file_exists(json_path):
		var old_f := FileAccess.open(json_path, FileAccess.READ)
		if old_f != null:
			var bak_f := FileAccess.open(json_path + ".bak", FileAccess.WRITE)
			if bak_f != null:
				bak_f.store_string(old_f.get_as_text())

	var f := FileAccess.open(json_path, FileAccess.WRITE)
	if f == null:
		_set_status("Не удалось записать: " + json_path)
		return
	f.store_string(_format_json(layout_data, 0) + "\n")
	is_dirty = false
	_update_save_btn()
	_set_status("Сохранено: " + json_path)


func _reload_current_json() -> void:
	undo_stack.clear()
	redo_stack.clear()
	_load_layout_json()
	is_dirty = false
	_refresh_variants_dropdown()
	_reroll_test_data()
	_sync_inspector_from_data()
	_update_save_btn()
	_set_status("Перезагружено с диска")


func _copy_variant_json() -> void:
	var snippet := '"%s": %s' % [current_variant_id, _format_json(_get_variant_dict(), 1)]
	DisplayServer.clipboard_set(snippet)
	_set_status("JSON '%s' скопирован" % current_variant_id)


func _format_json(val: Variant, indent: int) -> String:
	var tab: String = "\t".repeat(indent)
	var next_tab: String = "\t".repeat(indent + 1)

	if val is Dictionary:
		var d: Dictionary = val
		if d.is_empty():
			return "{}"
		var parts: Array[String] = []
		for k in d.keys():
			parts.append('%s%s: %s' % [next_tab, JSON.stringify(str(k)), _format_json(d[k], indent + 1)])
		return "{\n%s\n%s}" % [",\n".join(parts), tab]

	if val is Array:
		var a: Array = val
		if a.is_empty():
			return "[]"
		var all_simple: bool = a.size() <= 10
		if all_simple:
			for item in a:
				if item is Dictionary or item is Array:
					all_simple = false
					break
		if all_simple:
			var inline: Array[String] = []
			for item in a:
				inline.append(_format_json(item, 0))
			return "[%s]" % ", ".join(inline)
		var lines: Array[String] = []
		for item in a:
			lines.append("%s%s" % [next_tab, _format_json(item, indent + 1)])
		return "[\n%s\n%s]" % [",\n".join(lines), tab]

	if val is float:
		if is_equal_approx(val, roundf(val)):
			return str(int(roundf(val)))
		return str(val)

	return JSON.stringify(val)


# ==============================================================================
# HELPERS
# ==============================================================================

func _get_variant_dict() -> Dictionary:
	if not layout_data.has(current_variant_id) or not (layout_data[current_variant_id] is Dictionary):
		layout_data[current_variant_id] = _make_default_variant_dict()
	return layout_data[current_variant_id]


func _get_field_def(fid: String) -> Dictionary:
	for field_raw in current_doc_def.get("fields", []):
		if str(field_raw["id"]) == fid:
			return field_raw
	return {}


func _set_zoom(new_zoom: int) -> void:
	zoom = clampi(new_zoom, 1, 8)
	if zoom_label != null:
		zoom_label.text = "%dx" % zoom
	canvas_area.queue_redraw()


func _update_save_btn() -> void:
	if save_btn != null:
		save_btn.text = "Сохранить*" if is_dirty else "Сохранить"
		save_btn.modulate = Color(0.75, 1.0, 0.75) if is_dirty else Color.WHITE


func _update_status_line() -> void:
	if status_label == null:
		return
	status_label.text = "[%d, %d] | %dx%d | ЛКМ: поле | ПКМ/СКМ: холст | Стрелки: ±1px | Tab: панель" % [
		hover_doc_px.x, hover_doc_px.y, int(doc_size.x), int(doc_size.y)
	]


func _set_status(msg: String) -> void:
	if status_label != null:
		status_label.text = msg


func _ensure_parent_dir(res_path: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(res_path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(abs_dir)


func _select_option_by_meta(opt: OptionButton, target: String) -> void:
	for i in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == target:
			opt.select(i)
			return
	if not target.is_empty():
		var idx: int = opt.item_count
		opt.add_item(target.get_file(), idx)
		opt.set_item_metadata(idx, target)
		opt.select(idx)
	else:
		opt.select(0)


func _make_lbl(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _make_btn(text: String, cb: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(cb)
	return b


func _make_spin(min_v: float, max_v: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = 1.0
	s.rounded = true
	s.allow_greater = true
	s.allow_lesser = true
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	return s

func _labeled_row(title: String, ctrl: Control) -> HBoxContainer:
	var hb := HBoxContainer.new()
	var l := _make_lbl(title)
	l.custom_minimum_size.x = 72
	hb.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctrl)
	return hb

func _to_vec2(val: Variant) -> Vector2:
	if val is Array and val.size() >= 2:
		return Vector2(float(val[0]), float(val[1]))
	return Vector2.ZERO

func _get_field_color_key(fd: Dictionary) -> String:
	if fd.has("color_key"):
		return str(fd["color_key"])
	var fid: String = str(fd.get("id", ""))
	return (fid + "_color") if not fid.is_empty() else ""


func _on_field_color_picked(col: Color) -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	_set_field_color("#" + col.to_html(false))


func _on_field_color_text(text: String) -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	var s: String = text.strip_edges()
	if s.is_empty():
		_clear_field_color()
	elif Color.html_is_valid(s):
		_set_field_color("#" + s.trim_prefix("#"))


func _clear_field_color() -> void:
	if _ui_updating or selected_field_id.is_empty():
		return
	_set_field_color("")


func _set_field_color(hex_val: String) -> void:
	var fd: Dictionary = _get_field_def(selected_field_id)
	var col_key: String = _get_field_color_key(fd)
	if fd.is_empty() or col_key.is_empty():
		return
	var v: Dictionary = _get_variant_dict()
	var before: Dictionary = v.duplicate(true)
	if hex_val.is_empty():
		v.erase(col_key)
	else:
		v[col_key] = hex_val
	_push_undo(before)
	_sync_inspector_from_data()
	_update_preview()
