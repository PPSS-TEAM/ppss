extends Node2D

const DONOR_W := 150
const DONOR_H := 120
const RULES_VERSION := 2

@export_dir var faces_dir: String = "res://faces"
@export_file("*.json") var rules_file_path: String = "res://faces/face_rules.json"

@export_group("Палитры цветов")
@export var use_recolor: bool = true
@export var common_palettes: Array[PersonPalette] = []
@export var exclusive_palettes: Array[PersonPalette] = []
@export var mix_face_and_clothes: bool = true

@export_group("Общие поправки слоёв")
@export var head_offset := Vector2.ZERO
@export var mouth_offset := Vector2.ZERO
@export var eyes_offset := Vector2.ZERO

@onready var body_sprite: Sprite2D = $Body
@onready var head_sprite: Sprite2D = $Head
@onready var mouth_sprite: Sprite2D = $NoseMouth
@onready var eyes_sprite: Sprite2D = $Eyes

var rules: Dictionary = {}
var _available_sheets: Dictionary = {"m": [], "f": []} # Все найденные пары Sheet+Mask на диске
var _loaded_sheets: Dictionary = {"m": {}, "f": {}}    # Кэш уже отсканированных листов
var _donor_by_key: Dictionary = {"m": {}, "f": {}}     # "sheet_cell" -> словарь донора
var _materials: Dictionary = {}

func _ready() -> void:
	_setup_materials()
	_ensure_fallback_palettes()
	rescan_sheets()
	load_rules()
	_preload_enabled_sheets()

func _setup_materials() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for spr in [body_sprite, head_sprite, mouth_sprite, eyes_sprite]:
		if spr != null:
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var base_mat := body_sprite.material as ShaderMaterial
	if base_mat == null or base_mat.shader == null:
		var shader_path := "res://portrait_palette.gdshader"
		if not ResourceLoader.exists(shader_path):
			shader_path = "res://faces/portrait_palette.gdshader"
		var shader := load(shader_path) as Shader
		if shader == null:
			push_warning("Passenger: не найден portrait_palette.gdshader!")
			return
		base_mat = ShaderMaterial.new()
		base_mat.shader = shader
		body_sprite.material = base_mat

	var map := {
		"body":  [body_sprite, 0],
		"head":  [head_sprite, 1],
		"eyes":  [eyes_sprite, 2],
		"mouth": [mouth_sprite, 3],
	}

	for key in map.keys():
		var sprite: Sprite2D = map[key][0]
		var mode: int = map[key][1]
		var mat := base_mat.duplicate() as ShaderMaterial
		mat.set_shader_parameter("part_mode", mode)
		sprite.material = mat
		_materials[key] = mat

# --- ЗАПАСНЫЕ ПАЛИТРЫ В КОДЕ ---

func _is_valid_palette(p: PersonPalette) -> bool:
	if p == null:
		return false
	if p.hair == Color.BLACK and p.skin == Color.BLACK and p.cheeks == Color.BLACK:
		return false
	return true

func _ensure_fallback_palettes() -> void:
	var clean_common: Array[PersonPalette] = []
	for p in common_palettes:
		if _is_valid_palette(p):
			clean_common.append(p)
	if clean_common.is_empty():
		clean_common = _build_default_common_palettes()
	common_palettes = clean_common

	var clean_excl: Array[PersonPalette] = []
	for p in exclusive_palettes:
		if _is_valid_palette(p):
			clean_excl.append(p)
	if clean_excl.is_empty():
		clean_excl = _build_default_exclusive_palettes()
	exclusive_palettes = clean_excl

func _build_default_common_palettes() -> Array[PersonPalette]:
	return [
		_make_palette("Arstotzka", "3B493E", "848E70", "DFDAB7", "8B2823", "521916"),
		_make_palette("Тёплая обычная", "4A3528", "C99B7B", "E8C7A8", "6E5748", "3B2F28"),
		_make_palette("Светлая / тёмный костюм", "2B2624", "D4B299", "F0D7C0", "4E5B69", "283038"),
		_make_palette("Смуглая / зелёная куртка", "291E19", "9C7254", "BF9675", "556B4E", "2E3B2B"),
		_make_palette("Северная / синяя форма", "635E5A", "E3C5AF", "F7E3D4", "394E66", "202D3D"),
	]

func _build_default_exclusive_palettes() -> Array[PersonPalette]:
	return [
		_make_palette("Special_Cold", "3C314F", "8A85A6", "B8DFEB", "4F4F4F", "242424"),
		_make_palette("Special_Gold", "2E2118", "D9A773", "F5D7B0", "8C6226", "4D3412"),
	]

func _make_palette(
	p_name: String,
	p_hair: String,
	p_skin: String,
	p_cheeks: String,
	p_clothes_light: String,
	p_clothes_dark: String
) -> PersonPalette:
	var p := PersonPalette.new()
	p.palette_name = p_name
	p.hair = Color(p_hair)
	p.skin = Color(p_skin)
	p.cheeks = Color(p_cheeks)
	p.clothes_light = Color(p_clothes_light)
	p.clothes_dark = Color(p_clothes_dark)
	return p

# --- АВТОПОИСК И ЛЕНИВАЯ ЗАГРУЗКА ЛИСТОВ ---

func rescan_sheets() -> void:
	_loaded_sheets = {"m": {}, "f": {}}
	_donor_by_key = {"m": {}, "f": {}}
	_available_sheets["m"] = _discover_sheet_indices("m")
	_available_sheets["f"] = _discover_sheet_indices("f")

func _discover_sheet_indices(gender: String) -> Array[int]:
	var prefix := "M" if gender == "m" else "F"
	var found_map: Dictionary = {}

	var dir := DirAccess.open(faces_dir)
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir():
				var clean := fname
				if clean.ends_with(".import"):
					clean = clean.substr(0, clean.length() - 7)
				var head_str := "Sheet" + prefix
				if clean.begins_with(head_str) and clean.ends_with(".png"):
					var mid := clean.substr(head_str.length(), clean.length() - head_str.length() - 4)
					if mid.is_valid_int():
						var idx := int(mid)
						var sheet_path := "%s/Sheet%s%d.png" % [faces_dir, prefix, idx]
						var mask_path := "%s/Sheet%s%dp.png" % [faces_dir, prefix, idx]
						if ResourceLoader.exists(sheet_path) and ResourceLoader.exists(mask_path):
							found_map[idx] = true
			fname = dir.get_next()
		dir.list_dir_end()

	# Страховка для экспортированного билда, если DirAccess скрыл файлы
	if found_map.is_empty():
		for idx in range(32):
			var sheet_path := "%s/Sheet%s%d.png" % [faces_dir, prefix, idx]
			var mask_path := "%s/Sheet%s%dp.png" % [faces_dir, prefix, idx]
			if ResourceLoader.exists(sheet_path) and ResourceLoader.exists(mask_path):
				found_map[idx] = true

	var indices: Array[int] = []
	for k in found_map.keys():
		indices.append(int(k))
	indices.sort()
	return indices

func get_available_sheets(gender: String) -> Array[int]:
	var arr: Array[int] = []
	for idx in _available_sheets.get(gender, []):
		arr.append(int(idx))
	return arr

func _ensure_sheet_loaded(gender: String, sheet_idx: int) -> bool:
	var loaded_map: Dictionary = _loaded_sheets.get(gender, {})
	if loaded_map.has(sheet_idx):
		return true

	var prefix := "M" if gender == "m" else "F"
	var sheet_path := "%s/Sheet%s%d.png" % [faces_dir, prefix, sheet_idx]
	var mask_path := "%s/Sheet%s%dp.png" % [faces_dir, prefix, sheet_idx]
	if not ResourceLoader.exists(sheet_path) or not ResourceLoader.exists(mask_path):
		return false

	var sheet_tex := load(sheet_path) as Texture2D
	var mask_tex := load(mask_path) as Texture2D
	if sheet_tex == null or mask_tex == null:
		return false

	var anchors := _scan_mask_anchors(mask_tex)
	var keys_in_sheet: Array[String] = []
	for cell_idx in range(anchors.size()):
		var d_key := "%d_%d" % [sheet_idx, cell_idx]
		var donor_info := {
			"key":       d_key,
			"sheet_idx": sheet_idx,
			"cell_idx":  cell_idx,
			"sheet_tex": sheet_tex,
			"mask_tex":  mask_tex,
			"red":       anchors[cell_idx]["red"],
			"blue":      anchors[cell_idx]["blue"],
			"green":     anchors[cell_idx]["green"],
		}
		_donor_by_key[gender][d_key] = donor_info
		keys_in_sheet.append(d_key)

	loaded_map[sheet_idx] = keys_in_sheet
	return true

func load_all_discovered_sheets(gender: String = "") -> void:
	var genders: Array[String] = ["m", "f"]
	if gender == "m" or gender == "f":
		genders = [gender]
	for g in genders:
		for sheet_idx in get_available_sheets(g):
			_ensure_sheet_loaded(g, sheet_idx)

func _preload_enabled_sheets() -> void:
	for gender in ["m", "f"]:
		var enabled := get_enabled_sheets(gender)
		for sheet_idx in enabled:
			_ensure_sheet_loaded(gender, sheet_idx)

func get_donor_keys(gender: String, sheets_filter: Array[int] = []) -> Array[String]:
	var target_sheets: Array[int] = []
	if sheets_filter.is_empty():
		target_sheets = get_available_sheets(gender)
	else:
		target_sheets = sheets_filter.duplicate()
		target_sheets.sort()

	var out: Array[String] = []
	for sheet_idx in target_sheets:
		if _ensure_sheet_loaded(gender, sheet_idx):
			var sheet_keys: Array = _loaded_sheets[gender][sheet_idx]
			for k in sheet_keys:
				out.append(str(k))
	_sort_donor_keys(out)
	return out

func get_exclusive_palette_names() -> Array[String]:
	_ensure_fallback_palettes()
	var names: Array[String] = []
	for p in exclusive_palettes:
		if p != null and p.palette_name != "":
			names.append(p.palette_name)
	return names

# --- ПРАВИЛА И JSON (ВЕРСИЯ 2: ЧЁРНЫЕ СПИСКИ + ЭКСКЛЮЗИВЫ + БЭКАП) ---

func _default_head_rule() -> Dictionary:
	return {
		"only_own_body":  false,
		"only_own_eyes":  false,
		"only_own_mouth": false,
		"blocked_bodies": [] as Array[String],
		"blocked_eyes":   [] as Array[String],
		"blocked_mouths": [] as Array[String],
		"head_offsets":   {},
		"eyes_offsets":   {},
		"mouth_offsets":  {},
	}

func load_rules() -> bool:
	var loaded_ok := false
	var raw: Dictionary = {}

	if FileAccess.file_exists(rules_file_path):
		var file := FileAccess.open(rules_file_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				raw = parsed
				loaded_ok = true

	var file_version: int = int(raw.get("version", 1))
	rules = {}

	for gender in ["m", "f"]:
		var g_raw: Dictionary = raw.get(gender, {})
		var excl_heads: Array[String]  = _to_key_array(g_raw.get("exclusive_heads", []))
		var excl_bodies: Array[String] = _to_key_array(g_raw.get("exclusive_bodies", []))
		var excl_eyes: Array[String]   = _to_key_array(g_raw.get("exclusive_eyes", []))
		var excl_mouths: Array[String] = _to_key_array(g_raw.get("exclusive_mouths", []))
		var heads_raw: Dictionary = g_raw.get("heads", {})
		var heads: Dictionary = {}

		var v1_universe: Array[String] = []
		if file_version < 2:
			var seen: Dictionary = {}
			for rk in heads_raw.keys():
				seen[_normalize_donor_key(rk)] = true
			for k in seen.keys():
				v1_universe.append(str(k))
			_sort_donor_keys(v1_universe)

		for raw_k in heads_raw.keys():
			var d_key := _normalize_donor_key(raw_k)
			var h_raw: Dictionary = heads_raw[raw_k]
			var is_v2_entry: bool = (file_version >= 2) or h_raw.has("blocked_bodies") or h_raw.has("blocked_eyes") or h_raw.has("blocked_mouths")

			var blocked_bodies: Array[String] = []
			var blocked_eyes: Array[String] = []
			var blocked_mouths: Array[String] = []

			if is_v2_entry:
				blocked_bodies = _to_key_array(h_raw.get("blocked_bodies", []))
				blocked_eyes   = _to_key_array(h_raw.get("blocked_eyes", []))
				blocked_mouths = _to_key_array(h_raw.get("blocked_mouths", []))
			else:
				blocked_bodies = _invert_allowed_to_blocked(h_raw.get("allowed_bodies", v1_universe), v1_universe)
				blocked_eyes   = _invert_allowed_to_blocked(h_raw.get("allowed_eyes", v1_universe), v1_universe)
				blocked_mouths = _invert_allowed_to_blocked(h_raw.get("allowed_mouths", v1_universe), v1_universe)

			heads[d_key] = {
				"only_own_body":  bool(h_raw.get("only_own_body", false)),
				"only_own_eyes":  bool(h_raw.get("only_own_eyes", false)),
				"only_own_mouth": bool(h_raw.get("only_own_mouth", false)),
				"blocked_bodies": blocked_bodies,
				"blocked_eyes":   blocked_eyes,
				"blocked_mouths": blocked_mouths,
				"head_offsets":   _deserialize_offsets(h_raw.get("head_offsets", {})),
				"eyes_offsets":   _deserialize_offsets(h_raw.get("eyes_offsets", {})),
				"mouth_offsets":  _deserialize_offsets(h_raw.get("mouth_offsets", {})),
			}

		var enabled_sheets: Array[int] = []
		if g_raw.has("enabled_sheets"):
			for s in g_raw.get("enabled_sheets", []):
				var si := int(round(float(s)))
				if not (si in enabled_sheets):
					enabled_sheets.append(si)
		else:
			var from_heads: Dictionary = {}
			for dk in heads.keys():
				from_heads[_sheet_idx_from_key(str(dk))] = true
			for si in from_heads.keys():
				enabled_sheets.append(int(si))
			if enabled_sheets.is_empty():
				var avail := get_available_sheets(gender)
				if not avail.is_empty():
					enabled_sheets.append(avail[0])
		enabled_sheets.sort()

		rules[gender] = {
			"enabled_sheets":   enabled_sheets,
			"exclusive_heads":  excl_heads,
			"exclusive_bodies": excl_bodies,
			"exclusive_eyes":   excl_eyes,
			"exclusive_mouths": excl_mouths,
			"heads":            heads,
		}

	return loaded_ok

func save_rules() -> bool:
	if rules.is_empty():
		load_rules()

	if FileAccess.file_exists(rules_file_path):
		var old_file := FileAccess.open(rules_file_path, FileAccess.READ)
		if old_file != null:
			var old_text := old_file.get_as_text()
			old_file.close()
			var bak_file := FileAccess.open(rules_file_path + ".bak", FileAccess.WRITE)
			if bak_file != null:
				bak_file.store_string(old_text)
				bak_file.close()

	var serializable: Dictionary = {
		"version": RULES_VERSION,
	}

	for gender in ["m", "f"]:
		var g_data: Dictionary = rules.get(gender, {})
		var heads_out: Dictionary = {}
		var heads_in: Dictionary = g_data.get("heads", {})
		var sorted_keys: Array[String] = []
		for k in heads_in.keys():
			sorted_keys.append(_normalize_donor_key(k))
		_sort_donor_keys(sorted_keys)

		for d_key in sorted_keys:
			var h: Dictionary = heads_in.get(d_key, _default_head_rule())
			var h_off := _serialize_offsets(h.get("head_offsets", {}))
			var e_off := _serialize_offsets(h.get("eyes_offsets", {}))
			var m_off := _serialize_offsets(h.get("mouth_offsets", {}))
			var b_bodies: Array[String] = _to_key_array(h.get("blocked_bodies", []))
			var b_eyes: Array[String]   = _to_key_array(h.get("blocked_eyes", []))
			var b_mouths: Array[String] = _to_key_array(h.get("blocked_mouths", []))
			var only_own_b: bool        = bool(h.get("only_own_body", false))
			var only_own_e: bool        = bool(h.get("only_own_eyes", false))
			var only_own_m: bool        = bool(h.get("only_own_mouth", false))

			if only_own_b or only_own_e or only_own_m \
				or not b_bodies.is_empty() or not b_eyes.is_empty() or not b_mouths.is_empty() \
				or not h_off.is_empty() or not e_off.is_empty() or not m_off.is_empty():
				heads_out[d_key] = {
					"only_own_body":  only_own_b,
					"only_own_eyes":  only_own_e,
					"only_own_mouth": only_own_m,
					"blocked_bodies": b_bodies,
					"blocked_eyes":   b_eyes,
					"blocked_mouths": b_mouths,
					"head_offsets":   h_off,
					"eyes_offsets":   e_off,
					"mouth_offsets":  m_off,
				}

		var enabled: Array[int] = []
		for s in g_data.get("enabled_sheets", []):
			var si := int(s)
			if not (si in enabled):
				enabled.append(si)
		enabled.sort()

		serializable[gender] = {
			"enabled_sheets":   enabled,
			"exclusive_heads":  _to_key_array(g_data.get("exclusive_heads", [])),
			"exclusive_bodies": _to_key_array(g_data.get("exclusive_bodies", [])),
			"exclusive_eyes":   _to_key_array(g_data.get("exclusive_eyes", [])),
			"exclusive_mouths": _to_key_array(g_data.get("exclusive_mouths", [])),
			"heads":            heads_out,
		}

	var file := FileAccess.open(rules_file_path, FileAccess.WRITE)
	if file == null:
		push_error("Passenger: не удалось сохранить %s" % rules_file_path)
		return false

	file.store_string(JSON.stringify(serializable, "\t"))
	file.close()
	return true

func _invert_allowed_to_blocked(allowed_raw: Variant, universe: Array[String]) -> Array[String]:
	var allowed: Array[String] = _to_key_array(allowed_raw if allowed_raw is Array else [])
	var blocked: Array[String] = []
	for k in universe:
		if not (k in allowed):
			blocked.append(k)
	_sort_donor_keys(blocked)
	return blocked

func _normalize_donor_key(val: Variant) -> String:
	if val is int:
		return "0_%d" % val
	if val is float:
		return "0_%d" % int(round(val))
	var s := str(val).strip_edges()
	if "_" in s:
		var parts := s.split("_")
		if parts.size() >= 2 and parts[0].is_valid_float() and parts[1].is_valid_float():
			return "%d_%d" % [int(round(parts[0].to_float())), int(round(parts[1].to_float()))]
		return s
	if s.is_valid_float():
		return "0_%d" % int(round(s.to_float()))
	return "0_" + s

func _sheet_idx_from_key(d_key: String) -> int:
	var parts := d_key.split("_")
	if parts.size() >= 1 and parts[0].is_valid_int():
		return int(parts[0])
	return 0

func _sort_donor_keys(arr: Array) -> void:
	arr.sort_custom(func(a: Variant, b: Variant) -> bool:
		var pa := str(a).split("_")
		var pb := str(b).split("_")
		var sa := int(pa[0]) if pa.size() > 0 else 0
		var sb := int(pb[0]) if pb.size() > 0 else 0
		if sa != sb:
			return sa < sb
		var ca := int(pa[1]) if pa.size() > 1 else 0
		var cb := int(pb[1]) if pb.size() > 1 else 0
		return ca < cb
	)

func _to_key_array(arr: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (arr is Array):
		return out
	for v in arr:
		var k := _normalize_donor_key(v)
		if not (k in out):
			out.append(k)
	_sort_donor_keys(out)
	return out

func _serialize_offsets(dict: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array[String] = []
	for k in dict.keys():
		keys.append(_normalize_donor_key(k))
	_sort_donor_keys(keys)
	for nk in keys:
		var raw_val: Variant = dict.get(nk, Vector2.ZERO)
		if raw_val is Vector2:
			var v: Vector2 = raw_val
			if v != Vector2.ZERO:
				out[nk] = [int(round(v.x)), int(round(v.y))]
	return out

func _deserialize_offsets(dict: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (dict is Dictionary):
		return out
	for k in dict.keys():
		var val: Variant = dict[k]
		var nk := _normalize_donor_key(k)
		if val is Array and val.size() >= 2:
			var v := Vector2(float(val[0]), float(val[1])).round()
			if v != Vector2.ZERO:
				out[nk] = v
		elif val is Vector2 and val != Vector2.ZERO:
			out[nk] = val.round()
	return out

func _blocked_key(part_type: String) -> String:
	match part_type:
		"body":  return "blocked_bodies"
		"eyes":  return "blocked_eyes"
		"mouth": return "blocked_mouths"
	return ""

func _exclusive_key(part_type: String) -> String:
	match part_type:
		"head":  return "exclusive_heads"
		"body":  return "exclusive_bodies"
		"eyes":  return "exclusive_eyes"
		"mouth": return "exclusive_mouths"
	return ""

func _only_own_key(part_type: String) -> String:
	match part_type:
		"body":  return "only_own_body"
		"eyes":  return "only_own_eyes"
		"mouth": return "only_own_mouth"
	return ""

func _offset_key(part_type: String) -> String:
	match part_type:
		"body":  return "head_offsets"
		"eyes":  return "eyes_offsets"
		"mouth": return "mouth_offsets"
	return ""

# --- API ПРАВИЛ ДЛЯ РЕДАКТОРА И ИГРЫ ---

func get_enabled_sheets(gender: String) -> Array[int]:
	if rules.is_empty():
		load_rules()
	var avail := get_available_sheets(gender)
	var out: Array[int] = []
	for s in rules.get(gender, {}).get("enabled_sheets", []):
		var si := int(s)
		if (si in avail) and not (si in out):
			out.append(si)
	out.sort()
	return out

func is_sheet_enabled(gender: String, sheet_idx: int) -> bool:
	if rules.is_empty():
		load_rules()
	var arr: Array = rules.get(gender, {}).get("enabled_sheets", [])
	return sheet_idx in arr

func set_sheet_enabled(gender: String, sheet_idx: int, enabled: bool) -> void:
	if rules.is_empty():
		load_rules()
	var arr: Array = rules[gender]["enabled_sheets"]
	if enabled:
		if not (sheet_idx in arr):
			arr.append(sheet_idx)
			arr.sort()
	else:
		arr.erase(sheet_idx)

func get_head_rule(gender: String, head_key: String) -> Dictionary:
	if rules.is_empty():
		load_rules()
	var nk := _normalize_donor_key(head_key)
	var heads: Dictionary = rules.get(gender, {}).get("heads", {})
	if not heads.has(nk):
		heads[nk] = _default_head_rule()
	return heads[nk]

func is_head_only_own_part(gender: String, head_key: String, part_type: String) -> bool:
	var k := _only_own_key(part_type)
	if k.is_empty():
		return false
	return bool(get_head_rule(gender, head_key).get(k, false))

func set_head_only_own_part(gender: String, head_key: String, part_type: String, only_own: bool) -> void:
	var k := _only_own_key(part_type)
	if k.is_empty():
		return
	var rule := get_head_rule(gender, head_key)
	rule[k] = only_own

func is_head_only_own_body(gender: String, head_key: String) -> bool:
	return is_head_only_own_part(gender, head_key, "body")

func set_head_only_own_body(gender: String, head_key: String, only_own: bool) -> void:
	set_head_only_own_part(gender, head_key, "body", only_own)

func is_part_exclusive(gender: String, part_type: String, part_key: String) -> bool:
	if rules.is_empty():
		load_rules()
	var e_key := _exclusive_key(part_type)
	if e_key.is_empty():
		return false
	var excl: Array = rules.get(gender, {}).get(e_key, [])
	return _normalize_donor_key(part_key) in excl

func set_part_exclusive(gender: String, part_type: String, part_key: String, exclusive: bool) -> void:
	if rules.is_empty():
		load_rules()
	var e_key := _exclusive_key(part_type)
	if e_key.is_empty():
		return
	var g_dict: Dictionary = rules[gender]
	if not g_dict.has(e_key):
		g_dict[e_key] = [] as Array[String]
	var excl: Array = g_dict[e_key]
	var nk := _normalize_donor_key(part_key)
	if exclusive:
		if not (nk in excl):
			excl.append(nk)
			_sort_donor_keys(excl)
	else:
		excl.erase(nk)

func is_head_exclusive(gender: String, head_key: String) -> bool:
	return is_part_exclusive(gender, "head", head_key)

func set_head_exclusive(gender: String, head_key: String, exclusive: bool) -> void:
	set_part_exclusive(gender, "head", head_key, exclusive)

func is_body_exclusive(gender: String, body_key: String) -> bool:
	return is_part_exclusive(gender, "body", body_key)

func set_body_exclusive(gender: String, body_key: String, exclusive: bool) -> void:
	set_part_exclusive(gender, "body", body_key, exclusive)

func is_eyes_exclusive(gender: String, eyes_key: String) -> bool:
	return is_part_exclusive(gender, "eyes", eyes_key)

func set_eyes_exclusive(gender: String, eyes_key: String, exclusive: bool) -> void:
	set_part_exclusive(gender, "eyes", eyes_key, exclusive)

func is_mouth_exclusive(gender: String, mouth_key: String) -> bool:
	return is_part_exclusive(gender, "mouth", mouth_key)

func set_mouth_exclusive(gender: String, mouth_key: String, exclusive: bool) -> void:
	set_part_exclusive(gender, "mouth", mouth_key, exclusive)

func is_part_allowed(gender: String, head_key: String, part_type: String, part_key: String) -> bool:
	var rule := get_head_rule(gender, head_key)
	var blocked: Array = rule.get(_blocked_key(part_type), [])
	return not (_normalize_donor_key(part_key) in blocked)

func set_part_allowed(gender: String, head_key: String, part_type: String, part_key: String, allowed: bool) -> void:
	var rule := get_head_rule(gender, head_key)
	var blocked: Array = rule[_blocked_key(part_type)]
	var nk := _normalize_donor_key(part_key)
	if allowed:
		blocked.erase(nk)
	else:
		if not (nk in blocked):
			blocked.append(nk)
			_sort_donor_keys(blocked)

func get_pair_offset(gender: String, head_key: String, part_type: String, part_key: String) -> Vector2:
	var rule := get_head_rule(gender, head_key)
	var offsets: Dictionary = rule.get(_offset_key(part_type), {})
	var val: Variant = offsets.get(_normalize_donor_key(part_key), Vector2.ZERO)
	return val if val is Vector2 else Vector2.ZERO

func set_pair_offset(gender: String, head_key: String, part_type: String, part_key: String, offset: Vector2) -> void:
	var rule := get_head_rule(gender, head_key)
	var offsets: Dictionary = rule[_offset_key(part_type)]
	var nk := _normalize_donor_key(part_key)
	var rounded := offset.round()
	if rounded == Vector2.ZERO:
		offsets.erase(nk)
	else:
		offsets[nk] = rounded

# --- СКАНИРОВАНИЕ МАСОК И ГЕНЕРАЦИЯ ---

func _scan_mask_anchors(mask_tex: Texture2D) -> Array:
	var img := mask_tex.get_image()
	if img == null:
		return []
	if img.is_compressed():
		img.decompress()

	var cols := maxi(1, floori(float(img.get_width()) / float(DONOR_W)))
	var rows := maxi(1, floori(float(img.get_height()) / float(DONOR_H)))
	var total := cols * rows

	var result := []
	for cell_idx in range(total):
		var ox := (cell_idx % cols) * DONOR_W
		var oy := floori(float(cell_idx) / float(cols)) * DONOR_H

		var red_sum := Vector2.ZERO
		var red_count := 0
		var blue_sum := Vector2.ZERO
		var blue_count := 0
		var green_sum := Vector2.ZERO
		var green_count := 0

		var red_anchor := Vector2.ZERO
		var has_red_anchor := false
		var blue_anchor := Vector2.ZERO
		var has_blue_anchor := false

		for y in range(DONOR_H):
			for x in range(DONOR_W):
				var c := img.get_pixel(ox + x, oy + y)
				if c.a < 0.5:
					continue

				if c.r > 0.4 and c.g < 0.25 and c.b < 0.25:
					red_sum += Vector2(x, y)
					red_count += 1
				elif c.b > 0.3 and c.r < 0.25 and c.g < 0.25:
					blue_sum += Vector2(x, y)
					blue_count += 1
				elif c.g > 0.4 and c.r < 0.25 and c.b < 0.25:
					green_sum += Vector2(x, y)
					green_count += 1
				elif c.r > 0.8 and c.g > 0.8 and c.b > 0.8:
					if x > 0 and x < DONOR_W - 1:
						var cl := img.get_pixel(ox + x - 1, oy + y)
						var cr := img.get_pixel(ox + x + 1, oy + y)
						if cl.r > 0.4 and cl.g < 0.25 and cr.r > 0.4 and cr.g < 0.25:
							red_anchor = Vector2(x, y)
							has_red_anchor = true
						elif cl.b > 0.3 and cl.r < 0.25 and cr.b > 0.3 and cr.r < 0.25:
							blue_anchor = Vector2(x, y)
							has_blue_anchor = true

		result.append({
			"red":   red_anchor if has_red_anchor else (red_sum / max(red_count, 1)),
			"blue":  blue_anchor if has_blue_anchor else (blue_sum / max(blue_count, 1)),
			"green": green_sum / max(green_count, 1),
		})

	return result

func roll_colors(rng: RandomNumberGenerator = null, exclusive_palette_name: String = "") -> Dictionary:
	_ensure_fallback_palettes()
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var face_pal: PersonPalette = null
	var cloth_pal: PersonPalette = null

	if exclusive_palette_name != "":
		for p in exclusive_palettes:
			if p != null and p.palette_name.nocasecmp_to(exclusive_palette_name) == 0:
				face_pal = p
				cloth_pal = p
				break

	if face_pal == null:
		var face_idx := rng.randi_range(0, common_palettes.size() - 1)
		face_pal = common_palettes[face_idx]
		if mix_face_and_clothes and common_palettes.size() > 1:
			var cloth_candidates: Array[PersonPalette] = []
			for i in range(common_palettes.size()):
				if i != face_idx and common_palettes[i].clothes_light != face_pal.clothes_light:
					cloth_candidates.append(common_palettes[i])
			if cloth_candidates.is_empty():
				for i in range(common_palettes.size()):
					if i != face_idx:
						cloth_candidates.append(common_palettes[i])
			cloth_pal = cloth_candidates[rng.randi_range(0, cloth_candidates.size() - 1)]
		else:
			cloth_pal = face_pal

	return {
		"palette_tag":       exclusive_palette_name if exclusive_palette_name != "" else face_pal.palette_name,
		"cloth_palette_tag": exclusive_palette_name if exclusive_palette_name != "" else cloth_pal.palette_name,
		"cheeks":            face_pal.cheeks,
		"skin":              face_pal.skin,
		"hair":              face_pal.hair,
		"cloth_light":       cloth_pal.clothes_light,
		"cloth_dark":        cloth_pal.clothes_dark,
	}

func _pick_from_pool(rng: RandomNumberGenerator, candidates: Array[String], prefer_sheet: int = -1) -> String:
	if prefer_sheet >= 0:
		var preferred: Array[String] = []
		for k in candidates:
			if _sheet_idx_from_key(k) == prefer_sheet:
				preferred.append(k)
		if not preferred.is_empty():
			return preferred[rng.randi_range(0, preferred.size() - 1)]
	return candidates[rng.randi_range(0, candidates.size() - 1)]

func _collect_valid_parts(gender: String, head_key: String, part_type: String, pool_keys: Array[String]) -> Array[String]:
	if is_head_only_own_part(gender, head_key, part_type):
		return [head_key]

	var e_key := _exclusive_key(part_type)
	var excl: Array = rules.get(gender, {}).get(e_key, [])
	var out: Array[String] = []
	for pk in pool_keys:
		if is_part_allowed(gender, head_key, part_type, pk) and (pk == head_key or not (pk in excl)):
			out.append(pk)
	if out.is_empty():
		out.append(head_key)
	return out

func generate_random(
	gender: String = "m",
	custom_seed: int = -1,
	exclusive_palette_name: String = "",
	sheets_override: Array[int] = [],
	force_include_sheet: int = -1
) -> Dictionary:
	if rules.is_empty():
		load_rules()

	var pool_sheets: Array[int] = []
	if not sheets_override.is_empty():
		pool_sheets = sheets_override.duplicate()
	else:
		pool_sheets = get_enabled_sheets(gender)

	var pool_keys := get_donor_keys(gender, pool_sheets)
	if pool_keys.is_empty():
		push_warning("Passenger: нет загруженных доноров для пола '%s'" % gender)
		return {}

	var rng := RandomNumberGenerator.new()
	if custom_seed >= 0:
		rng.seed = custom_seed
	else:
		rng.randomize()

	var excl_heads: Array = rules.get(gender, {}).get("exclusive_heads", [])
	var head_candidates: Array[String] = []
	for hk in pool_keys:
		if not (hk in excl_heads):
			head_candidates.append(hk)
	if head_candidates.is_empty():
		head_candidates = pool_keys.duplicate()

	var prefer_head := force_include_sheet if (force_include_sheet >= 0 and rng.randi() % 2 == 0) else -1
	var head_key := _pick_from_pool(rng, head_candidates, prefer_head)

	var bodies := _collect_valid_parts(gender, head_key, "body", pool_keys)
	var eyes   := _collect_valid_parts(gender, head_key, "eyes", pool_keys)
	var mouths := _collect_valid_parts(gender, head_key, "mouth", pool_keys)

	var need_force := force_include_sheet >= 0 and _sheet_idx_from_key(head_key) != force_include_sheet
	var forced_slot := rng.randi_range(0, 2) if need_force else -1

	var body_key  := _pick_from_pool(rng, bodies, force_include_sheet if forced_slot == 0 else -1)
	var eyes_key  := _pick_from_pool(rng, eyes,   force_include_sheet if forced_slot == 1 else -1)
	var mouth_key := _pick_from_pool(rng, mouths, force_include_sheet if forced_slot == 2 else -1)

	var appearance := {
		"seed": rng.seed,
		"gender": gender,
		"parts": {
			"body":  body_key,
			"head":  head_key,
			"mouth": mouth_key,
			"eyes":  eyes_key,
		},
		"colors": roll_colors(rng, exclusive_palette_name),
	}

	apply_appearance(appearance)
	return appearance

func apply_appearance(data: Dictionary) -> void:
	if rules.is_empty():
		load_rules()

	var gender: String = str(data.get("gender", "m"))
	var parts: Dictionary = data.get("parts", {})

	var raw_keys: Array[String] = [
		_normalize_donor_key(parts.get("body", "0_0")),
		_normalize_donor_key(parts.get("head", "0_0")),
		_normalize_donor_key(parts.get("mouth", "0_0")),
		_normalize_donor_key(parts.get("eyes", "0_0")),
	]
	for k in raw_keys:
		_ensure_sheet_loaded(gender, _sheet_idx_from_key(k))

	var map: Dictionary = _donor_by_key.get(gender, {})
	if map.is_empty():
		var avail := get_available_sheets(gender)
		if not avail.is_empty():
			_ensure_sheet_loaded(gender, avail[0])
			map = _donor_by_key.get(gender, {})
	if map.is_empty():
		return

	var fallback_key: String = str(map.keys()[0])
	var body_key  := raw_keys[0]
	var head_key  := raw_keys[1]
	var mouth_key := raw_keys[2]
	var eyes_key  := raw_keys[3]

	var d_body: Dictionary  = map.get(body_key, map[fallback_key])
	var d_head: Dictionary  = map.get(head_key, map[fallback_key])
	var d_mouth: Dictionary = map.get(mouth_key, map[fallback_key])
	var d_eyes: Dictionary  = map.get(eyes_key, map[fallback_key])

	var colors: Dictionary = data.get("colors", {})
	var layer_masks := {
		"body":  d_body["mask_tex"],
		"head":  d_head["mask_tex"],
		"mouth": d_mouth["mask_tex"],
		"eyes":  d_eyes["mask_tex"],
	}

	for mat_key in _materials.keys():
		var mat: ShaderMaterial = _materials[mat_key]
		mat.set_shader_parameter("parts_mask", layer_masks[mat_key])
		mat.set_shader_parameter("use_recolor", use_recolor)
		mat.set_shader_parameter("cheeks_color", colors.get("cheeks", Color("dfdab7")))
		mat.set_shader_parameter("skin_color", colors.get("skin", Color("848e70")))
		mat.set_shader_parameter("hair_color", colors.get("hair", Color("3b493e")))
		mat.set_shader_parameter("cloth_light_color", colors.get("cloth_light", Color("8b2823")))
		mat.set_shader_parameter("cloth_dark_color", colors.get("cloth_dark", Color("521916")))

	_set_donor_region(body_sprite, d_body)
	_set_donor_region(head_sprite, d_head)
	_set_donor_region(mouth_sprite, d_mouth)
	_set_donor_region(eyes_sprite, d_eyes)

	var r_head  := get_pair_offset(gender, head_key, "body", body_key)
	var r_eyes  := get_pair_offset(gender, head_key, "eyes", eyes_key)
	var r_mouth := get_pair_offset(gender, head_key, "mouth", mouth_key)

	body_sprite.position = Vector2.ZERO
	head_sprite.position = (d_body["red"] - d_head["red"] + head_offset + r_head).round()
	mouth_sprite.position = (head_sprite.position + d_head["blue"] - d_mouth["blue"] + mouth_offset + r_mouth).round()
	eyes_sprite.position = (head_sprite.position + d_head["green"] - d_eyes["green"] + eyes_offset + r_eyes).round()

func _set_donor_region(sprite: Sprite2D, donor: Dictionary) -> void:
	var cell_idx: int = int(donor["cell_idx"])
	var tex: Texture2D = donor["sheet_tex"]
	var cols := maxi(1, floori(float(tex.get_width()) / float(DONOR_W)))
	var col := cell_idx % cols
	var row := floori(float(cell_idx) / float(cols))
	sprite.texture = tex
	sprite.region_enabled = true
	sprite.region_rect = Rect2(col * DONOR_W, row * DONOR_H, DONOR_W, DONOR_H)
