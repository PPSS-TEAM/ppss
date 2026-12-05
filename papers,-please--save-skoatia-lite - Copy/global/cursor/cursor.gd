extends Sprite2D

@export var bottom_right_margin := Vector2(12, 16)

func _ready() -> void:
	# Прячем системный курсор внутри окна, но не запираем его
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

func _process(_delta: float) -> void:
	position = get_viewport().get_mouse_position()

	var current_shape := Input.get_current_cursor_shape()
	match current_shape:
		Input.CURSOR_ARROW:
			frame = 0
		Input.CURSOR_POINTING_HAND:
			frame = 1
		_:
			frame = 0
