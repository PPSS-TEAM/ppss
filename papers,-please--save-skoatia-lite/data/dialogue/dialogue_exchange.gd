extends Resource
class_name DialogueExchange

@export_enum(
	"expired",
	"invalid_city",
	"wrong_photo",
	"wrong_sex",
	"wrong_weight",
	"wrong_height",
	"custom"
) var reason_code: String = "expired"
@export var custom_code: String = "" # Используется, если сверху выбрано "custom"
@export var lines: Array[DialogueLine] = []


func get_effective_code() -> String:
	if reason_code == "custom":
		return custom_code.strip_edges()
	return reason_code
