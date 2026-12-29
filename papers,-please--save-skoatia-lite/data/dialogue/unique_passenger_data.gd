extends Resource
class_name UniquePassengerData

@export_group("Основное")
@export var id: String = ""
@export var display_name: String = ""
@export_multiline var notes: String = ""

@export_group("Расписание (без кода через EventDirector)")
@export var appear_day: int = 1
@export var appear_slot: int = 1

@export_group("Внешность (точная из сэндбокса)")
@export_enum("random", "m", "f") var gender: String = "random"
@export var head_key: String = ""          # Формат "2_1" или "2:1" (пусто = по сиду)
@export var body_key: String = ""
@export var eyes_key: String = ""
@export var mouth_key: String = ""
@export var custom_palette: PersonPalette  # Перетащи .tres палитры (например pal_romantism.tres)
@export_enum("random", "normal", "mirrored") var mirror_mode: String = "random"

@export_group("Внешность по сиду, рост и вес")
@export var fixed_seed: int = -1
@export var exclusive_palette: String = ""
@export var real_height_cm: int = 0
@export var doc_height_cm: int = 0
@export var real_weight_kg: int = 0          # 0 = по формуле BMI (фиксированно по ID), >0 = свой точный вес (напр. 64)
@export var doc_weight_kg: int = 0           # 0 = совпадает с базовым весом, >0 = вес, указанный в документе
@export var contraband_weight_kg: int = 0    # Вес контрабанды (добавляется к весам поверх базы)
@export_range(0, 3) var daily_weight_jitter_kg: int = 0 # 0 = строго фиксирован, 1..3 = разброс между визитами

@export_group("Паспорт (пусто — случайно)")
@export var country_id: String = ""        # skoatia, unitedfed, kolechia, tailon, juntoria...
@export var issuing_city: String = ""
@export var force_clean_passport: bool = false
@export var forced_violations: Array[String] = []

@export_group("Голос (опционально)")
@export var custom_voice: AudioStream
@export_range(0.5, 1.8, 0.01) var voice_pitch: float = 1.0

@export_group("Диалоги персонажа")
@export var intro_lines: Array[DialogueLine] = []
@export var discrepancy_exchanges: Array[DialogueExchange] = []
@export var approved_lines: Array[DialogueLine] = []
@export var denied_lines: Array[DialogueLine] = []
@export var detained_lines: Array[DialogueLine] = []

@export_group("Уникальная логика (опционально)")
@export var custom_script: Script


static func normalize_part_key(raw: String) -> String:
	return raw.strip_edges().replace(":", "_")


func has_exact_appearance() -> bool:
	return (
		not head_key.strip_edges().is_empty()
		or not body_key.strip_edges().is_empty()
		or not eyes_key.strip_edges().is_empty()
		or not mouth_key.strip_edges().is_empty()
		or custom_palette != null
		or mirror_mode != "random"
	)


func pick_discrepancy_lines(reason_code: String) -> Array[DialogueLine]:
	var pool: Array[DialogueExchange] = []
	for ex: DialogueExchange in discrepancy_exchanges:
		if ex != null and ex.get_effective_code() == reason_code and not ex.lines.is_empty():
			pool.append(ex)
	if pool.is_empty():
		return []
	var chosen: DialogueExchange = pool[randi() % pool.size()]
	return chosen.lines


func get_verdict_lines(decision: String) -> Array[DialogueLine]:
	match decision:
		"approved": return approved_lines
		"denied": return denied_lines
		"detained": return detained_lines
	return []


func to_profile_dict() -> Dictionary:
	var profile: Dictionary = {
		"unique_character": self,
	}
	if not id.is_empty():
		profile["character_id"] = id
	if not display_name.is_empty():
		profile["name"] = display_name
	if gender != "random":
		profile["forced_gender"] = gender
	if fixed_seed >= 0:
		profile["custom_seed"] = fixed_seed
	if not exclusive_palette.is_empty():
		profile["exclusive_palette"] = exclusive_palette
	if real_height_cm > 0:
		profile["real_height_cm"] = real_height_cm
	if doc_height_cm > 0:
		profile["doc_height_cm"] = doc_height_cm
	if real_weight_kg > 0:
		profile["real_weight_kg"] = real_weight_kg
	if doc_weight_kg > 0:
		profile["doc_weight_kg"] = doc_weight_kg
	if contraband_weight_kg > 0:
		profile["contraband_weight_kg"] = contraband_weight_kg
	if daily_weight_jitter_kg > 0:
		profile["daily_weight_jitter_kg"] = daily_weight_jitter_kg
	if not country_id.is_empty():
		profile["country_id"] = country_id.strip_edges().to_lower()
	if not issuing_city.is_empty():
		profile["issuing_city"] = issuing_city.strip_edges()
	if force_clean_passport:
		profile["force_clean"] = true
	if not forced_violations.is_empty():
		profile["forced_violations"] = forced_violations.duplicate()
	return profile
