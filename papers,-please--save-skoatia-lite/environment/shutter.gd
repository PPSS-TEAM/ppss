extends Node2D

@export var slats: Array[Sprite2D]
@export var backing: ColorRect
@export var booth_person: Node2D
@export var slat_stack_step: float = 3.0
@export var open_top_y: float = -25.0 # Чем меньше число (в минус), тем глубже планки уходят под Floor

var base_y: Array[float] = []
var _bottom_slat_half_h: float = 10.0
var progress: float = 0.0

func _ready() -> void:
	if not slats.is_empty():
		for s in slats:
			base_y.append(s.position.y)
		var last_slat: Sprite2D = slats.back()
		if last_slat.texture:
			_bottom_slat_half_h = last_slat.get_rect().size.y * 0.5

	call_deferred("_sync_from_current_slats")

func _sync_from_current_slats() -> void:
	if slats.is_empty():
		return
	var current_bottom_y: float = slats.back().position.y
	_update_backing_and_cut(current_bottom_y)

func _update_backing_and_cut(current_bottom_y: float) -> void:
	var bottom_global: Vector2 = to_global(Vector2(0.0, current_bottom_y + _bottom_slat_half_h))

	if backing:
		var local_bottom: Vector2 = backing.get_global_transform().affine_inverse() * bottom_global
		backing.size.y = clampf(local_bottom.y, 0.0, 115.0)

	if booth_person and booth_person.has_method("set_shutter_cut"):
		booth_person.set_shutter_cut(true, bottom_global.y)

func set_open_progress(p: float) -> void:
	progress = p
	if slats.is_empty():
		return

	var closed_bottom_y: float = base_y.back()
	var open_bottom_y: float = open_top_y + (slats.size() - 1) * slat_stack_step
	var current_bottom_y: float = lerp(closed_bottom_y, open_bottom_y, p)

	for i in slats.size():
		var max_y: float = current_bottom_y - (slats.size() - 1 - i) * slat_stack_step
		slats[i].position.y = min(base_y[i], max_y)

	_update_backing_and_cut(current_bottom_y)

func toggle() -> void:
	pass # Replace with function body.
