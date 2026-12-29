extends RefCounted
class_name PassportGenerator

const LAYOUTS_PATH := "res://papers/passports/passports_layout.json"
const NUMBER_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const TYPO_GROUPS := [
	"аоуэ", "еиы", "бвп", "гкх", "дт", "зсц", "лр", "мн", "шщ",
	"aeiou", "iuy", "pgq", "lj", "ck", "bh"
]
const LEGACY_CITY_CHANCE: float = 0.1
const LEGACY_CITIES := [
	"Вост. Грештин",
	"Ведор",
	"Зап. Грештин",
	"Хайхан",
	"Цункейдо",
	"Энкё",
	"Ст-Глориан",
	"Санто-Марио",
	"Юрко-Сити",
	"Нова-Гамиль",
	"Хузистан",
	"Скала",
	"Шинглектон",
	"Шинглетон",
	"Шиленгтон",
	"Шленгтон",
	"Шиглетон"
]

const DEFAULT_YEAR := 1987
const DEFAULT_DATE := {"year": 1987, "month": 11, "day": 8}

var layouts: Dictionary = {}


func load_layouts(path: String = LAYOUTS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_error("PassportGenerator: файл не найден: " + path)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false

	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	if err != OK or not (json.data is Dictionary):
		push_error("PassportGenerator: ошибка JSON в %s (строка %d): %s" % [
			path,
			json.get_error_line(),
			json.get_error_message()
		])
		return false

	layouts = json.data
	return true


func get_layout(country_id: String) -> Dictionary:
	if layouts.has(country_id) and layouts[country_id] is Dictionary:
		return layouts[country_id]
	return {}


# 1=Пн, 2=Вт, 3=Ср, 4=Чт, 5=Пт, 6=Сб, 7=Вс
static func get_flow_for_weekday(weekday: int) -> String:
	match weekday:
		1, 3, 5:
			return "arrival"
		2, 4, 6:
			return "departure"
		_:
			return "day_off"


func generate(
	name_loader: NameLoader,
	seed_val: int,
	sex: String = "M",
	current_date: Dictionary = {"year": 1987, "month": 11, "day": 8},
	forced_country: String = "",
	violation_chance: float = 0.18,
	flow: String = "arrival",
	home_country_id: String = "skoatia",
	enabled_violations: Array = []
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var country_ids: Array = layouts.keys()
	if country_ids.is_empty():
		push_error("PassportGenerator: layouts пустой, вызови load_layouts() перед generate()")
		return {}

	var country_id: String = (
		forced_country
		if (not forced_country.is_empty() and layouts.has(forced_country))
		else str(country_ids[rng.randi_range(0, country_ids.size() - 1)])
	)
	var layout: Dictionary = layouts[country_id]

	var name_parts: Dictionary = name_loader.pick_name_parts(sex, seed_val + 17)
	var cur_year: int = int(current_date.get("year", 1987))
	var cur_month: int = int(current_date.get("month", 11))

	var dob: Dictionary = _random_date(rng, cur_year - 60, cur_year - 18)
	var exp_date: Dictionary = _offset_valid_exp(rng, cur_year)
	var issuing_city: String = _pick_valid_city(rng, layout)
	var stamp: Dictionary = _build_valid_stamp(rng, flow, country_id, home_country_id, current_date)
	var discrepancies: Array[String] = []

	if rng.randf() < violation_chance:
		var source_pool: Array = (
			enabled_violations
			if not enabled_violations.is_empty()
			else ["expired", "invalid_city", "wrong_photo"]
		)
		var valid_pool := _filter_applicable_violations(source_pool, stamp)

		if not valid_pool.is_empty():
			var violation: String = valid_pool[rng.randi_range(0, valid_pool.size() - 1)]
			discrepancies.append(violation)
			match violation:
				"expired":
					exp_date = _offset_expired_exp(rng, cur_year, cur_month)
				"impossible_date":
					exp_date = _make_impossible_date(rng, cur_year + 1)
				"invalid_city":
					issuing_city = _make_invalid_city(issuing_city, layout, rng)
				"missing_stamp":
					stamp["present"] = true
					stamp["type"] = ""
					stamp["date"] = ""
				"unexpected_stamp":
					stamp["present"] = true
					stamp["type"] = "exit" if flow == "departure" else "entry"
					stamp["date"] = _format_date(current_date)
				"wrong_photo":
					pass

	return {
		"seed": seed_val,
		"country_id": country_id,
		"flow": flow,
		"name_parts": name_parts,
		"sex": sex,
		"dob": _format_date(dob),
		"issuing_city": issuing_city,
		"exp_date": _format_date(exp_date),
		"passport_number": _make_passport_number(rng),
		"stamp": stamp,
		"wrong_photo": discrepancies.has("wrong_photo"),
		"discrepancies": discrepancies,
	}


func _build_valid_stamp(
	rng: RandomNumberGenerator,
	flow: String,
	country_id: String,
	home_country_id: String,
	current_date: Dictionary
) -> Dictionary:
	var is_citizen := (country_id == home_country_id)

	if flow == "departure":
		# Иностранец на вылете: должен быть прошлый штамп въезда в Скоатию.
		# Гражданин на вылете: штампа выезда ещё нет (погранконтроль впереди).
		if not is_citizen:
			var entered_days_ago := rng.randi_range(1, 14)
			return {
				"present": true,
				"type": "entry",
				"date": _format_date(_shift_date(current_date, -entered_days_ago)),
				"country_id": home_country_id,
			}
		return {"present": false, "type": "", "date": "", "country_id": home_country_id}

	# Прилёт: погранконтроль уже позади, стоит свежий штамп въезда.
	# (Если своих граждан в Скоатии не штампуют — просто добавь проверку if is_citizen.)
	return {
		"present": true,
		"type": "entry",
		"date": _format_date(current_date),
		"country_id": home_country_id,
	}


func _filter_applicable_violations(source_pool: Array, stamp: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var has_stamp := bool(stamp.get("present", false))
	for item in source_pool:
		var v := str(item)
		if v == "unexpected_stamp" and has_stamp:
			continue
		result.append(v)
	return result


func _pick_valid_city(rng: RandomNumberGenerator, layout: Dictionary) -> String:
	var cities_raw: Variant = layout.get("valid_cities", [])
	if cities_raw is Array and not cities_raw.is_empty():
		return str(cities_raw[rng.randi_range(0, cities_raw.size() - 1)])
	return "—"

func _make_city_typo(city: String, rng: RandomNumberGenerator) -> String:
	if city == "—" or city.length() < 3:
		return city + "ск"

	var candidates: Array[int] = []
	for i in range(1, city.length()):
		var ch := city[i].to_lower()
		for grp in TYPO_GROUPS:
			if str(grp).contains(ch):
				candidates.append(i)
				break

	if not candidates.is_empty():
		var idx: int = candidates[rng.randi_range(0, candidates.size() - 1)]
		var orig := city[idx]
		var low := orig.to_lower()
		for grp in TYPO_GROUPS:
			var grp_str: String = str(grp)
			if grp_str.contains(low):
				var options: String = grp_str.replace(low, "")
				if not options.is_empty():
					var repl: String = options[rng.randi_range(0, options.length() - 1)]
					if orig == orig.to_upper():
						repl = repl.to_upper()
					return city.substr(0, idx) + repl + city.substr(idx + 1)

	var pos := rng.randi_range(1, city.length() - 2)
	return city.substr(0, pos) + city[pos + 1] + city[pos] + city.substr(pos + 2)

func _make_invalid_city(city: String, layout: Dictionary, rng: RandomNumberGenerator) -> String:
	if rng.randf() < LEGACY_CITY_CHANCE:
		var source_raw: Variant = layout.get("fake_cities", LEGACY_CITIES)
		if source_raw is Array and not source_raw.is_empty():
			var valid_lookup: Dictionary = {}
			var valid_raw: Variant = layout.get("valid_cities", [])
			if valid_raw is Array:
				for v in valid_raw:
					valid_lookup[str(v).strip_edges().to_lower()] = true

			var pool: Array[String] = []
			for item in source_raw:
				var candidate: String = str(item).strip_edges()
				if not candidate.is_empty() and not valid_lookup.has(candidate.to_lower()):
					pool.append(candidate)

			if not pool.is_empty():
				return pool[rng.randi_range(0, pool.size() - 1)]

	return _make_city_typo(city, rng)

func _make_passport_number(rng: RandomNumberGenerator) -> String:
	var left := ""
	var right := ""
	for i in range(5):
		left += NUMBER_CHARS[rng.randi_range(0, NUMBER_CHARS.length() - 1)]
		right += NUMBER_CHARS[rng.randi_range(0, NUMBER_CHARS.length() - 1)]
	return "%s-%s" % [left, right]


func _random_date(rng: RandomNumberGenerator, min_year: int, max_year: int) -> Dictionary:
	return {
		"year": rng.randi_range(min_year, max_year),
		"month": rng.randi_range(1, 12),
		"day": rng.randi_range(1, 28),
	}


func _offset_valid_exp(rng: RandomNumberGenerator, y: int) -> Dictionary:
	return {
		"year": rng.randi_range(y + 1, y + 3),
		"month": rng.randi_range(1, 12),
		"day": rng.randi_range(1, 28),
	}


func _offset_expired_exp(rng: RandomNumberGenerator, y: int, m: int) -> Dictionary:
	if m > 1 and rng.randf() < 0.5:
		return {
			"year": y,
			"month": rng.randi_range(1, m - 1),
			"day": rng.randi_range(1, 28),
		}
	return {
		"year": rng.randi_range(y - 2, y - 1),
		"month": rng.randi_range(1, 12),
		"day": rng.randi_range(1, 28),
	}


func _make_impossible_date(rng: RandomNumberGenerator, year: int) -> Dictionary:
	if rng.randf() < 0.5:
		return {"year": year, "month": rng.randi_range(13, 19), "day": rng.randi_range(1, 28)}
	return {"year": year, "month": rng.randi_range(1, 12), "day": rng.randi_range(32, 39)}


func _shift_date(base: Dictionary, delta_days: int) -> Dictionary:
	var dt := {
		"year": int(base.get("year", 1987)),
		"month": int(base.get("month", 11)),
		"day": int(base.get("day", 8)),
		"hour": 12,
		"minute": 0,
		"second": 0,
	}
	var unix := Time.get_unix_time_from_datetime_dict(dt) + delta_days * 86400
	var out := Time.get_datetime_dict_from_unix_time(unix)
	return {"year": int(out["year"]), "month": int(out["month"]), "day": int(out["day"])}


func _format_date(d: Dictionary) -> String:
	return "%02d.%02d.%04d" % [int(d["day"]), int(d["month"]), int(d["year"])]
