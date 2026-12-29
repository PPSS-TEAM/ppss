extends Node

const THEME_PATH := "res://sounds/Theme.mp3"

var _player: AudioStreamPlayer
var _theme_stream: AudioStream
var _fade_tween: Tween
var _base_volume_db: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

	_player = AudioStreamPlayer.new()
	_base_volume_db = _player.volume_db
	add_child(_player)

	print("THEME exists: ", ResourceLoader.exists(THEME_PATH))
	if ResourceLoader.exists(THEME_PATH):
		_theme_stream = load(THEME_PATH)
	print("THEME loaded: ", _theme_stream)

func play_theme() -> void:
	print("play_theme called, stream: ", _theme_stream, " paused: ", get_tree().paused)
	_cancel_fade()
	if not _theme_stream:
		return
	if _player.stream == _theme_stream and _player.playing:
		return
	_player.stream = _theme_stream
	_player.play()

func play_track(stream: AudioStream) -> void:
	_cancel_fade()
	if not stream:
		stop_music()
		return
	if _player.stream == stream and _player.playing:
		return
	_player.stream = stream
	_player.play()

func fade_out(duration: float = 7.0) -> void:
	print("fade_out called, duration: ", duration)
	print_stack()
	if not _player.playing:
		return

	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()

	var start_linear: float = db_to_linear(_player.volume_db)
	_fade_tween = create_tween()
	_fade_tween.tween_method(
		func(val: float) -> void:
			_player.volume_db = linear_to_db(maxf(val, 0.0001)),
		start_linear,
		0.0,
		duration
	)
	_fade_tween.tween_callback(stop_music)

func stop_music() -> void:
	print("stop_music called")
	print_stack()
	_cancel_fade()
	_player.stop()
	_player.stream = null

func _cancel_fade() -> void:
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
	if _player:
		_player.volume_db = _base_volume_db
