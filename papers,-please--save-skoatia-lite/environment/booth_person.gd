extends Sprite2D

signal passenger_entered
signal documents_ready
signal footstep_played
signal passenger_exited(outcome: String) # "approved", "denied", "detained"

enum State {
	HIDDEN,
	ENTERING,
	IDLE,
	EXITING_APPROVED,
	EXITING_DENIED,
}

const VIRTUAL_WINDOW_W: float = 214.0
const PORTRAIT_W: float = 150.0
const PORTRAIT_H: float = 120.0
const HALF_PORTRAIT_W: float = PORTRAIT_W * 0.5
const HALF_PORTRAIT_H: float = PORTRAIT_H * 0.5
const OFFSCREEN_MARGIN_PX: float = 4.0
const WALK_STEPS: int = 3

@export var common_palettes: Array[PersonPalette] = []
@export var exclusive_palettes: Array[PersonPalette] = []
@export var mix_face_and_clothes: bool = true
@export_enum("auto", "m", "f") var debug_force_gender: String = "auto"

@export_group("Тайминги входа")
@export var enter_move_duration: float = 1.80       # Длительность подхода и поворота в тени (чем больше — тем медленнее)
@export var enter_pause_before_light: float = 0.15  # Пауза в тени уже в анфас перед включением света
@export var enter_light_fade_duration: float = 0.55 # Плавный выход из тени в цвет
@export var post_enter_pause: float = 0.22          # Пауза перед сигналом documents_ready

@export_group("Тайминги выхода")
@export var exit_shadow_fade_duration: float = 2.00 # Сколько секунд уходит в тень ПОСЛЕ вердикта
@export var exit_pause_after_shadow: float = 1.00   # Пауза в полной тени ПЕРЕД стартом движения
@export var exit_move_duration: float = 1.80        # Длительность самого поворота и ухода (чем больше — тем медленнее)
@export var detained_move_duration: float = 1.20    # Длительность ухода при задержании

@export_group("Движение и глубина (2.5D)")
@export var step_fps: float = 24.0
@export var start_scale: float = 0.72
@export var end_scale: float = 1.0
@export var max_bob_px: float = 1.0            # Лёгкая просадка веса вниз при шаге
@export var anchor_bottom_to_desk: bool = true # Не даёт нижнему краю торса всплывать над столом
@export var start_y_offset: float = 0.0        # Доп. смещение по Y на дальнем плане
@export var mirror_on_denied: bool = true      # Отражать ли знак scale.x при развороте влево (в тени)

@export_group("Параллакс поворота и плотность шеи")
@export var body_min_scale_x: float = 0.88
@export var head_min_scale_x: float = 0.88
@export var eyes_min_scale_x: float = 0.90
@export var mouth_min_scale_x: float = 0.90
@export var body_parallax_px: float = 0.0
@export var head_parallax_px: float = 0.0      # 0.0 — голова и воротник не разъезжаются по X
@export var eyes_parallax_px: float = 3.5
@export var mouth_parallax_px: float = 4.5
@export var idle_neck_overlap_px: float = 0.0  # Постоянный сдвиг головы вниз в покое (0..2 px)
@export var neck_tuck_px: float = 2.0          # Доп. прижатие шеи к воротнику при повороте
@export_range(0, 5) var idle_neck_seam_px: int = 2   # Запас воротника вверх под шеей всегда (px)
@export_range(0, 5) var anim_extra_line_px: int = 2  # Доп. лайн (px) строго во время анимации движения

@export_group("Монотон (ходьба и шторка)")
@export var walk_monotone_color: Color = Color(0.11, 0.09, 0.09, 1.0)
@export var shutter_monotone_color: Color = Color(0.18, 0.09, 0.14, 1.0)

@export_group("Анимация дыхания (Idle)")
@export var enable_breathing: bool = true
@export var breath_amplitude_px: float = 1.0
@export var breath_cycle_duration: float = 2.6

@export_group("Ростомер (линейка на стене)")
@export var enable_height_scaling: bool = true
@export var enable_body_stretch: bool = false  # Старое растяжение (выключено, чтобы не рвало шею)
@export var extend_body_hem: bool = true       # Доращивает нижний край одежды до стойки без растяжения шеи
@export var ruler_200_window_y: float = -3.5
@export var ruler_110_window_y: float = 95.5
@export var min_desk_overlap_px: float = 4.0
@export var min_height_cm: int = 160
@export var max_height_cm: int = 192
@export_range(0.0, 1.0, 0.05) var height_mismatch_chance: float = 0.15
@export var show_ruler_debug_lines: bool = false
@export var debug_log_height: bool = false

@export_group("Звуки (опционально)")
@export var footstep_sound: AudioStreamPlayer
@export var paper_sound: AudioStreamPlayer

@onready var passenger: Node2D = $Passenger

var state: State = State.HIDDEN
var end_pos: Vector2 = Vector2(104.0, 58.0)
var start_pos: Vector2 = Vector2(-58.0, 58.0)
var exit_right_pos: Vector2 = Vector2(272.0, 58.0)

var current_appearance: Dictionary = {}
var current_floor_npc: Node2D = null
var current_unique_character: UniquePassengerData = null
var is_present: bool = false
var is_moving: bool = false
var is_mirrored: bool = false

var real_height_cm: int = 175
var doc_height_cm: int = 175

var _base_end_pos: Vector2 = Vector2(104.0, 58.0)
var _active_end_scale: float = 1.0
var _crown_canvas_y: float = 22.0
var _last_crown_win_y: float = 35.0

var _body_top_local_y: float = 60.0
var _body_bot_local_y: float = PORTRAIT_H
var _body_scale_y: float = 1.0
var _body_anchor_shift_y: float = 0.0

var _body_ext: Sprite2D = null
var _body_ext_row_local_y: float = PORTRAIT_H - 1.0
var _body_ext_top_y: float = PORTRAIT_H - 1.0
var _body_ext_height: float = 0.0
var _initial_layer_pos: Dictionary = {}

var _layers: Dictionary = {}
var _base_layer_pos: Dictionary = {}
var _pivot_x: float = HALF_PORTRAIT_W

var _anim_elapsed: float = 0.0
var _breath_time: float = 0.0
var _active_move_duration: float = 1.80
var _anim_duration: float = 2.50
var _frame_accum: float = 0.0
var _steps_emitted: int = 0
var _waiting_docs_pause: bool = false
var _state_token: int = 0
var _pending_exit_outcome: String = ""
var _front_pose_locked: bool = false

var _walk_monotone_mix: float = 0.0
var _anim_line_active: float = 0.0
var _shutter_cut_active: bool = false
var _shutter_cut_y: float = -10000.0

func _ready() -> void:
	end_pos = position.round()
	_base_end_pos = end_pos
	_active_end_scale = end_scale
	texture = null
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rotation = 0.0
	modulate = Color.WHITE
	visible = false

	_cache_layers()
	_recompute_bounds()
	_sync_passenger_settings()
	_apply_shutter_cut_to_materials()

func _cache_layers() -> void:
	if passenger == null:
		return
	passenger.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pivot_x = -passenger.position.x if not is_zero_approx(passenger.position.x) else HALF_PORTRAIT_W

	var map := {
		"body":  passenger.get_node_or_null("Body") as Sprite2D,
		"head":  passenger.get_node_or_null("Head") as Sprite2D,
		"eyes":  passenger.get_node_or_null("Eyes") as Sprite2D,
		"mouth": passenger.get_node_or_null("NoseMouth") as Sprite2D,
	}

	for k: String in map.keys():
		var spr: Sprite2D = map[k]
		if spr != null:
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_layers[k] = spr
			_base_layer_pos[k] = spr.position
			_initial_layer_pos[k] = spr.position

	_ensure_body_ext_node()

func _recompute_bounds() -> void:
	var clip_parent := get_parent() as Control
	var win_w: float = clip_parent.size.x if (clip_parent != null and clip_parent.size.x > 0.0) else VIRTUAL_WINDOW_W
	var half_w_far: float = HALF_PORTRAIT_W * start_scale
	var far_y: float = _calc_y_for_scale(start_scale, 1.0)

	start_pos = Vector2(-(half_w_far + OFFSCREEN_MARGIN_PX), far_y)
	exit_right_pos = Vector2(win_w + half_w_far + OFFSCREEN_MARGIN_PX, far_y)

func _calc_y_for_scale(cur_scale: float, far_weight: float) -> float:
	var desk_comp: float = HALF_PORTRAIT_H * (_active_end_scale - cur_scale) if anchor_bottom_to_desk else 0.0
	return end_pos.y + desk_comp + start_y_offset * far_weight

func _reset_layer_transforms() -> void:
	_body_scale_y = 1.0
	_body_anchor_shift_y = 0.0
	_body_ext_height = 0.0
	if is_instance_valid(_body_ext):
		_body_ext.visible = false
	for k: String in _layers.keys():
		var spr: Sprite2D = _layers[k]
		if spr != null:
			spr.scale = Vector2.ONE
			if _initial_layer_pos.has(k):
				spr.position = _initial_layer_pos[k]

func _capture_base_layer_poses() -> void:
	for k: String in _layers.keys():
		var spr: Sprite2D = _layers[k]
		if spr != null:
			spr.scale = Vector2.ONE
			_base_layer_pos[k] = spr.position

func _sync_passenger_settings() -> void:
	if passenger == null:
		return
	if not common_palettes.is_empty():
		passenger.common_palettes = common_palettes
	if not exclusive_palettes.is_empty():
		passenger.exclusive_palettes = exclusive_palettes
	passenger.mix_face_and_clothes = mix_face_and_clothes

func _apply_horizontal_flip(mirrored: bool) -> void:
	is_mirrored = mirrored
	if passenger == null:
		return
	passenger.scale.x = -1.0 if is_mirrored else 1.0
	passenger.position.x = _pivot_x if is_mirrored else -_pivot_x

func is_input_locked() -> bool:
	return state != State.IDLE

# --- РОСТОМЕР И ВЫСОТА ПЕРСОНАЖА ---

func _setup_passenger_height(gender: String, data: Dictionary) -> void:
	_crown_canvas_y = _detect_head_crown_y()
	_body_top_local_y = _get_body_neck_anchor_y()

	var body_spr := _layers.get("body") as Sprite2D
	var last_row: int = _detect_body_bottom_row(body_spr)
	_body_ext_row_local_y = float(last_row)
	_body_ext_top_y = float(last_row) # Начинаем с последней строки (1px нахлёст убирает щель при масштабе)
	_body_bot_local_y = float(last_row + 1)

	var lo: int = mini(min_height_cm, max_height_cm)
	var hi: int = maxi(min_height_cm, max_height_cm)

	if data.has("real_height_cm"):
		real_height_cm = clampi(int(data["real_height_cm"]), lo, hi)
	else:
		real_height_cm = _roll_realistic_height_cm(gender, lo, hi)

	if data.has("doc_height_cm"):
		doc_height_cm = clampi(int(data["doc_height_cm"]), lo, hi)
	elif not bool(data.get("force_clean", false)) and randf() < height_mismatch_chance:
		var diff: int = randi_range(8, 16) * (-1 if randf() < 0.5 else 1)
		doc_height_cm = clampi(real_height_cm + diff, lo, hi)
		if abs(doc_height_cm - real_height_cm) < 6:
			doc_height_cm = clampi(real_height_cm - diff, lo, hi)
	else:
		doc_height_cm = real_height_cm

	current_appearance["real_height_cm"] = real_height_cm
	current_appearance["doc_height_cm"] = doc_height_cm
	current_appearance["height_mismatch"] = (real_height_cm != doc_height_cm)
	_apply_height_pose()

func _get_body_neck_anchor_y() -> float:
	if passenger != null:
		var gender: String = str(current_appearance.get("gender", "m"))
		var parts: Dictionary = current_appearance.get("parts", {})
		var body_key: String = str(parts.get("body", "0_0"))
		var donor_map: Variant = passenger.get("_donor_by_key")
		if donor_map is Dictionary and donor_map.has(gender):
			var g_map: Dictionary = donor_map[gender]
			if g_map.has(body_key):
				var red_pos: Variant = g_map[body_key].get("red", null)
				if red_pos is Vector2:
					return clampf((red_pos as Vector2).y, 40.0, PORTRAIT_H - 12.0)
	return 82.0

func _roll_realistic_height_cm(gender: String, lo: int, hi: int) -> int:
	if gender == "f":
		var f_hi: int = clampi(182, lo, hi)
		return clampi(roundi(randfn(168.0, 6.0)), lo, f_hi)
	var m_lo: int = clampi(165, lo, hi)
	return clampi(roundi(randfn(178.0, 6.5)), m_lo, hi)

func _detect_head_crown_y() -> float:
	var head_spr := _layers.get("head") as Sprite2D
	if head_spr == null or head_spr.texture == null:
		return 28.0

	var img: Image = head_spr.texture.get_image()
	if img == null or img.is_empty():
		return 28.0
	if img.is_compressed():
		img.decompress()

	var rx: int = 0
	var ry: int = 0
	var rw: int = img.get_width()
	var rh: int = img.get_height()

	if head_spr.region_enabled:
		rx = clampi(int(head_spr.region_rect.position.x), 0, img.get_width())
		ry = clampi(int(head_spr.region_rect.position.y), 0, img.get_height())
		rw = clampi(int(head_spr.region_rect.size.x), 0, img.get_width() - rx)
		rh = clampi(int(head_spr.region_rect.size.y), 0, img.get_height() - ry)

	if rw <= 0 or rh <= 0:
		return 28.0

	var bg_color: Color = img.get_pixel(rx, ry)
	var center_off: float = float(rh) * 0.5 if head_spr.centered else 0.0

	for y: int in range(rh):
		for x: int in range(rw):
			var px: Color = img.get_pixel(rx + x, ry + y)
			if px.a <= 0.1:
				continue
			if bg_color.a > 0.1 and px.is_equal_approx(bg_color):
				continue
			return clampf(float(y) - center_off + head_spr.position.y, 0.0, PORTRAIT_H - 10.0)

	return 28.0

func _ensure_body_ext_node() -> void:
	var body_spr := _layers.get("body") as Sprite2D
	if passenger == null or body_spr == null or is_instance_valid(_body_ext):
		return
	_body_ext = Sprite2D.new()
	_body_ext.name = "BodyHemExt"
	_body_ext.centered = false
	_body_ext.region_enabled = true
	_body_ext.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_body_ext.visible = false
	passenger.add_child(_body_ext)
	passenger.move_child(_body_ext, body_spr.get_index())

func _detect_body_bottom_row(body_spr: Sprite2D) -> int:
	if body_spr == null or body_spr.texture == null:
		return int(PORTRAIT_H) - 1

	var img: Image = body_spr.texture.get_image()
	if img == null or img.is_empty():
		return int(PORTRAIT_H) - 1
	if img.is_compressed():
		img.decompress()

	var mask_img: Image = null
	if body_spr.material is ShaderMaterial:
		var mask_tex := (body_spr.material as ShaderMaterial).get_shader_parameter("parts_mask") as Texture2D
		if mask_tex != null:
			mask_img = mask_tex.get_image()
			if mask_img != null and mask_img.is_compressed():
				mask_img.decompress()

	var rx: int = 0
	var ry: int = 0
	var rw: int = img.get_width()
	var rh: int = img.get_height()
	if body_spr.region_enabled:
		rx = clampi(int(body_spr.region_rect.position.x), 0, img.get_width())
		ry = clampi(int(body_spr.region_rect.position.y), 0, img.get_height())
		rw = clampi(int(body_spr.region_rect.size.x), 0, img.get_width() - rx)
		rh = clampi(int(body_spr.region_rect.size.y), 0, img.get_height() - ry)
	if rw <= 0 or rh <= 0:
		return int(PORTRAIT_H) - 1

	var bg_color: Color = img.get_pixel(rx, ry)
	var stop_y: int = maxi(0, rh / 2)
	for y: int in range(rh - 1, stop_y - 1, -1):
		for x: int in range(rw):
			var px: Color = img.get_pixel(rx + x, ry + y)
			if px.a <= 0.1 or (bg_color.a > 0.1 and px.is_equal_approx(bg_color)):
				continue
			if mask_img != null and rx + x < mask_img.get_width() and ry + y < mask_img.get_height():
				var mc: Color = mask_img.get_pixel(rx + x, ry + y)
				if not (mc.a > 0.5 and mc.r < 0.15 and mc.g < 0.15 and mc.b < 0.15):
					continue
			return y

	return rh - 1

func _update_body_extension() -> void:
	_ensure_body_ext_node()
	var body_spr := _layers.get("body") as Sprite2D
	if not is_instance_valid(_body_ext) or body_spr == null or body_spr.texture == null:
		return
	if _body_ext_height <= 0.0:
		_body_ext.visible = false
		return

	var src_rect: Rect2 = body_spr.region_rect if body_spr.region_enabled else Rect2(Vector2.ZERO, body_spr.texture.get_size())
	var sample_y: float = src_rect.position.y + _body_ext_row_local_y + 0.25
	_body_ext.texture = body_spr.texture
	_body_ext.material = body_spr.material
	_body_ext.region_enabled = true
	_body_ext.region_rect = Rect2(src_rect.position.x, sample_y, src_rect.size.x, 0.5)
	_body_ext.visible = true
	_body_ext.scale = Vector2(body_spr.scale.x, _body_ext_height * 2.0)

	var base: Vector2 = _base_layer_pos.get("body", Vector2.ZERO)
	var half_w: float = src_rect.size.x * 0.5 * body_spr.scale.x if body_spr.centered else 0.0
	var half_h: float = src_rect.size.y * 0.5 if body_spr.centered else 0.0
	_body_ext.position = Vector2(roundf(body_spr.position.x - half_w), roundf(base.y - half_h + _body_ext_top_y))

func _apply_height_pose() -> void:
	if not enable_height_scaling:
		_active_end_scale = end_scale
		_body_scale_y = 1.0
		_body_anchor_shift_y = 0.0
		_body_ext_height = 0.0
		end_pos = _base_end_pos
		_update_body_extension()
		if show_ruler_debug_lines:
			queue_redraw()
		return

	var clip_parent := get_parent() as Control
	var win_h: float = clip_parent.size.y if (clip_parent != null and clip_parent.size.y > 0.0) else 106.0
	var breath_pad: float = breath_amplitude_px if enable_breathing else 0.0

	var norm: float = float(200 - real_height_cm) / 90.0
	var target_crown_y: float = lerpf(ruler_200_window_y, ruler_110_window_y, norm)
	_last_crown_win_y = target_crown_y

	_active_end_scale = end_scale
	_body_scale_y = 1.0
	_body_anchor_shift_y = 0.0
	_body_ext_height = 0.0

	var target_y: float = target_crown_y - (_crown_canvas_y - HALF_PORTRAIT_H) * _active_end_scale
	end_pos = Vector2(_base_end_pos.x, roundf(target_y))

	var min_bottom_y: float = win_h + min_desk_overlap_px + breath_pad
	var body_base_y: float = (_base_layer_pos.get("body", Vector2.ZERO) as Vector2).y
	var neck_canvas: float = body_base_y + _body_top_local_y
	var bot_canvas: float = body_base_y + _body_bot_local_y
	var needed_bot_canvas: float = (min_bottom_y - end_pos.y) / maxf(_active_end_scale, 0.01) + HALF_PORTRAIT_H

	if enable_body_stretch and needed_bot_canvas > bot_canvas:
		var torso_h: float = maxf(bot_canvas - neck_canvas, 16.0)
		_body_scale_y = clampf((needed_bot_canvas - neck_canvas) / torso_h, 1.0, 1.8)
		_body_anchor_shift_y = -_body_top_local_y * (_body_scale_y - 1.0)
	elif extend_body_hem and needed_bot_canvas > bot_canvas:
		_body_ext_height = ceilf(needed_bot_canvas - bot_canvas) + 3.0

	_update_body_extension()

	if debug_log_height:
		var parts: Dictionary = current_appearance.get("parts", {})
		print("[HEIGHT] h=%d crown=%.1f end_pos=%s body_base_y=%.1f neck=%.1f bot=%.1f need=%.1f sy=%.3f shift=%.2f ext=%.1f body=%s head=%s" % [
			real_height_cm, _crown_canvas_y, str(end_pos), body_base_y, _body_top_local_y, bot_canvas, needed_bot_canvas, _body_scale_y, _body_anchor_shift_y, _body_ext_height,
			str(parts.get("body", "?")), str(parts.get("head", "?"))
		])

	if show_ruler_debug_lines:
		queue_redraw()

func get_height_discrepancy_cm() -> int:
	return abs(real_height_cm - doc_height_cm)

func is_height_valid(tolerance_cm: int = 2) -> bool:
	return get_height_discrepancy_cm() <= tolerance_cm

func _draw() -> void:
	if not show_ruler_debug_lines:
		return
	var inv: Transform2D = get_transform().affine_inverse()
	draw_line(inv * Vector2(0.0, ruler_200_window_y), inv * Vector2(VIRTUAL_WINDOW_W, ruler_200_window_y), Color(1.0, 0.25, 0.25, 0.9), 1.0)
	draw_line(inv * Vector2(0.0, ruler_110_window_y), inv * Vector2(VIRTUAL_WINDOW_W, ruler_110_window_y), Color(0.25, 0.9, 1.0, 0.9), 1.0)
	draw_line(inv * Vector2(0.0, _last_crown_win_y), inv * Vector2(VIRTUAL_WINDOW_W, _last_crown_win_y), Color(0.35, 1.0, 0.45, 0.9), 1.0)

# --- ШТОРКА, ТЕНЬ И ДОП. ЛАЙН В ШЕЙДЕРЕ ---

func set_shutter_cut(active: bool, bottom_global_y: float) -> void:
	_shutter_cut_active = active
	_shutter_cut_y = bottom_global_y
	_apply_shutter_cut_to_materials()

func _set_shader_anim_state(monotone_mix: float, anim_line: float) -> void:
	var new_mix: float = clampf(monotone_mix, 0.0, 1.0)
	var new_line: float = clampf(anim_line, 0.0, 1.0)
	if is_equal_approx(_walk_monotone_mix, new_mix) and is_equal_approx(_anim_line_active, new_line):
		return
	_walk_monotone_mix = new_mix
	_anim_line_active = new_line
	_apply_shutter_cut_to_materials()

func _apply_shutter_cut_to_materials() -> void:
	for k: String in _layers.keys():
		var spr: Sprite2D = _layers[k]
		if spr != null and spr.material is ShaderMaterial:
			var mat := spr.material as ShaderMaterial
			mat.set_shader_parameter("neck_seam_overlap_px", idle_neck_seam_px)
			mat.set_shader_parameter("anim_extra_line_px", anim_extra_line_px)
			mat.set_shader_parameter("anim_line_active", _anim_line_active)
			mat.set_shader_parameter("walk_monotone_mix", _walk_monotone_mix)
			mat.set_shader_parameter("walk_monotone_color", walk_monotone_color)
			mat.set_shader_parameter("use_shutter_cut", _shutter_cut_active)
			mat.set_shader_parameter("shutter_bottom_y", _shutter_cut_y)
			mat.set_shader_parameter("shutter_monotone_color", shutter_monotone_color)

# --- ГЕНЕРАЦИЯ И ПУБЛИЧНЫЕ МЕТОДЫ ---

func spawn_for_floor_npc(npc: Node2D = null) -> Dictionary:
	current_floor_npc = npc if is_instance_valid(npc) else null
	current_unique_character = null

	var forced_gender: String = ""
	var custom_seed: int = -1
	var excl_palette: String = ""
	var height_overrides: Dictionary = {}

	if current_floor_npc != null:
		if current_floor_npc.has_meta("unique_character"):
			var u_var: Variant = current_floor_npc.get_meta("unique_character")
			if u_var is UniquePassengerData:
				current_unique_character = u_var as UniquePassengerData

		forced_gender = str(current_floor_npc.get_meta("forced_gender", current_floor_npc.get_meta("gender", "")))
		custom_seed = int(current_floor_npc.get_meta("custom_seed", current_floor_npc.get_meta("seed", -1)))
		excl_palette = str(current_floor_npc.get_meta("exclusive_palette", ""))
		if current_floor_npc.has_meta("real_height_cm"):
			height_overrides["real_height_cm"] = int(current_floor_npc.get_meta("real_height_cm"))
		if current_floor_npc.has_meta("doc_height_cm"):
			height_overrides["doc_height_cm"] = int(current_floor_npc.get_meta("doc_height_cm"))
		if bool(current_floor_npc.get_meta("force_clean", false)):
			height_overrides["force_clean"] = true

	if current_unique_character != null:
		set_meta("unique_character", current_unique_character)
		if forced_gender.is_empty() and current_unique_character.gender != "random":
			forced_gender = current_unique_character.gender
		if custom_seed < 0 and current_unique_character.fixed_seed >= 0:
			custom_seed = current_unique_character.fixed_seed
		if excl_palette.is_empty() and not current_unique_character.exclusive_palette.is_empty():
			excl_palette = current_unique_character.exclusive_palette
		if not height_overrides.has("real_height_cm") and current_unique_character.real_height_cm > 0:
			height_overrides["real_height_cm"] = current_unique_character.real_height_cm
		if not height_overrides.has("doc_height_cm") and current_unique_character.doc_height_cm > 0:
			height_overrides["doc_height_cm"] = current_unique_character.doc_height_cm
		if current_unique_character.force_clean_passport:
			height_overrides["force_clean"] = true

		if current_unique_character.has_exact_appearance():
			var gender: String = forced_gender.strip_edges().to_lower()
			if gender != "m" and gender != "f":
				gender = debug_force_gender if (debug_force_gender == "m" or debug_force_gender == "f") else ("f" if randi() % 2 == 0 else "m")

			_sync_passenger_settings()
			if passenger.has_method("load_all_discovered_sheets"):
				passenger.load_all_discovered_sheets()

			var app: Dictionary = passenger.generate_random(gender, custom_seed, excl_palette)
			var parts: Dictionary = (app.get("parts", {}) as Dictionary).duplicate()
			if not current_unique_character.head_key.strip_edges().is_empty():
				parts["head"] = UniquePassengerData.normalize_part_key(current_unique_character.head_key)
			if not current_unique_character.body_key.strip_edges().is_empty():
				parts["body"] = UniquePassengerData.normalize_part_key(current_unique_character.body_key)
			if not current_unique_character.eyes_key.strip_edges().is_empty():
				parts["eyes"] = UniquePassengerData.normalize_part_key(current_unique_character.eyes_key)
			if not current_unique_character.mouth_key.strip_edges().is_empty():
				parts["mouth"] = UniquePassengerData.normalize_part_key(current_unique_character.mouth_key)
			app["parts"] = parts

			if current_unique_character.custom_palette != null:
				var saved_common = passenger.common_palettes
				var saved_mix: bool = passenger.mix_face_and_clothes
				var one_pal: Array[PersonPalette] = [current_unique_character.custom_palette]
				passenger.common_palettes = one_pal
				passenger.mix_face_and_clothes = false
				app["colors"] = passenger.roll_colors(null, "")
				passenger.common_palettes = saved_common
				passenger.mix_face_and_clothes = saved_mix

			for hk in height_overrides.keys():
				app[hk] = height_overrides[hk]

			match current_unique_character.mirror_mode:
				"normal":
					app["mirrored"] = false
				"mirrored":
					app["mirrored"] = true
				_:
					app["mirrored"] = randf() < 0.5

			app["unique_character"] = current_unique_character
			build_from_data(app, true)
			return current_appearance
	elif has_meta("unique_character"):
		remove_meta("unique_character")

	var result: Dictionary = spawn_random_person(forced_gender, custom_seed, excl_palette, height_overrides)
	if current_unique_character != null:
		current_appearance["unique_character"] = current_unique_character
	return result

func spawn_random_person(forced_gender: String = "", custom_seed: int = -1, exclusive_palette_name: String = "", height_overrides: Dictionary = {}) -> Dictionary:
	var gender: String = forced_gender.strip_edges().to_lower()
	if gender != "m" and gender != "f":
		if debug_force_gender == "m" or debug_force_gender == "f":
			gender = debug_force_gender
		else:
			gender = "f" if randi() % 2 == 0 else "m"

	_sync_passenger_settings()
	_reset_layer_transforms()
	current_appearance = passenger.generate_random(gender, custom_seed, exclusive_palette_name)
	_capture_base_layer_poses()
	_setup_passenger_height(gender, height_overrides)
	_apply_horizontal_flip(randf() < 0.5)
	current_appearance["mirrored"] = is_mirrored
	_apply_shutter_cut_to_materials()
	play_enter()
	return current_appearance

func spawn_exclusive_person(palette_name: String, forced_gender: String = "", custom_seed: int = -1) -> Dictionary:
	return spawn_random_person(forced_gender, custom_seed, palette_name)

func build_from_data(data: Dictionary, auto_enter: bool = true) -> void:
	_sync_passenger_settings()
	_reset_layer_transforms()
	current_appearance = data.duplicate(true)
	passenger.apply_appearance(current_appearance)
	_capture_base_layer_poses()
	_setup_passenger_height(str(current_appearance.get("gender", "m")), current_appearance)
	var mirrored: bool = bool(current_appearance.get("mirrored", randf() < 0.5))
	_apply_horizontal_flip(mirrored)
	_apply_shutter_cut_to_materials()
	if auto_enter:
		play_enter()

func play_enter() -> void:
	_recompute_bounds()
	_state_token += 1
	_waiting_docs_pause = false
	_front_pose_locked = false
	state = State.ENTERING
	is_present = true
	is_moving = true
	visible = true
	rotation = 0.0
	modulate = Color.WHITE

	_anim_elapsed = 0.0
	_frame_accum = 0.0
	_active_move_duration = maxf(enter_move_duration, 0.05)
	_anim_duration = _active_move_duration + maxf(enter_pause_before_light, 0.0) + maxf(enter_light_fade_duration, 0.0)
	_steps_emitted = 0
	_pending_exit_outcome = ""

	_walk_monotone_mix = 1.0
	_anim_line_active = 1.0
	_apply_shutter_cut_to_materials()
	_apply_enter_move_pose(0.0)

func play_exit(approved: bool, custom_outcome: String = "", custom_move_duration: float = -1.0) -> void:
	var outcome: String = custom_outcome if custom_outcome != "" else ("approved" if approved else "denied")
	if state == State.HIDDEN and not visible:
		passenger_exited.emit(outcome)
		return

	_recompute_bounds()
	_state_token += 1
	_waiting_docs_pause = false
	_front_pose_locked = true
	state = State.EXITING_APPROVED if approved else State.EXITING_DENIED
	is_moving = true
	visible = true

	_anim_elapsed = 0.0
	_frame_accum = 0.0
	_active_move_duration = maxf(custom_move_duration if custom_move_duration > 0.0 else exit_move_duration, 0.05)
	_anim_duration = maxf(exit_shadow_fade_duration, 0.0) + maxf(exit_pause_after_shadow, 0.0) + _active_move_duration
	_steps_emitted = 0
	_pending_exit_outcome = outcome

	# На старте выхода стоим ровно анфас и начинаем плавно уходить в тень (без доп. лайна и поворота)
	_lock_front_pose()
	_walk_monotone_mix = 0.0 if exit_shadow_fade_duration > 0.005 else 1.0
	_anim_line_active = 0.0
	_apply_shutter_cut_to_materials()

func exit_with_result(result: String) -> void:
	match result:
		"approved":
			play_exit(true, "approved", exit_move_duration)
		"denied":
			play_exit(false, "denied", exit_move_duration)
		"detained":
			play_exit(false, "detained", detained_move_duration)
		_:
			play_exit(false, "denied", exit_move_duration)

# --- ПОКАДРОВОЕ ОБНОВЛЕНИЕ ---

func _lock_front_pose() -> void:
	position = end_pos.round()
	scale = Vector2(_active_end_scale, _active_end_scale)
	_apply_turn_parallax(1.0, 1.0, 1.0)

func _process(delta: float) -> void:
	if _waiting_docs_pause:
		return

	if state == State.IDLE:
		if enable_breathing:
			_breath_time += delta
			var phase: float = (_breath_time / maxf(breath_cycle_duration, 0.2)) * TAU
			var lift: float = (1.0 - cos(phase)) * 0.5 * breath_amplitude_px
			position = Vector2(end_pos.x, roundf(end_pos.y - lift))
		return

	if state != State.ENTERING and state != State.EXITING_APPROVED and state != State.EXITING_DENIED:
		return

	_anim_elapsed += delta
	if _anim_elapsed >= _anim_duration:
		_emit_footsteps_up_to(WALK_STEPS)
		_finish_current_animation()
		return

	if state == State.ENTERING:
		_process_entering(delta)
	else:
		_process_exiting(delta, state == State.EXITING_APPROVED)

func _process_entering(delta: float) -> void:
	var t_move_end: float = _active_move_duration
	var t_pause_end: float = t_move_end + maxf(enter_pause_before_light, 0.0)

	if _anim_elapsed < t_move_end:
		# Фаза 1: подход и поворот в полной тени + активный доп. лайн 2px
		_set_shader_anim_state(1.0, 1.0)
		if _step_tick(delta):
			var move_t: float = clampf(_anim_elapsed / t_move_end, 0.0, 1.0)
			_apply_enter_move_pose(move_t)
	elif _anim_elapsed < t_pause_end:
		# Фаза 2: короткая пауза в анфас перед включением света
		if not _front_pose_locked:
			_front_pose_locked = true
			_emit_footsteps_up_to(WALK_STEPS)
			_lock_front_pose()
		_set_shader_anim_state(1.0, 0.0)
	else:
		# Фаза 3: плавный выход из тени в цвет, стоя ровно анфас
		if not _front_pose_locked:
			_front_pose_locked = true
			_emit_footsteps_up_to(WALK_STEPS)
			_lock_front_pose()
		var fade_dur: float = maxf(enter_light_fade_duration, 0.001)
		var fade_t: float = clampf((_anim_elapsed - t_pause_end) / fade_dur, 0.0, 1.0)
		_set_shader_anim_state(1.0 - fade_t, 0.0)

func _process_exiting(delta: float, approved: bool) -> void:
	var t_fade_end: float = maxf(exit_shadow_fade_duration, 0.0)
	var t_pause_end: float = t_fade_end + maxf(exit_pause_after_shadow, 0.0)

	if _anim_elapsed < t_fade_end:
		# Фаза 1: плавный уход в тень, персонаж стоит ровно анфас
		var fade_t: float = clampf(_anim_elapsed / maxf(t_fade_end, 0.001), 0.0, 1.0)
		_set_shader_anim_state(fade_t, 0.0)
	elif _anim_elapsed < t_pause_end:
		# Фаза 2: пауза в полной тени перед запуском анимации ухода
		_set_shader_anim_state(1.0, 0.0)
	else:
		# Фаза 3: поворот и неспешный уход в тени + активный доп. лайн 2px
		_set_shader_anim_state(1.0, 1.0)
		if _front_pose_locked:
			_front_pose_locked = false
			_frame_accum = 0.0
			_apply_exit_move_pose(0.0, approved)
			return
		if _step_tick(delta):
			var move_t: float = clampf((_anim_elapsed - t_pause_end) / _active_move_duration, 0.0, 1.0)
			_apply_exit_move_pose(move_t, approved)

func _step_tick(delta: float) -> bool:
	var step_interval: float = 1.0 / maxf(step_fps, 1.0)
	_frame_accum += delta
	if _frame_accum < step_interval:
		return false
	_frame_accum = fmod(_frame_accum, step_interval)
	return true

# --- РАСЧЁТ 2.5D-ПОЗЫ НА ВХОДЕ И ВЫХОДЕ ---

func _apply_enter_move_pose(move_t: float) -> void:
	var turn: float
	var cur_scale: float
	var cur_x: float
	var far_weight: float
	var bob_y: float = 0.0

	if move_t <= 0.70:
		var wt: float = move_t / 0.70
		var stride: float = _calc_step_stride(wt)
		turn = lerpf(0.0, 0.35, stride)
		cur_scale = lerpf(start_scale, 0.92, stride)
		cur_x = lerpf(start_pos.x, end_pos.x, stride)
		far_weight = 1.0 - stride * 0.75
		bob_y = _calc_step_dip(wt)
		_emit_footsteps_up_to(floori(wt * float(WALK_STEPS)))
	else:
		var tt: float = (move_t - 0.70) / 0.30
		var ease_tt: float = 1.0 - pow(1.0 - tt, 2.2)
		turn = lerpf(0.35, 1.0, ease_tt)
		cur_scale = lerpf(0.92, _active_end_scale, ease_tt)
		cur_x = end_pos.x
		far_weight = (1.0 - ease_tt) * 0.25
		_emit_footsteps_up_to(WALK_STEPS)

	var cur_y: float = _calc_y_for_scale(cur_scale, far_weight) + bob_y
	position = Vector2(roundf(cur_x), roundf(cur_y))
	scale = Vector2(cur_scale, cur_scale)
	_apply_turn_parallax(turn, 1.0, 1.0)

func _apply_exit_move_pose(move_t: float, approved: bool) -> void:
	var visual_dir: float = 1.0 if approved else -1.0
	var target_x: float = exit_right_pos.x if approved else start_pos.x

	var turn: float
	var cur_scale: float
	var cur_x: float
	var far_weight: float
	var bob_y: float = 0.0

	if move_t <= 0.30:
		var tt: float = move_t / 0.30
		turn = lerpf(1.0, 0.25, tt)
		cur_scale = lerpf(_active_end_scale, 0.90, tt)
		cur_x = end_pos.x
		far_weight = tt * 0.25
	else:
		var wt: float = (move_t - 0.30) / 0.70
		var stride: float = _calc_step_stride(wt)
		turn = lerpf(0.25, 0.0, stride)
		cur_scale = lerpf(0.90, start_scale, stride)
		cur_x = lerpf(end_pos.x, target_x, stride)
		far_weight = 0.25 + stride * 0.75
		bob_y = _calc_step_dip(wt)
		_emit_footsteps_up_to(floori(wt * float(WALK_STEPS)))

	var rig_sign: float = 1.0
	if not approved and mirror_on_denied and turn < 0.5:
		rig_sign = -1.0

	var cur_y: float = _calc_y_for_scale(cur_scale, far_weight) + bob_y
	position = Vector2(roundf(cur_x), roundf(cur_y))
	scale = Vector2(cur_scale * rig_sign, cur_scale)
	_apply_turn_parallax(turn, visual_dir, rig_sign)

func _calc_step_stride(walk_t: float) -> float:
	var t: float = clampf(walk_t, 0.0, 1.0)
	var steps: float = float(WALK_STEPS)
	return clampf(t - sin(t * TAU * steps) / (TAU * steps) * 0.22, 0.0, 1.0)

func _calc_step_dip(walk_t: float) -> float:
	var phase: float = fmod(clampf(walk_t, 0.0, 0.9999) * float(WALK_STEPS), 1.0)
	if phase > 0.45:
		var dip_t: float = (phase - 0.45) / 0.55
		return sin(dip_t * PI) * max_bob_px
	return 0.0

func _apply_turn_parallax(turn: float, visual_dir: float, rig_sign: float) -> void:
	var profile: float = clampf(1.0 - turn, 0.0, 1.0)
	var mirror_sign: float = -1.0 if is_mirrored else 1.0
	var local_dir: float = visual_dir * rig_sign * mirror_sign
	var tuck_y: float = roundf(idle_neck_overlap_px + profile * neck_tuck_px)

	_set_layer_pose("body",  lerpf(body_min_scale_x,  1.0, turn), profile * body_parallax_px  * local_dir, 0.0)
	_set_layer_pose("head",  lerpf(head_min_scale_x,  1.0, turn), profile * head_parallax_px  * local_dir, tuck_y)
	_set_layer_pose("eyes",  lerpf(eyes_min_scale_x,  1.0, turn), profile * eyes_parallax_px  * local_dir, tuck_y)
	_set_layer_pose("mouth", lerpf(mouth_min_scale_x, 1.0, turn), profile * mouth_parallax_px * local_dir, tuck_y)

func _set_layer_pose(layer_key: String, scale_x: float, shift_x: float, shift_y: float) -> void:
	if not _layers.has(layer_key):
		return
	var spr: Sprite2D = _layers[layer_key]
	var base: Vector2 = _base_layer_pos.get(layer_key, Vector2.ZERO)

	var sy: float = _body_scale_y if layer_key == "body" else 1.0
	var anchor_y: float = _body_anchor_shift_y if layer_key == "body" else 0.0
	var new_x: float = _pivot_x - (_pivot_x - base.x) * scale_x + shift_x
	spr.scale = Vector2(scale_x, sy)
	spr.position = Vector2(roundf(new_x), roundf(base.y + shift_y + anchor_y))

	if layer_key == "body" and is_instance_valid(_body_ext) and _body_ext.visible:
		var src_rect: Rect2 = spr.region_rect if spr.region_enabled else (Rect2(Vector2.ZERO, spr.texture.get_size()) if spr.texture != null else Rect2(0.0, 0.0, PORTRAIT_W, PORTRAIT_H))
		var half_w: float = src_rect.size.x * 0.5 * scale_x if spr.centered else 0.0
		var half_h: float = src_rect.size.y * 0.5 if spr.centered else 0.0
		_body_ext.scale = Vector2(scale_x, _body_ext_height * 2.0)
		_body_ext.position = Vector2(roundf(new_x - half_w), roundf(base.y + shift_y - half_h + _body_ext_top_y))

func _emit_footsteps_up_to(target_step: int) -> void:
	var clamped: int = mini(target_step, WALK_STEPS)
	while _steps_emitted < clamped:
		_steps_emitted += 1
		footstep_played.emit()
		if footstep_sound != null:
			footstep_sound.play()

func _finish_current_animation() -> void:
	if state == State.ENTERING:
		_lock_front_pose()
		_walk_monotone_mix = 0.0
		_anim_line_active = 0.0
		_apply_shutter_cut_to_materials()
		passenger_entered.emit()

		_waiting_docs_pause = true
		var token: int = _state_token
		get_tree().create_timer(maxf(post_enter_pause, 0.0)).timeout.connect(func() -> void:
			if token != _state_token or not is_instance_valid(self):
				return
			_waiting_docs_pause = false
			_breath_time = 0.0
			state = State.IDLE
			is_moving = false
			if paper_sound != null:
				paper_sound.play()
			documents_ready.emit()
		)
	else:
		var outcome: String = _pending_exit_outcome
		_walk_monotone_mix = 0.0
		_anim_line_active = 0.0
		_apply_shutter_cut_to_materials()
		_lock_front_pose()
		visible = false
		is_present = false
		is_moving = false
		state = State.HIDDEN
		passenger_exited.emit(outcome)
		current_floor_npc = null
		current_unique_character = null
		if has_meta("unique_character"):
			remove_meta("unique_character")

func _on_speech_next_called() -> void:
	pass
