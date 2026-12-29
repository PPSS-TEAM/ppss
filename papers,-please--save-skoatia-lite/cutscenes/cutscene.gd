extends Control

@export var cutscene_music: AudioStream
@export var slides: Array[CutsceneSlide] = []
@export_file("*.tscn") var next_scene: String = "res://main.tscn"

@onready var slide_image: TextureRect = $CutsceneArea/SlideImage
@onready var dialogue_label: RichTextLabel = $CutsceneArea/DialogueLabel
@onready var voice_player: AudioStreamPlayer = $VoicePlayer
@onready var fade_rect: ColorRect = $FadeRect

var _current_index: int = 0
var _is_typing: bool = false
var _is_transitioning: bool = false
var _type_tween: Tween

func _ready() -> void:
	BackgroundMusic.play_track(cutscene_music)
	fade_rect.modulate.a = 1.0

	if slides.is_empty():
		_finish_cutscene()
		return

	_show_slide(0)
	var fade_in := create_tween()
	fade_in.tween_property(fade_rect, "modulate:a", 0.0, 0.5)

func _show_slide(index: int) -> void:
	_current_index = index
	var slide := slides[index]

	slide_image.texture = slide.image
	dialogue_label.text = slide.text
	dialogue_label.visible_ratio = 0.0

	voice_player.stop()
	if slide.voice:
		voice_player.stream = slide.voice
		voice_player.play()

	if _type_tween:
		_type_tween.kill()

	var total_chars := dialogue_label.get_total_character_count()
	if total_chars == 0:
		_is_typing = false
		return

	_is_typing = true
	var duration := total_chars / maxf(slide.chars_per_second, 1.0)
	_type_tween = create_tween()
	_type_tween.tween_property(dialogue_label, "visible_ratio", 1.0, duration)
	_type_tween.finished.connect(func(): _is_typing = false)

func _unhandled_input(event: InputEvent) -> void:
	if _is_transitioning:
		return

	if event.is_action_pressed("ui_cancel"):
		_finish_cutscene()
		return

	var is_advance: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or event.is_action_pressed("ui_accept")

	if not is_advance:
		return

	if _is_typing:
		if _type_tween:
			_type_tween.kill()
		dialogue_label.visible_ratio = 1.0
		_is_typing = false
	else:
		if _current_index + 1 < slides.size():
			_show_slide(_current_index + 1)
		else:
			_finish_cutscene()

func _finish_cutscene() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	voice_player.stop()

	var fade_out := create_tween()
	fade_out.tween_property(fade_rect, "modulate:a", 1.0, 0.5)
	fade_out.finished.connect(func():
		get_tree().change_scene_to_file(next_scene)
	)
