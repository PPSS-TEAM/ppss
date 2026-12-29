extends ColorRect

func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)

func _on_visibility_changed() -> void:
	if visible:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null:
			focus_owner.release_focus()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and not event.is_action("speech"):
		get_viewport().set_input_as_handled()
