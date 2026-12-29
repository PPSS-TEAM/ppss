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
	"Фух, слава богу. Всё хорошо.",
	"Это было непросто.",
	"Просто надеюсь, что всё хорошо.",
	"Повезло - всё хорошо.",
	"На удивление, всё хорошо.",
	"Нормально, проходите.",
	"Надеюсь мама мной гордится.",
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

# Диалоги прямо в коде: код_ошибки -> список вариантов.
# Каждый вариант — массив реплик [кто, текст].
const DEFAULT_DISCREPANCY_EXCHANGES: Dictionary = {
	"expired": [
		[
			["inspector", "Срок действия паспорта истёк."],
			["passenger", "Блин, я забыл его продлить…"],
			["inspector", "Досадно."],
		],
		[
			["inspector", "У паспорта истёк срок действия."],
			["passenger", "Чёрт побери."],
			["inspector", "Попробуйте ещё раз позже."],
		],
		[
			["inspector", "У вашего паспорта истёк срок."],
			["passenger", "Неужели это проблема?"],
			["inspector", "А вы что думали?"],
		],
	],
	"invalid_city": [
		[
			["inspector", "Такого города выдачи нет."],
			["passenger", "Странно, мне так в конторе написали."],
		],
		[
			["inspector", "Город выдачи неправильный."],
			["passenger", "..."],
			["passenger", "Как же так?"],
			["inspector", "Всякое бывает."],
			["inspector", "Попробуйте позже."]
		],
	],
	"wrong_photo": [
		[
			["inspector", "Человек на фотографии явно не вы."],
			["passenger", "Это давний снимок, я тогда иначе выглядел."],
		],
		[
			["inspector", "Это вы на фото?"],
			["passenger", "А что, есть сомнения?"],
		],
		[
			["inspector", "На фото другой человек."],
			["passenger", "Не может быть. Это я, клянусь."],
		],
		[
			["inspector", "Это вы?"],
			["passenger", "Возраст."],
		],
	],
	"wrong_sex": [
		[
			["inspector", "Вы женщина или мужчина?"],
			["passenger", "Что за вопросы?"],
		],
	],
	"wrong_weight": [
		[
			["inspector", "Ваш вес на весах расходится с записью в паспорте."],
			["passenger", "Плотно поел в дороге, с кем не бывает."],
		],
	],
	"wrong_height": [
		[
			["inspector", "По ростомеру вы не сходитесь с данными документа."],
			["passenger", "Может, это из-за подошвы на ботинках?"],
		],
	],
}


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
	if not pool.is_empty():
		var chosen: DialogueExchange = pool[randi() % pool.size()]
		return chosen.lines

	return _pick_default_exchange(reason_code)


func _pick_default_exchange(reason_code: String) -> Array[DialogueLine]:
	var variants: Variant = DEFAULT_DISCREPANCY_EXCHANGES.get(reason_code, [])
	if not (variants is Array) or (variants as Array).is_empty():
		return []

	var chosen_variant: Variant = (variants as Array)[randi() % (variants as Array).size()]
	if not (chosen_variant is Array):
		return []

	var result: Array[DialogueLine] = []
	for entry: Variant in (chosen_variant as Array):
		if not (entry is Array) or (entry as Array).size() < 2:
			continue
		var line := DialogueLine.new()
		line.speaker = str(entry[0])
		line.text = str(entry[1])
		result.append(line)
	return result


func _pick_str(arr: Array[String]) -> String:
	var valid: Array[String] = []
	for s: String in arr:
		var trimmed: String = s.strip_edges()
		if not trimmed.is_empty():
			valid.append(trimmed)
	if valid.is_empty():
		return ""
	return valid[randi() % valid.size()]
