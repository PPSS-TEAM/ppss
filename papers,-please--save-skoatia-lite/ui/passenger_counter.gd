extends Label
class_name PassengerCounter

signal counts_changed(processed: int, approved: int, denied: int, detained: int, quota: int)

enum DisplayMode {
	PROCESSED_TOTAL, # 3/20 (или 3, если квота = 0)
	PROCESSED_ONLY,  # 3
	REMAINING,       # 17 (сколько осталось до квоты)
	BREAKDOWN,       # 3/20  +2 -1 !0
	DETAILED,        # ПРИНЯТО: 2 | ОТКАЗ: 1 | ЗАДЕРЖ.: 0
}

@export var event_director: Node
@export var passport_desk: PassportDesk
@export var booth_person: Node2D

@export_group("Отображение")
@export var count_on_entry: bool = true # Считать по входу в будку (documents_ready), а не по выходу
@export var display_mode: DisplayMode = DisplayMode.PROCESSED_TOTAL
@export var prefix: String = ""
@export var suffix: String = ""
@export var pad_digits: int = 1
@export var show_detained: bool = true
@export var fallback_quota: int = 0 # Используется, если у event_director нет max_passengers_per_shift

@export_group("Обратная связь и синхронизация")
@export var pulse_on_change: bool = true
@export var flash_approved_color: Color = Color(0.45, 1.0, 0.55, 1.0)
@export var flash_denied_color: Color = Color(1.0, 0.42, 0.42, 1.0)
@export var flash_detained_color: Color = Color(1.0, 0.85, 0.35, 1.0)
@export var flash_default_color: Color = Color(1.0, 1.0, 0.70, 1.0)
@export var flash_duration: float = 0.35
@export var poll_interval_sec: float = 0.2

var processed: int = 0
var approved: int = 0
var denied: int = 0
var detained: int = 0
var max_passengers: int = 0

var _counted_current_visitor: bool = false
var _last_quota: int = -1
var _poll_accum: float = 0.0
var _base_modulate: Color = Color.WHITE
var _flash_tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_modulate = modulate
	max_passengers = maxi(0, fallback_quota)

	if is_instance_valid(booth_person):
		if booth_person.has_signal("documents_ready") and not booth_person.documents_ready.is_connected(_on_documents_ready):
			booth_person.documents_ready.connect(_on_documents_ready)
		if booth_person.has_signal("passenger_exited") and not booth_person.passenger_exited.is_connected(_on_passenger_exited):
			booth_person.passenger_exited.connect(_on_passenger_exited)

	if is_instance_valid(passport_desk) and passport_desk.has_signal("passport_resolved"):
		if not passport_desk.passport_resolved.is_connected(_on_passport_resolved):
			passport_desk.passport_resolved.connect(_on_passport_resolved)

	_refresh_text()
	call_deferred("_sync_from_event_director")


func _process(delta: float) -> void:
	if not is_instance_valid(event_director):
		return
	_poll_accum += delta
	if _poll_accum >= maxf(poll_interval_sec, 0.05):
		_poll_accum = 0.0
		_sync_from_event_director()


func reset_counts() -> void:
	processed = 0
	approved = 0
	denied = 0
	detained = 0
	_counted_current_visitor = false
	_refresh_text()
	counts_changed.emit(processed, approved, denied, detained, max_passengers)


func get_stats() -> Dictionary:
	return {
		"processed": processed,
		"approved": approved,
		"denied": denied,
		"detained": detained,
		"quota": max_passengers,
	}


func _is_entry_driven() -> bool:
	return count_on_entry and is_instance_valid(booth_person) and booth_person.has_signal("documents_ready")


func _on_documents_ready() -> void:
	if not count_on_entry or _counted_current_visitor:
		return
	_counted_current_visitor = true
	processed += 1
	_refresh_text()
	counts_changed.emit(processed, approved, denied, detained, max_passengers)
	_play_flash(flash_default_color)


func _on_passenger_exited(_outcome: String) -> void:
	_counted_current_visitor = false


func _on_passport_resolved(result: Dictionary) -> void:
	if is_instance_valid(event_director) and event_director.get("shift_stats") is Dictionary:
		call_deferred("_sync_from_event_director")
		return

	var entry_driven: bool = _is_entry_driven()
	var decision: String = str(result.get("decision", "")).to_lower()
	if not entry_driven:
		processed += 1

	var flash_col: Color = flash_default_color
	match decision:
		"approved":
			approved += 1
			flash_col = flash_approved_color
		"denied":
			denied += 1
			flash_col = flash_denied_color
		"detained":
			detained += 1
			flash_col = flash_detained_color

	_refresh_text()
	counts_changed.emit(processed, approved, denied, detained, max_passengers)
	if not entry_driven or display_mode in [DisplayMode.BREAKDOWN, DisplayMode.DETAILED]:
		_play_flash(flash_col)


func _sync_from_event_director() -> bool:
	if not is_instance_valid(event_director):
		return false

	var quota_var: Variant = event_director.get("max_passengers_per_shift")
	if quota_var != null:
		max_passengers = maxi(0, int(quota_var))

	var stats_var: Variant = event_director.get("shift_stats")
	if not (stats_var is Dictionary):
		if max_passengers != _last_quota:
			_last_quota = max_passengers
			_refresh_text()
			counts_changed.emit(processed, approved, denied, detained, max_passengers)
		return false

	var stats: Dictionary = stats_var
	var entry_driven: bool = _is_entry_driven()
	var new_processed: int = processed if entry_driven else int(stats.get("processed", 0))
	var new_approved: int = int(stats.get("approved", 0))
	var new_denied: int = int(stats.get("denied", 0))
	var new_detained: int = int(stats.get("detained", 0))

	if (
		new_processed == processed
		and new_approved == approved
		and new_denied == denied
		and new_detained == detained
		and max_passengers == _last_quota
	):
		return true

	var prev_processed: int = processed
	var prev_approved: int = approved
	var prev_denied: int = denied
	var prev_detained: int = detained

	processed = new_processed
	approved = new_approved
	denied = new_denied
	detained = new_detained
	_last_quota = max_passengers

	_refresh_text()
	counts_changed.emit(processed, approved, denied, detained, max_passengers)

	var verdict_changed: bool = (
		new_approved > prev_approved
		or new_denied > prev_denied
		or new_detained > prev_detained
	)
	if (not entry_driven and new_processed > prev_processed) or (verdict_changed and display_mode in [DisplayMode.BREAKDOWN, DisplayMode.DETAILED]):
		var flash_col: Color = flash_default_color
		if new_approved > prev_approved:
			flash_col = flash_approved_color
		elif new_denied > prev_denied:
			flash_col = flash_denied_color
		elif new_detained > prev_detained:
			flash_col = flash_detained_color
		_play_flash(flash_col)

	return true


func _format_num(val: int) -> String:
	var s: String = str(maxi(0, val))
	if pad_digits > 1:
		s = s.lpad(pad_digits, "0")
	return s


func _refresh_text() -> void:
	var core: String = ""
	var total_str: String = (
		"%s/%s" % [_format_num(processed), _format_num(max_passengers)]
		if max_passengers > 0
		else _format_num(processed)
	)

	match display_mode:
		DisplayMode.PROCESSED_ONLY:
			core = _format_num(processed)
		DisplayMode.REMAINING:
			core = _format_num(maxi(0, max_passengers - processed)) if max_passengers > 0 else "0"
		DisplayMode.BREAKDOWN:
			core = (
				"%s  +%d -%d !%d" % [total_str, approved, denied, detained]
				if show_detained
				else "%s  +%d -%d" % [total_str, approved, denied]
			)
		DisplayMode.DETAILED:
			core = (
				"ПРИНЯТО: %d | ОТКАЗ: %d | ЗАДЕРЖ.: %d" % [approved, denied, detained]
				if show_detained
				else "ПРИНЯТО: %d | ОТКАЗ: %d" % [approved, denied]
			)
		_:
			core = total_str

	text = prefix + core + suffix


func _play_flash(flash_col: Color) -> void:
	if not pulse_on_change:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = flash_col
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", _base_modulate, maxf(flash_duration, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
