extends Node

const NEWSPAPER_DIR: String = "res://Newspapers/"

var current_day: int = 1
var max_unlocked_day: int = 1
var max_days: int = 5

var flags: Dictionary = {}
var credits: int = 0
var checkpoints: Dictionary = {}
var last_shift_stats: Dictionary = {}

var days_config: Dictionary = {
	1: {
		"date_code": "0811",
		"short_date": "08.11",
		"date_title": "НОЯБРЬ 8, 1987\nДЕНЬ 1",
		"date": {"year": 1987, "month": 11, "day": 8},
		"weekday": 1,
		"violation_chance": 0.18,
		"enabled_violations": ["expired", "invalid_city", "wrong_photo"],
		"start_event": "shift_start_colleagues"
	},
	2: {
		"date_code": "0911",
		"short_date": "09.11",
		"date_title": "НОЯБРЬ 9, 1987\nДЕНЬ 2",
		"date": {"year": 1987, "month": 11, "day": 9},
		"weekday": 2,
		"violation_chance": 0.22,
		"enabled_violations": ["expired", "invalid_city", "wrong_photo"],
		"start_event": "shift_start_colleagues"
	},
	3: {
		"date_code": "1011",
		"short_date": "10.11",
		"date_title": "НОЯБРЬ 10, 1987\nДЕНЬ 3",
		"date": {"year": 1987, "month": 11, "day": 10},
		"weekday": 3,
		"violation_chance": 0.25,
		"enabled_violations": ["expired", "invalid_city", "wrong_photo"],
		"start_event": "shift_start_colleagues"
	},
	4: {
		"date_code": "1111",
		"short_date": "11.11",
		"date_title": "НОЯБРЬ 11, 1987\nДЕНЬ 4",
		"date": {"year": 1987, "month": 11, "day": 11},
		"weekday": 4,
		"violation_chance": 0.28,
		"enabled_violations": ["expired", "invalid_city", "wrong_photo"],
		"start_event": "shift_start_colleagues"
	},
	5: {
		"date_code": "1211",
		"short_date": "12.11",
		"date_title": "НОЯБРЬ 12, 1987\nДЕНЬ 5",
		"date": {"year": 1987, "month": 11, "day": 12},
		"weekday": 5,
		"violation_chance": 0.30,
		"enabled_violations": ["expired", "invalid_city", "wrong_photo"],
		"start_event": "shift_start_colleagues"
	}
}

var newspaper_rules: Dictionary = {
	2: [
		{
			"version": "03",
			"require_all": ["day1_helped_dissident"],
			"forbid_any": []
		},
		{
			"version": "02",
			"require_all": ["day1_let_agent_pass"],
			"forbid_any": ["day1_detained_agent"]
		}
	],
	3: [
		{
			"version": "02",
			"require_all": ["day2_incident"],
			"forbid_any": []
		}
	]
}

func _ready() -> void:
	start_new_game()
	last_shift_stats.clear()

func start_new_game() -> void:
	current_day = 1
	max_unlocked_day = 1
	flags.clear()
	checkpoints.clear()
	credits = 0
	record_day_checkpoint(1)

func set_flag(flag_name: String, value: Variant = true) -> void:
	flags[flag_name] = value

func has_flag(flag_name: String) -> bool:
	return bool(flags.get(flag_name, false))

func get_day_data() -> Dictionary:
	return days_config.get(current_day, days_config[1])

func record_day_checkpoint(day: int) -> void:
	checkpoints[day] = {
		"flags": flags.duplicate(true),
		"credits": credits
	}
	if day > max_unlocked_day:
		max_unlocked_day = day

func select_day_from_timeline(day: int) -> bool:
	if not checkpoints.has(day):
		return false
	current_day = day
	var snap: Dictionary = checkpoints[day]
	flags = snap["flags"].duplicate(true)
	credits = int(snap.get("credits", 0))
	return true

func advance_day() -> bool:
	current_day += 1
	if current_day > max_days:
		return false
	record_day_checkpoint(current_day)
	return true

func resolve_newspaper_version() -> String:
	var rules: Array = newspaper_rules.get(current_day, [])
	for rule_variant in rules:
		var rule: Dictionary = rule_variant
		var req_all: Array = rule.get("require_all", [])
		var forbid_any: Array = rule.get("forbid_any", [])

		var all_ok: bool = true
		for flag_name in req_all:
			if not has_flag(String(flag_name)):
				all_ok = false
				break
		if not all_ok:
			continue

		var any_forbidden: bool = false
		for flag_name in forbid_any:
			if has_flag(String(flag_name)):
				any_forbidden = true
				break
		if not any_forbidden:
			return String(rule.get("version", "01"))

	return "01"

func get_newspaper_texture() -> Texture2D:
	var data: Dictionary = get_day_data()
	var date_code: String = String(data.get("date_code", "0811"))
	var version: String = resolve_newspaper_version()

	var exact_path: String = "%sNewspaper%s%s.png" % [NEWSPAPER_DIR, date_code, version]
	if ResourceLoader.exists(exact_path):
		return load(exact_path) as Texture2D

	var fallback_path: String = "%sNewspaper%s01.png" % [NEWSPAPER_DIR, date_code]
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as Texture2D

	push_warning("GameState: не найден файл газеты %s" % exact_path)
	return null

func get_day_date() -> Dictionary:
	var data: Dictionary = get_day_data()
	var d: Variant = data.get("date", {"year": 1987, "month": 11, "day": 8})
	return (d as Dictionary).duplicate() if d is Dictionary else {"year": 1987, "month": 11, "day": 8}

func get_day_weekday() -> int:
	return int(get_day_data().get("weekday", 1))

func get_day_violation_chance() -> float:
	return float(get_day_data().get("violation_chance", 0.2))

func get_day_enabled_violations() -> Array:
	var v: Variant = get_day_data().get("enabled_violations", ["expired", "invalid_city", "wrong_photo"])
	return (v as Array).duplicate() if v is Array else ["expired", "invalid_city", "wrong_photo"]
