extends Control

const NEWSPAPER_SCENE: String = "res://Newspapers/newspaper.tscn"
const TME_URL: String = "https://t.me/ppssdev/694"
const YT_URL: String = "https://www.youtube.com/@bekirou7"

const APPEAL_EMAIL: String = "bekirousultan7@gmail.com"
const APPEAL_EMAIL_SUBJECT: String = "Papers, Please: Save Skoatia - Appeal to bekirou"
const APPEAL_EMAIL_BODY: String = "" # Необязательный стартовый текст письма

const FONT_BODY: Font = preload("res://Fonts/53Veda-U--misaki_gothic.ttf")
const FONT_TITLE: Font = preload("res://Fonts/Bangalor-U--elisat10.ttf")
const FONT_CLOSE: Font = preload("res://Fonts/MiniKylie-U--misaki_gothic.ttf")
const FONT_BUTTON: Font = preload("res://Fonts/04B03-U--misaki_gothic.ttf")

@export var button_click_sound: AudioStream = preload("res://sounds/button-up.wav")
@export var appeal_title: String = "APPEAL to LUCAS from BEKIROU"
@export_multiline var appeal_text: String = "Dear Lucas Pope. If you are reading this message, it means you have already heard about our project (i am afraid(. Before you bust us (I know you want to), please read this brief appeal. We want to assure you that we are not trying to infringe on your game, Papers, Please. Our project is not a sequel, nor does it claim to be anything more than a non-profit fan game made by fans for fans from fans. We do not position Papers, Please: Save Skoatia (hereinafter PPSS) as a commercial product - the game is completely free-to-play and will be distributed strictly for free. Furthermore, any potential merchandise or planned book will not infringe on your copyright, as all characters featured in them are entirely original and do not appear in the original game. Fictional nations from the Papers, Please universe, such as Arstotzka, Kolechia, or Antegria, (and etc.) are not mentioned in these materials, as everything pertains exclusively to our own original setting. Just don't hit me pls.
Thank you for your time and consideration. If you have any questions, email me.

P.S. (not PPSS): u are sexman. like batman, but sex

P.P.S. (not PPPSS): no one fan suffered"

static var _has_opened_once: bool = false
var _is_busy: bool = false
var _ui_sfx: AudioStreamPlayer
var _appeal_popup: Control


func _ready() -> void:
	_ui_sfx = AudioStreamPlayer.new()
	_ui_sfx.bus = &"Sounds" if AudioServer.get_bus_index("Sounds") != -1 else &"Master"
	add_child(_ui_sfx)

	_build_appeal_popup()
	_connect_button_sounds(self)

	$MenuArea/TmeButton.pressed.connect(_on_tme_button_pressed)
	$MenuArea/YtButton.pressed.connect(_on_yt_button_pressed)
	if not $MenuArea/Buttons/AppealButton.pressed.is_connected(_on_appeal_button_pressed):
		$MenuArea/Buttons/AppealButton.pressed.connect(_on_appeal_button_pressed)

	BackgroundMusic.play_theme()

	if _has_opened_once:
		await Transition.fade_out()
	else:
		_has_opened_once = true


func _unhandled_key_input(event: InputEvent) -> void:
	if _appeal_popup == null or not _appeal_popup.visible or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE or key_event.keycode == KEY_ESCAPE:
		_close_appeal_popup()
		get_viewport().set_input_as_handled()


func _connect_button_sounds(root: Node) -> void:
	for child: Node in root.get_children():
		if child is BaseButton:
			(child as BaseButton).pressed.connect(_play_button_sound)
		_connect_button_sounds(child)


func _play_button_sound() -> void:
	if _ui_sfx == null or button_click_sound == null:
		return
	_ui_sfx.stream = button_click_sound
	_ui_sfx.play()


func _build_appeal_popup() -> void:
	_appeal_popup = Control.new()
	_appeal_popup.name = "AppealPopup"
	_appeal_popup.visible = false
	_appeal_popup.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_appeal_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_appeal_popup)

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_appeal_popup.add_child(backdrop)

	# Тема и скроллбар из BugReporter
	var popup_theme := Theme.new()
	popup_theme.default_font = FONT_BODY
	popup_theme.default_font_size = 8

	var sb_grabber := StyleBoxFlat.new()
	sb_grabber.bg_color = Color(0.65, 0.65, 0.65, 1.0)
	var sb_grabber_hi := StyleBoxFlat.new()
	sb_grabber_hi.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	var sb_track := StyleBoxFlat.new()
	sb_track.content_margin_left = 4.0
	sb_track.content_margin_right = 4.0
	sb_track.bg_color = Color(0.12, 0.12, 0.12, 1.0)

	popup_theme.set_stylebox("grabber", "VScrollBar", sb_grabber)
	popup_theme.set_stylebox("grabber_highlight", "VScrollBar", sb_grabber_hi)
	popup_theme.set_stylebox("grabber_pressed", "VScrollBar", sb_grabber_hi)
	popup_theme.set_stylebox("scroll", "VScrollBar", sb_track)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.theme = popup_theme
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -200.0
	panel.offset_top = -135.0
	panel.offset_right = 200.0
	panel.offset_bottom = 135.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var sb_panel := StyleBoxFlat.new()
	sb_panel.bg_color = Color(0.0, 0.0, 0.0, 1.0)
	sb_panel.set_border_width_all(2)
	sb_panel.border_color = Color(1.0, 1.0, 1.0, 1.0)
	panel.add_theme_stylebox_override("panel", sb_panel)
	_appeal_popup.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	margin.add_child(layout)

	# Шапка: заголовок + кнопка X
	var header := HBoxContainer.new()
	layout.add_child(header)

	var title_lbl := Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	title_lbl.add_theme_font_override("font", FONT_TITLE)
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.text = appeal_title
	header.add_child(title_lbl)

	var close_btn := _make_styled_button("X", FONT_CLOSE, 16, 7.0, 1.0, 5.0, 3.0)
	close_btn.custom_minimum_size = Vector2(24.0, 20.0)
	close_btn.pressed.connect(_close_appeal_popup)
	header.add_child(close_btn)

	var sep := HSeparator.new()
	var sb_sep := StyleBoxLine.new()
	sb_sep.color = Color(0.45, 0.45, 0.45, 1.0)
	sep.add_theme_stylebox_override("separator", sb_sep)
	layout.add_child(sep)

	# Прокручиваемый текст (редактировать нельзя)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)

	var body_lbl := Label.new()
	body_lbl.custom_minimum_size = Vector2(10.0, 0.0)
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_lbl.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85, 1.0))
	body_lbl.add_theme_constant_override("line_spacing", 2)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.text = appeal_text
	scroll.add_child(body_lbl)

# Нижняя панель с двумя кнопками
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 8)
	layout.add_child(footer)

	var alright_btn := _make_styled_button("Alright", FONT_BUTTON, 16, 14.0, 6.0, 14.0, 6.0)
	alright_btn.pressed.connect(_close_appeal_popup)
	footer.add_child(alright_btn)

	var connect_btn := _make_styled_button("I wanna email", FONT_BUTTON, 16, 14.0, 6.0, 14.0, 6.0)
	connect_btn.pressed.connect(_on_appeal_connect_pressed)
	footer.add_child(connect_btn)

func _make_styled_button(
	label_text: String,
	font: Font,
	font_size: int,
	pad_l: float,
	pad_t: float,
	pad_r: float,
	pad_b: float
) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS

	btn.add_theme_font_override("font", font)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.BLACK)
	btn.add_theme_color_override("font_hover_color", Color.BLACK)
	btn.add_theme_color_override("font_hover_pressed_color", Color.BLACK)
	btn.add_theme_color_override("font_disabled_color", Color(0.4, 0.4, 0.4, 1.0))

	btn.add_theme_stylebox_override("normal", _make_btn_box(Color.BLACK, Color.WHITE, pad_l, pad_t, pad_r, pad_b))
	btn.add_theme_stylebox_override("hover", _make_btn_box(Color.WHITE, Color.WHITE, pad_l, pad_t, pad_r, pad_b))
	btn.add_theme_stylebox_override("pressed", _make_btn_box(Color(0.75, 0.75, 0.75, 1.0), Color.WHITE, pad_l, pad_t, pad_r, pad_b))
	btn.add_theme_stylebox_override("disabled", _make_btn_box(Color(0.05, 0.05, 0.05, 1.0), Color(0.35, 0.35, 0.35, 1.0), pad_l, pad_t, pad_r, pad_b))
	return btn


func _make_btn_box(bg: Color, border: Color, pad_l: float, pad_t: float, pad_r: float, pad_b: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = pad_l
	sb.content_margin_top = pad_t
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	sb.bg_color = bg
	sb.set_border_width_all(1)
	sb.border_color = border
	return sb


func _open_appeal_popup() -> void:
	if _appeal_popup != null:
		_appeal_popup.visible = true


func _close_appeal_popup() -> void:
	if _appeal_popup != null:
		_appeal_popup.visible = false


func _on_play_button_pressed() -> void:
	if _is_busy:
		return
	_is_busy = true
	SceneTransition.change_scene(NEWSPAPER_SCENE)


func _on_useless_button_pressed() -> void:
	if _is_busy:
		return
	_is_busy = true
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()


func _on_appeal_button_pressed() -> void:
	if _is_busy:
		return
	_open_appeal_popup()


func _on_appeal_connect_pressed() -> void:
	var url: String = "https://mail.google.com/mail/?view=cm&fs=1&to=%s" % APPEAL_EMAIL.uri_encode()
	if not APPEAL_EMAIL_SUBJECT.is_empty():
		url += "&su=%s" % APPEAL_EMAIL_SUBJECT.uri_encode()
	if not APPEAL_EMAIL_BODY.is_empty():
		url += "&body=%s" % APPEAL_EMAIL_BODY.uri_encode()
	OS.shell_open(url)


func _on_tme_button_pressed() -> void:
	OS.shell_open(TME_URL)


func _on_yt_button_pressed() -> void:
	OS.shell_open(YT_URL)
