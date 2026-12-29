extends Node2D

signal path_finished(npc: Node2D)

const COLOR_CUSTOMS := Color("39314F")   # Иград и коллеги-таможенники
const COLOR_PASSENGER := Color("1B1B1B") # Обычные пассажиры

@export var speed: float = 18.0
@export var anim_prefix: String = "Man0":
	set(value):
		anim_prefix = value
		_apply_role_color()
@export var start_flip_h: bool = false
@export var idle_fps: float = 0.8
@export var walk_fps: float = 5.0
@export var is_customs_staff: bool = false:
	set(value):
		is_customs_staff = value
		_apply_role_color()

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D

var waypoints: Array[Vector2] = []
var role: String = "lounge"
var lounge_spot: Marker2D = null

func _ready() -> void:
	_apply_role_color()
	set_process(false)
	anim.flip_h = start_flip_h

	if anim.sprite_frames:
		for anim_name in anim.sprite_frames.get_animation_names():
			var lower_name: String = anim_name.to_lower()
			if lower_name.ends_with("idle"):
				anim.sprite_frames.set_animation_speed(anim_name, idle_fps)
			elif "walk" in lower_name:
				anim.sprite_frames.set_animation_speed(anim_name, walk_fps)

	var idle_anim: String = anim_prefix + "-Idle"
	if anim.sprite_frames and anim.sprite_frames.has_animation(idle_anim):
		anim.play(idle_anim)
		var frame_count: int = anim.sprite_frames.get_frame_count(idle_anim)
		if frame_count > 1:
			anim.frame = randi() % frame_count

func walk_to(points: Array[Vector2], new_role: String = "") -> void:
	if new_role != "":
		role = new_role
	waypoints = points.duplicate()
	set_process(true)

func is_idle() -> bool:
	return waypoints.is_empty()

func _process(delta: float) -> void:
	if waypoints.is_empty():
		set_process(false)
		anim.flip_h = start_flip_h
		anim.play(anim_prefix + "-Idle")
		path_finished.emit(self)
		return

	var target: Vector2 = waypoints[0]
	var diff: Vector2 = target - position

	if diff.length() <= speed * delta:
		position = target
		waypoints.remove_at(0)
	else:
		var dir: Vector2 = diff.normalized()
		position += dir * speed * delta
		if abs(dir.x) > abs(dir.y):
			anim.play(anim_prefix + "-WalkH")
			anim.flip_h = dir.x < 0
		else:
			anim.flip_h = false
			anim.play(anim_prefix + "-WalkV")

func _apply_role_color() -> void:
	if not anim:
		return
	if anim_prefix != "Man0":
		anim.self_modulate = Color.WHITE
		return
	anim.self_modulate = COLOR_CUSTOMS if is_customs_staff else COLOR_PASSENGER
