extends TextureButton

@export var passport_desk: PassportDesk
@export var inspect_overlay: InspectOverlay
@export var click_sound: AudioStream = preload("res://sounds/button-up.wav")

@export_group("Плейсхолдеры кнопок вердикта")
@export var buttons_pos: Vector2 = Vector2(44.0, 24.0) # Позиция относительно левого верхнего угла Pc
@export var button_size: Vector2 = Vector2(28.0, 22.0)
@export var button_gap: int = 6
@export var approve_text: String = "✓"
@export var deny_text: String = "✕"

var pc_active: bool = false

var _buttons_row: HBoxContainer
var _approve_btn: Button
var _deny_btn: Button
var _sfx: AudioStreamPlayer
var _active_decision: String = ""


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	pressed.connect(toggle_pc)

	# Убираем shortcut у Booting, чтобы C обрабатывался в одном месте и не срабатывал дважды
	var booting := get_node_or_null("Booting") as BaseButton
	if booting != null:
		booting.focus_mode = Control.FOCUS_NONE
		booting.toggle_mode = false
		booting.shortcut = null
		booting.pressed.connect(toggle_pc)

	_sfx = AudioStreamPlayer.new()
	_sfx.bus = &"Sounds" if AudioServer.get_bus_index("Sounds") != -1 else &"Master"
	add_child(_sfx)

	_build_verdict_buttons()
	_mount_buttons_above_inspect.call_deferred()

	if is_instance_valid(inspect_overlay):
		if not inspect_overlay.inspect_toggled.is_connected(_on_inspect_toggled):
			inspect_overlay.inspect_toggled.connect(_on_inspect_toggled)

	if is_instance_valid(passport_desk):
		passport_desk.passport_issued.connect(_on_passport_issued)
		passport_desk.verdict_pending.connect(_on_verdict_pending)
		passport_desk.passport_resolved.connect(_on_passport_resolved)

	_refresh_buttons()


func _exit_tree() -> void:
	if is_instance_valid(_buttons_row) and _buttons_row.get_parent() != self:
		_buttons_row.queue_free()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	if _is_typing_in_ui():
		return

	var is_c: bool = (
		event.physical_keycode == KEY_C
		or (InputMap.has_action(&"pc") and event.is_action_pressed(&"pc"))
	)
	if is_c:
		get_viewport().set_input_as_handled()
		toggle_pc()


func _is_typing_in_ui() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focused: Control = vp.gui_get_focus_owner()
	if not is_instance_valid(focused) or not focused.is_visible_in_tree():
		return false
	return focused is LineEdit or focused is TextEdit


func toggle_pc() -> void:
	set_pc_active(not pc_active)


func set_pc_active(active: bool) -> void:
	if active:
		if is_instance_valid(inspect_overlay):
			if not inspect_overlay.inspect_active:
				inspect_overlay.set_inspect_active(true, true)
			# Если Inspect заблокирован (например, открыт DayIntroOverlay) — ПК тоже не открываем
			if not inspect_overlay.inspect_active:
				return
		pc_active = true
	else:
		# Закрываем только ПК — InspectOverlay при этом остаётся включённым
		pc_active = false

	_play_click()
	_refresh_buttons()


func _on_inspect_toggled(active: bool) -> void:
	# Отключили режим проверки (Пробелом, Esc или после несоответствия) — ПК тоже отключается
	if not active and pc_active:
		pc_active = false
		_refresh_buttons()


func _build_verdict_buttons() -> void:
	_buttons_row = HBoxContainer.new()
	_buttons_row.name = "VerdictPlaceholders"
	_buttons_row.visible = false
	_buttons_row.add_theme_constant_override("separation", button_gap)

	_approve_btn = _make_btn(approve_text)
	_approve_btn.pressed.connect(func() -> void: _choose_verdict("approved"))
	_buttons_row.add_child(_approve_btn)

	_deny_btn = _make_btn(deny_text)
	_deny_btn.pressed.connect(func() -> void: _choose_verdict("denied"))
	_buttons_row.add_child(_deny_btn)


func _mount_buttons_above_inspect() -> void:
	if not is_instance_valid(_buttons_row):
		return

	if is_instance_valid(inspect_overlay) and inspect_overlay.get_parent() is Control:
		var host := inspect_overlay.get_parent() as Control
		host.add_child(_buttons_row)
		host.move_child(_buttons_row, inspect_overlay.get_index() + 1)
		if host == get_parent():
			_buttons_row.position = (position + buttons_pos).round()
		else:
			_buttons_row.position = (host.get_global_transform().affine_inverse() * (global_position + buttons_pos)).round()
	else:
		add_child(_buttons_row)
		_buttons_row.position = buttons_pos.round()

	_refresh_buttons()


func _make_btn(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = button_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	return btn


func _play_click() -> void:
	if _sfx != null and click_sound != null:
		_sfx.stream = click_sound
		_sfx.play()


func _choose_verdict(decision: String) -> void:
	if not pc_active:
		return
	if not is_instance_valid(passport_desk) or not is_instance_valid(passport_desk.current_doc):
		return
	_play_click()
	passport_desk.resolve_from_pc(decision)

func _on_passport_issued(_doc: PassportDoc, _data: Dictionary) -> void:
	_active_decision = ""
	_refresh_buttons()

func _on_verdict_pending(decision: String) -> void:
	_active_decision = decision
	_close_pc_and_inspect()

func _on_passport_resolved(_result: Dictionary) -> void:
	_active_decision = ""
	_close_pc_and_inspect()

func _close_pc_and_inspect() -> void:
	pc_active = false
	if is_instance_valid(inspect_overlay) and inspect_overlay.inspect_active:
		inspect_overlay.set_inspect_active(false)
	_refresh_buttons()

func _refresh_buttons() -> void:
	if not is_instance_valid(_buttons_row):
		return

	_buttons_row.visible = pc_active
	if not pc_active:
		return

	var has_doc: bool = is_instance_valid(passport_desk) and is_instance_valid(passport_desk.current_doc)
	_approve_btn.disabled = not has_doc
	_deny_btn.disabled = not has_doc

	_apply_btn_style(_approve_btn, _active_decision == "approved", Color(0.20, 0.58, 0.25, 1.0))
	_apply_btn_style(_deny_btn, _active_decision == "denied", Color(0.68, 0.18, 0.18, 1.0))


func _apply_btn_style(btn: Button, selected: bool, active_bg: Color) -> void:
	var normal_bg: Color = active_bg if selected else Color(0.10, 0.10, 0.12, 0.92)
	var hover_bg: Color = active_bg.lightened(0.15) if selected else Color(0.22, 0.22, 0.26, 0.95)
	var border_col: Color = Color.WHITE if selected else Color(0.75, 0.75, 0.75, 1.0)

	btn.add_theme_stylebox_override("normal", _box(normal_bg, border_col))
	btn.add_theme_stylebox_override("hover", _box(hover_bg, Color.WHITE))
	btn.add_theme_stylebox_override("pressed", _box(active_bg, Color.WHITE))
	btn.add_theme_stylebox_override("disabled", _box(Color(0.08, 0.08, 0.08, 0.45), Color(0.35, 0.35, 0.35, 0.5)))


func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	return sb
