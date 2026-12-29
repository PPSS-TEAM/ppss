extends Node

signal time_changed(formatted_time: String, hour: int, minute: int)
signal shift_time_up

@export var start_hour: int = 8
@export var end_hour: int = 18
@export var shift_duration_sec: float = 300.0 # Реальная длительность дня (5 минут)
@export var pad_hours: bool = false           # false -> "8:00", true -> "08:00"
@export var clock_label: Label                # Опционально: Label на экране ПК
@export var end_bell_sound: AudioStreamPlayer # Опционально: гудок в 18:00

var is_running: bool = false
var is_finished: bool = false

var _elapsed_sec: float = 0.0
var _last_emitted_minute: int = -1

func _ready() -> void:
	reset_clock()

func configure_and_reset(duration_sec: float, from_hour: int = -1, to_hour: int = -1) -> void:
	if duration_sec > 0.0:
		shift_duration_sec = duration_sec
	if from_hour >= 0:
		start_hour = from_hour
	if to_hour > start_hour:
		end_hour = to_hour
	reset_clock()

func reset_clock() -> void:
	is_running = false
	is_finished = false
	_elapsed_sec = 0.0
	_last_emitted_minute = -1
	_emit_current_time(true)

func start_clock() -> void:
	if is_finished:
		return
	is_running = true

func pause_clock() -> void:
	is_running = false

func get_formatted_time() -> String:
	var total_min: int = _calc_current_total_minutes()
	var h: int = floori(total_min / 60.0)
	var m: int = total_min % 60
	return ("%02d:%02d" if pad_hours else "%d:%02d") % [h, m]

func _process(delta: float) -> void:
	if not is_running or is_finished:
		return

	_elapsed_sec += delta
	_emit_current_time(false)

	if _elapsed_sec >= shift_duration_sec:
		_elapsed_sec = shift_duration_sec
		is_running = false
		is_finished = true
		_emit_current_time(true)
		if end_bell_sound != null:
			end_bell_sound.play()
		shift_time_up.emit()

func _calc_current_total_minutes() -> int:
	var start_min: int = start_hour * 60
	var end_min: int = end_hour * 60
	var ratio: float = clampf(_elapsed_sec / maxf(shift_duration_sec, 1.0), 0.0, 1.0)
	return clampi(start_min + floori(ratio * float(end_min - start_min)), start_min, end_min)

func _emit_current_time(force: bool) -> void:
	var total_min: int = _calc_current_total_minutes()
	if not force and total_min == _last_emitted_minute:
		return
	_last_emitted_minute = total_min
	var h: int = floori(total_min / 60.0)
	var m: int = total_min % 60
	var text: String = ("%02d:%02d" if pad_hours else "%d:%02d") % [h, m]
	if clock_label == null and m % 15 == 0:
		print("Время на смене: ", text)
	time_changed.emit(text, h, m)
