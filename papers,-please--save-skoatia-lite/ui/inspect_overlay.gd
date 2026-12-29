extends Control
class_name InspectOverlay

signal inspect_toggled(active: bool)
signal discrepancy_found(fact_a: String, fact_b: String, reason_code: String, reason_text: String)
signal match_confirmed(fact_a: String, fact_b: String)

const COMPARE_GROUPS: Array[Dictionary] = [
	{
		"id": "expiration",
		"facts": ["Passport/ExpirationDate", "Booth/Clock"],
		"reason_code": "expired",
		"mismatch_text": "СРОК ИСТЁК",
	},
	{
		"id": "issuing_city",
		"facts": ["Passport/IssuingCity", "Rules/IssuingCities"],
		"reason_code": "invalid_city",
		"mismatch_text": "НЕВЕРНЫЙ ГОРОД",
	},
	{
		"id": "photo",
		"facts": ["Passport/Face", "Booth/Face"],
		"reason_code": "wrong_photo",
		"mismatch_text": "ФОТО НЕ СОВПАДАЕТ",
	},
	{
		"id": "gender",
		"facts": ["Passport/Gender", "Booth/Face"],
		"reason_code": "wrong_sex",
		"mismatch_text": "НЕВЕРНЫЙ ПОЛ",
	},
	{
		"id": "weight",
		"facts": ["Passport/Weight", "Booth/Weight"],
		"reason_code": "wrong_weight",
		"mismatch_text": "ВЕС НЕ СОВПАДАЕТ",
	},
	{
		"id": "height",
		"facts": ["Passport/Height", "Booth/Face"],
		"reason_code": "wrong_height",
		"mismatch_text": "РОСТ НЕ СОВПАДАЕТ",
	},
]

@export_group("Ссылки на сцену")
@export var passport_desk: PassportDesk
@export var booth_person: Node2D
@export var booth_window_clip: Control
@export var scales_control: Control
@export var clock_control: Control
@export var rules_cities_control: Control
@export var block_when_visible: Control
@export var extra_block_controls: Array[Control] = []
@export var pc_toggle_control: Control

@export_group("Спрайты проверки")
@export var tex_button_open: Texture2D          # InspectButtonOpen.png
@export var tex_button_close: Texture2D         # InspectButtonClose.png
@export var tex_selection_outer: Texture2D      # InspectSelectionOuter.png (9-slice рамка)
@export var tex_selection_inner: Texture2D      # InspectSelectionInner.png (используется, если выключен авто-контур)
@export var tex_inspect_line: Texture2D         # InspectLine.png (соединительная линия)
@export_range(0, 16) var selection_slice_margin: int = 5 # 0 = авто (треть от стороны спрайта)
@export var selection_expand_px: float = 1.0    # Отступ рамки наружу от области факта
@export var label_target_pad_px: float = 1.0    # Поля вокруг текстовых строк паспорта (чтобы не цеплять соседние)
@export var strip_white_from_outer: bool = true # Срезает белые артефакты внутри/по краям тёмной рамки
@export_range(0.2, 1.0, 0.05) var outer_strip_luminance: float = 0.65
@export var match_inner_to_outer_contour: bool = true # Внутренняя заливка повторяет точный контур outer-рамки
@export var line_thickness: float = 2.0
@export var corner_button_scale: float = 1.0
@export var corner_button_margin: Vector2 = Vector2.ZERO
@export var banner_overlap_x: float = 4.0       # Нахлёст красной полосы под скос кнопки «X»

@export_group("Стиль и анимация рамки")
@export var hover_show_outer_frame: bool = false        # false = на наведении только лёгкая подсветка без жёсткой рамки
@export var selected_use_dashed_frame: bool = true      # true = пиксельный пунктир на первом выбранном элементе
@export var selected_blink: bool = true                 # Лёгкое мигание рамки выбранного элемента
@export_range(0.5, 10.0, 0.25) var selected_blink_hz: float = 2.8
@export_range(0.1, 1.0, 0.05) var selected_blink_min_alpha: float = 0.45
@export_range(1, 12) var dash_len_px: int = 3
@export_range(1, 12) var dash_gap_px: int = 2
@export var dash_scroll_px_sec: float = 8.0             # 0.0 = неподвижный пунктир, >0 = «бегущие» штрихи
@export var result_flash_duration_sec: float = 0.45     # Длительность короткого мигания при итоге проверки
@export_range(2.0, 24.0, 1.0) var result_flash_hz: float = 12.0
@export var mismatch_shake_duration_sec: float = 0.30   # Длительность тряски при несоответствии
@export var mismatch_shake_px: float = 2.0              # Амплитуда тряски в пикселях

@export_group("Шрифты и тексты")
@export var ui_font: Font
@export var result_font: Font                   # Если пусто — используется ui_font
@export var ui_font_size: int = 8
@export var result_font_size: int = 0           # 0 = как ui_font_size
@export var banner_font_size: int = 0           # 0 = как ui_font_size
@export var text_banner: String = "ВЫДЕЛИТЬ НЕСООТВЕТСТВИЯ"
@export var text_match: String = "СОВПАДЕНИЕ"
@export var text_mismatch_title: String = "НЕСООТВЕТСТВИЕ"
@export var text_unrelated: String = "НЕТ СВЯЗИ"
@export var text_date_prefix: String = "ДАТА: "
@export var text_cities_label: String = "ГОРОДА ВЫДАЧИ"
@export var show_closed_passport_hint: bool = false
@export var text_closed_passport_hint: String = "РАСКРОЙТЕ ПАСПОРТ НА СТОЛЕ"

@export_group("Цвета")
@export var color_dim: Color = Color(0.05, 0.04, 0.05, 0.62)
@export var color_outer_hover: Color = Color(1.0, 1.0, 1.0, 0.45)
@export var color_outer_selected: Color = Color(0.95, 0.96, 0.88, 1.0)
@export var color_outer_match: Color = Color(0.56, 0.86, 0.58, 1.0)
@export var color_outer_mismatch: Color = Color(1.0, 0.32, 0.28, 1.0)
@export var color_outer_neutral: Color = Color(0.84, 0.84, 0.78, 0.95)
@export var color_inner_hover: Color = Color(0.92, 0.94, 0.84, 0.14)
@export var color_inner_selected: Color = Color(0.88, 0.92, 0.78, 0.20)
@export var color_inner_match: Color = Color(0.46, 0.82, 0.50, 0.22)
@export var color_inner_mismatch: Color = Color(1.0, 0.24, 0.20, 0.26)
@export var color_inner_neutral: Color = Color(0.84, 0.84, 0.78, 0.14)
@export var color_line: Color = Color("d8e2c3")
@export var color_line_match: Color = Color(0.56, 0.86, 0.58, 1.0)
@export var color_line_mismatch: Color = Color(1.0, 0.32, 0.28, 1.0)
@export var color_line_neutral: Color = Color(0.80, 0.80, 0.74, 0.92)
@export var color_result_bg: Color = Color(0.07, 0.06, 0.07, 0.96)
@export var color_result_text: Color = Color(0.96, 0.96, 0.92, 1.0)
@export var color_banner_bg: Color = Color(0.36, 0.09, 0.11, 0.96)
@export var color_banner_border: Color = Color(0.72, 0.22, 0.22, 1.0)
@export var color_banner_text: Color = Color(0.96, 0.96, 0.92, 1.0)
@export var color_fallback_btn: Color = Color(0.76, 0.18, 0.18, 1.0)
@export var color_fallback_btn_hover: Color = Color(0.90, 0.26, 0.24, 1.0)
@export var color_ref_bg: Color = Color(0.13, 0.12, 0.14, 0.92)
@export var color_ref_border: Color = Color(0.62, 0.62, 0.60, 0.85)
@export var color_ref_text: Color = Color(0.92, 0.92, 0.88, 1.0)

@export_group("Поведение и тайминги")
@export var desk_top_y: float = 120.0           # Ниже этой линии затемняется будка и стол
@export var show_corner_button: bool = true
@export var show_corner_banner: bool = true
@export var toggle_key: Key = KEY_SPACE
@export var allow_right_click_toggle: bool = false
@export var scan_duration_sec: float = 0.42     # Пауза сверки до появления вердикта
@export var result_display_sec: float = 1.4
@export var mismatch_close_delay_sec: float = 0.85
@export var auto_close_on_mismatch: bool = true

@export_group("Временная плашка даты и городов (без ПК)")
@export var show_lite_ref_bar: bool = true
@export var lite_ref_only_in_inspect: bool = true
@export var ref_bar_top_y: float = 126.0
@export var ref_bar_right_margin: float = 6.0

@export_group("Звуки")
@export var sfx_bus: StringName = &"Sounds"
@export_range(-40.0, 12.0, 0.5) var sfx_volume_db: float = 0.0
@export var sfx_toggle: AudioStream             # Общий звук вкл/выкл, если sfx_open/sfx_close не заданы
@export var sfx_open: AudioStream               # Отдельный звук входа в режим проверки
@export var sfx_close: AudioStream              # Отдельный звук выхода из режима проверки
@export var sfx_ambient_loop: AudioStream       # Фоновый звук, пока включён режим проверки
@export_range(-40.0, 12.0, 0.5) var sfx_ambient_volume_db: float = -6.0
@export var sfx_hover: AudioStream
@export var sfx_select: AudioStream             # Короткий .wav на выбор элемента
@export var sfx_deselect: AudioStream
@export var sfx_scan: AudioStream
@export var sfx_match: AudioStream
@export var sfx_mismatch: AudioStream
@export var sfx_unrelated: AudioStream

var inspect_active: bool = false
var found_codes: Array[String] = []

var _found_reasons: Dictionary = {}
var _selected_id: String = ""
var _hovered_id: String = ""
var _corner_hovered: bool = false
var _custom_targets: Dictionary = {}

var _scan_active: bool = false
var _scan_timer: float = 0.0
var _pending_fact_a: String = ""
var _pending_fact_b: String = ""

var _result_active: bool = false
var _result_timer: float = 0.0
var _result_elapsed: float = 0.0
var _result_kind: String = "" # "match", "mismatch", "unrelated"
var _result_title: String = ""
var _result_subtext: String = ""
var _result_rect_a: Rect2 = Rect2()
var _result_rect_b: Rect2 = Rect2()
var _pulse_time: float = 0.0

var _sfx_player: AudioStreamPlayer = null
var _ambient_player: AudioStreamPlayer = null
var _sb_outer: StyleBoxTexture = StyleBoxTexture.new()
var _sb_inner: StyleBoxTexture = StyleBoxTexture.new()

var _cached_inner_source: Texture2D = null
var _cached_inner_white: Texture2D = null
var _cached_outer_source: Texture2D = null
var _cached_outer_strip: bool = false
var _cached_outer_lum: float = -1.0
var _cached_outer_clean: Texture2D = null
var _cached_outer_img: Image = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var target_bus: StringName = sfx_bus if AudioServer.get_bus_index(sfx_bus) != -1 else &"Master"

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = target_bus
	add_child(_sfx_player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = target_bus
	_ambient_player.finished.connect(_on_ambient_finished)
	add_child(_ambient_player)

	if is_instance_valid(passport_desk) and passport_desk.has_signal("passport_issued"):
		if not passport_desk.passport_issued.is_connected(_on_new_passport):
			passport_desk.passport_issued.connect(_on_new_passport)
	if is_instance_valid(booth_person) and booth_person.has_signal("passenger_exited"):
		if not booth_person.passenger_exited.is_connected(_on_passenger_exited):
			booth_person.passenger_exited.connect(_on_passenger_exited)

	set_inspect_active(false)
	queue_redraw()


func register_target(fact_id: String, node: Control) -> void:
	if node == null:
		_custom_targets.erase(fact_id)
	else:
		_custom_targets[fact_id] = node


func toggle_inspect() -> void:
	set_inspect_active(not inspect_active)


func _is_typing_in_ui() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focused: Control = vp.gui_get_focus_owner()
	if not is_instance_valid(focused) or not focused.is_visible_in_tree():
		return false
	return focused is LineEdit or focused is TextEdit


func _is_blocked() -> bool:
	if is_instance_valid(block_when_visible) and block_when_visible.is_visible_in_tree():
		return true
	for ctrl: Control in extra_block_controls:
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			return true
	return false


func set_inspect_active(active: bool, ignore_mouse_hold: bool = false) -> void:
	if active and _is_blocked():
		return
	if active and not ignore_mouse_hold and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return

	var changed: bool = (inspect_active != active)
	inspect_active = active
	mouse_filter = Control.MOUSE_FILTER_STOP if inspect_active else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_selected_id = ""
	_hovered_id = ""
	_clear_scan_and_result()

	if changed:
		if inspect_active:
			_play_sfx(sfx_open if sfx_open != null else sfx_toggle)
			_start_ambient()
		else:
			_stop_ambient()
			_play_sfx(sfx_close if sfx_close != null else sfx_toggle)
		inspect_toggled.emit(inspect_active)
	elif not inspect_active:
		_stop_ambient()

	queue_redraw()


func _on_new_passport(_doc: PassportDoc, _data: Dictionary) -> void:
	found_codes.clear()
	_found_reasons.clear()
	_selected_id = ""
	_clear_scan_and_result()
	queue_redraw()


func _on_passenger_exited(_outcome: String) -> void:
	found_codes.clear()
	_found_reasons.clear()
	_selected_id = ""
	_clear_scan_and_result()
	if inspect_active:
		set_inspect_active(false)
	queue_redraw()


func _clear_scan_and_result() -> void:
	_scan_active = false
	_scan_timer = 0.0
	_pending_fact_a = ""
	_pending_fact_b = ""
	_result_active = false
	_result_timer = 0.0
	_result_elapsed = 0.0
	_result_kind = ""
	_result_title = ""
	_result_subtext = ""


func _process(delta: float) -> void:
	var dirty: bool = false

	if inspect_active:
		_pulse_time += delta
		dirty = true

	if _scan_active:
		_scan_timer -= delta
		dirty = true
		if _scan_timer <= 0.0:
			_scan_active = false
			_finalize_pair(_pending_fact_a, _pending_fact_b)
	elif _result_active:
		_result_elapsed += delta
		_result_timer -= delta
		dirty = true
		if _result_timer <= 0.0:
			var was_mismatch: bool = (_result_kind == "mismatch")
			_clear_scan_and_result()
			if was_mismatch and auto_close_on_mismatch and inspect_active:
				set_inspect_active(false)
				return

	if dirty:
		queue_redraw()


func _get_active_corner_texture() -> Texture2D:
	return tex_button_close if inspect_active else tex_button_open


func _get_corner_btn_rect() -> Rect2:
	var tex: Texture2D = _get_active_corner_texture()
	var btn_sz: Vector2 = (tex.get_size() * maxf(corner_button_scale, 0.25)).round() if tex != null else Vector2(18.0, 18.0)
	var pos := Vector2(
		roundf(size.x - btn_sz.x - corner_button_margin.x),
		roundf(size.y - btn_sz.y - corner_button_margin.y)
	)
	return Rect2(pos, btn_sz)


func _input(event: InputEvent) -> void:
	if _is_typing_in_ui() or _is_blocked():
		return

	if not inspect_active and show_corner_button:
		if event is InputEventMouseMotion:
			var over: bool = _get_corner_btn_rect().has_point(get_local_mouse_position())
			if over != _corner_hovered:
				_corner_hovered = over
				queue_redraw()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if _get_corner_btn_rect().has_point(get_local_mouse_position()):
				get_viewport().set_input_as_handled()
				set_inspect_active(true, true)
				return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			return
		if event.physical_keycode == toggle_key:
			get_viewport().set_input_as_handled()
			toggle_inspect()
			return
		if inspect_active and event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if _selected_id != "" and not _scan_active:
				_selected_id = ""
				_play_sfx(sfx_deselect)
				queue_redraw()
			else:
				set_inspect_active(false)
			return

	if allow_right_click_toggle and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		get_viewport().set_input_as_handled()
		if inspect_active and _selected_id != "" and not _scan_active:
			_selected_id = ""
			_play_sfx(sfx_deselect)
			queue_redraw()
		else:
			toggle_inspect()

func _is_on_pc_toggle(local_pos: Vector2) -> bool:
	if not is_instance_valid(pc_toggle_control) or not pc_toggle_control.is_visible_in_tree():
		return false
	return _to_local_rect(pc_toggle_control.get_global_rect()).has_point(local_pos)

func _gui_input(event: InputEvent) -> void:
	if not inspect_active:
		return

	var local_mouse: Vector2 = get_local_mouse_position()
	var on_corner: bool = show_corner_button and _get_corner_btn_rect().has_point(local_mouse)
	var on_pc: bool = _is_on_pc_toggle(local_mouse)
	var on_ui_btn: bool = on_corner or on_pc

	if event is InputEventMouseMotion:
		var prev_hover: String = _hovered_id
		_corner_hovered = on_corner
		if _scan_active or (_result_active and _result_kind == "mismatch"):
			_hovered_id = ""
		else:
			_hovered_id = "" if on_ui_btn else _pick_target(local_mouse, _get_targets())

		if _hovered_id != prev_hover and _hovered_id != "":
			_play_sfx(sfx_hover)

		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (on_ui_btn or _hovered_id != "") else Control.CURSOR_ARROW
		queue_redraw()
		accept_event()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if on_corner:
			set_inspect_active(false)
			accept_event()
			return

		if on_pc:
			if pc_toggle_control.has_method("toggle_pc"):
				pc_toggle_control.call("toggle_pc")
			accept_event()
			return

		if _scan_active or (_result_active and _result_kind == "mismatch"):
			accept_event()
			return

		var targets: Dictionary = _get_targets()
		var hit_id: String = _pick_target(local_mouse, targets)

		if hit_id == "":
			if _selected_id != "":
				_play_sfx(sfx_deselect)
			_selected_id = ""
			_clear_scan_and_result()
		elif _selected_id == "":
			_clear_scan_and_result()
			_selected_id = hit_id
			_play_sfx(sfx_select)
		elif _selected_id == hit_id:
			_selected_id = ""
			_play_sfx(sfx_deselect)
		else:
			_start_pair_check(_selected_id, hit_id, targets)
			_selected_id = ""

		queue_redraw()
		accept_event()

func _start_pair_check(fact_a: String, fact_b: String, targets: Dictionary) -> void:
	_result_rect_a = targets.get(fact_a, Rect2())
	_result_rect_b = targets.get(fact_b, Rect2())
	_pending_fact_a = fact_a
	_pending_fact_b = fact_b
	_result_active = false
	_result_elapsed = 0.0

	if scan_duration_sec > 0.02:
		_scan_active = true
		_scan_timer = scan_duration_sec
		_play_sfx(sfx_scan if sfx_scan != null else sfx_select)
	else:
		_finalize_pair(fact_a, fact_b, true)


func _finalize_pair(fact_a: String, fact_b: String, fallback_select_sfx: bool = false) -> void:
	_result_active = true
	_result_elapsed = 0.0
	var grp: Dictionary = _find_group(fact_a, fact_b)
	if grp.is_empty():
		_result_kind = "unrelated"
		_result_title = text_unrelated
		_result_subtext = ""
		_result_timer = result_display_sec
		_play_sfx(sfx_unrelated if sfx_unrelated != null else (sfx_select if fallback_select_sfx else null))
		return

	var code: String = str(grp["reason_code"])
	var mismatch_text: String = str(grp["mismatch_text"])
	var doc_data: Dictionary = passport_desk.current_data if is_instance_valid(passport_desk) else {}
	var discs: Array = doc_data.get("discrepancies", [])
	var is_mismatch: bool = false

	match code:
		"expired":
			is_mismatch = discs.has("expired")
		"invalid_city":
			is_mismatch = discs.has("invalid_city")
		"wrong_photo":
			is_mismatch = discs.has("wrong_photo")
		"wrong_sex":
			if discs.has("wrong_sex"):
				is_mismatch = true
			elif is_instance_valid(booth_person) and not doc_data.is_empty():
				var app_var: Variant = booth_person.get("current_appearance")
				if app_var is Dictionary:
					var b_gender: String = str((app_var as Dictionary).get("gender", "")).to_lower()
					var p_sex: String = str(doc_data.get("sex", "")).to_lower()
					is_mismatch = (b_gender != "" and p_sex != "" and b_gender != p_sex)
		"wrong_weight":
			is_mismatch = discs.has("wrong_weight")
		"wrong_height":
			is_mismatch = discs.has("wrong_height") or (
				is_instance_valid(booth_person)
				and booth_person.has_method("is_height_valid")
				and not bool(booth_person.call("is_height_valid"))
			)

	if is_mismatch:
		_result_kind = "mismatch"
		_result_title = text_mismatch_title
		_result_subtext = mismatch_text
		_result_timer = mismatch_close_delay_sec if auto_close_on_mismatch else result_display_sec
		_play_sfx(sfx_mismatch if sfx_mismatch != null else (sfx_select if fallback_select_sfx else null))
		if not found_codes.has(code):
			found_codes.append(code)
			_found_reasons[code] = mismatch_text
		discrepancy_found.emit(fact_a, fact_b, code, mismatch_text)
	else:
		_result_kind = "match"
		_result_title = text_match
		_result_subtext = ""
		_result_timer = result_display_sec
		_play_sfx(sfx_match if sfx_match != null else (sfx_select if fallback_select_sfx else null))
		match_confirmed.emit(fact_a, fact_b)


func _get_ui_font() -> Font:
	return ui_font if ui_font != null else ThemeDB.fallback_font


func _get_result_font() -> Font:
	return result_font if result_font != null else _get_ui_font()


func _get_result_font_size() -> int:
	return result_font_size if result_font_size > 0 else ui_font_size


func _get_banner_font_size() -> int:
	return banner_font_size if banner_font_size > 0 else ui_font_size


func _measure_text_w(text: String, font: Font = null, f_size: int = 0) -> float:
	var f: Font = font if font != null else _get_ui_font()
	var sz: int = f_size if f_size > 0 else ui_font_size
	return ceilf(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)


func _draw_box_text(
	rect: Rect2,
	text: String,
	col: Color,
	centered: bool = false,
	pad_x: float = 5.0,
	font: Font = null,
	f_size: int = 0
) -> void:
	var f: Font = font if font != null else _get_ui_font()
	var sz: int = f_size if f_size > 0 else ui_font_size
	var asc: float = f.get_ascent(sz)
	var desc: float = f.get_descent(sz)
	var base_y: float = roundf(rect.position.y + (rect.size.y + asc - desc) * 0.5)
	var x: float = roundf(rect.position.x + (rect.size.x - _measure_text_w(text, f, sz)) * 0.5) if centered else roundf(rect.position.x + pad_x)
	draw_string(f, Vector2(x, base_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _to_local_rect(global_rect: Rect2) -> Rect2:
	var inv: Transform2D = get_global_transform().affine_inverse()
	var p1: Vector2 = inv * global_rect.position
	var p2: Vector2 = inv * global_rect.end
	return Rect2(p1, p2 - p1).abs()


func _get_current_date_text() -> String:
	var d: Dictionary = {}
	var gs: Node = get_node_or_null("/root/GameState")
	if is_instance_valid(gs) and gs.has_method("get_day_date"):
		var d_var: Variant = gs.call("get_day_date")
		if d_var is Dictionary:
			d = d_var
	return "%02d.%02d.%04d" % [int(d.get("day", 8)), int(d.get("month", 11)), int(d.get("year", 1987))]


func _get_active_country_hint() -> String:
	if not is_instance_valid(passport_desk) or passport_desk.current_data.is_empty():
		return ""
	var cid: String = str(passport_desk.current_data.get("country_id", ""))
	if passport_desk.passport_gen != null:
		var layout: Dictionary = passport_desk.passport_gen.get_layout(cid)
		var cities_var: Variant = layout.get("cities", layout.get("issuing_cities", layout.get("valid_cities", [])))
		if cities_var is Array and not (cities_var as Array).is_empty():
			var names: Array[String] = []
			for c in (cities_var as Array):
				names.append(str(c))
			return "%s: %s" % [cid.to_upper(), ", ".join(names)]
	return cid.to_upper()


func _get_lite_bar_rects() -> Dictionary:
	var date_label: String = text_date_prefix + _get_current_date_text()
	var cities_label: String = text_cities_label
	var box_h: float = maxf(16.0, float(ui_font_size) + 8.0)
	var gap: float = 4.0
	var right_x: float = size.x - ref_bar_right_margin

	var cities_rect := Rect2()
	var date_rect := Rect2()
	var cursor_x: float = right_x

	if not is_instance_valid(rules_cities_control):
		var cw: float = maxf(78.0, _measure_text_w(cities_label) + 12.0)
		cursor_x -= cw
		cities_rect = Rect2(Vector2(roundf(cursor_x), roundf(ref_bar_top_y)), Vector2(cw, box_h))
		cursor_x -= gap

	if not is_instance_valid(clock_control):
		var dw: float = maxf(82.0, _measure_text_w(date_label) + 12.0)
		cursor_x -= dw
		date_rect = Rect2(Vector2(roundf(cursor_x), roundf(ref_bar_top_y)), Vector2(dw, box_h))

	return {
		"date_rect": date_rect,
		"date_label": date_label,
		"cities_rect": cities_rect,
		"cities_label": cities_label,
	}


func _get_targets() -> Dictionary:
	var targets: Dictionary = {}
	var pad: float = maxf(0.0, label_target_pad_px)

	for fact_id: String in _custom_targets.keys():
		var ctrl := _custom_targets[fact_id] as Control
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			targets[fact_id] = _to_local_rect(ctrl.get_global_rect()).grow(pad)

	if is_instance_valid(passport_desk) and is_instance_valid(passport_desk.current_doc):
		var doc: PassportDoc = passport_desk.current_doc
		if doc.is_open and doc.is_visible_in_tree():
			if is_instance_valid(doc.exp_label) and doc.exp_label.text != "":
				targets["Passport/ExpirationDate"] = _to_local_rect(doc.exp_label.get_global_rect()).grow(pad)
			if is_instance_valid(doc.iss_label) and doc.iss_label.text != "":
				targets["Passport/IssuingCity"] = _to_local_rect(doc.iss_label.get_global_rect()).grow(pad)
			if is_instance_valid(doc.photo):
				targets["Passport/Face"] = _to_local_rect(doc.photo.get_global_rect()).grow(1.0)
			if is_instance_valid(doc.sex_label) and doc.sex_label.text != "":
				targets["Passport/Gender"] = _to_local_rect(doc.sex_label.get_global_rect()).grow(pad)

	if is_instance_valid(booth_person):
		var st: Variant = booth_person.get("state")
		if st != null and int(st) == 2:
			var win_ctrl: Control = booth_window_clip if is_instance_valid(booth_window_clip) else (booth_person.get_parent() as Control)
			if is_instance_valid(win_ctrl) and win_ctrl.is_visible_in_tree():
				targets["Booth/Face"] = _to_local_rect(win_ctrl.get_global_rect())

	if _custom_targets.has("Passport/Weight") and is_instance_valid(scales_control) and scales_control.is_visible_in_tree():
		targets["Booth/Weight"] = _to_local_rect(scales_control.get_global_rect()).grow(pad)

	var bar: Dictionary = _get_lite_bar_rects()
	if is_instance_valid(clock_control) and clock_control.is_visible_in_tree():
		targets["Booth/Clock"] = _to_local_rect(clock_control.get_global_rect()).grow(pad)
	elif show_lite_ref_bar and (bar["date_rect"] as Rect2).size.x > 0.0:
		targets["Booth/Clock"] = bar["date_rect"]

	if is_instance_valid(rules_cities_control) and rules_cities_control.is_visible_in_tree():
		targets["Rules/IssuingCities"] = _to_local_rect(rules_cities_control.get_global_rect()).grow(pad)
	elif show_lite_ref_bar and (bar["cities_rect"] as Rect2).size.x > 0.0:
		targets["Rules/IssuingCities"] = bar["cities_rect"]

	return targets


func _pick_target(pos: Vector2, targets: Dictionary) -> String:
	var best_id: String = ""
	var best_area: float = INF
	for fact_id: String in targets.keys():
		var rect: Rect2 = targets[fact_id]
		if rect.has_point(pos):
			var area: float = rect.size.x * rect.size.y
			if area < best_area:
				best_area = area
				best_id = fact_id
	return best_id


func _find_group(fact_a: String, fact_b: String) -> Dictionary:
	for grp in COMPARE_GROUPS:
		var facts: Array = grp["facts"]
		if facts.has(fact_a) and facts.has(fact_b):
			return grp
	return {}


func _subtract_rect(rects: Array[Rect2], hole: Rect2) -> Array[Rect2]:
	if hole.size.x <= 0.0 or hole.size.y <= 0.0:
		return rects
	var out: Array[Rect2] = []
	for r: Rect2 in rects:
		if not r.intersects(hole):
			out.append(r)
			continue
		var inter: Rect2 = r.intersection(hole)
		if inter.position.y > r.position.y:
			out.append(Rect2(r.position.x, r.position.y, r.size.x, inter.position.y - r.position.y))
		if inter.end.y < r.end.y:
			out.append(Rect2(r.position.x, inter.end.y, r.size.x, r.end.y - inter.end.y))
		if inter.position.x > r.position.x:
			out.append(Rect2(r.position.x, inter.position.y, inter.position.x - r.position.x, inter.size.y))
		if inter.end.x < r.end.x:
			out.append(Rect2(inter.end.x, inter.position.y, r.end.x - inter.end.x, inter.size.y))
	return out


func _ensure_outer_cache() -> void:
	if tex_selection_outer == null:
		_cached_outer_source = null
		_cached_outer_clean = null
		_cached_outer_img = null
		return
	if (
		_cached_outer_source == tex_selection_outer
		and _cached_outer_strip == strip_white_from_outer
		and is_equal_approx(_cached_outer_lum, outer_strip_luminance)
		and _cached_outer_clean != null
	):
		return

	_cached_outer_source = tex_selection_outer
	_cached_outer_strip = strip_white_from_outer
	_cached_outer_lum = outer_strip_luminance

	var img: Image = tex_selection_outer.get_image()
	if img == null or img.is_empty():
		_cached_outer_clean = tex_selection_outer
		_cached_outer_img = null
		return
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)

	if strip_white_from_outer:
		for y: int in range(img.get_height()):
			for x: int in range(img.get_width()):
				var c: Color = img.get_pixel(x, y)
				if c.a > 0.0 and c.get_luminance() > outer_strip_luminance:
					img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
		_cached_outer_clean = ImageTexture.create_from_image(img)
	else:
		_cached_outer_clean = tex_selection_outer

	_cached_outer_img = img


func _get_tintable_inner_texture() -> Texture2D:
	if tex_selection_inner == null:
		return null
	if _cached_inner_source == tex_selection_inner and _cached_inner_white != null:
		return _cached_inner_white
	_cached_inner_source = tex_selection_inner
	var img: Image = tex_selection_inner.get_image()
	if img == null or img.is_empty():
		_cached_inner_white = tex_selection_inner
		return _cached_inner_white
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y: int in range(img.get_height()):
		for x: int in range(img.get_width()):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, c.a))
	_cached_inner_white = ImageTexture.create_from_image(img)
	return _cached_inner_white


@warning_ignore("integer_division")
func _calc_slice_margin(tex: Texture2D) -> float:
	var min_side: int = mini(int(tex.get_width()), int(tex.get_height()))
	var max_safe: int = maxi(1, (min_side - 1) / 2)
	if selection_slice_margin > 0:
		return float(mini(selection_slice_margin, max_safe))
	return float(clampi(min_side / 3, 1, max_safe))

@warning_ignore("integer_division")
func _scan_row_insets(img: Image, tex_y: int) -> Vector2i:
	var w: int = img.get_width()
	var mid_x: int = w / 2
	if img.get_pixel(mid_x, tex_y).a > 0.1:
		return Vector2i(-1, -1)

	var found_left: bool = false
	var left_in: int = 0
	for x: int in range(mid_x, -1, -1):
		if img.get_pixel(x, tex_y).a > 0.1:
			left_in = x + 1
			found_left = true
			break

	var found_right: bool = false
	var right_in: int = 0
	for x: int in range(mid_x, w):
		if img.get_pixel(x, tex_y).a > 0.1:
			right_in = w - x
			found_right = true
			break

	# Пустая или стёртая внешняя строка — не окно внутри рамки
	if not found_left or not found_right:
		return Vector2i(-1, -1)

	return Vector2i(left_in, right_in)

@warning_ignore("integer_division")
func _build_hole_strips(draw_r: Rect2) -> Array[Rect2]:
	var strips: Array[Rect2] = []
	_ensure_outer_cache()
	if _cached_outer_img == null or _cached_outer_clean == null:
		strips.append(draw_r)
		return strips

	var img: Image = _cached_outer_img
	var th: int = img.get_height()
	var rw: int = int(draw_r.size.x)
	var rh: int = int(draw_r.size.y)
	if rw <= 0 or rh <= 0:
		return strips

	var m: int = int(_calc_slice_margin(_cached_outer_clean))
	var top_h: int = mini(m, rh / 2)
	var bot_h: int = mini(m, rh - top_h)

	for y: int in range(top_h):
		var ins: Vector2i = _scan_row_insets(img, mini(y, th - 1))
		if ins.x < 0:
			continue
		var sw: float = float(rw - ins.x - ins.y)
		if sw > 0.0:
			strips.append(Rect2(draw_r.position.x + float(ins.x), draw_r.position.y + float(y), sw, 1.0))

	var mid_h: int = rh - top_h - bot_h
	if mid_h > 0:
		var mid_ins: Vector2i = _scan_row_insets(img, th / 2)
		if mid_ins.x >= 0:
			var sw: float = float(rw - mid_ins.x - mid_ins.y)
			if sw > 0.0:
				strips.append(Rect2(draw_r.position.x + float(mid_ins.x), draw_r.position.y + float(top_h), sw, float(mid_h)))

	for i: int in range(bot_h):
		var tex_y: int = clampi(th - bot_h + i, 0, th - 1)
		var ins: Vector2i = _scan_row_insets(img, tex_y)
		if ins.x < 0:
			continue
		var sw: float = float(rw - ins.x - ins.y)
		if sw > 0.0:
			strips.append(Rect2(draw_r.position.x + float(ins.x), draw_r.position.y + float(rh - bot_h + i), sw, 1.0))

	return strips


func _get_draw_box_rect(rect: Rect2) -> Rect2:
	var r: Rect2 = rect.grow(selection_expand_px)
	return Rect2(r.position.round(), r.size.round())


func _subtract_hole(rects: Array[Rect2], hole: Rect2, use_rect_cutout: bool) -> Array[Rect2]:
	var draw_r: Rect2 = _get_draw_box_rect(hole)
	if use_rect_cutout:
		return _subtract_rect(rects, draw_r)
	var out: Array[Rect2] = rects
	for strip: Rect2 in _build_hole_strips(draw_r):
		out = _subtract_rect(out, strip)
	return out


func _get_mismatch_shake_offset() -> Vector2:
	if not _result_active or _result_kind != "mismatch":
		return Vector2.ZERO
	if mismatch_shake_px <= 0.0 or mismatch_shake_duration_sec <= 0.01:
		return Vector2.ZERO
	if _result_elapsed >= mismatch_shake_duration_sec:
		return Vector2.ZERO
	var decay: float = 1.0 - (_result_elapsed / mismatch_shake_duration_sec)
	var amp: float = mismatch_shake_px * decay
	var ox: float = roundf(sin(_result_elapsed * 58.0) * amp)
	var oy: float = roundf(cos(_result_elapsed * 43.0) * amp * 0.5)
	return Vector2(ox, oy)


func _draw_dashed_edge_h(x0: float, y: float, length: int, dir: int, perim_offset: int, shift: int, dash_len: int, period: int, col: Color) -> void:
	if length <= 0:
		return
	var i: int = 0
	while i < length:
		var phase: int = posmod(perim_offset + i - shift, period)
		if phase < dash_len:
			var run: int = mini(dash_len - phase, length - i)
			var sx: float = x0 + float(i) if dir > 0 else x0 - float(i + run - 1)
			draw_rect(Rect2(sx, y, float(run), 1.0), col, true)
			i += run
		else:
			i += period - phase


func _draw_dashed_edge_v(x: float, y0: float, length: int, dir: int, perim_offset: int, shift: int, dash_len: int, period: int, col: Color) -> void:
	if length <= 0:
		return
	var i: int = 0
	while i < length:
		var phase: int = posmod(perim_offset + i - shift, period)
		if phase < dash_len:
			var run: int = mini(dash_len - phase, length - i)
			var sy: float = y0 + float(i) if dir > 0 else y0 - float(i + run - 1)
			draw_rect(Rect2(x, sy, 1.0, float(run)), col, true)
			i += run
		else:
			i += period - phase


func _draw_dashed_rect(draw_r: Rect2, col: Color) -> void:
	var rw: int = int(roundf(draw_r.size.x))
	var rh: int = int(roundf(draw_r.size.y))
	if rw < 2 or rh < 2:
		draw_rect(draw_r, col, false, 1.0)
		return

	var rx: float = roundf(draw_r.position.x)
	var ry: float = roundf(draw_r.position.y)
	var d_len: int = maxi(1, dash_len_px)
	var d_gap: int = maxi(1, dash_gap_px)
	var period: int = d_len + d_gap
	var shift: int = int(floorf(_pulse_time * dash_scroll_px_sec))

	var top_len: int = rw
	var right_len: int = rh - 1
	var bot_len: int = rw - 1
	var left_len: int = rh - 2

	var off: int = 0
	_draw_dashed_edge_h(rx, ry, top_len, 1, off, shift, d_len, period, col)
	off += top_len
	_draw_dashed_edge_v(rx + float(rw - 1), ry + 1.0, right_len, 1, off, shift, d_len, period, col)
	off += right_len
	_draw_dashed_edge_h(rx + float(rw - 2), ry + float(rh - 1), bot_len, -1, off, shift, d_len, period, col)
	off += bot_len
	_draw_dashed_edge_v(rx, ry + float(rh - 2), left_len, -1, off, shift, d_len, period, col)


func _draw_selection_box(
	rect: Rect2,
	outer_col: Color,
	inner_col: Color,
	show_outer: bool = true,
	use_dashed: bool = false
) -> void:
	var draw_r: Rect2 = _get_draw_box_rect(rect)
	_ensure_outer_cache()

	if inner_col.a > 0.005:
		if not use_dashed and show_outer and match_inner_to_outer_contour and _cached_outer_img != null:
			for strip: Rect2 in _build_hole_strips(draw_r):
				draw_rect(strip, inner_col, true)
		else:
			var inner_tex: Texture2D = null if (use_dashed or not show_outer) else _get_tintable_inner_texture()
			if inner_tex != null:
				var im: float = _calc_slice_margin(inner_tex)
				_sb_inner.texture = inner_tex
				_sb_inner.texture_margin_left = im
				_sb_inner.texture_margin_top = im
				_sb_inner.texture_margin_right = im
				_sb_inner.texture_margin_bottom = im
				_sb_inner.modulate_color = inner_col
				draw_style_box(_sb_inner, draw_r)
			else:
				draw_rect(draw_r, inner_col, true)

	if not show_outer or outer_col.a <= 0.005:
		return

	if use_dashed:
		_draw_dashed_rect(draw_r, outer_col)
	elif _cached_outer_clean != null:
		var om: float = _calc_slice_margin(_cached_outer_clean)
		_sb_outer.texture = _cached_outer_clean
		_sb_outer.texture_margin_left = om
		_sb_outer.texture_margin_top = om
		_sb_outer.texture_margin_right = om
		_sb_outer.texture_margin_bottom = om
		_sb_outer.modulate_color = outer_col
		draw_style_box(_sb_outer, draw_r)
	else:
		draw_rect(draw_r, outer_col, false, 1.0)


func _draw_line_segment(a: Vector2, b: Vector2, line_col: Color) -> void:
	var thick: float = maxf(1.0, roundf(line_thickness))
	var half: float = thick * 0.5
	var seg_rect: Rect2

	if absf(a.x - b.x) <= 0.5:
		var top_y: float = minf(a.y, b.y) - half
		var bot_y: float = maxf(a.y, b.y) + half
		seg_rect = Rect2(roundf(a.x - half), roundf(top_y), thick, maxf(thick, roundf(bot_y - top_y)))
	else:
		var left_x: float = minf(a.x, b.x) - half
		var right_x: float = maxf(a.x, b.x) + half
		seg_rect = Rect2(roundf(left_x), roundf(a.y - half), maxf(thick, roundf(right_x - left_x)), thick)

	if tex_inspect_line != null:
		draw_texture_rect(tex_inspect_line, seg_rect, false, line_col)
	else:
		draw_rect(seg_rect, line_col, true)


func _draw_orthogonal_line(rect_a: Rect2, rect_b: Rect2, line_col: Color) -> Vector2:
	var ra: Rect2 = _get_draw_box_rect(rect_a)
	var rb: Rect2 = _get_draw_box_rect(rect_b)
	var pa: Vector2 = ra.get_center()
	var pb: Vector2 = rb.get_center()
	var pts: Array[Vector2] = []
	var label_anchor: Vector2 = (pa + pb) * 0.5

	if ra.end.x < rb.position.x:
		var s := Vector2(roundf(ra.end.x), roundf(pa.y))
		var e := Vector2(roundf(rb.position.x), roundf(pb.y))
		var mx: float = roundf((s.x + e.x) * 0.5)
		pts = [s, Vector2(mx, s.y), Vector2(mx, e.y), e]
		label_anchor = Vector2(mx, roundf((s.y + e.y) * 0.5))
	elif rb.end.x < ra.position.x:
		var s := Vector2(roundf(ra.position.x), roundf(pa.y))
		var e := Vector2(roundf(rb.end.x), roundf(pb.y))
		var mx: float = roundf((s.x + e.x) * 0.5)
		pts = [s, Vector2(mx, s.y), Vector2(mx, e.y), e]
		label_anchor = Vector2(mx, roundf((s.y + e.y) * 0.5))
	elif ra.end.y < rb.position.y:
		var s := Vector2(roundf(pa.x), roundf(ra.end.y))
		var e := Vector2(roundf(pb.x), roundf(rb.position.y))
		var my: float = roundf((s.y + e.y) * 0.5)
		pts = [s, Vector2(s.x, my), Vector2(e.x, my), e]
		label_anchor = Vector2(roundf((s.x + e.x) * 0.5), my)
	elif rb.end.y < ra.position.y:
		var s := Vector2(roundf(pa.x), roundf(ra.position.y))
		var e := Vector2(roundf(pb.x), roundf(rb.end.y))
		var my: float = roundf((s.y + e.y) * 0.5)
		pts = [s, Vector2(s.x, my), Vector2(e.x, my), e]
		label_anchor = Vector2(roundf((s.x + e.x) * 0.5), my)
	else:
		var corner := Vector2(roundf(pa.x), roundf(pb.y))
		pts = [pa.round(), corner, pb.round()]
		label_anchor = corner

	for i: int in range(pts.size() - 1):
		_draw_line_segment(pts[i], pts[i + 1], line_col)

	return label_anchor


func _draw_corner_ui() -> void:
	if not show_corner_button or _is_blocked():
		return

	var btn_rect: Rect2 = _get_corner_btn_rect()
	var tex: Texture2D = _get_active_corner_texture()

	if inspect_active and show_corner_banner and not text_banner.is_empty():
		var bf_size: int = _get_banner_font_size()
		var bh: float = minf(btn_rect.size.y, maxf(16.0, float(bf_size) + 8.0))
		if btn_rect.size.y <= 22.0:
			bh = btn_rect.size.y
		var bw: float = _measure_text_w(text_banner, _get_ui_font(), bf_size) + 12.0 + banner_overlap_x
		var banner_rect := Rect2(
			Vector2(roundf(btn_rect.position.x - bw + banner_overlap_x), roundf(btn_rect.end.y - bh)),
			Vector2(roundf(bw), roundf(bh))
		)
		draw_rect(banner_rect, color_banner_bg, true)
		draw_rect(banner_rect, color_banner_border, false, 1.0)
		var text_rect := Rect2(banner_rect.position, Vector2(banner_rect.size.x - banner_overlap_x, banner_rect.size.y))
		_draw_box_text(text_rect, text_banner, color_banner_text, true, 5.0, _get_ui_font(), bf_size)

	if tex != null:
		var tint: Color = Color(1.12, 1.12, 1.12, 1.0) if _corner_hovered else Color.WHITE
		draw_texture_rect(tex, btn_rect, false, tint)
	else:
		var btn_col: Color = color_fallback_btn_hover if _corner_hovered else color_fallback_btn
		draw_rect(btn_rect, btn_col, true)
		draw_rect(btn_rect, color_banner_border, false, 1.0)
		_draw_box_text(btn_rect, "X" if inspect_active else "!", color_banner_text, true)


func _draw() -> void:
	var bar: Dictionary = _get_lite_bar_rects()
	var should_draw_ref_bar: bool = show_lite_ref_bar and (inspect_active or not lite_ref_only_in_inspect)

	# 1. Временная плашка даты/городов (пока ПК не заменил её)
	if should_draw_ref_bar:
		var dr: Rect2 = bar["date_rect"]
		if dr.size.x > 0.0:
			draw_rect(dr, color_ref_bg, true)
			draw_rect(dr, color_ref_border, false, 1.0)
			_draw_box_text(dr, str(bar["date_label"]), color_ref_text, false, 6.0)
		var cr: Rect2 = bar["cities_rect"]
		if cr.size.x > 0.0:
			draw_rect(cr, color_ref_bg, true)
			draw_rect(cr, color_ref_border, false, 1.0)
			_draw_box_text(cr, str(bar["cities_label"]), color_ref_text, false, 6.0)

	if not inspect_active:
		_draw_corner_ui()
		return

	var targets: Dictionary = _get_targets()
	var shake_off: Vector2 = _get_mismatch_shake_offset()
	var ra_draw := Rect2(_result_rect_a.position + shake_off, _result_rect_a.size)
	var rb_draw := Rect2(_result_rect_b.position + shake_off, _result_rect_b.size)

	# 2. Затемнение рабочей зоны с вырезами под активные области
	var dim_area := Rect2(Vector2(0.0, desk_top_y), Vector2(size.x, maxf(0.0, size.y - desk_top_y)))
	var dim_pieces: Array[Rect2] = [dim_area]

	if _scan_active or _result_active:
		if ra_draw.size.x > 0.0:
			dim_pieces = _subtract_hole(dim_pieces, ra_draw, false)
		if rb_draw.size.x > 0.0:
			dim_pieces = _subtract_hole(dim_pieces, rb_draw, false)
	else:
		if _selected_id != "" and targets.has(_selected_id):
			dim_pieces = _subtract_hole(dim_pieces, targets[_selected_id] as Rect2, selected_use_dashed_frame)
		if _hovered_id != "" and _hovered_id != _selected_id and targets.has(_hovered_id):
			dim_pieces = _subtract_hole(dim_pieces, targets[_hovered_id] as Rect2, not hover_show_outer_frame)

	for piece: Rect2 in dim_pieces:
		draw_rect(piece, color_dim, true)

	if show_closed_passport_hint and is_instance_valid(passport_desk) and is_instance_valid(passport_desk.current_doc) and not passport_desk.current_doc.is_open:
		var box_h: float = maxf(16.0, float(ui_font_size) + 8.0)
		var ch_w: float = _measure_text_w(text_closed_passport_hint) + 12.0
		var ch_rect := Rect2(Vector2(218.0, roundf(ref_bar_top_y)), Vector2(ch_w, box_h))
		draw_rect(ch_rect, color_result_bg, true)
		draw_rect(ch_rect, color_outer_selected, false, 1.0)
		_draw_box_text(ch_rect, text_closed_passport_hint, color_result_text, false, 6.0)

	# 3. Hover (лёгкая подсветка) и первый выбранный элемент (пунктир / мягкое мигание)
	if not _scan_active and not _result_active:
		if _hovered_id != "" and _hovered_id != _selected_id and targets.has(_hovered_id):
			_draw_selection_box(
				targets[_hovered_id] as Rect2,
				color_outer_hover,
				color_inner_hover,
				hover_show_outer_frame,
				false
			)
		if _selected_id != "" and targets.has(_selected_id):
			var sel_outer: Color = color_outer_selected
			var sel_inner: Color = color_inner_selected
			if selected_blink:
				var pulse: float = 0.5 + 0.5 * sin(_pulse_time * TAU * selected_blink_hz)
				var alpha_mul: float = lerpf(selected_blink_min_alpha, 1.0, pulse)
				sel_outer.a *= alpha_mul
				sel_inner.a *= lerpf(0.7, 1.0, pulse)
			_draw_selection_box(
				targets[_selected_id] as Rect2,
				sel_outer,
				sel_inner,
				true,
				selected_use_dashed_frame
			)

	# Подсказка допустимых городов при наведении/выборе Rules/IssuingCities
	if _hovered_id == "Rules/IssuingCities" or _selected_id == "Rules/IssuingCities":
		var hint: String = _get_active_country_hint()
		if hint != "":
			var hint_h: float = maxf(16.0, float(ui_font_size) + 8.0)
			var hint_w: float = maxf(96.0, _measure_text_w(hint) + 12.0)
			var hx: float = clampf(size.x - ref_bar_right_margin - hint_w, 218.0, maxf(218.0, size.x - ref_bar_right_margin - hint_w))
			var hr := Rect2(Vector2(roundf(hx), roundf(ref_bar_top_y + hint_h + 4.0)), Vector2(hint_w, hint_h))
			draw_rect(hr, color_result_bg, true)
			draw_rect(hr, color_outer_selected, false, 1.0)
			_draw_box_text(hr, hint, color_result_text, false, 6.0)

	# 4. Фаза сканирования
	if _scan_active:
		var blink: bool = (int(floor(_pulse_time * 16.0)) % 2) == 0
		var frame_col: Color = color_outer_selected if blink else Color(color_outer_selected.r, color_outer_selected.g, color_outer_selected.b, 0.50)
		var fill_col: Color = color_inner_selected if blink else color_inner_hover
		_draw_selection_box(ra_draw, frame_col, fill_col, true, false)
		_draw_selection_box(rb_draw, frame_col, fill_col, true, false)
		_draw_orthogonal_line(ra_draw, rb_draw, color_line)

	# 5. Итог сравнения: красное мигание + тряска (mismatch), зелёный/нейтральный (match / unrelated)
	elif _result_active:
		var base_outer: Color
		var base_inner: Color
		var base_line: Color
		match _result_kind:
			"mismatch":
				base_outer = color_outer_mismatch
				base_inner = color_inner_mismatch
				base_line = color_line_mismatch
			"match":
				base_outer = color_outer_match
				base_inner = color_inner_match
				base_line = color_line_match
			_:
				base_outer = color_outer_neutral
				base_inner = color_inner_neutral
				base_line = color_line_neutral

		var outer_col: Color = base_outer
		var inner_col: Color = base_inner
		var line_col: Color = base_line

		if (_result_kind == "mismatch" or _result_kind == "match") and _result_elapsed < result_flash_duration_sec:
			var on_beat: bool = (int(floorf(_result_elapsed * result_flash_hz)) % 2) == 0
			if on_beat:
				outer_col = base_outer.lightened(0.25)
				inner_col = Color(base_inner.r, base_inner.g, base_inner.b, minf(0.42, base_inner.a + 0.14))
				line_col = base_line.lightened(0.20)
			else:
				outer_col.a *= 0.45
				inner_col.a *= 0.35
				line_col.a *= 0.55

		_draw_selection_box(ra_draw, outer_col, inner_col, true, false)
		_draw_selection_box(rb_draw, outer_col, inner_col, true, false)
		var anchor: Vector2 = _draw_orthogonal_line(ra_draw, rb_draw, line_col)

		var rf: Font = _get_result_font()
		var rf_sz: int = _get_result_font_size()
		var line_h: float = maxf(14.0, float(rf_sz) + 6.0)
		var has_sub: bool = not _result_subtext.is_empty()
		var box_h: float = line_h * (2.0 if has_sub else 1.0) + 4.0
		var text_w: float = maxf(
			78.0,
			maxf(_measure_text_w(_result_title, rf, rf_sz), _measure_text_w(_result_subtext, rf, rf_sz)) + 14.0
		)
		var btn_h: float = _get_corner_btn_rect().size.y if show_corner_button else 0.0
		var box_pos := Vector2(
			roundf(clampf(anchor.x - text_w * 0.5, 4.0, maxf(4.0, size.x - text_w - 4.0))),
			roundf(clampf(anchor.y - box_h * 0.5, desk_top_y + 4.0, maxf(desk_top_y + 4.0, size.y - box_h - btn_h - 6.0)))
		) + shake_off
		var box_rect := Rect2(box_pos, Vector2(text_w, box_h))
		draw_rect(box_rect, color_result_bg, true)
		draw_rect(box_rect, line_col, false, 1.0)
		if has_sub:
			_draw_box_text(Rect2(box_pos + Vector2(0.0, 2.0), Vector2(text_w, line_h)), _result_title, line_col, true, 5.0, rf, rf_sz)
			_draw_box_text(Rect2(box_pos + Vector2(0.0, 2.0 + line_h), Vector2(text_w, line_h)), _result_subtext, color_result_text, true, 5.0, rf, rf_sz)
		else:
			var title_col: Color = line_col if _result_kind == "match" else color_result_text
			_draw_box_text(box_rect, _result_title, title_col, true, 5.0, rf, rf_sz)

	# 6. Кнопка угла и красная полоса
	_draw_corner_ui()


func _start_ambient() -> void:
	if _ambient_player == null or sfx_ambient_loop == null:
		return
	_ambient_player.stream = sfx_ambient_loop
	_ambient_player.volume_db = sfx_ambient_volume_db
	if not _ambient_player.playing:
		_ambient_player.play()


func _stop_ambient() -> void:
	if _ambient_player != null and _ambient_player.playing:
		_ambient_player.stop()


func _on_ambient_finished() -> void:
	if inspect_active and sfx_ambient_loop != null:
		_ambient_player.volume_db = sfx_ambient_volume_db
		_ambient_player.play()


func _play_sfx(stream: AudioStream) -> void:
	if _sfx_player == null or stream == null:
		return
	_sfx_player.stream = stream
	_sfx_player.volume_db = sfx_volume_db
	_sfx_player.play()
