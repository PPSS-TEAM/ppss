extends AnimatedSprite2D

@export var sheet_texture: Texture2D
@export_file("*.xml") var atlas_xml_path: String
@export var default_fps: float = 8.0

func _ready() -> void:
	if sheet_texture and atlas_xml_path != "":
		sprite_frames = _build_sprite_frames(sheet_texture, atlas_xml_path)

func _build_sprite_frames(texture: Texture2D, xml_path: String) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	
	var parser := XMLParser.new()
	if parser.open(xml_path) != OK:
		push_error("Не удалось открыть XML: " + xml_path)
		return frames

	# Убирает номер кадра в конце имени ("Man0-WalkH 1" -> "Man0-WalkH")
	var strip_index := RegEx.create_from_string("[\\s-]?\\d+$")

	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT and parser.get_node_name() == "SubTexture":
			var raw_name := parser.get_named_attribute_value_safe("name")
			var x := parser.get_named_attribute_value_safe("x").to_int()
			var y := parser.get_named_attribute_value_safe("y").to_int()
			var w := parser.get_named_attribute_value_safe("width").to_int()
			var h := parser.get_named_attribute_value_safe("height").to_int()

			var anim_name := strip_index.sub(raw_name, "", false)
			if not frames.has_animation(anim_name):
				frames.add_animation(anim_name)
				frames.set_animation_speed(anim_name, default_fps)
				frames.set_animation_loop(anim_name, true)

			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(x, y, w, h)
			frames.add_frame(anim_name, atlas)

	return frames
