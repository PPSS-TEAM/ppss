extends RefCounted
class_name NameLoader

const BASE_DIR := "res://data/names/"

var active_lang: String = "ru"
var loaded_from_lang: String = "ru"

var names_m: PackedStringArray = []
var names_f: PackedStringArray = []
var first_m: PackedStringArray = []
var first_f: PackedStringArray = []
var last_names: PackedStringArray = []
var easter_eggs: PackedStringArray = []


func load_for_language(lang_code: String) -> void:
	active_lang = lang_code.strip_edges().to_lower()
	for code in _build_fallback_chain(active_lang):
		var path := BASE_DIR + code + ".json"
		if _try_load_json(path):
			loaded_from_lang = code
			return
	push_warning("NameLoader: не найден рабочий JSON имён в " + BASE_DIR)


func pick_name_parts(sex: String, seed_val: int, full_pool_chance: float = 0.5) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var is_female := sex == "F"
	var full_pool := names_f if is_female else names_m
	var first_pool := first_f if is_female else first_m
	var can_full := not full_pool.is_empty()
	var can_split := not first_pool.is_empty() and not last_names.is_empty()

	if not can_full and not can_split:
		if is_female:
			return pick_name_parts("M", seed_val, full_pool_chance)
		return {"first": "Иван", "last": "Иванов"}

	if can_full and (not can_split or rng.randf() < full_pool_chance):
		var raw := full_pool[rng.randi_range(0, full_pool.size() - 1)]
		return _split_full_name(raw)

	var first := first_pool[rng.randi_range(0, first_pool.size() - 1)]
	var raw_last := last_names[rng.randi_range(0, last_names.size() - 1)]
	return {
		"first": first,
		"last": _resolve_last_name(raw_last, is_female),
	}


static func format_name(parts: Dictionary, surname_first: bool = false) -> String:
	var first := str(parts.get("first", "")).strip_edges()
	var last := str(parts.get("last", "")).strip_edges()
	if last.is_empty():
		return first
	if first.is_empty():
		return last
	return "%s, %s" % [last, first] if surname_first else "%s %s" % [first, last]


func _build_fallback_chain(lang_code: String) -> Array[String]:
	if lang_code == "ru":
		return ["ru"]
	var chain: Array[String] = []
	if not lang_code.is_empty():
		chain.append(lang_code)
	if lang_code != "en":
		chain.append("en")
	chain.append("ru")
	return chain


func _try_load_json(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false

	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	if err != OK:
		push_error("NameLoader: ошибка в %s (строка %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return false
	if not (json.data is Dictionary):
		push_error("NameLoader: корень %s должен быть объектом {}" % path)
		return false

	var data: Dictionary = json.data
	var tmp_m := _to_string_array(data.get("names_m", []))
	var tmp_f := _to_string_array(data.get("names_f", []))
	var tmp_fm := _to_string_array(data.get("first_m", []))
	var tmp_ff := _to_string_array(data.get("first_f", []))
	var tmp_l := _to_string_array(data.get("last", []))
	var tmp_eggs := _to_string_array(data.get("easter_eggs", []))

	if tmp_m.is_empty() and (tmp_fm.is_empty() or tmp_l.is_empty()):
		return false

	names_m = tmp_m
	names_f = tmp_f
	first_m = tmp_fm
	first_f = tmp_ff
	last_names = tmp_l
	easter_eggs = tmp_eggs
	return true


func _split_full_name(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	if s.contains("|"):
		var custom := s.split("|", true, 1)
		return {
			"first": custom[0].strip_edges(),
			"last": custom[1].strip_edges() if custom.size() >= 2 else "",
		}
	var parts := s.rsplit(" ", false, 1)
	if parts.size() >= 2:
		return {"first": parts[0].strip_edges(), "last": parts[1].strip_edges()}
	return {"first": s, "last": ""}


func _resolve_last_name(raw: String, is_female: bool) -> String:
	var parts := raw.split("/", false)
	if parts.is_empty():
		return raw
	if is_female and parts.size() >= 2:
		return parts[1].strip_edges()
	return parts[0].strip_edges()


func _to_string_array(val: Variant) -> PackedStringArray:
	var result := PackedStringArray()
	if not (val is Array):
		return result
	for item in val:
		var s := str(item).strip_edges()
		if not s.is_empty():
			result.append(s)
	return result
