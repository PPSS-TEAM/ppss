extends TextureButton

signal next_called

@export var blink_interval: float = 0.45 # Интервал мигания кольца в секундах

var _orig_normal: Texture2D
var _orig_hover: Texture2D
var _blink_timer: float = 0.0
var _ring_visible: bool = true

var can_call: bool = false:
	set(value):
		if can_call == value:
			return
		can_call = value
		disabled = not can_call
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_call else Control.CURSOR_ARROW
		set_process(can_call)
		_blink_timer = 0.0
		_set_ring_visible(true)

func _ready() -> void:
	_orig_normal = texture_normal
	_orig_hover = texture_hover
	disabled = true
	set_process(false)
	pressed.connect(_on_pressed)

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
	if can_call and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		next_called.emit()

func _on_pressed() -> void:
	if can_call:
		next_called.emit()
