class_name DocumentPhoto
extends Control

const SIZE_PASSPORT := Vector2i(40, 48)
const SIZE_ID := Vector2i(32, 38)

const PALETTE_SHADER := preload("res://faces/portrait_palette.gdshader")
const PAPER_SHADER := preload("res://faces/document_photo.gdshader")

const SHADER_PARAMS: Array[StringName] = [
	&"parts_mask",
	&"part_mode",
	&"use_recolor",
	&"cheeks_color",
	&"skin_color",
	&"hair_color",
	&"cloth_light_color",
	&"cloth_dark_color",
]

@export var native_size: Vector2i = SIZE_PASSPORT:
	set(value):
		native_size = value
		_update_layout()

@export_range(1, 6, 1) var preview_zoom: int = 3:
	set(value):
		preview_zoom = maxi(value, 1)
		_update_layout()

@export var base_crop_zoom: float = 0.44
@export var frame_offset_y: float = 1.5
@export var use_paper_filter: bool = true:
	set(value):
		use_paper_filter = value
		if _paper_mat != null:
			_paper_mat.set_shader_parameter("use_paper_filter", use_paper_filter)

var _viewport: SubViewport
var _rig: Node2D
var _clone_passenger: Node2D
var _clone_layers: Dictionary = {}
var _display: TextureRect
var _paper_mat: ShaderMaterial

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_internal_nodes()
	_update_layout()

func _build_internal_nodes() -> void:
	if _viewport != null:
		return

	_viewport = SubViewport.new()
	_viewport.size = native_size
	_viewport.transparent_bg = true
	_viewport.world_2d = World2D.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_viewport)

	_rig = Node2D.new()
	_rig.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_viewport.add_child(_rig)

	_clone_passenger = Node2D.new()
	_clone_passenger.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_clone_passenger.position = Vector2(-75.0, -60.0)
	_rig.add_child(_clone_passenger)

	for layer_name: String in ["Body", "Head", "NoseMouth", "Eyes"]:
		var spr := Sprite2D.new()
		spr.name = layer_name
		spr.centered = false
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var mat := ShaderMaterial.new()
		mat.shader = PALETTE_SHADER
		spr.material = mat
		_clone_passenger.add_child(spr)
		_clone_layers[layer_name] = spr

	_paper_mat = ShaderMaterial.new()
	_paper_mat.shader = PAPER_SHADER
	_paper_mat.set_shader_parameter("use_paper_filter", use_paper_filter)

	_display = TextureRect.new()
	_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_SCALE
	_display.material = _paper_mat
	_display.texture = _viewport.get_texture()
	add_child(_display)

func _update_layout() -> void:
	var target_px := Vector2(native_size * preview_zoom)
	custom_minimum_size = target_px
	size = target_px

	if _viewport == null:
		return

	_viewport.size = native_size
	_display.position = Vector2.ZERO
	_display.size = target_px

	var height_ratio: float = float(native_size.y) / 48.0
	var z: float = base_crop_zoom * height_ratio
	_rig.scale = Vector2(z, z)
	_rig.position = Vector2(float(native_size.x) * 0.5, float(native_size.y) * 0.5 + frame_offset_y * height_ratio)

func set_preset_passport() -> void:
	native_size = SIZE_PASSPORT

func set_preset_id() -> void:
	native_size = SIZE_ID

func sync_from_passenger(src_passenger: Node2D) -> void:
	if _viewport == null:
		_build_internal_nodes()
	if not is_instance_valid(src_passenger):
		return

	var mirrored: bool = src_passenger.scale.x < 0.0
	_clone_passenger.scale = Vector2(-1.0 if mirrored else 1.0, 1.0)
	_clone_passenger.position = Vector2(75.0 if mirrored else -75.0, -60.0)

	for layer_name: String in ["Body", "Head", "NoseMouth", "Eyes"]:
		var src := src_passenger.get_node_or_null(layer_name) as Sprite2D
		var dst := _clone_layers.get(layer_name) as Sprite2D
		if src == null or dst == null:
			continue

		dst.visible = src.visible
		dst.texture = src.texture
		dst.region_enabled = src.region_enabled
		dst.region_rect = src.region_rect
		dst.position = src.position

		var src_mat := src.material as ShaderMaterial
		var dst_mat := dst.material as ShaderMaterial
		if src_mat != null and dst_mat != null:
			for param: StringName in SHADER_PARAMS:
				dst_mat.set_shader_parameter(param, src_mat.get_shader_parameter(param))
			dst_mat.set_shader_parameter(&"walk_monotone_mix", 0.0)
			dst_mat.set_shader_parameter(&"use_shutter_cut", false)
