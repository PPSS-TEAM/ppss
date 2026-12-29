extends Label
class_name ScalesDisplay

signal weight_updated(weight_kg: int)

# Точные значения bmi из Faces.xml оригинала (сетка 5 листов × 4 лица)
const BMI_BY_KEY: Dictionary = {
	# Male (M0..M4)
	"m:0_0": 25.0, "m:0_1": 18.0, "m:0_2": 20.0, "m:0_3": 23.0,
	"m:1_0": 22.0, "m:1_1": 17.0, "m:1_2": 24.0, "m:1_3": 34.0,
	"m:2_0": 19.0, "m:2_1": 23.0, "m:2_2": 22.0, "m:2_3": 24.0,
	"m:3_0": 19.0, "m:3_1": 26.0, "m:3_2": 32.0, "m:3_3": 22.0,
	"m:4_0": 20.0, "m:4_1": 19.0, "m:4_2": 24.0, "m:4_3": 22.0,
	# Female (F0..F4)
	"f:0_0": 19.0, "f:0_1": 18.0, "f:0_2": 33.0, "f:0_3": 22.0,
	"f:1_0": 19.0, "f:1_1": 24.0, "f:1_2": 26.0, "f:1_3": 17.0,
	"f:2_0": 23.0, "f:2_1": 30.0, "f:2_2": 22.0, "f:2_3": 24.0,
	"f:3_0": 26.0, "f:3_1": 24.0, "f:3_2": 20.0, "f:3_3": 18.0,
	"f:4_0": 20.0, "f:4_1": 20.0, "f:4_2": 24.0, "f:4_3": 20.0,
}

@export var booth_person: Node2D
@export var empty_text: String = "---"
@export var weight_suffix: String = "" # Оставь пустым, если ".kg" уже нарисовано на спрайте весов
@export var default_bmi: float = 22.0
@export var weight_variance_kg: int = 2
@export var min_weight_kg: int = 42
@export var max_weight_kg: int = 145
@export var roll_duration: float = 0.35
@export var enable_debug_log: bool = false

var current_weight_kg: int = 0
var _tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	text = empty_text

	if is_instance_valid(booth_person):
		if booth_person.has_signal("passenger_entered") and not booth_person.passenger_entered.is_connected(_on_passenger_entered):
			booth_person.passenger_entered.connect(_on_passenger_entered)
		if booth_person.has_signal("passenger_exited") and not booth_person.passenger_exited.is_connected(_on_passenger_exited):
			booth_person.passenger_exited.connect(_on_passenger_exited)


func _on_passenger_entered() -> void:
	if not is_instance_valid(booth_person):
		return

	var h_var: Variant = booth_person.get("real_height_cm")
	var h_cm: int = int(h_var) if h_var != null else 175
	var app_var: Variant = booth_person.get("current_appearance")
	var appearance: Dictionary = app_var if app_var is Dictionary else {}
	var gender: String = str(appearance.get("gender", "m")).to_lower()
	var parts_var: Variant = appearance.get("parts", {})
	var parts: Dictionary = parts_var if parts_var is Dictionary else {}
	var head_key: String = str(parts.get("head", ""))
	var body_key: String = str(parts.get("body", ""))
	var lookup_key: String = "%s:%s" % [gender, head_key]

	var unique_char: UniquePassengerData = null
	var u_var: Variant = appearance.get("unique_character", null)
	if u_var is UniquePassengerData:
		unique_char = u_var as UniquePassengerData
	elif booth_person.has_meta("unique_character"):
		var um: Variant = booth_person.get_meta("unique_character")
		if um is UniquePassengerData:
			unique_char = um as UniquePassengerData

	var fixed_base_kg: int = int(appearance.get("real_weight_kg", 0))
	if fixed_base_kg <= 0 and unique_char != null and unique_char.real_weight_kg > 0:
		fixed_base_kg = unique_char.real_weight_kg

	var contraband_kg: int = int(appearance.get("contraband_weight_kg", 0))
	if contraband_kg <= 0 and unique_char != null and unique_char.contraband_weight_kg > 0:
		contraband_kg = unique_char.contraband_weight_kg

	var daily_jitter_limit: int = int(appearance.get("daily_weight_jitter_kg", 0))
	if daily_jitter_limit <= 0 and unique_char != null and unique_char.daily_weight_jitter_kg > 0:
		daily_jitter_limit = unique_char.daily_weight_jitter_kg

	var bmi: float = float(BMI_BY_KEY.get(lookup_key, default_bmi))
	var base_weight_kg: int = 0

	if fixed_base_kg > 0:
		base_weight_kg = clampi(fixed_base_kg, min_weight_kg, max_weight_kg)
	else:
		var h_m: float = maxf(float(h_cm) / 100.0, 1.0)
		var base_f: float = bmi * h_m * h_m

		var rng := RandomNumberGenerator.new()
		var seed_val: int = int(appearance.get("seed", 0))
		if unique_char != null and not unique_char.id.strip_edges().is_empty():
			rng.seed = hash("weight_unique_" + unique_char.id.strip_edges())
		elif seed_val != 0:
			rng.seed = seed_val + 913
		elif not head_key.is_empty() or not body_key.is_empty():
			rng.seed = hash("weight_parts_%s_%s_%s_%d" % [gender, head_key, body_key, h_cm])
		else:
			rng.randomize()

		var variance: int = rng.randi_range(-weight_variance_kg, weight_variance_kg) if weight_variance_kg > 0 else 0
		base_weight_kg = clampi(roundi(base_f) + variance, min_weight_kg, max_weight_kg)

	var visit_jitter: int = randi_range(-daily_jitter_limit, daily_jitter_limit) if daily_jitter_limit > 0 else 0

	var doc_weight_kg: int = int(appearance.get("doc_weight_kg", 0))
	if doc_weight_kg <= 0 and unique_char != null and unique_char.doc_weight_kg > 0:
		doc_weight_kg = unique_char.doc_weight_kg
	if doc_weight_kg <= 0:
		doc_weight_kg = base_weight_kg

	current_weight_kg = clampi(base_weight_kg + visit_jitter + contraband_kg, min_weight_kg, max_weight_kg)

	appearance["base_weight_kg"] = base_weight_kg
	appearance["doc_weight_kg"] = doc_weight_kg
	appearance["contraband_weight_kg"] = contraband_kg
	appearance["real_weight_kg"] = current_weight_kg
	appearance["weight_mismatch"] = (current_weight_kg != doc_weight_kg)

	booth_person.set_meta("base_weight_kg", base_weight_kg)
	booth_person.set_meta("doc_weight_kg", doc_weight_kg)
	booth_person.set_meta("contraband_weight_kg", contraband_kg)
	booth_person.set_meta("real_weight_kg", current_weight_kg)

	if _tween != null and _tween.is_valid():
		_tween.kill()
	if roll_duration > 0.01:
		var start_val: int = maxi(15, current_weight_kg - 22)
		_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_method(_set_display_int, start_val, current_weight_kg, roll_duration)
	else:
		_set_display_int(current_weight_kg)

	weight_updated.emit(current_weight_kg)
	if enable_debug_log:
		print("[SCALES] %s h=%dcm bmi=%.1f base=%d jitter=%+d contraband=+%d -> %dkg (doc=%d)" % [
			lookup_key, h_cm, bmi, base_weight_kg, visit_jitter, contraband_kg, current_weight_kg, doc_weight_kg
		])


func _on_passenger_exited(_outcome: String) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_tween = null
	current_weight_kg = 0
	text = empty_text
	if is_instance_valid(booth_person):
		for meta_key: String in ["base_weight_kg", "doc_weight_kg", "contraband_weight_kg", "real_weight_kg"]:
			if booth_person.has_meta(meta_key):
				booth_person.remove_meta(meta_key)


func _set_display_int(val: int) -> void:
	text = "%d%s" % [val, weight_suffix]
