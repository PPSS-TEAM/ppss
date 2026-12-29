extends Control
class_name PassportDoc

signal picked_up(doc: PassportDoc)
signal dropped(doc: PassportDoc)

const DOC_PHOTO_SCRIPT := preload("res://faces/document_photo.gd")
const OUTER_SIZE := Vector2(30, 40)
const INNER_SIZE := Vector2(130, 162)
const STAMP_TEXTURES: Dictionary = {
	"approved": "res://papers/stamps/InkApproved.png",
	"denied": "res://papers/stamps/InkDenied.png",
	"reason": "res://papers/stamps/InkReason.png",
}
const SFX_DRAG_START: Array[String] = [
	"res://sounds/paper-dragstart0.wav",
	"res://sounds/paper-dragstart1.wav",
	"res://sounds/paper-dragstart2.wav",
]
const SFX_DRAG_STOP: Array[String] = [
	"res://sounds/paper-dragstop0.wav",
	"res://sounds/paper-dragstop1.wav",
	"res://sounds/paper-dragstop2.wav",
]
const SFX_TURN_PAGE: Array[String] = [
	"res://sounds/paper-turnpage0.wav",
	"res://sounds/paper-turnpage1.wav",
	"res://sounds/paper-turnpage2.wav",
]

@export var open_on_x: bool = false
@export var open_threshold_x: float = 214.0
@export var open_threshold_y: float = 180.0
@export var open_hysteresis_px: float = 10.0 # Запас от дребезга открыт/закрыт на границе стола
@export var drag_bounds: Rect2 = Rect2() # пустой = границы родителя/вьюпорта
@export var enable_paper_sfx: bool = true

@export_group("Физика, вес и тень")
@export var left_desk_top_y: float = 228.0 # Верхняя кромка фиолетовой стойки (выше неё — воздух/окно)
@export var left_desk_blocked_rects: Array[Rect2] = [Rect2(48.0, 212.0, 104.0, 148.0)] # Зона ПК (монитор, клава, мышь) в 640×360 — туда паспорт не падает
@export_range(0.0, 0.35, 0.01) var open_close_anim_duration: float = 0.15 # Длительность плавного складывания/разворота (0.0 — мгновенно)
@export var drag_lift_px: float = 2.0
@export var rest_shadow_offset: Vector2 = Vector2.ZERO
@export var drag_shadow_offset: Vector2 = Vector2(2.0, 2.0)
@export var rest_shadow_size_delta: Vector2 = Vector2.ZERO # px к размеру паспорта в покое (- сжимает, + расширяет)
@export var drag_shadow_size_delta: Vector2 = Vector2(-2.0, -2.0) # px к размеру паспорта при захвате
@export_range(0.0, 1.0, 0.01) var rest_shadow_alpha: float = 0.0 # 0.0 — полностью без тени в лежачем состоянии
@export_range(0.0, 1.0, 0.01) var drag_shadow_alpha: float = 0.28
@export var introscope_node: CanvasItem # если назначен и видим — над ним тень отключается
@export var no_shadow_rects: Array[Rect2] = [] # зоны в координатах GameArea (640×360) без тени
@export var throw_glide_factor: float = 0.08
@export var max_glide_px: float = 26.0

@onready var outer_view: TextureRect = $OuterView
@onready var inner_view: Control = $InnerView
@onready var bg: TextureRect = $InnerView/Bg
@onready var photo: TextureRect = $InnerView/Photo
@onready var name_label: Label = $InnerView/NameLabel
@onready var dob_label: Label = $InnerView/DobLabel
@onready var sex_label: Label = $InnerView/SexLabel
@onready var iss_label: Label = $InnerView/IssLabel
@onready var exp_label: Label = $InnerView/ExpLabel
@onready var number_label: Label = $InnerView/NumberLabel
@onready var stamps: Control = $InnerView/Stamps

var data: Dictionary = {}
var layout: Dictionary = {}
var surname_first: bool = false
var is_open: bool = false
var applied_stamps: Array[Dictionary] = []

var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _prev_mouse_pos: Vector2 = Vector2.ZERO
var _drag_velocity: Vector2 = Vector2.ZERO
var _drop_consumed: bool = false

var _outer_base_pos: Vector2 = Vector2.ZERO
var _inner_base_pos: Vector2 = Vector2.ZERO
var _visual_lift: float = 0.0
var _closed_angle_deg: float = 0.0
var _last_shadow_suppressed: bool = false
var _shadow_outer: TextureRect = null
var _shadow_inner: ColorRect = null
var _physics_tween: Tween = null

var _morph_active: bool = false
var _morph_t: float = 1.0
var _morph_from_center: Vector2 = Vector2.ZERO
var _morph_from_open: bool = false

var _base_label_overrides: Dictionary = {}
var _doc_photo: Control = null
var _portrait_source: Node2D = null
var _portrait_use_paper: bool = true
var _sfx_player: AudioStreamPlayer = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for node in [outer_view, inner_view, bg, photo, name_label, dob_label, sex_label, iss_label, exp_label, number_label, stamps]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_outer_base_pos = outer_view.position
	_inner_base_pos = inner_view.position
	_create_shadows()

	for lbl in _all_labels():
		_base_label_overrides[lbl] = {
			"has_font": lbl.has_theme_font_override("font"),
			"font": lbl.get_theme_font("font") if lbl.has_theme_font_override("font") else null,
			"has_size": lbl.has_theme_font_size_override("font_size"),
			"size": lbl.get_theme_font_size("font_size") if lbl.has_theme_font_size_override("font_size") else 0,
			"has_color": lbl.has_theme_color_override("font_color"),
			"color": lbl.get_theme_color("font_color") if lbl.has_theme_color_override("font_color") else Color.WHITE,
		}

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = &"Sounds" if AudioServer.get_bus_index("Sounds") != -1 else &"Master"
	add_child(_sfx_player)

	set_open(false, false)
	_update_cursor_shape()
	_apply_visual_pose()
	if not data.is_empty() and not layout.is_empty():
		_apply_data()


func _create_shadows() -> void:
	_shadow_outer = TextureRect.new()
	_shadow_outer.name = "OuterShadow"
	_shadow_outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow_outer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shadow_outer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow_outer.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow_outer.custom_minimum_size = Vector2.ZERO
	_shadow_outer.size = OUTER_SIZE
	_shadow_outer.texture = outer_view.texture
	_shadow_outer.modulate = Color(0.0, 0.0, 0.0, rest_shadow_alpha)
	_shadow_outer.visible = false
	add_child(_shadow_outer)
	move_child(_shadow_outer, 0)

	_shadow_inner = ColorRect.new()
	_shadow_inner.name = "InnerShadow"
	_shadow_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow_inner.size = INNER_SIZE
	_shadow_inner.color = Color(0.0, 0.0, 0.0, rest_shadow_alpha)
	_shadow_inner.visible = false
	add_child(_shadow_inner)
	move_child(_shadow_inner, 0)


func _process(delta: float) -> void:
	var pose_dirty: bool = false

	if _morph_active:
		_morph_t = minf(1.0, _morph_t + delta / maxf(open_close_anim_duration, 0.01))
		if _morph_t >= 1.0:
			_morph_active = false
		pose_dirty = true

	if _dragging:
		var cur_mouse: Vector2 = _get_parent_mouse_pos()
		var inst_vel: Vector2 = (cur_mouse - _prev_mouse_pos) / maxf(delta, 0.001)
		_drag_velocity = _drag_velocity.lerp(inst_vel, clampf(delta * 18.0, 0.0, 1.0))
		_prev_mouse_pos = cur_mouse

		_visual_lift = lerpf(_visual_lift, drag_lift_px, clampf(delta * 26.0, 0.0, 1.0))
		pose_dirty = true
	elif _physics_tween == null or not _physics_tween.is_running():
		if _visual_lift > 0.01:
			_visual_lift = lerpf(_visual_lift, 0.0, clampf(delta * 22.0, 0.0, 1.0))
			if _visual_lift <= 0.05:
				_visual_lift = 0.0
			pose_dirty = true
		elif _is_shadow_suppressed() != _last_shadow_suppressed:
			pose_dirty = true

	if pose_dirty:
		_apply_visual_pose()


func _is_shadow_suppressed() -> bool:
	if is_instance_valid(introscope_node) and introscope_node.is_visible_in_tree():
		if introscope_node is Control:
			var intro_rect: Rect2 = (introscope_node as Control).get_global_rect()
			if intro_rect.size.x > 0.0 and intro_rect.size.y > 0.0 and get_global_rect().intersects(intro_rect):
				return true
	if not no_shadow_rects.is_empty():
		var doc_rect := Rect2(position, size)
		for zone in no_shadow_rects:
			if zone.size.x > 0.0 and zone.size.y > 0.0 and doc_rect.intersects(zone):
				return true
	return false


func _get_visual_center() -> Vector2:
	var target_center: Vector2 = position + size * 0.5
	if not _morph_active:
		return target_center
	var ease_t: float = 1.0 - pow(1.0 - _morph_t, 2.2)
	return _morph_from_center.lerp(target_center, ease_t)


func _apply_visual_pose() -> void:
	var lift_t: float = clampf(_visual_lift / maxf(drag_lift_px, 0.01), 0.0, 1.0)
	var lift_offset := Vector2(0.0, -roundf(_visual_lift))
	var shadow_off: Vector2 = rest_shadow_offset.lerp(drag_shadow_offset, lift_t).round()
	var size_delta: Vector2 = rest_shadow_size_delta.lerp(drag_shadow_size_delta, lift_t)
	var shadow_a: float = lerpf(rest_shadow_alpha, drag_shadow_alpha, lift_t)

	_last_shadow_suppressed = _is_shadow_suppressed()
	var show_shadow: bool = (not _last_shadow_suppressed) and (shadow_a > 0.005)

	var outer_base_sz: Vector2 = outer_view.size if outer_view.size != Vector2.ZERO else OUTER_SIZE
	var inner_base_sz: Vector2 = inner_view.size if inner_view.size != Vector2.ZERO else INNER_SIZE

	var active_is_open: bool = is_open
	var outer_morph_off := Vector2.ZERO
	var inner_morph_off := Vector2.ZERO
	var outer_scale := Vector2.ONE
	var inner_scale := Vector2.ONE
	var outer_rot: float = _closed_angle_deg

	if _morph_active:
		var ease_t: float = 1.0 - pow(1.0 - _morph_t, 2.2)
		var target_center: Vector2 = position + size * 0.5
		var vis_center: Vector2 = _morph_from_center.lerp(target_center, ease_t)
		var showing_outgoing: bool = (_morph_t < 0.5)
		active_is_open = _morph_from_open if showing_outgoing else is_open

		if showing_outgoing:
			var p: float = _morph_t / 0.5
			var ep: float = p * p
			if _morph_from_open:
				# Закрываем: разворот складывается к ~10×68 px
				inner_scale = Vector2(lerpf(1.0, 0.08, ep), lerpf(1.0, 0.42, ep))
			else:
				# Открываем: обложка выпрямляется и складывается к ~10×58 px
				outer_scale = Vector2(lerpf(1.0, 0.34, ep), lerpf(1.0, 1.45, ep))
				outer_rot = lerpf(_closed_angle_deg, 0.0, ep)
		else:
			var p: float = (_morph_t - 0.5) / 0.5
			var ep: float = 1.0 - pow(1.0 - p, 2.0)
			if is_open:
				# Открываем: разворот раскрывается из ~10×68 px до 1:1
				inner_scale = Vector2(lerpf(0.08, 1.0, ep), lerpf(0.42, 1.0, ep))
			else:
				# Закрываем: обложка разворачивается из ~10×58 px и уходит в свой угол
				outer_scale = Vector2(lerpf(0.34, 1.0, ep), lerpf(1.45, 1.0, ep))
				outer_rot = lerpf(0.0, _closed_angle_deg, ep)

		outer_morph_off = vis_center - position - outer_base_sz * 0.5 - _outer_base_pos
		inner_morph_off = vis_center - position - inner_base_sz * 0.5 - _inner_base_pos

	outer_view.visible = not active_is_open
	inner_view.visible = active_is_open

	outer_view.pivot_offset = outer_base_sz * 0.5
	outer_view.scale = outer_scale
	outer_view.rotation_degrees = outer_rot
	outer_view.position = (_outer_base_pos + lift_offset + outer_morph_off).round()

	inner_view.pivot_offset = inner_base_sz * 0.5
	inner_view.scale = inner_scale
	inner_view.position = (_inner_base_pos + lift_offset + inner_morph_off).round()

	var outer_sz := Vector2(
		maxf(1.0, OUTER_SIZE.x + size_delta.x),
		maxf(1.0, OUTER_SIZE.y + size_delta.y)
	).round()
	var inner_sz := Vector2(
		maxf(1.0, INNER_SIZE.x + size_delta.x),
		maxf(1.0, INNER_SIZE.y + size_delta.y)
	).round()
	var outer_inset: Vector2 = ((OUTER_SIZE - outer_sz) * 0.5).round()
	var inner_inset: Vector2 = ((INNER_SIZE - inner_sz) * 0.5).round()

	if is_instance_valid(_shadow_outer):
		_shadow_outer.visible = show_shadow and (not active_is_open)
		_shadow_outer.size = outer_sz
		_shadow_outer.pivot_offset = outer_sz * 0.5
		_shadow_outer.scale = outer_scale
		_shadow_outer.rotation_degrees = outer_rot
		_shadow_outer.position = (_outer_base_pos + shadow_off + outer_inset + outer_morph_off).round()
		_shadow_outer.modulate = Color(0.0, 0.0, 0.0, shadow_a)
	if is_instance_valid(_shadow_inner):
		_shadow_inner.visible = show_shadow and active_is_open
		_shadow_inner.size = inner_sz
		_shadow_inner.pivot_offset = inner_sz * 0.5
		_shadow_inner.scale = inner_scale
		_shadow_inner.position = (_inner_base_pos + shadow_off + inner_inset + inner_morph_off).round()
		_shadow_inner.color = Color(0.0, 0.0, 0.0, shadow_a)


func set_closed_rotation_deg(angle_deg: float) -> void:
	_closed_angle_deg = angle_deg
	if not _morph_active:
		_apply_closed_rotation()


func get_closed_rotation_deg() -> float:
	return _closed_angle_deg


func _apply_closed_rotation() -> void:
	if is_instance_valid(outer_view):
		var outer_sz: Vector2 = outer_view.size if outer_view.size != Vector2.ZERO else OUTER_SIZE
		outer_view.pivot_offset = outer_sz * 0.5
		outer_view.rotation_degrees = _closed_angle_deg
	if is_instance_valid(_shadow_outer):
		var sh_sz: Vector2 = _shadow_outer.size if _shadow_outer.size != Vector2.ZERO else OUTER_SIZE
		_shadow_outer.pivot_offset = sh_sz * 0.5
		_shadow_outer.rotation_degrees = _closed_angle_deg


func _update_cursor_shape() -> void:
	mouse_default_cursor_shape = Control.CURSOR_ARROW if is_open else Control.CURSOR_POINTING_HAND


func _all_labels() -> Array[Label]:
	return [name_label, dob_label, sex_label, iss_label, exp_label, number_label]


func setup(
	doc_data: Dictionary,
	country_layout: Dictionary,
	portrait_tex: Texture2D = null,
	use_surname_first: bool = false
) -> void:
	data = doc_data
	layout = country_layout
	surname_first = use_surname_first
	if portrait_tex != null:
		data["portrait_tex"] = portrait_tex
	if is_node_ready():
		_apply_data()


func set_surname_first(enabled: bool) -> void:
	surname_first = enabled
	if is_node_ready() and not data.is_empty():
		_update_name_label()


func set_portrait_from_passenger(src_passenger: Node2D, use_paper_filter: bool = true) -> void:
	_portrait_source = src_passenger
	_portrait_use_paper = use_paper_filter
	data.erase("portrait_tex")
	if not is_node_ready():
		return
	photo.texture = null
	if not is_instance_valid(src_passenger):
		if is_instance_valid(_doc_photo):
			_doc_photo.visible = false
		return
	_sync_doc_photo()


func _sync_doc_photo() -> void:
	if not is_instance_valid(_portrait_source):
		return
	if not is_instance_valid(_doc_photo):
		_doc_photo = DOC_PHOTO_SCRIPT.new()
		_doc_photo.preview_zoom = 1
		_doc_photo.native_size = Vector2i(maxi(1, int(photo.size.x)), maxi(1, int(photo.size.y)))
		_doc_photo.use_paper_filter = _portrait_use_paper
		photo.add_child(_doc_photo)
		_doc_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for child in _doc_photo.get_children():
			if child is Control:
				(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_doc_photo.use_paper_filter = _portrait_use_paper

	var target_sz := Vector2i(maxi(1, int(photo.size.x)), maxi(1, int(photo.size.y)))
	if _doc_photo.native_size != target_sz:
		_doc_photo.native_size = target_sz
	_doc_photo.visible = true
	_doc_photo.sync_from_passenger(_portrait_source)


func _apply_data() -> void:
	var outer_path: String = str(layout.get("outer", ""))
	var inner_path: String = str(layout.get("inner", ""))
	if not outer_path.is_empty() and ResourceLoader.exists(outer_path):
		outer_view.texture = load(outer_path)
		if is_instance_valid(_shadow_outer):
			_shadow_outer.texture = outer_view.texture
	else:
		push_error("PassportDoc: не найден outer: %s" % outer_path)

	if not inner_path.is_empty() and ResourceLoader.exists(inner_path):
		bg.texture = load(inner_path)
	else:
		push_error("PassportDoc: не найден inner: %s" % inner_path)

	photo.position = _to_vec2(layout.get("photo_pos", [8, 97]))
	photo.size = _to_vec2(layout.get("photo_size", [40, 48]))
	if data.has("portrait_tex") and data["portrait_tex"] is Texture2D:
		photo.texture = data["portrait_tex"]
		if is_instance_valid(_doc_photo):
			_doc_photo.visible = false
	elif is_instance_valid(_portrait_source):
		_sync_doc_photo()

	stamps.position = _to_vec2(layout.get("stamp_pos", [18, 16]))
	stamps.size = _to_vec2(layout.get("stamp_size", [94, 52]))
	stamps.clip_contents = false
	clear_stamps()
	apply_stamp_from_data()

	_apply_font_overrides()

	var reverse_text: bool = bool(layout.get("reverse_text", false))

	_update_name_label()
	dob_label.text = _maybe_reverse(str(data.get("dob", "")), reverse_text)
	sex_label.text = _format_sex(str(data.get("sex", "M")))
	iss_label.text = _maybe_reverse(str(data.get("issuing_city", "")), reverse_text)
	exp_label.text = _maybe_reverse(str(data.get("exp_date", "")), reverse_text)
	number_label.text = _maybe_reverse(str(data.get("passport_number", "")), reverse_text)

	_place_label(dob_label, _to_vec2(layout.get("dob_pos", [70, 99])), str(layout.get("dob_align", "left")))
	_place_label(sex_label, _to_vec2(layout.get("sex_pos", [70, 108])), str(layout.get("sex_align", "left")))
	_place_label(iss_label, _to_vec2(layout.get("iss_pos", [70, 117])), str(layout.get("iss_align", "left")))
	_place_label(exp_label, _to_vec2(layout.get("exp_pos", [70, 126])), str(layout.get("exp_align", "left")))
	_place_label(number_label, _to_vec2(layout.get("number_pos", [70, 149])), str(layout.get("number_align", "left")))


func _apply_font_overrides() -> void:
	var font_path: String = str(layout.get("font_path", ""))
	var custom_font: Font = load(font_path) as Font if (not font_path.is_empty() and ResourceLoader.exists(font_path)) else null
	var custom_size: int = int(layout.get("font_size", 0))
	var color_hex: String = str(layout.get("font_color", ""))
	var has_custom_color: bool = (not color_hex.is_empty() and Color.html_is_valid(color_hex))

	var labels: Array[Label] = _all_labels()
	var field_color_keys: Array[String] = [
		"name_color", "dob_color", "sex_color", "iss_color", "exp_color", "number_color"
	]

	for i in range(labels.size()):
		var lbl: Label = labels[i]
		var base: Dictionary = _base_label_overrides.get(lbl, {})
		if custom_font != null:
			lbl.add_theme_font_override("font", custom_font)
		elif bool(base.get("has_font", false)) and base.get("font") != null:
			lbl.add_theme_font_override("font", base["font"])
		else:
			lbl.remove_theme_font_override("font")

		if custom_size > 0:
			lbl.add_theme_font_size_override("font_size", custom_size)
		elif bool(base.get("has_size", false)):
			lbl.add_theme_font_size_override("font_size", int(base["size"]))
		else:
			lbl.remove_theme_font_size_override("font_size")

		var field_hex: String = str(layout.get(field_color_keys[i], ""))
		if not field_hex.is_empty() and Color.html_is_valid(field_hex):
			lbl.add_theme_color_override("font_color", Color(field_hex))
		elif has_custom_color:
			lbl.add_theme_color_override("font_color", Color(color_hex))
		elif bool(base.get("has_color", false)):
			lbl.add_theme_color_override("font_color", base["color"])
		else:
			lbl.remove_theme_color_override("font_color")


func _place_label(label: Label, anchor_pos: Vector2, align_mode: String = "left") -> void:
	label.anchor_left = 0.0
	label.anchor_top = 0.0
	label.anchor_right = 0.0
	label.anchor_bottom = 0.0
	label.grow_horizontal = Control.GROW_DIRECTION_END
	label.grow_vertical = Control.GROW_DIRECTION_END
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = false
	label.custom_minimum_size = Vector2.ZERO
	label.text_direction = Control.TEXT_DIRECTION_LTR
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.reset_size()

	var sz: Vector2 = label.get_minimum_size()
	label.size = sz
	match align_mode:
		"right":
			label.position = Vector2(roundf(anchor_pos.x - sz.x), anchor_pos.y)
		"center":
			label.position = Vector2(roundf(anchor_pos.x - sz.x * 0.5), anchor_pos.y)
		_:
			label.position = anchor_pos


func _update_name_label() -> void:
	var parts: Variant = data.get("name_parts", {})
	var text: String = ""
	if parts is Dictionary and not parts.is_empty():
		text = NameLoader.format_name(parts, surname_first)
	else:
		text = str(data.get("full_name", ""))
	name_label.text = _maybe_reverse(text, bool(layout.get("reverse_text", false)))
	_place_label(name_label, _to_vec2(layout.get("name_pos", [8, 86])), str(layout.get("name_align", "left")))


func _maybe_reverse(text: String, should_reverse: bool) -> String:
	return text.reverse() if should_reverse else text


func _format_sex(sex_code: String) -> String:
	return "ЖЕН" if sex_code == "F" else "МУЖ"


func set_open(open_state: bool, anchor_to_mouse: bool = true) -> void:
	if is_open == open_state and outer_view.visible != open_state and inner_view.visible == open_state:
		_update_cursor_shape()
		_apply_visual_pose()
		return

	var state_changed: bool = (is_open != open_state)
	var prev_open: bool = is_open
	var prev_visual_center: Vector2 = _get_visual_center()

	is_open = open_state
	size = INNER_SIZE if is_open else OUTER_SIZE
	_update_cursor_shape()

	if anchor_to_mouse:
		if state_changed:
			_play_random_sfx(SFX_TURN_PAGE)
		var mouse_pos := _get_parent_mouse_pos()
		var lim := _get_position_limits()
		var target := _clamp_to_bounds(mouse_pos - size * 0.5)
		if open_on_x:
			if is_open:
				target.x = clampf(target.x, maxf(lim.position.x, open_threshold_x), lim.end.x)
			else:
				target.x = clampf(target.x, lim.position.x, minf(lim.end.x, open_threshold_x - size.x))
		position = target.round()
		_drag_offset = mouse_pos - position

		if state_changed and open_close_anim_duration > 0.01:
			_morph_from_center = prev_visual_center
			_morph_from_open = prev_open
			_morph_t = 0.0
			_morph_active = true
		else:
			_morph_active = false
			_morph_t = 1.0
	else:
		_morph_active = false
		_morph_t = 1.0

	_apply_visual_pose()


func consume_drop() -> void:
	_drop_consumed = true
	_dragging = false
	_kill_physics_tween()
	_morph_active = false
	_morph_t = 1.0
	_visual_lift = 0.0
	_apply_visual_pose()


func _kill_physics_tween() -> void:
	if _physics_tween != null and _physics_tween.is_running():
		_physics_tween.kill()
	_physics_tween = null


func _begin_drag() -> void:
	_kill_physics_tween()
	_dragging = true
	move_to_front()
	var mouse_pos := _get_parent_mouse_pos()
	_drag_offset = mouse_pos - position
	_prev_mouse_pos = mouse_pos
	_drag_velocity = Vector2.ZERO
	_play_random_sfx(SFX_DRAG_START)
	picked_up.emit(self)


func _end_drag() -> void:
	if not _dragging:
		return
	_dragging = false
	position = position.round()
	_drop_consumed = false
	dropped.emit(self)
	if not _drop_consumed and is_instance_valid(self):
		_apply_drop_physics()


func _resolve_closed_drop_pos(pos: Vector2, bounds: Rect2, max_closed_x: float) -> Vector2:
	var result := Vector2(
		clampf(pos.x, bounds.position.x, max_closed_x),
		clampf(pos.y, maxf(bounds.position.y, left_desk_top_y), bounds.end.y)
	)
	if left_desk_blocked_rects.is_empty():
		return result.round()

	for _pass in range(left_desk_blocked_rects.size() + 1):
		var moved: bool = false
		var doc_rect := Rect2(result, size)
		for zone in left_desk_blocked_rects:
			if zone.size.x <= 0.0 or zone.size.y <= 0.0:
				continue
			if not doc_rect.intersects(zone):
				continue

			var right_x: float = clampf(zone.end.x, bounds.position.x, max_closed_x)
			var left_x: float = clampf(zone.position.x - size.x, bounds.position.x, max_closed_x)
			var right_rect := Rect2(Vector2(right_x, result.y), size)
			var left_rect := Rect2(Vector2(left_x, result.y), size)

			if not right_rect.intersects(zone):
				result.x = right_x
				moved = true
			elif not left_rect.intersects(zone):
				result.x = left_x
				moved = true
			elif right_x > result.x:
				result.x = right_x
				moved = true
			else:
				var above_y: float = zone.position.y - size.y
				if above_y >= maxf(bounds.position.y, left_desk_top_y):
					result.y = above_y
					moved = true
			doc_rect.position = result
		if not moved:
			break

	return result.round()


func _apply_drop_physics() -> void:
	_kill_physics_tween()
	var bounds := _get_position_limits()
	var cur_pos := position.round()

	# Если закрытый паспорт отпустили в воздухе над стойкой (в окне будки) — роняем вниз мимо зоны ПК
	if not is_open and cur_pos.y < left_desk_top_y - 1.0:
		var max_closed_x: float = maxf(bounds.position.x, minf(bounds.end.x, open_threshold_x - size.x))
		var drift_x: float = clampf(_drag_velocity.x * 0.05, -14.0, 14.0)
		var fall_target_pos: Vector2 = _resolve_closed_drop_pos(Vector2(cur_pos.x + drift_x, left_desk_top_y), bounds, max_closed_x)

		var fall_dist: float = maxf(fall_target_pos.y - cur_pos.y, 1.0)
		var horiz_dist: float = absf(fall_target_pos.x - cur_pos.x)
		var fall_dur: float = clampf(maxf(sqrt(fall_dist / 1100.0), horiz_dist / 520.0), 0.12, 0.34)
		var bounce_h: float = clampf(fall_dist * 0.06, 1.0, 3.0)

		_physics_tween = create_tween()
		_physics_tween.set_parallel(true)
		_physics_tween.tween_property(self, "position:y", roundf(fall_target_pos.y), fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_physics_tween.tween_property(self, "position:x", roundf(fall_target_pos.x), fall_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_physics_tween.tween_method(_set_visual_lift, _visual_lift, 0.0, fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_physics_tween.chain().tween_callback(func() -> void:
			_play_random_sfx(SFX_DRAG_STOP)
		)
		_physics_tween.chain().tween_property(self, "position:y", roundf(fall_target_pos.y - bounce_h), 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_physics_tween.chain().tween_property(self, "position:y", roundf(fall_target_pos.y), 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		return

	# Обычная посадка на стол: сразу звук бумаги + лёгкое скольжение по инерции
	_play_random_sfx(SFX_DRAG_STOP)
	var glide: Vector2 = (_drag_velocity * throw_glide_factor).limit_length(max_glide_px)
	var target_pos: Vector2 = cur_pos
	if glide.length() >= 3.0:
		target_pos = _clamp_to_bounds(cur_pos + glide).round()

	# Проверка границ зоны и выталкивание из зоны ПК выполняются всегда, даже без инерции
	if not is_open:
		var max_closed_x := maxf(bounds.position.x, minf(bounds.end.x, open_threshold_x - size.x))
		target_pos = _resolve_closed_drop_pos(target_pos, bounds, max_closed_x)
	elif open_on_x:
		target_pos.x = clampf(target_pos.x, maxf(bounds.position.x, open_threshold_x), bounds.end.x)

	var slide_dist: float = target_pos.distance_to(cur_pos)
	var slide_dur: float = clampf(slide_dist / 420.0, 0.14, 0.26)
	_physics_tween = create_tween()
	_physics_tween.set_parallel(true)
	_physics_tween.tween_method(_set_visual_lift, _visual_lift, 0.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if slide_dist >= 1.0:
		_physics_tween.tween_property(self, "position", target_pos, slide_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_visual_lift(val: float) -> void:
	_visual_lift = val
	_apply_visual_pose()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_begin_drag()
		accept_event()


func _input(event: InputEvent) -> void:
	if not _dragging:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_drag()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var mouse_pos := _get_parent_mouse_pos()
		var threshold: float = open_threshold_x if open_on_x else open_threshold_y
		var coord: float = mouse_pos.x if open_on_x else mouse_pos.y
		var should_open: bool = (coord >= threshold - open_hysteresis_px) if is_open else (coord >= threshold)
		if should_open != is_open:
			set_open(should_open, true)
		else:
			var next_pos := _clamp_to_bounds(mouse_pos - _drag_offset)
			if open_on_x and is_open:
				next_pos.x = maxf(next_pos.x, open_threshold_x - 12.0)
			position = next_pos.round()
		get_viewport().set_input_as_handled()


func _get_parent_mouse_pos() -> Vector2:
	var parent_ctrl := get_parent() as Control
	if parent_ctrl != null:
		return parent_ctrl.get_local_mouse_position()
	return get_global_mouse_position()


func _get_position_limits() -> Rect2:
	if drag_bounds.size.x > 0.0 and drag_bounds.size.y > 0.0:
		var min_x := drag_bounds.position.x
		var min_y := drag_bounds.position.y
		var lim_w := maxf(0.0, drag_bounds.end.x - size.x - min_x)
		var lim_h := maxf(0.0, drag_bounds.end.y - size.y - min_y)
		return Rect2(min_x, min_y, lim_w, lim_h)

	var parent_ctrl := get_parent() as Control
	var area: Vector2 = (
		parent_ctrl.size
		if (parent_ctrl != null and parent_ctrl.size.x > 0.0 and parent_ctrl.size.y > 0.0)
		else get_viewport_rect().size
	)
	var area_max_x := maxf(0.0, area.x - size.x)
	var area_max_y := maxf(0.0, area.y - size.y)
	return Rect2(0.0, 0.0, area_max_x, area_max_y)


func _clamp_to_bounds(pos: Vector2) -> Vector2:
	var lim := _get_position_limits()
	return Vector2(
		clampf(pos.x, lim.position.x, lim.end.x),
		clampf(pos.y, lim.position.y, lim.end.y)
	)


func _play_random_sfx(paths: Array[String]) -> void:
	if not enable_paper_sfx or _sfx_player == null or paths.is_empty():
		return
	var path: String = paths[randi() % paths.size()]
	if not ResourceLoader.exists(path):
		return
	_sfx_player.stream = load(path) as AudioStream
	_sfx_player.pitch_scale = randf_range(0.96, 1.04)
	_sfx_player.play()


func _to_vec2(val: Variant) -> Vector2:
	if val is Array and val.size() >= 2:
		return Vector2(float(val[0]), float(val[1]))
	return Vector2.ZERO


func add_stamp(
	kind: String,
	local_pos: Vector2,
	clamp_inside: bool = true,
	ink_alpha: float = 0.92
) -> TextureRect:
	var tex_path: String = str(STAMP_TEXTURES.get(kind, ""))
	if tex_path.is_empty() or not ResourceLoader.exists(tex_path):
		push_warning("PassportDoc: не найден спрайт штампа '%s' (%s)" % [kind, tex_path])
		return null

	var tex := load(tex_path) as Texture2D
	if tex == null:
		return null

	stamps.visible = true
	stamps.move_to_front()

	var stamp_rect := TextureRect.new()
	stamp_rect.name = "Stamp_" + kind
	stamp_rect.texture = tex
	stamp_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stamp_rect.expand_mode = TextureRect.EXPAND_KEEP_SIZE
	stamp_rect.stretch_mode = TextureRect.STRETCH_KEEP
	stamp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp_rect.modulate = Color(1.0, 1.0, 1.0, ink_alpha)

	var tex_size := tex.get_size()
	var target_pos := local_pos
	if clamp_inside:
		var stamp_max_x := maxf(0.0, stamps.size.x - tex_size.x)
		var stamp_max_y := maxf(0.0, stamps.size.y - tex_size.y)
		target_pos = Vector2(clampf(target_pos.x, 0.0, stamp_max_x), clampf(target_pos.y, 0.0, stamp_max_y))
	stamp_rect.position = target_pos.round()
	stamp_rect.size = tex_size
	stamps.add_child(stamp_rect)

	applied_stamps.append({
		"kind": kind,
		"pos": stamp_rect.position,
	})
	return stamp_rect


func apply_stamp_from_data() -> void:
	if not is_instance_valid(stamps):
		return
	var stamp_info: Variant = data.get("stamp", {})
	if not (stamp_info is Dictionary) or stamp_info.is_empty():
		return
	if not bool(stamp_info.get("present", false)):
		return

	var raw_type: String = str(stamp_info.get("kind", stamp_info.get("type", "entry"))).to_lower()
	var kind: String = "denied" if raw_type in ["denied", "exit", "refused"] else "approved"

	var tex_path: String = str(STAMP_TEXTURES.get(kind, ""))
	var tex_size := Vector2.ZERO
	if not tex_path.is_empty() and ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			tex_size = tex.get_size()

	var area_max_x := maxf(0.0, stamps.size.x - tex_size.x)
	var area_max_y := maxf(0.0, stamps.size.y - tex_size.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", hash(str(data.get("passport_number", "")))))
	var pos := Vector2(
		roundf(rng.randf_range(0.0, area_max_x)),
		roundf(rng.randf_range(0.0, area_max_y))
	)

	add_stamp(kind, pos, true)


func has_stamp(kind: String) -> bool:
	for s in applied_stamps:
		if str(s.get("kind", "")) == kind:
			return true
	return false


func clear_stamps() -> void:
	applied_stamps.clear()
	if stamps == null:
		return
	for child in stamps.get_children():
		stamps.remove_child(child)
		child.queue_free()
