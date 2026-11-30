class_name RosterLoader
extends RefCounted

## Загрузчик утверждённого ростера GDD v0.18 (1 герой + 6 союзников).
## Данные и имена живут в src/data/roster.json, а не в коде сцены.

const DEFAULT_PATH := "res://src/data/roster.json"

static func load_roster(path: String = DEFAULT_PATH) -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("RosterLoader: не удалось прочитать %s" % path)
		return result
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("RosterLoader: %s не является JSON-объектом" % path)
		return result
	var entries: Variant = parsed.get("characters", [])
	if typeof(entries) != TYPE_ARRAY:
		push_error("RosterLoader: в %s нет массива characters" % path)
		return result
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY:
			var character := _character_from_dict(entry)
			if character != null:
				result.append(character)
	return result

static func _character_from_dict(data: Dictionary) -> CharacterData:
	var stats := SpecialStats.new()
	var special: Variant = data.get("special", {})
	if typeof(special) == TYPE_DICTIONARY:
		for key in ["strength", "perception", "endurance", "charisma", "intelligence", "agility", "luck"]:
			stats.set(key, int(special.get(key, 10)))
	var character := CharacterData.new(
		String(data.get("id", "")),
		String(data.get("display_name", "")),
		bool(data.get("is_protagonist", false)),
		stats,
		int(data.get("move_range", 3))
	)
	character.role = String(data.get("role", ""))
	character.passive_id = String(data.get("passive_id", ""))
	character.passive_name = String(data.get("passive_name", ""))
	character.passive_description = String(data.get("passive_description", ""))
	var levels: Variant = data.get("weapon_levels", {})
	if typeof(levels) == TYPE_DICTIONARY:
		character.weapon_levels = levels.duplicate(true)
	var skills: Variant = data.get("skills", [])
	if typeof(skills) == TYPE_ARRAY:
		for skill_data in skills:
			if typeof(skill_data) == TYPE_DICTIONARY:
				character.base_skills.append(SkillData.from_dict(skill_data))
	var ultimate: Variant = data.get("ultimate", {})
	if typeof(ultimate) == TYPE_DICTIONARY:
		character.ultimate = SkillData.from_dict(ultimate)
		character.ultimate.is_ultimate = true
	if character.id.is_empty() or character.base_stats == null:
		return null
	return character
