extends Control
class_name SpeechBubble

signal char_revealed(ch: String)
signal typing_finished(bubble: SpeechBubble)
signal bubble_finished(bubble: SpeechBubble)

enum Style {
	INSPECTOR,
	PASSENGER,
	SHOUT,
}

enum ShoutPhase {
	NONE,
	DOTS,
	REVEAL,
	DONE,
	HIDE_BUBBLE,
	HIDE_DOTS,
}

const COLOR_INSPECTOR_BG := Color("#e5dcd3")
const COLOR_INSPECTOR_TEXT := Color("#221b17")
const COLOR_PASSENGER_BG := Color("#d3d8cf")
const COLOR_PASSENGER_TEXT := Color("#1a1d1a")
const COLOR_SHOUT_BG := Color("#e5dcd3")
const COLOR_SHOUT_TEXT := Color("#221b17")
const COLOR_SHOUT_BORDER := Color("#3b302a")

static var _tex_cache: Dictionary = {}

var bubble_style: Style = Style.INSPECTOR
var hold_duration: float = 2.4
var fade_duration: float = 0.22
var chars_per_sec: float = 34.0

var _label: Label = null
var _bg_color: Color = COLOR_INSPECTOR_BG
var _text_color: Color = COLOR_INSPECTOR_TEXT
var _border_color: Color = COLOR_SHOUT_BORDER
var _show_border: bool = false

var _bubble_tex: Texture2D = null
var _slice_margin: int = 3
var _tint_tex: bool = true
var _shadow_offset: Vector2 = Vector2.ZERO
var _shadow_color: Color = Color(0.08, 0.06, 0.06, 0.35)
var _sb_bg: StyleBoxTexture = StyleBoxTexture.new()
var _sb_shadow: StyleBoxTexture = StyleBoxTexture.new()

var _has_tail: bool = false
var _tail_local_x: float = 0.0
var _tail_target_local_y: float = 0.0
var _tail_dots: Array[Vector2] = []
var _dot_size: int = 1
var _dot_step: int = 3
var _dot_interval: float = 0.12
var _reveal_duration: float = 0.22
var _shout_animated: bool = false
var _shout_phase: ShoutPhase = ShoutPhase.NONE
var _visible_dots: int = 0
var _phase_timer: float = 0.0

var _total_chars: int = 0
var _shown_chars: int = 0
var _char_accum: float = 0.0
var _typing: bool = false
var _typing_emitted: bool = false
var _hold_timer: float = 0.0
var _fading: bool = false
var _fade_timer: float = 0.0
var _finished_emitted: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_label()


func _ensure_label() -> void:
	if is_instance_valid(_label):
		return
	_label = Label.new()
	_label.name = "TextLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.clip_text = false
	add_child(_label)


func is_typing() -> bool:
	return _typing


func cancel() -> void:
	if _typing and not _typing_emitted:
		_typing = false
		_typing_emitted = true
		typing_finished.emit(self)
	queue_free()


func setup_bubble(
	text: String,
	style: Style,
	ui_font: Font,
	ui_font_size: int,
	max_width: float,
	type_speed: float = 34.0,
	hold_sec: float = 2.4,
	fade_sec: float = 0.22,
	visual_cfg: Dictionary = {}
) -> void:
	_ensure_label()
	bubble_style = style
	chars_per_sec = type_speed
	hold_duration = maxf(hold_sec, 0.2)
	fade_duration = maxf(fade_sec, 0.05)
	_finished_emitted = false
	_typing_emitted = false
	_fading = false
	_fade_timer = 0.0
	_hold_timer = 0.0
	_has_tail = false
	_tail_dots.clear()
	_shout_animated = false
	_shout_phase = ShoutPhase.NONE
	_visible_dots = 0
	_phase_timer = 0.0
	_label.visible = true
	modulate = Color.WHITE

	match style:
		Style.PASSENGER:
			_bg_color = visual_cfg.get("passenger_bg", COLOR_PASSENGER_BG)
			_text_color = visual_cfg.get("passenger_text", COLOR_PASSENGER_TEXT)
			_show_border = false
		Style.SHOUT:
			_bg_color = visual_cfg.get("shout_bg", COLOR_SHOUT_BG)
			_text_color = visual_cfg.get("shout_text", COLOR_SHOUT_TEXT)
			_border_color = visual_cfg.get("shout_border", COLOR_SHOUT_BORDER)
			_show_border = true
		_:
			_bg_color = visual_cfg.get("inspector_bg", COLOR_INSPECTOR_BG)
			_text_color = visual_cfg.get("inspector_text", COLOR_INSPECTOR_TEXT)
			_show_border = false

	var raw_tex: Texture2D = visual_cfg.get("texture", null) as Texture2D
	var strip_black: bool = bool(visual_cfg.get("strip_black_corners", true))
	var black_lum: float = float(visual_cfg.get("black_corner_luminance", 0.15))
	_tint_tex = bool(visual_cfg.get("tint_texture", true))
	_slice_margin = int(visual_cfg.get("slice_margin", 3))
	_shadow_offset = visual_cfg.get("shadow_offset", Vector2.ZERO)
	_shadow_color = visual_cfg.get("shadow_color", Color(0.08, 0.06, 0.06, 0.35))

	_dot_size = maxi(1, int(visual_cfg.get("shout_dot_size", 1)))
	_dot_step = maxi(_dot_size + 1, int(visual_cfg.get("shout_dot_step", 3)))
	_dot_interval = maxf(0.0, float(visual_cfg.get("shout_dot_interval", 0.12)))
	_reveal_duration = maxf(0.0, float(visual_cfg.get("shout_reveal_duration", 0.22)))

	_bubble_tex = _get_processed_texture(raw_tex, strip_black, black_lum, _tint_tex) if raw_tex != null else null
	_configure_style_boxes()

	var font: Font = ui_font if ui_font != null else ThemeDB.fallback_font
	var pad_x: float = float(visual_cfg.get("pad_x", 6.0))
	var pad_y: float = float(visual_cfg.get("pad_y", 4.0))
	var text_offset_y: float = float(visual_cfg.get("text_offset_y", -1.0))
	var line_spacing: int = int(visual_cfg.get("line_spacing", 1))
	var border_pad: float = 1.0 if (_show_border and _bubble_tex == null) else 0.0
	var inner_max_w: float = maxf(24.0, floorf(max_width - (pad_x + border_pad) * 2.0))

	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", ui_font_size)
	_label.add_theme_color_override("font_color", _text_color)
	_label.add_theme_constant_override("line_spacing", line_spacing)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if style == Style.SHOUT else HORIZONTAL_ALIGNMENT_LEFT
	_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_label.visible_characters = -1
	_label.text = text

	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.custom_minimum_size = Vector2.ZERO
	_label.reset_size()
	var single_sz: Vector2 = _label.get_minimum_size()
	var use_wrap: bool = (single_sz.x > inner_max_w) or text.contains("\n")

	var final_text_w: float
	var final_text_h: float

	if not use_wrap:
		final_text_w = maxf(8.0, ceilf(single_sz.x) + 1.0)
		final_text_h = maxf(float(ui_font_size), ceilf(single_sz.y))
	else:
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var brk_flags: int = (
			TextServer.BREAK_MANDATORY
			| TextServer.BREAK_WORD_BOUND
			| TextServer.BREAK_GRAPHEME_BOUND
		)
		var measured: Vector2 = font.get_multiline_string_size(
			text,
			_label.horizontal_alignment,
			inner_max_w,
			ui_font_size,
			-1,
			brk_flags
		)
		final_text_w = clampf(ceilf(measured.x) + 2.0, 8.0, inner_max_w)
		_label.custom_minimum_size = Vector2(final_text_w, 0.0)
		_label.size = Vector2(final_text_w, 0.0)
		var line_cnt: int = maxi(1, _label.get_line_count())
		var line_h: float = float(_label.get_line_height())
		var calc_h: float = float(line_cnt) * line_h + float(maxi(0, line_cnt - 1) * line_spacing)
		final_text_h = maxf(ceilf(measured.y), ceilf(calc_h))

	_label.position = Vector2(roundf(pad_x + border_pad), roundf(pad_y + border_pad + text_offset_y))
	_label.custom_minimum_size = Vector2(final_text_w, final_text_h)
	_label.size = Vector2(final_text_w, final_text_h)

	size = Vector2(
		final_text_w + (pad_x + border_pad) * 2.0,
		final_text_h + (pad_y + border_pad) * 2.0
	).ceil()

	_total_chars = maxi(text.length(), _label.get_total_character_count())
	if type_speed > 0.01 and _total_chars > 0:
		_shown_chars = 0
		_char_accum = 0.0
		_typing = true
		_label.visible_characters = 0
	else:
		_shown_chars = _total_chars
		_typing = false
		_typing_emitted = true
		_label.visible_characters = -1

	queue_redraw()


func _configure_style_boxes() -> void:
	if _bubble_tex == null:
		return
	var min_side: int = mini(_bubble_tex.get_width(), _bubble_tex.get_height())
	var max_safe: int = maxi(1, (min_side - 1) / 2)
	var m: float = float(mini(_slice_margin, max_safe)) if _slice_margin > 0 else float(clampi(min_side / 3, 1, max_safe))

	_sb_bg.texture = _bubble_tex
	_sb_bg.texture_margin_left = m
	_sb_bg.texture_margin_top = m
	_sb_bg.texture_margin_right = m
	_sb_bg.texture_margin_bottom = m
	_sb_bg.modulate_color = _bg_color if _tint_tex else Color.WHITE

	_sb_shadow.texture = _bubble_tex
	_sb_shadow.texture_margin_left = m
	_sb_shadow.texture_margin_top = m
	_sb_shadow.texture_margin_right = m
	_sb_shadow.texture_margin_bottom = m
	_sb_shadow.modulate_color = _shadow_color


static func _get_processed_texture(
	src: Texture2D,
	strip_black: bool,
	black_lum: float,
	make_tintable: bool
) -> Texture2D:
	if not strip_black and not make_tintable:
		return src

	var key: String = "%d_%d_%.2f_%d" % [src.get_instance_id(), int(strip_black), black_lum, int(make_tintable)]
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D

	var img: Image = src.get_image()
	if img == null or img.is_empty():
		return src
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)

	for y: int in range(img.get_height()):
		for x: int in range(img.get_width()):
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.05:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			if strip_black and c.get_luminance() < black_lum:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			if make_tintable:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, c.a))

	var out_tex: Texture2D = ImageTexture.create_from_image(img)
	_tex_cache[key] = out_tex
	return out_tex


func set_dotted_tail(anchor_parent_pos: Vector2, animate: bool = true, custom_offsets: Array[Vector2] = []) -> void:
	_has_tail = true
	_tail_local_x = clampf(anchor_parent_pos.x - position.x, 4.0, maxf(4.0, size.x - 5.0))
	_tail_target_local_y = maxf(size.y, anchor_parent_pos.y - position.y)
	_tail_dots.clear()

	if not custom_offsets.is_empty():
		var half_dot: Vector2 = Vector2(floorf(float(_dot_size) * 0.5), floorf(float(_dot_size) * 0.5))
		for off: Vector2 in custom_offsets:
			var local_pt: Vector2 = (anchor_parent_pos + off - position - half_dot).round()
			_tail_dots.append(local_pt)
		_tail_local_x = clampf(_tail_dots[_tail_dots.size() - 1].x, 4.0, maxf(4.0, size.x - 5.0))
	else:
		var dot_x: float = roundf(_tail_local_x - float(_dot_size) * 0.5)
		var min_y: float = roundf(size.y + 1.0)
		var y: float = roundf(_tail_target_local_y - float(_dot_size))
		while y >= min_y:
			_tail_dots.append(Vector2(dot_x, y))
			y -= float(_dot_step)

	_shout_animated = animate and (_dot_interval > 0.005 or _reveal_duration > 0.005)
	if _shout_animated:
		_phase_timer = 0.0
		if not _tail_dots.is_empty() and _dot_interval > 0.005:
			_shout_phase = ShoutPhase.DOTS
			_visible_dots = 1
			_label.visible = false
		elif _reveal_duration > 0.005:
			_shout_phase = ShoutPhase.REVEAL
			_visible_dots = _tail_dots.size()
			_label.visible = false
		else:
			_shout_phase = ShoutPhase.DONE
			_visible_dots = _tail_dots.size()
			_label.visible = true
	else:
		_shout_phase = ShoutPhase.DONE
		_visible_dots = _tail_dots.size()
		_label.visible = true

	queue_redraw()


func _finish_and_free() -> void:
	if _finished_emitted:
		return
	_finished_emitted = true
	bubble_finished.emit(self)
	queue_free()


func _start_shout_outro() -> void:
	_label.visible = false
	_phase_timer = 0.0
	if _reveal_duration > 0.005:
		_shout_phase = ShoutPhase.HIDE_BUBBLE
		_visible_dots = _tail_dots.size()
	elif not _tail_dots.is_empty() and _dot_interval > 0.005:
		_shout_phase = ShoutPhase.HIDE_DOTS
		_visible_dots = _tail_dots.size()
	else:
		_finish_and_free()
		return
	queue_redraw()


func force_fade_out() -> void:
	if _fading or _shout_phase == ShoutPhase.HIDE_BUBBLE or _shout_phase == ShoutPhase.HIDE_DOTS:
		return
	if _typing and not _typing_emitted:
		_typing = false
		_typing_emitted = true
		typing_finished.emit(self)
	if _shout_animated:
		_start_shout_outro()
		return
	_fading = true
	_fade_timer = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _shout_phase == ShoutPhase.DOTS:
		_phase_timer += delta
		if _phase_timer >= _dot_interval:
			_phase_timer -= _dot_interval
			if _visible_dots < _tail_dots.size():
				_visible_dots += 1
			else:
				if _reveal_duration > 0.005:
					_shout_phase = ShoutPhase.REVEAL
					_phase_timer = 0.0
				else:
					_shout_phase = ShoutPhase.DONE
					_label.visible = true
			queue_redraw()
		return

	if _shout_phase == ShoutPhase.REVEAL:
		_phase_timer += delta
		if _phase_timer >= _reveal_duration:
			_shout_phase = ShoutPhase.DONE
			_label.visible = true
		queue_redraw()
		return

	if _shout_phase == ShoutPhase.HIDE_BUBBLE:
		_phase_timer += delta
		if _phase_timer >= _reveal_duration:
			if not _tail_dots.is_empty() and _dot_interval > 0.005:
				_shout_phase = ShoutPhase.HIDE_DOTS
				_visible_dots = _tail_dots.size()
				_phase_timer = 0.0
			else:
				_finish_and_free()
				return
		queue_redraw()
		return

	if _shout_phase == ShoutPhase.HIDE_DOTS:
		_phase_timer += delta
		if _phase_timer >= _dot_interval:
			_phase_timer -= _dot_interval
			_visible_dots -= 1
			if _visible_dots <= 0:
				_finish_and_free()
				return
			queue_redraw()
		return

	if _typing:
		_char_accum += delta * chars_per_sec
		var next_chars: int = mini(_total_chars, int(floorf(_char_accum)))
		if next_chars > _shown_chars:
			var prev: int = _shown_chars
			_shown_chars = next_chars
			_label.visible_characters = _shown_chars
			var txt_len: int = _label.text.length()
			for i: int in range(mini(_shown_chars, txt_len) - 1, mini(prev, txt_len) - 1, -1):
				var ch: String = _label.text.substr(i, 1)
				if ch not in [" ", ".", ",", "!", "?", ":", ";", "-", "—", "\n"]:
					char_revealed.emit(ch)
					break
			if _shown_chars >= _total_chars:
				_typing = false
				_label.visible_characters = -1
				if not _typing_emitted:
					_typing_emitted = true
					typing_finished.emit(self)
		return

	if not _fading:
		_hold_timer += delta
		if _hold_timer >= hold_duration:
			if _shout_animated:
				_start_shout_outro()
			else:
				_fading = true
				_fade_timer = 0.0
		return

	_fade_timer += delta
	var t: float = clampf(_fade_timer / fade_duration, 0.0, 1.0)
	modulate.a = 1.0 - t
	if t >= 1.0:
		_finish_and_free()


func _draw() -> void:
	if _shout_phase != ShoutPhase.DOTS and _shout_phase != ShoutPhase.HIDE_DOTS:
		var body_rect := Rect2(Vector2.ZERO, size)
		if _shout_phase == ShoutPhase.REVEAL or _shout_phase == ShoutPhase.HIDE_BUBBLE:
			var raw_t: float = clampf(_phase_timer / maxf(_reveal_duration, 0.001), 0.0, 1.0)
			var t: float = (1.0 - raw_t) if _shout_phase == ShoutPhase.HIDE_BUBBLE else raw_t
			var ease_t: float = 1.0 - pow(1.0 - t, 3.0)
			var min_sz: float = maxf(float(_slice_margin * 2), 6.0)
			var cur_w: float = roundf(lerpf(minf(min_sz, size.x), size.x, ease_t))
			var cur_h: float = roundf(lerpf(minf(min_sz, size.y), size.y, ease_t))
			var rx: float = roundf(clampf(_tail_local_x - cur_w * 0.5, 0.0, maxf(0.0, size.x - cur_w)))
			var ry: float = roundf(size.y - cur_h)
			body_rect = Rect2(rx, ry, cur_w, cur_h)

		if _bubble_tex != null:
			if _shadow_offset != Vector2.ZERO and _shadow_color.a > 0.005:
				draw_style_box(_sb_shadow, Rect2(body_rect.position + _shadow_offset.round(), body_rect.size))
			draw_style_box(_sb_bg, body_rect)
		else:
			if _shadow_offset != Vector2.ZERO and _shadow_color.a > 0.005:
				_draw_pixel_rect(Rect2(body_rect.position + _shadow_offset.round(), body_rect.size), _shadow_color)
			if _show_border:
				_draw_pixel_rect(body_rect, _border_color)
				_draw_pixel_rect(Rect2(body_rect.position + Vector2.ONE, body_rect.size - Vector2(2.0, 2.0)), _bg_color)
			else:
				_draw_pixel_rect(body_rect, _bg_color)

	if _has_tail:
		var dot_count: int = _visible_dots if (_shout_phase == ShoutPhase.DOTS or _shout_phase == ShoutPhase.HIDE_DOTS) else _tail_dots.size()
		var dot_sz := Vector2(_dot_size, _dot_size)
		for i: int in range(mini(dot_count, _tail_dots.size())):
			var dp: Vector2 = _tail_dots[i]
			if _shadow_offset != Vector2.ZERO and _shadow_color.a > 0.005:
				draw_rect(Rect2(dp + _shadow_offset.round(), dot_sz), _shadow_color, true)
			draw_rect(Rect2(dp, dot_sz), _bg_color, true)


func _draw_pixel_rect(rect: Rect2, col: Color) -> void:
	var x: float = floorf(rect.position.x)
	var y: float = floorf(rect.position.y)
	var w: float = ceilf(rect.size.x)
	var h: float = ceilf(rect.size.y)
	if w < 6.0 or h < 6.0:
		draw_rect(Rect2(x, y, w, h), col, true)
		return
	draw_rect(Rect2(x + 2.0, y, w - 4.0, h), col, true)
	draw_rect(Rect2(x + 1.0, y + 1.0, w - 2.0, h - 2.0), col, true)
	draw_rect(Rect2(x, y + 2.0, w, h - 4.0), col, true)
