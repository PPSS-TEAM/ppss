extends Node

signal event_started(event_id: String)
signal event_finished(event_id: String)

@export var floor_manager: Node2D
@export var auto_play_shift_start: bool = true

@export_group("Коллеги-таможенники")
@export var colleague_anim_prefix: String = "Man0"
@export var colleague_color: Color = Color(0.65, 0.65, 0.65, 1.0)
@export var colleague_speed: float = 18.0

var _pending_colleagues: int = 0

func _ready() -> void:
	if auto_play_shift_start:
		# Ждём 1 кадр, чтобы FloorManager и все маркеры гарантированно прогрузились
		call_deferred("play_event", "shift_start_colleagues")

# Единая точка запуска любого скриптованного события
func play_event(event_id: String) -> void:
	if not floor_manager:
		push_warning("EventDirector: не назначен Floor Manager в Inspector!")
		return

	event_started.emit(event_id)
	match event_id:
		"shift_start_colleagues":
			_run_shift_start_colleagues()
		# Позже сюда добавятся остальные сюжетные ивенты:
		# "lunch_break":
		# 	_run_lunch_break()
		# "terrorist_attack":
		# 	_run_terrorist_attack()
		_:
			push_warning("EventDirector: неизвестное событие '%s'" % event_id)

# --- БАЗОВЫЙ СПАВНЕР ДЛЯ ЛЮБОГО СКРИПТОВАННОГО ПЕРСОНАЖА ---

func _spawn_actor(anim_prefix: String, tint: Color, start_marker: Marker2D, speed_val: float = 18.0) -> Node2D:
	if not floor_manager.npc_scene or not start_marker:
		return null

	var actor: Node2D = floor_manager.npc_scene.instantiate()
	actor.anim_prefix = anim_prefix
	actor.speed = speed_val
	actor.modulate = tint
	actor.position = floor_manager.get_marker_pos(start_marker)
	actor.path_finished.connect(_on_actor_path_finished)
	floor_manager.get_characters_parent().add_child(actor)
	return actor

# --- СОБЫТИЕ: ЗАХОД КОЛЛЕГ В СОСЕДНИЕ КАБИНЫ ---

func _run_shift_start_colleagues() -> void:
	if not floor_manager.entrance_point:
		return

	var lanes: Array[Dictionary] = []
	if floor_manager.top_entry and floor_manager.top_booth:
		lanes.append({"entry": floor_manager.top_entry, "booth": floor_manager.top_booth, "delay": 0.4})
	if floor_manager.bot_entry and floor_manager.bot_booth:
		lanes.append({"entry": floor_manager.bot_entry, "booth": floor_manager.bot_booth, "delay": 1.6})

	_pending_colleagues = lanes.size()
	if _pending_colleagues == 0:
		event_finished.emit("shift_start_colleagues")
		return

	for lane in lanes:
		var entry_m: Marker2D = lane["entry"]
		var booth_m: Marker2D = lane["booth"]
		var delay: float = lane["delay"]

		get_tree().create_timer(delay).timeout.connect(func() -> void:
			var colleague: Node2D = _spawn_actor(
				colleague_anim_prefix,
				colleague_color,
				floor_manager.entrance_point,
				colleague_speed
			)
			if not colleague:
				return

			var start_pos: Vector2 = colleague.position
			var entry_pos: Vector2 = floor_manager.get_marker_pos(entry_m)
			var booth_pos: Vector2 = floor_manager.get_marker_pos(booth_m)

			var path: Array[Vector2] = floor_manager.build_path(start_pos, entry_pos)
			path.append(booth_pos + Vector2(floor_manager.booth_enter_offset_x, 0))
			colleague.walk_to(path, "colleague_enter")
		)

# --- РЕАКЦИИ ПО ЗАВЕРШЕНИЮ МАРШРУТА ---

func _on_actor_path_finished(actor: Node2D) -> void:
	match actor.role:
		"colleague_enter":
			var tween := create_tween()
			tween.tween_property(actor, "modulate:a", 0.0, 0.2)
			tween.tween_callback(actor.queue_free)
			_pending_colleagues -= 1
			if _pending_colleagues <= 0:
				event_finished.emit("shift_start_colleagues")

			_pending_colleagues -= 1
			if _pending_colleagues <= 0:
				event_finished.emit("shift_start_colleagues")
