class_name WeaponProficiency
extends RefCounted

## Шкала владения оружием 0..100 (GDD v0.17, 8.4). 50 — нейтральная база 1.0x.

enum WeaponCategory { BLUNT, BLADE, UNARMED, THROWN, GADGETS, RANGED }

const CATEGORY_KEYS: Array[StringName] = [
	&"blunt", &"blade", &"unarmed", &"thrown", &"gadgets", &"ranged"
]
const CATEGORY_NAMES: Array[String] = [
	"Тупое", "Режущее / Колющее", "Рукопашное", "Метательное / Подручное", "Примочки", "Стрелковое"
]

var config: CombatBalanceConfig
var levels: Dictionary = {}

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

static func category_key(category: int) -> StringName:
	return CATEGORY_KEYS[clampi(category, 0, CATEGORY_KEYS.size() - 1)]

static func category_name(category: int) -> String:
	return CATEGORY_NAMES[clampi(category, 0, CATEGORY_NAMES.size() - 1)]

## Совместимость со старыми демо-ключами: "bow" — это категория RANGED.
static func normalize_key(weapon_type: StringName) -> StringName:
	match String(weapon_type):
		"bow", "ranged":
			return &"ranged"
		"blunt", "blade", "unarmed", "thrown", "gadgets":
			return weapon_type
	return &"unarmed"

func set_level(weapon_type: StringName, value: int) -> void:
	levels[String(normalize_key(weapon_type))] = clampi(value, 0, config.proficiency_max)

func get_level(weapon_type: StringName) -> int:
	return int(levels.get(String(normalize_key(weapon_type)), config.proficiency_neutral))

func get_multiplier(weapon_type: StringName) -> float:
	var level := get_level(weapon_type)
	var value := 1.0 + float(level - config.proficiency_neutral) * config.proficiency_bonus_per_point
	return maxf(config.proficiency_min_multiplier, value)

func apply_newcomer_start(weapon_type: StringName) -> void:
	set_level(weapon_type, config.newcomer_start_proficiency)

func to_dict() -> Dictionary:
	return {"levels": levels.duplicate(true)}

func from_dict(data: Dictionary) -> void:
	levels.clear()
	var stored: Variant = data.get("levels", {})
	if typeof(stored) == TYPE_DICTIONARY:
		for key in stored:
			set_level(StringName(key), int(stored[key]))
