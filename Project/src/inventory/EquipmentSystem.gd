class_name EquipmentSystem
extends RefCounted

## Бесконечный инвентарь, 5 грейдов и 6 затачиваемых слотов + косметический (GDD v0.14, 8.6).

enum Grade { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
enum Slot { HEAD, BODY, HANDS, LEGS, WEAPON, ACCESSORY, COSMETIC }

const GRADE_NAMES: Dictionary = {
	int(Grade.COMMON): "Обычный",
	int(Grade.UNCOMMON): "Необычный",
	int(Grade.RARE): "Редкий",
	int(Grade.EPIC): "Эпический",
	int(Grade.LEGENDARY): "Легендарный",
}
const SLOT_NAMES: Dictionary = {
	int(Slot.HEAD): "Голова",
	int(Slot.BODY): "Тело",
	int(Slot.HANDS): "Руки",
	int(Slot.LEGS): "Ноги",
	int(Slot.WEAPON): "Оружие",
	int(Slot.ACCESSORY): "Аксессуар",
	int(Slot.COSMETIC): "Косметика",
}

var config: CombatBalanceConfig
var inventory: Array = []
var equipped: Dictionary = {}
var enchant_levels: Dictionary = {}

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

func add_item(item: Dictionary) -> void:
	if String(item.get("id", "")) == "":
		return
	inventory.append(item.duplicate(true))

func find_item(item_id: String) -> Dictionary:
	for item in inventory:
		if String(item.get("id", "")) == item_id:
			return item
	return {}

func equip(character_id: String, item_id: String) -> bool:
	var item := find_item(item_id)
	if item.is_empty():
		return false
	var slot := int(item.get("slot", -1))
	if slot < int(Slot.HEAD) or slot > int(Slot.COSMETIC):
		return false
	if not equipped.has(character_id):
		equipped[character_id] = {}
	equipped[character_id][slot] = item_id
	return true

func unequip(character_id: String, slot: int) -> bool:
	if not equipped.has(character_id) or not equipped[character_id].has(slot):
		return false
	equipped[character_id].erase(slot)
	return true

func get_equipped_item(character_id: String, slot: int) -> Dictionary:
	if not equipped.has(character_id):
		return {}
	var item_id := String(equipped[character_id].get(slot, ""))
	if item_id == "":
		return {}
	return find_item(item_id)

func is_enchantable(slot: int) -> bool:
	return slot >= int(Slot.HEAD) and slot <= int(Slot.ACCESSORY)

func get_enchant_level(character_id: String, slot: int) -> int:
	if not enchant_levels.has(character_id):
		return 0
	return int(enchant_levels[character_id].get(slot, 0))

func set_enchant_level(character_id: String, slot: int, level: int) -> void:
	if not enchant_levels.has(character_id):
		enchant_levels[character_id] = {}
	enchant_levels[character_id][slot] = clampi(level, 0, config.enchant_max_level)

## Сумма статов надетых вещей и бонусов заточки слотов. Заточка живёт на слоте.
func get_stat_bonuses(character_id: String) -> Dictionary:
	var totals: Dictionary = {}
	var slots: Dictionary = equipped.get(character_id, {})
	for slot in slots:
		var item := find_item(String(slots[slot]))
		if item.is_empty():
			continue
		var stats: Variant = item.get("stats", {})
		if typeof(stats) == TYPE_DICTIONARY:
			for key in stats:
				totals[key] = float(totals.get(key, 0.0)) + float(stats[key])
		var level := get_enchant_level(character_id, int(slot))
		if level <= 0:
			continue
		if int(slot) == int(Slot.WEAPON):
			totals["attack"] = float(totals.get("attack", 0.0)) + level * config.enchant_attack_per_level
		elif int(slot) != int(Slot.COSMETIC):
			totals["resistance_physical"] = float(
				totals.get("resistance_physical", 0.0)
			) + level * config.enchant_resistance_per_level
			totals["max_hp"] = float(totals.get("max_hp", 0.0)) + level * config.enchant_hp_per_level
	return totals

func to_dict() -> Dictionary:
	var equipped_data: Dictionary = {}
	for character_id in equipped:
		var slots: Dictionary = {}
		for slot in equipped[character_id]:
			slots[str(slot)] = equipped[character_id][slot]
		equipped_data[character_id] = slots
	var enchant_data: Dictionary = {}
	for character_id in enchant_levels:
		var slots: Dictionary = {}
		for slot in enchant_levels[character_id]:
			slots[str(slot)] = int(enchant_levels[character_id][slot])
		enchant_data[character_id] = slots
	return {
		"inventory": inventory.duplicate(true),
		"equipped": equipped_data,
		"enchant_levels": enchant_data,
	}

func from_dict(data: Dictionary) -> void:
	inventory.clear()
	equipped.clear()
	enchant_levels.clear()
	var stored_inventory: Variant = data.get("inventory", [])
	if typeof(stored_inventory) == TYPE_ARRAY:
		for item in stored_inventory:
			if typeof(item) == TYPE_DICTIONARY:
				inventory.append(item.duplicate(true))
	var stored_equipped: Variant = data.get("equipped", {})
	if typeof(stored_equipped) == TYPE_DICTIONARY:
		for character_id in stored_equipped:
			var slots: Dictionary = {}
			for slot_key in stored_equipped[character_id]:
				slots[int(slot_key)] = String(stored_equipped[character_id][slot_key])
			equipped[String(character_id)] = slots
	var stored_enchant: Variant = data.get("enchant_levels", {})
	if typeof(stored_enchant) == TYPE_DICTIONARY:
		for character_id in stored_enchant:
			var slots: Dictionary = {}
			for slot_key in stored_enchant[character_id]:
				slots[int(slot_key)] = int(stored_enchant[character_id][slot_key])
			enchant_levels[String(character_id)] = slots
