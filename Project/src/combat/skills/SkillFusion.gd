class_name SkillFusion
extends RefCounted

## Совмещение навыков Новенького (GDD v0.18, 4.4).
## База: два базовых одного типа. Мид-гейм: две Ульты одного типа.
## Глубина строго 1, исходники остаются, дубликаты запрещены.

static func can_fuse(
	first: SkillData,
	second: SkillData,
	is_protagonist: bool = false,
	existing_skills: Array = [],
	ultimate_fusion_unlocked: bool = false
) -> bool:
	if not is_protagonist:
		return false
	if first == null or second == null or first == second:
		return false
	if first.is_fused or second.is_fused:
		return false
	if first.skill_type != second.skill_type:
		return false
	if first.is_ultimate != second.is_ultimate:
		return false
	if first.is_ultimate and not ultimate_fusion_unlocked:
		return false
	var combo := _combo_ids(first, second)
	for skill in existing_skills:
		if skill is SkillData and skill.is_fused and _same_ids(skill.source_skill_ids, combo):
			return false
	return true

static func fuse(
	first: SkillData,
	second: SkillData,
	new_id: String = "",
	new_name: String = "",
	is_protagonist: bool = false,
	existing_skills: Array = [],
	ultimate_fusion_unlocked: bool = false
) -> SkillData:
	if not can_fuse(first, second, is_protagonist, existing_skills, ultimate_fusion_unlocked):
		return null
	var result := SkillData.new()
	result.id = new_id if new_id != "" else "%s_%s" % [first.id, second.id]
	result.display_name = (
		new_name if new_name != "" else "%s + %s" % [first.display_name, second.display_name]
	)
	result.damage = first.damage + second.damage
	result.energy_cost = first.energy_cost + second.energy_cost
	result.range = maxi(first.range, second.range)
	result.is_melee = first.is_melee and second.is_melee
	result.guaranteed_hit = first.guaranteed_hit or second.guaranteed_hit
	result.skill_type = first.skill_type
	result.targets_allies = first.targets_allies and second.targets_allies
	result.targets_all_enemies = first.targets_all_enemies or second.targets_all_enemies
	result.hits = maxi(1, first.hits + second.hits - 1)
	result.is_ultimate = first.is_ultimate
	result.is_fused = true
	result.source_skill_ids = _combo_ids(first, second)
	for effect in first.effects:
		result.effects.append(effect.duplicate(true))
	for effect in second.effects:
		result.effects.append(effect.duplicate(true))
	return result

static func _combo_ids(first: SkillData, second: SkillData) -> Array[String]:
	var ids: Array[String] = [first.id, second.id]
	ids.sort()
	return ids

static func _same_ids(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in range(left.size()):
		if String(left[index]) != String(right[index]):
			return false
	return true
