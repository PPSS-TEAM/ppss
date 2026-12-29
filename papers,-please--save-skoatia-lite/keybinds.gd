extends Node

signal keybinds_changed

const CONFIG_PATH: String = "user://keybinds.cfg"
const CONFIG_SECTION: String = "hotkeys"

# Базовые клавиши. KEY_NONE — действие существует, но по умолчанию не назначено.
const DEFAULT_BINDS: Dictionary = {
	&"hotkey_speech": KEY_E,
	&"hotkey_drawer": KEY_F,
	&"hotkey_shutter": KEY_NONE,
}

# Подписи для будущего меню настроек
const ACTION_LABELS: Dictionary = {
	&"hotkey_speech": "Рупор",
	&"hotkey_drawer": "Ящик стола",
	&"hotkey_shutter": "Шторка",
}

# Блокировка игровых хоткеев во время вступления, паузы или переназначения клавиш
var gameplay_hotkeys_enabled: bool = true

func _ready() -> void:
	_register_actions()
	load_keybinds()

func _register_actions() -> void:
	for action: StringName in DEFAULT_BINDS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)

func is_gameplay_action_pressed(event: InputEvent, action: StringName) -> bool:
	if not gameplay_hotkeys_enabled:
		return false
	if not InputMap.has_action(action):
		return false

	# Не срабатывать, если игрок вводит текст в какое-либо поле
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return false

	return event.is_action_pressed(action)

# --- API ДЛЯ БУДУЩЕГО МЕНЮ НАСТРОЕК ---

func rebind_key(action: StringName, physical_keycode: Key) -> void:
	if not DEFAULT_BINDS.has(action):
		return

	# Снимаем эту клавишу с другого действия, чтобы не было конфликтов
	if physical_keycode != KEY_NONE:
		for other_action: StringName in DEFAULT_BINDS.keys():
			if other_action != action and get_action_key(other_action) == physical_keycode:
				_apply_key(other_action, KEY_NONE)

	_apply_key(action, physical_keycode)
	save_keybinds()
	keybinds_changed.emit()

func clear_bind(action: StringName) -> void:
	rebind_key(action, KEY_NONE)

func reset_defaults() -> void:
	for action: StringName in DEFAULT_BINDS.keys():
		_apply_key(action, DEFAULT_BINDS[action] as Key)
	save_keybinds()
	keybinds_changed.emit()

func get_action_key(action: StringName) -> Key:
	if not InputMap.has_action(action):
		return KEY_NONE
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var key_ev := ev as InputEventKey
			return key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
	return KEY_NONE

func get_action_key_text(action: StringName) -> String:
	var key: Key = get_action_key(action)
	if key == KEY_NONE:
		return "—"
	return OS.get_keycode_string(key)

func save_keybinds() -> void:
	var cfg := ConfigFile.new()
	for action: StringName in DEFAULT_BINDS.keys():
		cfg.set_value(CONFIG_SECTION, String(action), int(get_action_key(action)))
	cfg.save(CONFIG_PATH)

func load_keybinds() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(CONFIG_PATH)

	for action: StringName in DEFAULT_BINDS.keys():
		var default_key: Key = DEFAULT_BINDS[action] as Key
		var saved_key: Key = default_key
		if err == OK:
			saved_key = cfg.get_value(CONFIG_SECTION, String(action), int(default_key)) as Key
		_apply_key(action, saved_key)

	keybinds_changed.emit()

func _apply_key(action: StringName, physical_keycode: Key) -> void:
	InputMap.action_erase_events(action)
	if physical_keycode == KEY_NONE:
		return

	var ev := InputEventKey.new()
	ev.physical_keycode = physical_keycode
	InputMap.action_add_event(action, ev)
