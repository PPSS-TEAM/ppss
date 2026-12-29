extends Control
class_name SpeechSystem

signal sequence_finished

const FALLBACK_EXCHANGES: Dictionary = {
	"expired": [
		["У вас просрочен паспорт.", "Правда? Я не заметил."],
		["Срок действия паспорта истёк.", "Простите, я не успел продлить."],
	],
	"invalid_city": [
		["Неверный город выдачи.", "Не может быть, там же выдавали."],
		["Этот город не принадлежит этой стране.", "Наверное, опечатка в бланке."],
	],
	"wrong_photo": [
		["Фото в паспорте не ваше.", "Это старый снимок, я похудел."],
		["Вы совсем не похожи на фото.", "Я тогда иначе стригся."],
	],
	"wrong_sex": [
		["Пол в паспорте не совпадает.", "Это ошибка паспортиста."],
	],
	"wrong_weight": [
		["Ваш вес не совпадает с документом.", "Недавно поправился, бывает."],
	],
	"wrong_height": [
		["Ваш рост не совпадает с паспортом.", "Вероятно, дело в обуви."],
	],
}

const FALLBACK_GREETINGS: Array[String] = [
	"Ваши документы!",
	"Документы.",
	"Паспорт, пожалуйста.",
]

@export var booth_person: Node2D
@export var booth_window_clip: Control
@export var passport_desk: PassportDesk
@export var inspect_overlay: Node
@export var block_when_visible: Control
@export var extra_block_controls: Array[Control] = []

@export_group("База диалогов и персонажи")
@export var dialogue_bank: DialogueBank
@export var debug_force_character: UniquePassengerData # Для теста: принудительно вешает .tres на каждого пассажира

@export_group("Внешний вид баблов")
@export var bubble_texture: Texture2D
@export var shout_bubble_texture: Texture2D
@export_range(0, 16) var bubble_slice_margin: int = 3
@export var strip_black_corners: bool = true
@export_range(0.02, 0.5, 0.01) var black_corner_luminance: float = 0.15
@export var tint_bubble_texture: bool = true
@export var bubble_pad_x: float = 6.0
@export var bubble_pad_y: float = 4.0
@export var bubble_text_offset_y: float = -1.0 # Сдвиг текста по Y без изменения высоты облачка
@export var bubble_line_spacing: int = 1
@export var bubble_shadow_offset: Vector2 = Vector2(1.0, 1.0)
@export var bubble_shadow_color: Color = Color(0.08, 0.06, 0.06, 0.38)
@export var color_inspector_bg: Color = Color("#e5dcd3")
@export var color_inspector_text: Color = Color("#221b17")
@export var color_passenger_bg: Color = Color("#d3d8cf")
@export var color_passenger_text: Color = Color("#1a1d1a")
@export var color_shout_bg: Color = Color("#e5dcd3")
@export var color_shout_text: Color = Color("#221b17")
@export var color_shout_border: Color = Color("#3b302a")

@export_group("Шрифт и расположение")
@export var ui_font: Font
@export var ui_font_size: int = 8
@export var shout_font: Font # Отдельный шрифт для облачков на полу (если пусто — берётся ui_font)
@export var shout_font_size: int = 0 # 0 = брать ui_font_size
@export_enum("bottom_up", "top_down") var booth_stack_direction: String = "bottom_up"
@export var booth_pad_x: float = 4.0
@export var booth_pad_top: float = 4.0
@export var booth_pad_bottom: float = 4.0
@export var booth_bubble_gap_y: float = 3.0
@export_range(0.45, 1.0, 0.02) var booth_max_bubble_width_ratio: float = 0.78
@export var max_booth_bubbles: int = 3
@export var relayout_slide_sec: float = 0.10
@export var fallback_booth_rect: Rect2 = Rect2(0.0, 120.0, 214.0, 106.0)

@export_group("Тайминги речи")
@export var auto_greet_on_docs_ready: bool = true
@export var auto_interrogate_on_discrepancy: bool = true
@export var interrogation_delay_sec: float = 1.0
@export var auto_react_on_verdict: bool = true
@export var dialog_chars_per_sec: float = 34.0
@export var dialog_hold_sec: float = 2.6
@export var reply_pause_sec: float = 0.35
@export var shout_hold_sec: float = 1.15
@export var shout_tail_len_px: float = 10.0

@export_group("Голоса (2 мужских + 2 женских)")
@export var male_voices: Array[AudioStream] = []
@export var female_voices: Array[AudioStream] = []
@export var inspector_voice: AudioStream
@export var next_shout_sound: AudioStream
@export var colleague_shout_sounds: Array[AudioStream] = []
@export var play_voice_once_per_bubble: bool = true # true = звук произносится 1 раз на реплику и стоп
@export var chars_per_blip: int = 3
@export var allow_blip_restart: bool = false
@export var voice_volume_db: float = -4.0

@export_group("Мегафоны будок (NOVAPRIBAVŠI!)")
@export var default_shout_text: String = "NOVAPRIBAVŠI!"
@export var player_booth_index: int = 1
@export var booth_shout_markers: Array[Node2D] = []
@export var fallback_shout_anchors: Array[Vector2] = [
	Vector2(618.0, 36.0),
	Vector2(618.0, 68.0),
	Vector2(618.0, 100.0),
]
@export var shout_bubble_offset: Vector2 = Vector2(-16.0, 0.0) # Сдвиг самого облачка относительно мегафона
@export var shout_tail_offset: Vector2 = Vector2.ZERO          # Точная подгонка старта нижней точки
@export_range(1, 4) var shout_dot_size: int = 1                # 1 = пиксельная точка, 2 = крупнее
@export_range(2, 8) var shout_dot_step: int = 3                # Шаг между точками по вертикали
@export var shout_dot_interval: float = 0.07                   # Скорость появления точек снизу вверх
@export var shout_reveal_duration: float = 0.12                # Длительность раскрытия облачка
@export var shout_dot_offsets: Array[Vector2] = [
	Vector2(0.0, 0.0),   # 1-я точка (ближайшая к рупору)
	Vector2(-3.0, 0.0),  # 2-я точка (левее)
	Vector2(-3.0, -3.0), # 3-я точка (выше, прямо под облачком)
]
@export_enum("center_on_dots", "align_right", "center_on_anchor") var shout_align_mode: String = "center_on_dots"
@export var shout_clamp_to_screen: bool = true # Сними галочку, если не хочешь, чтобы край экрана тормозил сдвиг

var _booth_bubbles: Array[SpeechBubble] = []
var _shout_bubbles: Dictionary = {}
var _inspector_player: AudioStreamPlayer = null
var _passenger_player: AudioStreamPlayer = null
var _shout_players: Array[AudioStreamPlayer] = []

var _inspector_char_count: int = 0
var _passenger_char_count: int = 0
var _active_passenger_voice: AudioStream = null
var _active_passenger_pitch: float = 1.0
var _dialog_token: int = 0

var _active_character: UniquePassengerData = null
var _active_behavior: Object = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bus_name: StringName = &"Sounds" if AudioServer.get_bus_index("Sounds") != -1 else &"Master"
	_inspector_player = _make_player(bus_name)
	_passenger_player = _make_player(bus_name)
	for _i: int in range(3):
		_shout_players.append(_make_player(bus_name))

	if is_instance_valid(booth_person):
		if booth_person.has_signal("documents_ready") and not booth_person.documents_ready.is_connected(_on_documents_ready):
			booth_person.documents_ready.connect(_on_documents_ready)
		if booth_person.has_signal("passenger_exited") and not booth_person.passenger_exited.is_connected(_on_passenger_exited):
			booth_person.passenger_exited.connect(_on_passenger_exited)

	if is_instance_valid(inspect_overlay) and inspect_overlay.has_signal("discrepancy_found"):
		if not inspect_overlay.discrepancy_found.is_connected(_on_discrepancy_found):
			inspect_overlay.discrepancy_found.connect(_on_discrepancy_found)

	if is_instance_valid(passport_desk) and passport_desk.has_signal("passport_resolved"):
		if not passport_desk.passport_resolved.is_connected(_on_passport_resolved):
			passport_desk.passport_resolved.connect(_on_passport_resolved)


func _make_player(bus_name: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.volume_db = voice_volume_db
	add_child(p)
	return p


func _disable_stream_loop(stream: AudioStream) -> void:
	if stream == null:
		return
	if stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = false
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false


func _is_blocked() -> bool:
	if is_instance_valid(block_when_visible) and block_when_visible.is_visible_in_tree():
		return true
	for ctrl: Control in extra_block_controls:
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			return true
	return false


func _build_visual_cfg(style: SpeechBubble.Style) -> Dictionary:
	var is_custom_shout: bool = (style == SpeechBubble.Style.SHOUT and shout_bubble_texture != null)
	var tex: Texture2D = shout_bubble_texture if is_custom_shout else bubble_texture
	return {
		"texture": tex,
		"slice_margin": bubble_slice_margin,
		"strip_black_corners": false if is_custom_shout else strip_black_corners,
		"black_corner_luminance": black_corner_luminance,
		"tint_texture": false if is_custom_shout else tint_bubble_texture,
		"pad_x": bubble_pad_x,
		"pad_y": bubble_pad_y,
		"text_offset_y": bubble_text_offset_y,
		"line_spacing": bubble_line_spacing,
		"shadow_offset": bubble_shadow_offset,
		"shadow_color": bubble_shadow_color,
		"inspector_bg": color_inspector_bg,
		"inspector_text": color_inspector_text,
		"passenger_bg": color_passenger_bg,
		"passenger_text": color_passenger_text,
		"shout_bg": color_shout_bg,
		"shout_text": color_shout_text,
		"shout_border": color_shout_border,
		"shout_dot_size": shout_dot_size,
		"shout_dot_step": shout_dot_step,
		"shout_dot_interval": shout_dot_interval,
		"shout_reveal_duration": shout_reveal_duration,
	}


# --- УНИКАЛЬНЫЕ ПЕРСОНАЖИ И КАСТОМНЫЕ СКРИПТЫ ---

func set_active_character(char_data: UniquePassengerData) -> void:
	_active_character = char_data
	_active_behavior = null
	if _active_character != null and _active_character.custom_script != null:
		var inst: Variant = _active_character.custom_script.new()
		if inst is Object:
			_active_behavior = inst as Object
	_update_passenger_voice()


func _detect_character_from_booth() -> UniquePassengerData:
	if debug_force_character != null:
		return debug_force_character
	if is_instance_valid(booth_person):
		if booth_person.has_meta("unique_character"):
			var m: Variant = booth_person.get_meta("unique_character")
			if m is UniquePassengerData:
				return m as UniquePassengerData
		var floor_npc_var: Variant = booth_person.get("current_floor_npc")
		if floor_npc_var is Object and is_instance_valid(floor_npc_var):
			var npc_obj := floor_npc_var as Object
			if npc_obj.has_meta("unique_character"):
				var nm: Variant = npc_obj.get_meta("unique_character")
				if nm is UniquePassengerData:
					return nm as UniquePassengerData
	return null


func _build_behavior_ctx() -> Dictionary:
	return {
		"speech": self,
		"booth_person": booth_person,
		"passport_desk": passport_desk,
		"inspect_overlay": inspect_overlay,
		"character": _active_character,
	}


func _call_behavior_hook(method_name: String, args: Array = []) -> bool:
	if _active_behavior == null or not _active_behavior.has_method(method_name):
		return false
	var call_args: Array = args.duplicate()
	call_args.append(_build_behavior_ctx())
	var res: Variant = _active_behavior.callv(method_name, call_args)
	return res is bool and res == true


func _update_passenger_voice() -> void:
	_active_passenger_voice = null
	_active_passenger_pitch = 1.0

	if _active_character != null and _active_character.custom_voice != null:
		_active_passenger_voice = _active_character.custom_voice
		_active_passenger_pitch = _active_character.voice_pitch
		return

	if not is_instance_valid(booth_person):
		return

	var app_var: Variant = booth_person.get("current_appearance")
	var app: Dictionary = app_var if app_var is Dictionary else {}
	var gender: String = str(app.get("gender", "m")).to_lower()
	var seed_val: int = int(app.get("seed", 0))

	var raw_pool: Array[AudioStream] = female_voices if gender == "f" else male_voices
	var valid_pool: Array[AudioStream] = []
	for s: AudioStream in raw_pool:
		if s != null:
			valid_pool.append(s)

	if valid_pool.is_empty():
		return

	var pick_idx: int = absi(seed_val % valid_pool.size())
	_active_passenger_voice = valid_pool[pick_idx]
	@warning_ignore("integer_division")
	var pitch_step: int = absi((seed_val / 7) % 11)
	_active_passenger_pitch = lerpf(0.95, 1.06, float(pitch_step) / 10.0)


func _get_booth_rect() -> Rect2:
	var win_ctrl: Control = booth_window_clip
	if not is_instance_valid(win_ctrl) and is_instance_valid(booth_person):
		win_ctrl = booth_person.get_parent() as Control
	if is_instance_valid(win_ctrl):
		var gr: Rect2 = win_ctrl.get_global_rect()
		var inv: Transform2D = get_global_transform().affine_inverse()
		var p1: Vector2 = inv * gr.position
		var p2: Vector2 = inv * gr.end
		return Rect2(p1, p2 - p1).abs()
	return fallback_booth_rect


# --- ПУБЛИЧНОЕ API ---

func shout_next(booth_index: int = 0, text: String = "", play_sfx: bool = true) -> void:
	if _is_blocked():
		return

	if _shout_bubbles.has(booth_index):
		var prev := _shout_bubbles[booth_index] as SpeechBubble
		if is_instance_valid(prev):
			prev.cancel()
		_shout_bubbles.erase(booth_index)

	var final_text: String = default_shout_text if text.is_empty() else text
	var used_font: Font = shout_font if shout_font != null else ui_font
	var used_font_size: int = shout_font_size if shout_font_size > 0 else ui_font_size

	var anchor: Vector2 = _get_shout_anchor(booth_index) + shout_tail_offset
	var bubble := SpeechBubble.new()
	add_child(bubble)
	bubble.setup_bubble(
		final_text,
		SpeechBubble.Style.SHOUT,
		used_font,
		used_font_size,
		140.0,
		0.0,
		shout_hold_sec,
		0.20,
		_build_visual_cfg(SpeechBubble.Style.SHOUT)
	)

	var ref_x: float = anchor.x
	if shout_align_mode == "center_on_dots" and not shout_dot_offsets.is_empty():
		var min_dx: float = shout_dot_offsets[0].x
		var max_dx: float = shout_dot_offsets[0].x
		for off: Vector2 in shout_dot_offsets:
			min_dx = minf(min_dx, off.x)
			max_dx = maxf(max_dx, off.x)
		ref_x = anchor.x + (min_dx + max_dx) * 0.5

	var bx: float
	var by: float = roundf(anchor.y - bubble.size.y + shout_bubble_offset.y)

	match shout_align_mode:
		"align_right":
			bx = roundf(anchor.x - bubble.size.x + shout_bubble_offset.x)
		"center_on_anchor":
			bx = roundf(anchor.x - bubble.size.x * 0.5 + shout_bubble_offset.x)
		_:
			bx = roundf(ref_x - bubble.size.x * 0.5 + shout_bubble_offset.x)

	if shout_clamp_to_screen:
		bx = clampf(bx, 0.0, maxf(0.0, size.x - bubble.size.x))
		by = clampf(by, 0.0, maxf(0.0, size.y - bubble.size.y))

	bubble.position = Vector2(bx, by)
	bubble.set_dotted_tail(anchor, true, shout_dot_offsets)

	_shout_bubbles[booth_index] = bubble
	bubble.bubble_finished.connect(func(b: SpeechBubble) -> void:
		if _shout_bubbles.get(booth_index) == b:
			_shout_bubbles.erase(booth_index)
	)

	if play_sfx:
		_play_shout_sound(booth_index)

	if booth_index == player_booth_index and is_instance_valid(booth_person) and booth_person.has_method("_on_speech_next_called"):
		booth_person.call("_on_speech_next_called")


func shout_player_next(text: String = "") -> void:
	shout_next(player_booth_index, text)


func say_inspector(text: String, hold_sec: float = -1.0) -> SpeechBubble:
	_inspector_char_count = 0
	return _spawn_booth_bubble(text, SpeechBubble.Style.INSPECTOR, hold_sec)


func say_passenger(text: String, hold_sec: float = -1.0) -> SpeechBubble:
	_update_passenger_voice()
	_passenger_char_count = 0
	return _spawn_booth_bubble(text, SpeechBubble.Style.PASSENGER, hold_sec)


func play_exchange(inspector_line: String, passenger_line: String) -> void:
	play_sequence([
		{"speaker": "inspector", "text": inspector_line},
		{"speaker": "passenger", "text": passenger_line},
	])


func play_dialogue_lines(lines: Array[DialogueLine]) -> void:
	var steps: Array = []
	for line: DialogueLine in lines:
		if line != null and not line.text.strip_edges().is_empty():
			steps.append(line.to_step())
	if not steps.is_empty():
		play_sequence(steps)


func play_sequence(steps: Array) -> void:
	if _is_blocked() or steps.is_empty():
		return
	_dialog_token += 1
	_run_sequence(steps.duplicate(true), _dialog_token)


func _run_sequence(steps: Array, token: int) -> void:
	for i: int in range(steps.size()):
		if token != _dialog_token or not is_instance_valid(self) or not is_inside_tree() or _is_blocked():
			return
		var raw_step: Variant = steps[i]
		if not (raw_step is Dictionary):
			continue
		var step: Dictionary = raw_step
		var text: String = str(step.get("text", "")).strip_edges()
		if text.is_empty():
			continue

		var speaker: String = str(step.get("speaker", "inspector")).to_lower()
		var hold_val: float = float(step.get("hold", -1.0))
		var pause_val: float = float(step.get("pause", -1.0))
		var has_next: bool = (i < steps.size() - 1)
		if hold_val < 0.0:
			hold_val = dialog_hold_sec + (0.8 if has_next else 0.0)

		var bubble: SpeechBubble = (
			say_passenger(text, hold_val)
			if speaker == "passenger"
			else say_inspector(text, hold_val)
		)
		if is_instance_valid(bubble) and bubble.is_typing():
			await bubble.typing_finished
			if token != _dialog_token or not is_instance_valid(self) or not is_inside_tree() or _is_blocked():
				return

		if has_next:
			var wait_sec: float = reply_pause_sec if pause_val < 0.0 else maxf(pause_val, 0.0)
			if wait_sec > 0.01:
				await get_tree().create_timer(wait_sec).timeout
				if token != _dialog_token or not is_instance_valid(self) or not is_inside_tree() or _is_blocked():
					return

	if token == _dialog_token and is_instance_valid(self):
		sequence_finished.emit()


func clear_booth_bubbles() -> void:
	_dialog_token += 1
	if is_instance_valid(_inspector_player):
		_inspector_player.stop()
	if is_instance_valid(_passenger_player):
		_passenger_player.stop()
	for b: SpeechBubble in _booth_bubbles:
		if is_instance_valid(b):
			b.cancel()
	_booth_bubbles.clear()


func _get_shout_anchor(booth_index: int) -> Vector2:
	if booth_index >= 0 and booth_index < booth_shout_markers.size():
		var marker: Node2D = booth_shout_markers[booth_index]
		if is_instance_valid(marker):
			return get_global_transform().affine_inverse() * marker.global_position
	if booth_index >= 0 and booth_index < fallback_shout_anchors.size():
		return fallback_shout_anchors[booth_index]
	return Vector2(618.0, 36.0)


func _spawn_booth_bubble(text: String, style: SpeechBubble.Style, hold_sec: float) -> SpeechBubble:
	var win_rect: Rect2 = _get_booth_rect()
	var full_w: float = maxf(60.0, win_rect.size.x - booth_pad_x * 2.0)
	var max_w: float = maxf(60.0, floorf(full_w * clampf(booth_max_bubble_width_ratio, 0.45, 1.0)))
	var eff_hold: float = dialog_hold_sec if hold_sec < 0.0 else hold_sec

	while _booth_bubbles.size() >= maxi(1, max_booth_bubbles):
		var oldest: SpeechBubble = _booth_bubbles.pop_front()
		if is_instance_valid(oldest):
			oldest.cancel()

	var bubble := SpeechBubble.new()
	add_child(bubble)
	bubble.setup_bubble(
		text,
		style,
		ui_font,
		ui_font_size,
		max_w,
		dialog_chars_per_sec,
		eff_hold,
		0.22,
		_build_visual_cfg(style)
	)
	bubble.set_meta("_just_spawned", true)
	bubble.bubble_finished.connect(_on_booth_bubble_finished)
	_booth_bubbles.append(bubble)
	_relayout_booth_bubbles()

	if play_voice_once_per_bubble:
		_trigger_bubble_voice_once(style)
	else:
		bubble.char_revealed.connect(_on_bubble_char.bind(style))

	return bubble


func _relayout_booth_bubbles() -> void:
	var win_rect: Rect2 = _get_booth_rect()

	for i: int in range(_booth_bubbles.size() - 1, -1, -1):
		if not is_instance_valid(_booth_bubbles[i]):
			_booth_bubbles.remove_at(i)

	if booth_stack_direction == "bottom_up":
		var cursor_bottom: float = roundf(win_rect.end.y - booth_pad_bottom)
		for i: int in range(_booth_bubbles.size() - 1, -1, -1):
			var bubble: SpeechBubble = _booth_bubbles[i]
			var bx: float = roundf(win_rect.position.x + booth_pad_x)
			if bubble.bubble_style == SpeechBubble.Style.PASSENGER:
				bx = roundf(win_rect.end.x - bubble.size.x - booth_pad_x)
			var by: float = roundf(cursor_bottom - bubble.size.y)
			_move_bubble(bubble, Vector2(bx, by))
			cursor_bottom = by - booth_bubble_gap_y
	else:
		var cursor_y: float = roundf(win_rect.position.y + booth_pad_top)
		for bubble: SpeechBubble in _booth_bubbles:
			var bx: float = roundf(win_rect.position.x + booth_pad_x)
			if bubble.bubble_style == SpeechBubble.Style.PASSENGER:
				bx = roundf(win_rect.end.x - bubble.size.x - booth_pad_x)
			_move_bubble(bubble, Vector2(bx, roundf(cursor_y)))
			cursor_y += bubble.size.y + booth_bubble_gap_y


func _move_bubble(bubble: SpeechBubble, target_pos: Vector2) -> void:
	var is_new: bool = bool(bubble.get_meta("_just_spawned", false))
	bubble.set_meta("_just_spawned", false)

	if bubble.has_meta("_slide_tween"):
		var old_tw: Variant = bubble.get_meta("_slide_tween")
		if old_tw is Tween and (old_tw as Tween).is_running():
			(old_tw as Tween).kill()

	if is_new or relayout_slide_sec <= 0.005 or bubble.position.distance_to(target_pos) < 1.0:
		bubble.position = target_pos
		return

	var tw: Tween = bubble.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(bubble, "position", target_pos, relayout_slide_sec)
	bubble.set_meta("_slide_tween", tw)


func _on_booth_bubble_finished(bubble: SpeechBubble) -> void:
	_booth_bubbles.erase(bubble)
	_relayout_booth_bubbles()


# --- ЗВУКИ ---

func _trigger_bubble_voice_once(style: SpeechBubble.Style) -> void:
	if style == SpeechBubble.Style.PASSENGER:
		_play_voice_once(_passenger_player, _active_passenger_voice, _active_passenger_pitch + randf_range(-0.04, 0.04))
	elif style == SpeechBubble.Style.INSPECTOR:
		_play_voice_once(_inspector_player, inspector_voice, randf_range(0.96, 1.04))


func _play_voice_once(player: AudioStreamPlayer, stream: AudioStream, pitch: float) -> void:
	if player == null or stream == null:
		return
	_disable_stream_loop(stream)
	player.stop()
	player.stream = stream
	player.volume_db = voice_volume_db
	player.pitch_scale = maxf(0.5, pitch)
	player.play()


func _on_bubble_char(_ch: String, style: SpeechBubble.Style) -> void:
	var stride: int = maxi(1, chars_per_blip)
	if style == SpeechBubble.Style.PASSENGER:
		_passenger_char_count += 1
		if (_passenger_char_count - 1) % stride != 0:
			return
		_play_voice(_passenger_player, _active_passenger_voice, _active_passenger_pitch + randf_range(-0.05, 0.05))
	elif style == SpeechBubble.Style.INSPECTOR:
		_inspector_char_count += 1
		if (_inspector_char_count - 1) % stride != 0:
			return
		_play_voice(_inspector_player, inspector_voice, randf_range(0.95, 1.05))


func _play_voice(player: AudioStreamPlayer, stream: AudioStream, pitch: float) -> void:
	if player == null or stream == null:
		return
	if not allow_blip_restart and player.playing:
		return
	_disable_stream_loop(stream)
	player.stream = stream
	player.volume_db = voice_volume_db
	player.pitch_scale = maxf(0.5, pitch)
	player.play()


func _play_shout_sound(booth_index: int) -> void:
	var stream: AudioStream = next_shout_sound
	if booth_index >= 0 and booth_index < colleague_shout_sounds.size() and colleague_shout_sounds[booth_index] != null:
		stream = colleague_shout_sounds[booth_index]
	if stream == null:
		stream = inspector_voice
	if stream == null:
		return

	_disable_stream_loop(stream)
	var p: AudioStreamPlayer = _shout_players[posmod(booth_index, _shout_players.size())]
	var base_pitches: Array[float] = [1.0, 1.07, 0.93]
	p.stop()
	p.stream = stream
	p.volume_db = voice_volume_db
	p.pitch_scale = base_pitches[posmod(booth_index, base_pitches.size())] + randf_range(-0.03, 0.03)
	p.play()


# --- АВТО-РЕАКЦИИ НА СОБЫТИЯ ИГРЫ ---

func _on_documents_ready() -> void:
	var detected: UniquePassengerData = _detect_character_from_booth()
	if detected != null:
		set_active_character(detected)
	else:
		_active_character = null
		_active_behavior = null
		_update_passenger_voice()

	if _is_blocked():
		return

	if _call_behavior_hook("on_enter"):
		return

	if _active_character != null and not _active_character.intro_lines.is_empty():
		play_dialogue_lines(_active_character.intro_lines)
		return

	if not auto_greet_on_docs_ready:
		return

	var greet: String = dialogue_bank.pick_greeting() if dialogue_bank != null else ""
	if greet.is_empty():
		greet = FALLBACK_GREETINGS[randi() % FALLBACK_GREETINGS.size()]
	say_inspector(greet, 2.0)


func _on_discrepancy_found(_fact_a: String, _fact_b: String, reason_code: String, _reason_text: String) -> void:
	if _is_blocked():
		return

	var token: int = _dialog_token
	get_tree().create_timer(maxf(interrogation_delay_sec, 0.0)).timeout.connect(func() -> void:
		if token != _dialog_token or not is_instance_valid(self) or _is_blocked():
			return

		if _call_behavior_hook("on_discrepancy", [reason_code]):
			return

		if _active_character != null:
			var char_lines: Array[DialogueLine] = _active_character.pick_discrepancy_lines(reason_code)
			if not char_lines.is_empty():
				play_dialogue_lines(char_lines)
				return

		if not auto_interrogate_on_discrepancy:
			return

		if dialogue_bank != null:
			var bank_lines: Array[DialogueLine] = dialogue_bank.pick_discrepancy_lines(reason_code)
			if not bank_lines.is_empty():
				play_dialogue_lines(bank_lines)
				return

		var pairs: Variant = FALLBACK_EXCHANGES.get(reason_code, [])
		if pairs is Array and not (pairs as Array).is_empty():
			var pair: Array = (pairs as Array)[randi() % (pairs as Array).size()]
			play_exchange(str(pair[0]), str(pair[1]))
	)


func _on_passport_resolved(result: Dictionary) -> void:
	if _is_blocked():
		return
	var decision: String = str(result.get("decision", ""))

	if _call_behavior_hook("on_verdict", [decision]):
		return

	if _active_character != null:
		var v_lines: Array[DialogueLine] = _active_character.get_verdict_lines(decision)
		if not v_lines.is_empty():
			play_dialogue_lines(v_lines)
			return

	if not auto_react_on_verdict:
		return

	var line: String = dialogue_bank.pick_verdict_line(decision) if dialogue_bank != null else ""
	if line.is_empty():
		match decision:
			"approved": line = "Проходите."
			"denied": line = "Въезд запрещён."
			"detained": line = "Задержать!"
	if not line.is_empty():
		say_inspector(line, 1.5)


func _on_passenger_exited(outcome: String) -> void:
	_call_behavior_hook("on_exit", [outcome])
	_active_character = null
	_active_behavior = null
	clear_booth_bubbles()
