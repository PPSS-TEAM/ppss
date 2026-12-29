extends CanvasLayer

var _rect: ColorRect
var _is_transitioning: bool = false

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

	_rect = ColorRect.new()
	_rect.color = Color.BLACK
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.modulate.a = 0.0
	add_child(_rect)

func change_scene(scene_path: String, duration: float = 0.5, hold_time: float = 0.2) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	var fade_out := create_tween()
	fade_out.tween_property(_rect, "modulate:a", 1.0, duration)
	await fade_out.finished

	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	if hold_time > 0.0:
		await get_tree().create_timer(hold_time).timeout

	var fade_in := create_tween()
	fade_in.tween_property(_rect, "modulate:a", 0.0, duration)
	await fade_in.finished

	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false
