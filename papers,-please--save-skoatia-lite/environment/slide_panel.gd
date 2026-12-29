extends Node2D # Если Introscope у тебя TextureButton, замени на CanvasItem

@export var slide_offset: Vector2 = Vector2(120, 0) # Куда едет: вправо (+X) или вверх (-Y)
@export var open_duration: float = 0.35
@export var close_duration: float = 0.25

@export var open_sound: AudioStreamPlayer
@export var close_sound: AudioStreamPlayer
@export var click_sound: AudioStreamPlayer

@export var toggle_action: StringName = &""

var is_open: bool = false
var closed_pos: Vector2
var current_tween: Tween

func _ready() -> void:
	# Запоминаем стартовую (закрытую) позицию из редактора
	closed_pos = position

func toggle() -> void:
	is_open = not is_open
	
	if click_sound:
		click_sound.play()
	
	# Если игрок кликнул повторно во время движения — сбрасываем старую анимацию
	if current_tween and current_tween.is_running():
		current_tween.kill()
		
	current_tween = create_tween()
	var target_pos = closed_pos + slide_offset if is_open else closed_pos
	
	if is_open:
		if close_sound:
			close_sound.stop()
		if open_sound:
			open_sound.play()
		# TRANS_BACK даёт ту самую механическую отдачу/перелёт на пару пикселей
		current_tween.set_trans(Tween.TRANS_BACK)
		current_tween.set_ease(Tween.EASE_OUT)
		current_tween.tween_property(self, "position", target_pos, open_duration)
	else:
		if open_sound:
			open_sound.stop()
		if close_sound:
			close_sound.play()
		# Закрывается чуть быстрее и жёстче, без отскока
		current_tween.set_trans(Tween.TRANS_CUBIC)
		current_tween.set_ease(Tween.EASE_OUT)
		current_tween.tween_property(self, "position", target_pos, close_duration)

func _unhandled_input(event: InputEvent) -> void:
	if toggle_action != &"" and event.is_action_pressed(toggle_action):
		toggle()
		get_viewport().set_input_as_handled()
