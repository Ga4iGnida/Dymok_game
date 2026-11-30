class_name SkillData
extends Resource

## Активный навык. Для песочницы и тестов; полноценный каталог — data-driven.

@export var id: String = ""
@export var display_name: String = ""
@export var short_name: String = ""
@export var damage: int = 0
@export var energy_cost: int = 0
@export var range: int = 1
@export var is_melee: bool = true
@export var guaranteed_hit: bool = false
@export var is_fused: bool = false
@export var is_ultimate: bool = false
## Мультицельная Ульта: применяется ко всем подходящим врагам.
@export var targets_all_enemies: bool = false
## Число ударов серии (например, три удара ПГВГ).
@export var hits: int = 1
## Тип для крафта: совмещать можно только навыки одного типа.
@export var skill_type: StringName = &"melee"
## Поддержка (лечение/щит/баф) выбирает союзников, а не врагов.
@export var targets_allies: bool = false
## Для совмещённого навыка: id исходных базовых навыков (отсортированы).
@export var source_skill_ids: Array[String] = []
## Эффекты: [{ "id": String, "category": int, "duration": int, "strength": float, "chance": float }]
@export var effects: Array = []

func to_dict() -> Dictionary:
	return {
		"id": id,
		"display_name": display_name,
		"short_name": short_name,
		"damage": damage,
		"energy_cost": energy_cost,
		"range": range,
		"is_melee": is_melee,
		"guaranteed_hit": guaranteed_hit,
		"is_fused": is_fused,
		"is_ultimate": is_ultimate,
		"targets_all_enemies": targets_all_enemies,
		"hits": hits,
		"skill_type": String(skill_type),
		"targets_allies": targets_allies,
		"source_skill_ids": source_skill_ids.duplicate(),
		"effects": effects.duplicate(true),
	}

static func from_dict(data: Dictionary) -> SkillData:
	var skill := SkillData.new()
	skill.id = String(data.get("id", ""))
	skill.display_name = String(data.get("display_name", ""))
	skill.short_name = String(data.get("short_name", ""))
	skill.damage = int(data.get("damage", 0))
	skill.energy_cost = int(data.get("energy_cost", 0))
	skill.range = int(data.get("range", 1))
	skill.is_melee = bool(data.get("is_melee", true))
	skill.guaranteed_hit = bool(data.get("guaranteed_hit", false))
	skill.is_fused = bool(data.get("is_fused", false))
	skill.is_ultimate = bool(data.get("is_ultimate", false))
	skill.targets_all_enemies = bool(data.get("targets_all_enemies", false))
	skill.hits = maxi(1, int(data.get("hits", 1)))
	skill.skill_type = StringName(data.get("skill_type", "melee"))
	skill.targets_allies = bool(data.get("targets_allies", false))
	var stored_sources: Variant = data.get("source_skill_ids", [])
	if typeof(stored_sources) == TYPE_ARRAY:
		for source in stored_sources:
			skill.source_skill_ids.append(String(source))
	var stored_effects: Variant = data.get("effects", [])
	if typeof(stored_effects) == TYPE_ARRAY:
		for effect in stored_effects:
			if typeof(effect) == TYPE_DICTIONARY:
				skill.effects.append(effect.duplicate(true))
	return skill
