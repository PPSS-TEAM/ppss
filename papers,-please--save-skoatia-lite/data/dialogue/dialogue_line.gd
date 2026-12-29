extends Resource
class_name DialogueLine

@export_enum("inspector", "passenger") var speaker: String = "inspector"
@export_multiline var text: String = ""
@export var hold_sec: float = 2.0        # -1 = стандартное время из SpeechSystem
@export var pause_after_sec: float = 1.0 # -1 = стандартная пауза до следующей реплики


func to_step() -> Dictionary:
	return {
		"speaker": speaker,
		"text": text,
		"hold": hold_sec,
		"pause": pause_after_sec,
	}
