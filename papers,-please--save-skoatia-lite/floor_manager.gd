extends Node2D

signal passenger_arrived_at_booth(npc: Node2D)

@export var npc_scene: PackedScene
@export var speech_button: TextureButton
@export var characters_container: Node2D
@export var is_shutter_open: bool = true

@export_group("Настройки толпы")
@export var passenger_prefixes: Array[String] = ["Man0"]
@export var initial_min_npcs: int = 3
@export var initial_max_npcs: int = 6
@export var max_lounge_npcs: int = 10
@export var spawn_interval: float = 5.0
@export var ambient_action_interval: float = 16.0
@export var min_idle_time: float = 20.0
@export var max_idle_time: float = 45.0
@export var spot_jitter: Vector2 = Vector2(5.0, 3.0)
@export var called_walk_speed: float = 32.0

@export_group("Очереди в коридорах")
@export var queue_capacity: int = 12
@export var queue_right_margin: float = 28.0
@export var queue_left_margin: float = 24.0
@export var queue_spacing: float = 12.0
@export var queue_jitter: Vector2 = Vector2(2.5, 2.5)
@export var prefill_queues: bool = true
@export var queue_wave_delay: float = 0.10
@export var queue_refill_interval: float = 2.0

@export_group("Коридоры к кабинкам")
@export var top_entry: Marker2D
@export var top_booth: Marker2D
@export var top_exit_booth: Marker2D
@export var top_exit_entry: Marker2D
@export var mid_entry: Marker2D
@export var mid_booth: Marker2D
@export var mid_exit_booth: Marker2D
@export var mid_exit_entry: Marker2D
@export var bot_entry: Marker2D
@export var bot_booth: Marker2D
@export var bot_exit_booth: Marker2D
@export var bot_exit_entry: Marker2D

@export_group("Соседние кабинки и будки")
@export var enable_fake_booths: bool = true
@export var fake_booths_require_shutter: bool = true
@export var fake_booth_interval: float = 14.0
@export var booth_enter_offset_x: float = 42.0
@export var top_voice_stream: AudioStream
@export var mid_voice_stream: AudioStream
@export var bot_voice_stream: AudioStream
@export var colleague_voice_volume_db: float = -6.0
@export var top_callout: CanvasItem
@export var mid_callout: CanvasItem
@export var bot_callout: CanvasItem
@export var call_reaction_delay: float = 0.35

@export_group("Основные точки")
@export var entrance_point: Marker2D
@export var detention_point: Marker2D
@export var aisle_markers: Array[Marker2D] = []
@export var lounge_folder: Node
@export var lounge_points: Array[Marker2D] = []

@export_group("Отладка (тест очереди)")
@export var enable_debug_verdict_keys: bool = true # 1 = пропуск, 2 = отказ, 3 = задержание

var lounge_npcs: Array[Node2D] = []
var player_booth_npc: Node2D = null
var top_booth_npc: Node2D = null
var bot_booth_npc: Node2D = null
var shift_started: bool = false

var _queues: Dictionary = {
	"top": [],
	"mid": [],
	"bot": [],
}
var _voice_players: Dictionary = {}

func _ready() -> void:
	_collect_lounge_folder_points()
	_init_queues()
	_init_voice_players()

	if speech_button:
		speech_button.next_called.connect(call_next_passenger)

	_make_timer(spawn_interval, _try_spawn_lounge_npc)
	_make_timer(ambient_action_interval, _ambient_lounge_tick)
	_make_timer(fake_booth_interval, _try_call_fake_booths)
	_make_timer(queue_refill_interval, _try_refill_queues)

	_spawn_initial_lounge_npcs()
	if prefill_queues:
		_prefill_queues()
	_update_speech_state()

func _process(_delta: float) -> void:
	_update_speech_state()

func _unhandled_input(event: InputEvent) -> void:
	if not enable_debug_verdict_keys or not player_booth_npc or not player_booth_npc.is_idle():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				resolve_player_passenger("approved")
			KEY_2:
				resolve_player_passenger("denied")
			KEY_3:
				resolve_player_passenger("detained")

func set_shutter_open(opened: bool) -> void:
	is_shutter_open = opened
	_update_speech_state()

func _collect_lounge_folder_points() -> void:
	if not lounge_folder:
		return
	for child in lounge_folder.get_children():
		if child is Marker2D and not lounge_points.has(child):
			lounge_points.append(child)

func _init_queues() -> void:
	for lane in ["top", "mid", "bot"]:
		var slots: Array = []
		if queue_capacity > 0 and _get_lane_entry(lane) and _get_lane_booth(lane):
			slots.resize(queue_capacity)
		_queues[lane] = slots

func _init_voice_players() -> void:
	for lane in ["top", "mid", "bot"]:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voice_players[lane] = p

func _get_voice_stream(lane: String) -> AudioStream:
	match lane:
		"top": return top_voice_stream
		"mid": return mid_voice_stream
		"bot": return bot_voice_stream
	return null

func _disable_stream_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.loop = false

func _make_timer(interval: float, callback: Callable) -> void:
	var t := Timer.new()
	t.wait_time = interval
	t.autostart = true
	t.timeout.connect(callback)
	add_child(t)

func get_characters_parent() -> Node2D:
	if characters_container:
		return characters_container
	var chars := get_node_or_null("Characters") as Node2D
	return chars if chars else self

func _pos(marker: Marker2D) -> Vector2:
	return get_characters_parent().to_local(marker.global_position)

func _jittered_pos(marker: Marker2D) -> Vector2:
	var base: Vector2 = _pos(marker)
	return base + Vector2(
		randf_range(-spot_jitter.x, spot_jitter.x),
		randf_range(-spot_jitter.y, spot_jitter.y)
	)

func _get_lane_entry(lane: String) -> Marker2D:
	match lane:
		"top": return top_entry
		"mid": return mid_entry
		"bot": return bot_entry
	return null

func _get_lane_booth(lane: String) -> Marker2D:
	match lane:
		"top": return top_booth
		"mid": return mid_booth
		"bot": return bot_booth
	return null

func _get_lane_exit_booth(lane: String) -> Marker2D:
	match lane:
		"top": return top_exit_booth
		"mid": return mid_exit_booth
		"bot": return bot_exit_booth
	return null

func _get_lane_exit_entry(lane: String) -> Marker2D:
	match lane:
		"top": return top_exit_entry
		"mid": return mid_exit_entry
		"bot": return bot_exit_entry
	return null

func _get_queue_slot_pos(lane: String, slot_idx: int) -> Vector2:
	var entry_m: Marker2D = _get_lane_entry(lane)
	var booth_m: Marker2D = _get_lane_booth(lane)
	if not entry_m or not booth_m:
		return Vector2.ZERO

	var entry_pos: Vector2 = _pos(entry_m)
	var booth_pos: Vector2 = _pos(booth_m)
	var head_x: float = booth_pos.x - queue_right_margin
	var min_x: float = entry_pos.x + queue_left_margin
	var target_x: float = maxf(head_x - float(slot_idx) * queue_spacing, min_x)

	return Vector2(target_x, booth_pos.y) + Vector2(
		randf_range(-queue_jitter.x, queue_jitter.x),
		randf_range(-queue_jitter.y, queue_jitter.y)
	)

func _set_npc_flip(npc: Node2D, flip: bool) -> void:
	var spr := npc.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if spr:
		spr.flip_h = flip

func _configure_passenger(npc: Node2D, random_flip: bool = true) -> void:
	if not passenger_prefixes.is_empty():
		npc.anim_prefix = passenger_prefixes.pick_random()
	npc.speed = randf_range(16.0, 21.0)
	if "can_look_around" in npc:
		npc.can_look_around = true
	if random_flip:
		_set_npc_flip(npc, randf() < 0.5)

func _get_nearest_aisle_y(from_y: float, to_y: float) -> float:
	if aisle_markers.is_empty():
		return from_y
	var best_y: float = _pos(aisle_markers[0]).y
	var best_dist: float = abs(from_y - best_y) + abs(to_y - best_y)
	for m in aisle_markers:
		if not m:
			continue
		var my: float = _pos(m).y
		var d: float = abs(from_y - my) + abs(to_y - my)
		if d < best_dist:
			best_dist = d
			best_y = my
	return best_y

func _build_lounge_path(from_pos: Vector2, to_pos: Vector2) -> Array[Vector2]:
	var path: Array[Vector2] = []
	if abs(from_pos.x - to_pos.x) < 6.0:
		path.append(to_pos)
		return path
	var aisle_y: float = _get_nearest_aisle_y(from_pos.y, to_pos.y) + randf_range(-3.0, 3.0)
	path.append(Vector2(from_pos.x, aisle_y))
	path.append(Vector2(to_pos.x, aisle_y))
	path.append(to_pos)
	return path

func _get_free_lounge_spots() -> Array[Marker2D]:
	var taken: Array[Marker2D] = []
	for npc in lounge_npcs:
		if is_instance_valid(npc) and npc.lounge_spot != null:
			taken.append(npc.lounge_spot)
	var free: Array[Marker2D] = []
	for spot in lounge_points:
		if spot and not taken.has(spot):
			free.append(spot)
	return free

# --- СТАРТОВОЕ ЗАПОЛНЕНИЕ ЗАЛА И ОЧЕРЕДЕЙ ---

func _spawn_initial_lounge_npcs() -> void:
	if not npc_scene:
		return
	var free_spots: Array[Marker2D] = _get_free_lounge_spots()
	free_spots.shuffle()
	var target_count: int = randi_range(initial_min_npcs, initial_max_npcs)
	var count: int = mini(target_count, free_spots.size())

	for i in range(count):
		var spot: Marker2D = free_spots[i]
		var npc: Node2D = npc_scene.instantiate()
		npc.position = _jittered_pos(spot)
		npc.lounge_spot = spot
		npc.role = "lounge"
		npc.path_finished.connect(_on_npc_path_finished)
		get_characters_parent().add_child(npc)
		_configure_passenger(npc, true)

		var wait_ms: int = int(randf_range(min_idle_time, max_idle_time) * 1000.0)
		npc.set_meta("idle_until", Time.get_ticks_msec() + wait_ms)
		lounge_npcs.append(npc)

func _prefill_queues() -> void:
	if not npc_scene:
		return
	for lane in ["top", "mid", "bot"]:
		var slots: Array = _queues[lane]
		var start_count: int = randi_range(maxi(1, slots.size() - 5), slots.size())
		for i in range(start_count):
			var npc: Node2D = npc_scene.instantiate()
			npc.position = _get_queue_slot_pos(lane, i)
			npc.role = "queue_wait"
			npc.set_meta("queue_lane", lane)
			npc.set_meta("queue_slot", i)
			npc.set_meta("in_corridor", true)
			npc.path_finished.connect(_on_npc_path_finished)
			get_characters_parent().add_child(npc)
			_configure_passenger(npc, false)
			_set_npc_flip(npc, false)
			slots[i] = npc

func _try_spawn_lounge_npc() -> void:
	if not shift_started:
		return
	if lounge_npcs.size() >= max_lounge_npcs or not npc_scene or not entrance_point:
		return
	var free_spots: Array[Marker2D] = _get_free_lounge_spots()
	if free_spots.is_empty():
		return

	var spot: Marker2D = free_spots.pick_random()
	var npc: Node2D = npc_scene.instantiate()
	var start_pos: Vector2 = _pos(entrance_point)
	npc.position = start_pos
	npc.lounge_spot = spot
	npc.path_finished.connect(_on_npc_path_finished)
	get_characters_parent().add_child(npc)
	_configure_passenger(npc, false)

	lounge_npcs.append(npc)
	npc.walk_to(_build_lounge_path(start_pos, _jittered_pos(spot)), "lounge")

func _ambient_lounge_tick() -> void:
	if randf() < 0.60:
		return

	var now: int = Time.get_ticks_msec()
	var ready_npcs: Array[Node2D] = []
	for npc in lounge_npcs:
		if is_instance_valid(npc) and npc.is_idle():
			var idle_until: int = int(npc.get_meta("idle_until", 0))
			if now >= idle_until:
				ready_npcs.append(npc)

	if ready_npcs.is_empty():
		return

	var npc: Node2D = ready_npcs.pick_random()
	if shift_started and lounge_npcs.size() >= 4 and randf() < 0.25 and entrance_point:
		lounge_npcs.erase(npc)
		npc.lounge_spot = null
		npc.walk_to(_build_lounge_path(npc.position, _pos(entrance_point)), "leaving")
		return

	var free_spots: Array[Marker2D] = _get_free_lounge_spots()
	if not free_spots.is_empty():
		var new_spot: Marker2D = free_spots.pick_random()
		npc.lounge_spot = new_spot
		npc.walk_to(_build_lounge_path(npc.position, _jittered_pos(new_spot)), "lounge")

func _pick_closest_lounge_npc(target_pos: Vector2, only_idle: bool = false) -> Node2D:
	var best: Node2D = null
	var best_dist: float = INF
	for npc in lounge_npcs:
		if not is_instance_valid(npc):
			continue
		if only_idle and not npc.is_idle():
			continue
		var d: float = npc.position.distance_to(target_pos)
		if d < best_dist:
			best_dist = d
			best = npc
	return best

# --- ЛОГИКА ОЧЕРЕДЕЙ (СДВИГ ВОЛНОЙ И ПОДПИТКА ИЗ ЗАЛА) ---

func _has_queue(lane: String) -> bool:
	return not (_queues[lane] as Array).is_empty()

func _has_ready_candidate(lane: String) -> bool:
	if _has_queue(lane):
		var slots: Array = _queues[lane]
		var front: Node2D = slots[0]
		return is_instance_valid(front) and front.get_meta("in_corridor", false) and front.is_idle()
	return not lounge_npcs.is_empty()

func _take_front_from_queue(lane: String) -> Node2D:
	var slots: Array = _queues[lane]
	if slots.is_empty():
		return null
	var front: Node2D = slots[0]
	if not is_instance_valid(front) or not front.get_meta("in_corridor", false) or not front.is_idle():
		return null

	slots[0] = null
	front.set_meta("queue_lane", "")
	front.set_meta("queue_slot", -1)

	get_tree().create_timer(call_reaction_delay).timeout.connect(func() -> void:
		_advance_queue(lane)
	)
	return front

func _advance_queue(lane: String) -> void:
	var slots: Array = _queues[lane]
	if slots.is_empty():
		return

	var write_idx: int = 0
	var wave_step: int = 0

	for read_idx in range(slots.size()):
		var npc: Node2D = slots[read_idx]
		if not is_instance_valid(npc):
			slots[read_idx] = null
			continue
		if write_idx != read_idx:
			slots[write_idx] = npc
			slots[read_idx] = null
			npc.set_meta("queue_slot", write_idx)
			if npc.get_meta("in_corridor", false):
				var delay: float = wave_step * queue_wave_delay
				wave_step += 1
				_move_queue_npc_delayed(npc, lane, write_idx, delay)
		write_idx += 1

func _move_queue_npc_delayed(npc: Node2D, lane: String, target_slot: int, delay: float) -> void:
	var move_fn := func() -> void:
		if not is_instance_valid(npc):
			return
		if str(npc.get_meta("queue_lane", "")) != lane or int(npc.get_meta("queue_slot", -1)) != target_slot:
			return
		npc.speed = randf_range(18.0, 23.0)
		var path: Array[Vector2] = [_get_queue_slot_pos(lane, target_slot)]
		npc.walk_to(path, "queue_wait")

	if delay <= 0.0:
		move_fn.call()
	else:
		get_tree().create_timer(delay).timeout.connect(move_fn)

func _find_tail_empty_slot(lane: String) -> int:
	var slots: Array = _queues[lane]
	var last_occupied: int = -1
	for i in range(slots.size()):
		if is_instance_valid(slots[i]):
			last_occupied = i
	var next_idx: int = last_occupied + 1
	return next_idx if next_idx < slots.size() else -1

func _try_refill_queues() -> void:
	if not shift_started or lounge_npcs.is_empty():
		return

	var lanes: Array[String] = ["mid", "top", "bot"]
	lanes.shuffle()
	for lane in lanes:
		if not _has_queue(lane):
			continue
		var tail_idx: int = _find_tail_empty_slot(lane)
		if tail_idx == -1:
			continue
		var entry_m: Marker2D = _get_lane_entry(lane)
		if not entry_m:
			continue

		var entry_pos: Vector2 = _pos(entry_m)
		var npc: Node2D = _pick_closest_lounge_npc(entry_pos, true)
		if not npc:
			continue

		lounge_npcs.erase(npc)
		npc.lounge_spot = null
		(_queues[lane] as Array)[tail_idx] = npc
		npc.set_meta("queue_lane", lane)
		npc.set_meta("queue_slot", tail_idx)
		npc.set_meta("in_corridor", false)
		npc.speed = randf_range(18.0, 24.0)

		var path: Array[Vector2] = _build_lounge_path(npc.position, entry_pos)
		path.append(_get_queue_slot_pos(lane, tail_idx))
		npc.walk_to(path, "queue_enter")
		return

# --- РУПОР И АНИМАЦИЯ «СЛЕДУЮЩИЙ!» ---

func _update_speech_state() -> void:
	if not speech_button:
		return
	speech_button.can_call = is_shutter_open and player_booth_npc == null and _has_ready_candidate("mid")

func _play_booth_callout(lane: String) -> void:
	var bubble: CanvasItem = null
	match lane:
		"top": bubble = top_callout
		"mid": bubble = mid_callout
		"bot": bubble = bot_callout

	var player: AudioStreamPlayer = _voice_players.get(lane) as AudioStreamPlayer
	var stream: AudioStream = _get_voice_stream(lane)
	if player and stream:
		_disable_stream_loop(stream)
		player.stop()
		player.stream = stream
		player.volume_db = 0.0 if lane == "mid" else colleague_voice_volume_db
		player.play()

	if not bubble:
		return

	if not bubble.has_meta("base_pos"):
		bubble.set_meta("base_pos", bubble.position)
	var base_pos: Vector2 = bubble.get_meta("base_pos")

	bubble.visible = true
	bubble.modulate.a = 1.0
	bubble.position = base_pos + Vector2(6.0, 0.0)
	bubble.scale = Vector2(0.75, 0.75)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(bubble, "position", base_pos - Vector2(6.0, 0.0), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(bubble, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(0.65)
	tween.chain().tween_property(bubble, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(func() -> void:
		bubble.visible = false
		bubble.position = base_pos
	)

# --- ТВОЯ СРЕДНЯЯ КАБИНКА ---

func call_next_passenger() -> void:
	if not is_shutter_open or player_booth_npc != null or not mid_entry or not mid_booth:
		return

	var npc: Node2D = null
	var from_queue: bool = _has_queue("mid")
	if from_queue:
		npc = _take_front_from_queue("mid")
	else:
		npc = _pick_closest_lounge_npc(_pos(mid_entry))
		if npc:
			lounge_npcs.erase(npc)
			npc.lounge_spot = null

	if not npc:
		return

	player_booth_npc = npc
	_play_booth_callout("mid")

	if not shift_started:
		shift_started = true
		_schedule_first_colleague_calls()

	get_tree().create_timer(call_reaction_delay).timeout.connect(func() -> void:
		if not is_instance_valid(npc):
			return
		npc.speed = called_walk_speed
		var path: Array[Vector2] = []
		var booth_inside: Vector2 = _pos(mid_booth) + Vector2(booth_enter_offset_x, 0.0)
		if from_queue:
			path.append(booth_inside)
		else:
			var entry_pos: Vector2 = _pos(mid_entry)
			path = _build_lounge_path(npc.position, entry_pos)
			path.append(booth_inside)
		npc.walk_to(path, "player_lane")
	)

func resolve_player_passenger(result: String) -> void:
	if not player_booth_npc:
		return
	var npc: Node2D = player_booth_npc
	player_booth_npc = null
	_finish_booth_npc(npc, "mid", result)

# --- СОСЕДНИЕ КАБИНКИ ---

func _schedule_first_colleague_calls() -> void:
	var first_is_top: bool = randf() < 0.5
	var delay_a: float = randf_range(1.0, 2.5)
	var delay_b: float = randf_range(2.5, 4.0)

	get_tree().create_timer(delay_a).timeout.connect(func() -> void:
		_call_fake_lane(first_is_top)
	)
	get_tree().create_timer(delay_b).timeout.connect(func() -> void:
		_call_fake_lane(not first_is_top)
	)

func _try_call_fake_booths() -> void:
	if not shift_started or not enable_fake_booths:
		return
	if fake_booths_require_shutter and not is_shutter_open:
		return

	if top_booth_npc == null and randf() < 0.55:
		_call_fake_lane(true)
	elif bot_booth_npc == null and randf() < 0.55:
		_call_fake_lane(false)

func _call_fake_lane(is_top: bool) -> void:
	if not shift_started or not enable_fake_booths:
		return
	if fake_booths_require_shutter and not is_shutter_open:
		return

	var lane: String = "top" if is_top else "bot"
	var entry_m: Marker2D = top_entry if is_top else bot_entry
	var booth_m: Marker2D = top_booth if is_top else bot_booth
	if (is_top and top_booth_npc != null) or (not is_top and bot_booth_npc != null):
		return
	if not entry_m or not booth_m:
		return

	var npc: Node2D = null
	var from_queue: bool = _has_queue(lane)
	if from_queue:
		npc = _take_front_from_queue(lane)
	else:
		if lounge_npcs.size() < 2:
			return
		npc = _pick_closest_lounge_npc(_pos(entry_m), true)
		if npc:
			lounge_npcs.erase(npc)
			npc.lounge_spot = null

	if not npc:
		return

	if is_top:
		top_booth_npc = npc
	else:
		bot_booth_npc = npc

	_play_booth_callout(lane)
	var lane_role: String = "fake_top" if is_top else "fake_bot"
	get_tree().create_timer(call_reaction_delay).timeout.connect(func() -> void:
		if not is_instance_valid(npc):
			return
		npc.speed = called_walk_speed
		var path: Array[Vector2] = []
		var booth_inside: Vector2 = _pos(booth_m) + Vector2(booth_enter_offset_x, 0.0)
		if from_queue:
			path.append(booth_inside)
		else:
			var entry_pos: Vector2 = _pos(entry_m)
			path = _build_lounge_path(npc.position, entry_pos)
			path.append(booth_inside)
		npc.walk_to(path, lane_role)
	)

func _schedule_fake_resolution(npc: Node2D, is_top: bool) -> void:
	var wait_sec: float = randf_range(8.0, 16.0)
	get_tree().create_timer(wait_sec).timeout.connect(func() -> void:
		if not is_instance_valid(npc):
			return
		if is_top:
			top_booth_npc = null
		else:
			bot_booth_npc = null

		var roll: float = randf()
		var outcome: String = "approved"
		if roll < 0.15:
			outcome = "denied"
		elif roll < 0.20:
			outcome = "detained"
		_finish_booth_npc(npc, "top" if is_top else "bot", outcome)
	)

func _finish_booth_npc(npc: Node2D, lane: String, result: String) -> void:
	if result == "approved":
		npc.queue_free()
		return

	var doorway_pos: Vector2 = npc.position - Vector2(booth_enter_offset_x, 0.0)
	npc.position = doorway_pos
	npc.visible = true
	npc.speed = called_walk_speed

	if result == "detained" and detention_point:
		var det_pos: Vector2 = _pos(detention_point)
		var path: Array[Vector2] = [Vector2(det_pos.x, doorway_pos.y), det_pos]
		npc.walk_to(path, "detained")
	elif entrance_point:
		var path: Array[Vector2] = []
		var exit_booth_m: Marker2D = _get_lane_exit_booth(lane)
		var exit_entry_m: Marker2D = _get_lane_exit_entry(lane)
		var start_back: Vector2 = doorway_pos

		if exit_booth_m and exit_entry_m:
			npc.position = _pos(exit_booth_m)
			start_back = _pos(exit_entry_m)
			path.append(start_back)
		else:
			var entry_m: Marker2D = _get_lane_entry(lane)
			if entry_m:
				start_back = _pos(entry_m)
				path.append(start_back)

		path.append_array(_build_lounge_path(start_back, _pos(entrance_point)))
		npc.walk_to(path, "leaving")

func _fade_and_free(npc: Node2D) -> void:
	var tween := create_tween()
	tween.tween_property(npc, "modulate:a", 0.0, 0.2)
	tween.tween_callback(npc.queue_free)

func _on_npc_path_finished(npc: Node2D) -> void:
	match npc.role:
		"lounge":
			var wait_ms: int = int(randf_range(min_idle_time, max_idle_time) * 1000.0)
			npc.set_meta("idle_until", Time.get_ticks_msec() + wait_ms)
		"queue_enter":
			npc.set_meta("in_corridor", true)
			var lane: String = str(npc.get_meta("queue_lane", ""))
			var slot_idx: int = int(npc.get_meta("queue_slot", -1))
			if _queues.has(lane) and slot_idx >= 0 and slot_idx < (_queues[lane] as Array).size():
				var target_pos: Vector2 = _get_queue_slot_pos(lane, slot_idx)
				if npc.position.distance_to(target_pos) > 4.0:
					var path: Array[Vector2] = [target_pos]
					npc.walk_to(path, "queue_wait")
				else:
					npc.role = "queue_wait"
					_set_npc_flip(npc, false)
		"queue_wait":
			_set_npc_flip(npc, false)
		"player_lane":
			npc.visible = false
			passenger_arrived_at_booth.emit(npc)
		"fake_top":
			npc.visible = false
			_schedule_fake_resolution(npc, true)
		"fake_bot":
			npc.visible = false
			_schedule_fake_resolution(npc, false)
		"approved":
			_fade_and_free(npc)
		"leaving", "detained":
			npc.queue_free()

# --- ПУБЛИЧНЫЙ API ДЛЯ EVENT DIRECTOR ---

func get_marker_pos(marker: Marker2D) -> Vector2:
	return _pos(marker)

func build_path(from_pos: Vector2, to_pos: Vector2) -> Array[Vector2]:
	return _build_lounge_path(from_pos, to_pos)
