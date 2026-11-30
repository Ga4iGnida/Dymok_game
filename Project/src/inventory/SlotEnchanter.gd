class_name SlotEnchanter
extends RefCounted

## Безопасная заточка слота: без уничтожения, шанс падает с уровнем,
## каждая неудача линейно повышает шанс следующей попытки (GDD v0.14, 8.6).

var config: CombatBalanceConfig
var equipment: EquipmentSystem
var failures: Dictionary = {}

func _init(p_equipment: EquipmentSystem, p_config: CombatBalanceConfig = null) -> void:
	equipment = p_equipment
	config = p_config if p_config != null else CombatBalanceConfig.new()

func _fail_count(character_id: String, slot: int) -> int:
	if not failures.has(character_id):
		return 0
	return int(failures[character_id].get(slot, 0))

func _set_fail_count(character_id: String, slot: int, value: int) -> void:
	if not failures.has(character_id):
		failures[character_id] = {}
	failures[character_id][slot] = maxi(0, value)

func get_success_chance(character_id: String, slot: int) -> float:
	var level := equipment.get_enchant_level(character_id, slot)
	var base := maxf(
		config.enchant_min_chance,
		config.enchant_base_chance - float(level) * config.enchant_chance_decay_per_level
	)
	return minf(1.0, base + float(_fail_count(character_id, slot)) * config.enchant_fail_bonus)

func attempt(character_id: String, slot: int, roll: float = -1.0) -> Dictionary:
	if not equipment.is_enchantable(slot):
		return {"success": false, "reason": "not_enchantable", "destroyed": false}
	var level := equipment.get_enchant_level(character_id, slot)
	if level >= config.enchant_max_level:
		return {"success": false, "reason": "max_level", "level": level, "destroyed": false}
	var chance := get_success_chance(character_id, slot)
	var actual_roll := roll if roll >= 0.0 else randf()
	if actual_roll < chance:
		equipment.set_enchant_level(character_id, slot, level + 1)
		_set_fail_count(character_id, slot, 0)
		return {
			"success": true,
			"level": level + 1,
			"chance": chance,
			"destroyed": false,
		}
	_set_fail_count(character_id, slot, _fail_count(character_id, slot) + 1)
	return {
		"success": false,
		"level": level,
		"chance": chance,
		"next_chance": get_success_chance(character_id, slot),
		"destroyed": false,
	}

func to_dict() -> Dictionary:
	var data: Dictionary = {}
	for character_id in failures:
		var slots: Dictionary = {}
		for slot in failures[character_id]:
			slots[str(slot)] = int(failures[character_id][slot])
		data[character_id] = slots
	return {"failures": data}

func from_dict(data: Dictionary) -> void:
	failures.clear()
	var stored: Variant = data.get("failures", {})
	if typeof(stored) != TYPE_DICTIONARY:
		return
	for character_id in stored:
		var slots: Dictionary = {}
		for slot_key in stored[character_id]:
			slots[int(slot_key)] = int(stored[character_id][slot_key])
		failures[String(character_id)] = slots
