class_name SpecialStats
extends Resource

## SPECIAL по GDD v0.11, разд. 8.2: база 1..100, итог может быть >100, но не ниже 1.
const MIN_BASE: int = 1
const MAX_BASE: int = 100

@export var strength: int = 10:
	set(value):
		strength = clampi(value, MIN_BASE, MAX_BASE)
@export var perception: int = 10:
	set(value):
		perception = clampi(value, MIN_BASE, MAX_BASE)
@export var endurance: int = 10:
	set(value):
		endurance = clampi(value, MIN_BASE, MAX_BASE)
@export var charisma: int = 10:
	set(value):
		charisma = clampi(value, MIN_BASE, MAX_BASE)
@export var intelligence: int = 10:
	set(value):
		intelligence = clampi(value, MIN_BASE, MAX_BASE)
@export var agility: int = 10:
	set(value):
		agility = clampi(value, MIN_BASE, MAX_BASE)
@export var luck: int = 10:
	set(value):
		luck = clampi(value, MIN_BASE, MAX_BASE)

## Временные модификаторы: имя параметра -> дельта. Итог считается через get_value().
var modifiers: Dictionary = {}

func set_modifier(stat: StringName, value: int) -> void:
	modifiers[stat] = value

func clear_modifiers() -> void:
	modifiers.clear()

func get_value(stat: StringName) -> int:
	var base_value: int = int(get(stat))
	return maxi(MIN_BASE, base_value + int(modifiers.get(stat, 0)))

func get_all_values() -> Dictionary:
	return {
		"strength": get_value(&"strength"),
		"perception": get_value(&"perception"),
		"endurance": get_value(&"endurance"),
		"charisma": get_value(&"charisma"),
		"intelligence": get_value(&"intelligence"),
		"agility": get_value(&"agility"),
		"luck": get_value(&"luck"),
	}
