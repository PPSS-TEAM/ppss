extends Resource
class_name DialogueBank

@export_group("Базовые фразы инспектора")
@export var greetings: Array[String] = [
	"Ваши документы и чемоданы!",
	"Документы и чемоданы.",
	"Дайте документы и чемоданы.",
	"Документы и чемоданы, пожалуйста.",
	"Пожалуйста, документы и чемоданы."
]

@export var approved_lines: Array[String] = [
	"Проходите.",
	"Это было просто.",
	"Приятного пути!",
	"Фух, слава богу.",
	"Это было непросто.",
	"Просто надеюсь, что всё хорошо."
]
@export var denied_lines: Array[String] = [
	"Извините, вы не сможете пройти.",
	"Простите.",
	"Нельзя, у вас ошибка в документах.",
	"Прошу прощения, вход воспрещён.",
	"Постарайтесь исправиться."
]
@export var detained_lines: Array[String] = [
	"Задержать!",
]

@export_group("Допросы по несоответствиям")
@export var discrepancy_exchanges: Array[DialogueExchange] = []


func pick_greeting() -> String:
	return _pick_str(greetings)


func pick_verdict_line(decision: String) -> String:
	match decision:
		"approved": return _pick_str(approved_lines)
		"denied": return _pick_str(denied_lines)
		"detained": return _pick_str(detained_lines)
	return ""


func pick_discrepancy_lines(reason_code: String) -> Array[DialogueLine]:
	var pool: Array[DialogueExchange] = []
	for ex: DialogueExchange in discrepancy_exchanges:
		if ex != null and ex.get_effective_code() == reason_code and not ex.lines.is_empty():
			pool.append(ex)
	if pool.is_empty():
		return []
	var chosen: DialogueExchange = pool[randi() % pool.size()]
	return chosen.lines


func _pick_str(arr: Array[String]) -> String:
	var valid: Array[String] = []
	for s: String in arr:
		var trimmed: String = s.strip_edges()
		if not trimmed.is_empty():
			valid.append(trimmed)
	if valid.is_empty():
		return ""
	return valid[randi() % valid.size()]
