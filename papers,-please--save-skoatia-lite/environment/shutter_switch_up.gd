extends TextureButton

@export var shutter: Node2D
@export var click_sound: AudioStreamPlayer
@export var open_sound: AudioStreamPlayer
@export var close_sound: AudioStreamPlayer
@export var open_duration: float = 0.85
@export var close_duration: float = 0.45

var current_tween: Tween

func _on_toggled(toggled_on: bool) -> void:
	if click_sound:
		click_sound.play()

	if toggled_on:
		if close_sound:
			close_sound.stop()
		if open_sound:
			open_sound.play()
	else:
		if open_sound:
			open_sound.stop()
		if close_sound:
			close_sound.play()

	if shutter and shutter.has_method("set_open_progress"):
		if current_tween and current_tween.is_running():
			current_tween.kill()

		var target := 1.0 if toggled_on else 0.0
		var time := open_duration if toggled_on else close_duration
		
		current_tween = create_tween()
		if toggled_on:
			current_tween.set_trans(Tween.TRANS_SINE)
			current_tween.set_ease(Tween.EASE_IN_OUT)
		else:
			current_tween.set_trans(Tween.TRANS_QUAD)
			current_tween.set_ease(Tween.EASE_IN)

		current_tween.tween_method(shutter.set_open_progress, shutter.progress, target, time)
