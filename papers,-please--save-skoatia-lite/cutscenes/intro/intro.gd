extends Control

const NORMAL_SPEED: float = 0.03
const END_WAIT_SEC: float = 3.0

@export_file("*.tscn", "*.scn") var next_scene: String = "res://cutscenes/intro_1/intro_1.tscn"

@onready var _label: RichTextLabel = $RichTextLabel
@onready var _timer: Timer = $Timer
@onready var _audio: AudioStreamPlayer2D = $AudioStreamPlayer2D

var _letter_count: int = 0
var _is_finished: bool = false


func _ready() -> void:
	BackgroundMusic.play_theme()

	_label.visible_characters = 0
	_timer.wait_time = NORMAL_SPEED
	_timer.timeout.connect(_on_timer_timeout)
	_timer.start()


func _on_timer_timeout() -> void:
	if _is_finished:
		return

	if _label.visible_characters < _label.get_total_character_count():
		_label.visible_characters += 1
		_letter_count += 1

		var current_text: String = _label.get_parsed_text()
		var char_index: int = _label.visible_characters - 1
		if char_index < 0 or char_index >= current_text.length():
			return

		var current_char: String = current_text[char_index]
		var next_delay: float = NORMAL_SPEED
		if current_char in [".", "?", "!"]:
			next_delay = 0.4
		elif current_char in [",", "-", ":"]:
			next_delay = 0.2
		else:
			next_delay = NORMAL_SPEED + randf_range(-0.01, 0.01)

		_timer.wait_time = maxf(0.01, next_delay)

		if current_char != " " and current_char != "\n" and current_char != "\r":
			if _letter_count % 4 == 0:
				_audio.pitch_scale = randf_range(0.95, 1.05)
				_audio.play()
		return

	_timer.stop()
	if _timer.timeout.is_connected(_on_timer_timeout):
		_timer.timeout.disconnect(_on_timer_timeout)

	await get_tree().create_timer(END_WAIT_SEC).timeout
	if _is_finished:
		return
	_change_scene()


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or \
	   (event is InputEventKey and event.pressed and not event.echo):
		_change_scene()


func _change_scene() -> void:
	if _is_finished:
		return
	_is_finished = true

	if _timer:
		_timer.stop()
		if _timer.timeout.is_connected(_on_timer_timeout):
			_timer.timeout.disconnect(_on_timer_timeout)

	get_tree().change_scene_to_file(next_scene)
