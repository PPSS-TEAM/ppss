extends BaseButton

@export var key_icon: Texture2D          # Необязательный спрайт (иконка клавиши или предмета)
@export var custom_font: Font            # Сюда можно перетащить PixelPlay
@export var font_size: int = 12
@export var only_first_day: bool = true  # Показывать подсказку только в День 1

func _ready() -> void:
	shortcut_in_tooltip = false
	if only_first_day and GameState.current_day != 1:
		tooltip_text = ""

func _make_custom_tooltip(for_text: String) -> Object:
	var panel := PanelContainer.new()

	# Тёмный пиксельный фон плашки (можно заменить на свой StyleBoxTexture)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.09, 0.95)
	style.border_color = Color(0.55, 0.52, 0.58, 1.0)
	style.set_border_width_all(1)
	style.set_content_margin_all(4)
	panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	panel.add_child(hbox)

	# Если задан спрайт — добавляем его слева от текста
	if key_icon:
		var icon_rect := TextureRect.new()
		icon_rect.texture = key_icon
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(icon_rect)

	var label := Label.new()
	var key_name: String = _get_clean_shortcut_name()
	if key_name != "":
		label.text = "[%s] %s" % [key_name, for_text]
	else:
		label.text = for_text

	if custom_font:
		label.add_theme_font_override("font", custom_font)
	label.add_theme_font_size_override("font_size", font_size)
	hbox.add_child(label)

	return panel

func _get_clean_shortcut_name() -> String:
	if not shortcut:
		return ""

	for ev in shortcut.events:
		if ev is InputEventAction:
			for action_ev in InputMap.action_get_events((ev as InputEventAction).action):
				if action_ev is InputEventKey:
					return _key_event_to_string(action_ev as InputEventKey)
		elif ev is InputEventKey:
			return _key_event_to_string(ev as InputEventKey)

	return ""

func _key_event_to_string(key_ev: InputEventKey) -> String:
	var code: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
	if code == KEY_NONE:
		return ""
	return OS.get_keycode_string(code).to_upper()
