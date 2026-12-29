extends TextureButton

signal next_called

@export var blink_interval: float = 0.45 # Интервал мигания кольца в секундах

var _orig_normal: Texture2D
var _orig_hover: Texture2D
var _blink_timer: float = 0.0
var _ring_visible: bool = true

var is_locked: bool = false:
	set(value):
		if is_locked == value:
			return
		is_locked = value
		_update_state()

var can_call: bool = false:
	set(value):
		if can_call == value:
			return
		can_call = value
		_update_state()

func _ready() -> void:
	_orig_normal = texture_normal
	_orig_hover = texture_hover
	pressed.connect(_on_pressed)
	_update_state()

func _update_state() -> void:
	if not is_node_ready():
		return

	var active: bool = can_call and not is_locked
	disabled = not active
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if active else Control.CURSOR_ARROW
	set_process(active)
	_blink_timer = 0.0
	_set_ring_visible(true)

func _process(delta: float) -> void:
	_blink_timer += delta
	if _blink_timer >= blink_interval:
		_blink_timer = 0.0
		_set_ring_visible(not _ring_visible)

func _set_ring_visible(show_ring: bool) -> void:
	_ring_visible = show_ring
	var off_tex: Texture2D = texture_disabled if texture_disabled else _orig_normal
	texture_normal = _orig_normal if show_ring else off_tex
	if _orig_hover:
		texture_hover = _orig_hover if show_ring else off_tex

func _unhandled_input(event: InputEvent) -> void:
	if can_call and not is_locked and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		next_called.emit()

func _on_pressed() -> void:
	if can_call and not is_locked:
		next_called.emit()
