extends Control

@export_file("*.tscn") var work_scene: String = "res://main.tscn"
@export var click_delay: float = 0.35 # Задержка перед затемнением, как в меню

@onready var timeline_bar: HBoxContainer = $NewspaperArea/TimelineBar
@onready var newspaper_image: TextureRect = $NewspaperArea/NewspaperImage
@onready var work_button: BaseButton = $NewspaperArea/WalkToWork/WalkToWork

var _is_starting: bool = false

func _ready() -> void:
	if BackgroundMusic.has_method("play_theme"):
		BackgroundMusic.play_theme()

	work_button.pressed.connect(_on_work_button_pressed)
	_refresh_view()

func _refresh_view() -> void:
	newspaper_image.texture = GameState.get_newspaper_texture()
	_build_timeline()

func _build_timeline() -> void:
	for child in timeline_bar.get_children():
		child.queue_free()

	for day_num: int in range(1, GameState.max_days + 1):
		var btn := Button.new()
		var cfg: Dictionary = GameState.days_config.get(day_num, {})
		btn.text = String(cfg.get("short_date", "ДЕНЬ %d" % day_num))
		btn.disabled = day_num > GameState.max_unlocked_day

		if day_num == GameState.current_day:
			btn.modulate = Color(1.0, 0.85, 1.0)

		btn.pressed.connect(func() -> void:
			if GameState.select_day_from_timeline(day_num):
				_refresh_view()
		)
		timeline_bar.add_child(btn)

func _on_work_button_pressed() -> void:
	if _is_starting:
		return
	_is_starting = true

	if work_button is TextureButton:
		var tex_btn := work_button as TextureButton
		if tex_btn.texture_pressed:
			tex_btn.texture_disabled = tex_btn.texture_pressed
	work_button.disabled = true

	if click_delay > 0.0:
		await get_tree().create_timer(click_delay).timeout

	SceneTransition.change_scene(work_scene, 0.8, 0.3)
