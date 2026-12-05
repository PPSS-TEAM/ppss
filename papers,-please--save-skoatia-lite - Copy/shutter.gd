extends Node2D

@export var slats: Array[Sprite2D]
@export var backing: ColorRect
@export var slat_stack_step: float = 3.0
@export var open_top_y: float = -25.0 # Чем меньше число (в минус), тем глубже планки уходят под Floor

var base_y: Array[float] = []
var slat_height: float = 0.0
var progress: float = 0.0

func _ready() -> void:
	if slats.is_empty():
		return
	for s in slats:
		base_y.append(s.position.y)
	if slats[0].texture:
		slat_height = slats[0].get_rect().size.y

func set_open_progress(p: float) -> void:
	progress = p
	if slats.is_empty():
		return

	var closed_bottom_y: float = base_y.back()
	var open_bottom_y: float = open_top_y + (slats.size() - 1) * slat_stack_step
	var current_bottom_y: float = lerp(closed_bottom_y, open_bottom_y, p)

	# Учитываем смещение ColorRect и не даём высоте уйти в минус
	if backing:
		backing.size.y = max(0.0, (current_bottom_y + slat_height) - backing.position.y)

	for i in slats.size():
		var max_y: float = current_bottom_y - (slats.size() - 1 - i) * slat_stack_step
		slats[i].position.y = min(base_y[i], max_y)


func toggle() -> void:
	pass # Replace with function body.
