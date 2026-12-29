class_name PassengerData
extends Resource

# --- Внешность (общая для будки, фото и человечка сверху) ---
@export var gender: String = "m"          # "m" или "f"
@export var head_index: int = 0           # базовый спрайт головы/тела
@export var eyes_index: int = 0           # донор глаз
@export var mouth_index: int = 0          # донор рта
@export var clothes_index: int = 0        # донор одежды/капюшона
@export var palette_index: int = 0        # индекс из массива PersonPalette
@export var floor_tint: Color = Color.WHITE # цвет куртки для мелкого NPC в очереди

# --- Физика и анкета ---
@export var full_name: String = ""
@export var citizenship: String = ""
@export var height_cm: int = 175          # для ростомера за спиной
@export var weight_kg: int = 70           # для весов справа

# --- Авиакасса / документы ---
@export var destination: String = ""      # куда летит
@export var flight_class: String = ""     # класс билета / тариф
@export var has_discrepancy: bool = false
@export var discrepancy_type: String = "" # например "wrong_photo", "wrong_weight"

# --- Если нужно подсунуть чужое фото в паспорт ---
@export var photo_override_head: int = -1 # -1 значит фото совпадает с лицом в окне
