extends Node

## Сквозное состояние вертикального среза: кошелёк, ростер, хаб и буфер вылазки.
## Autoload. JSON-сериализуется через SaveManager (отдельный слот от боевой песочницы).

const BUILDING_IDS: Array[String] = [
	"shop", "kitchen", "bar", "lounge", "vip", "computers", "housekeeping", "contracts"
]
const BUILDING_NAMES: Dictionary = {
	"shop": "Магазин «Дымка»",
	"kitchen": "Кухня Лаунджа",
	"bar": "Бар",
	"lounge": "Лаундж-зона",
	"vip": "Первая ВИПка",
	"computers": "Зона компов",
	"housekeeping": "Хоз-комната",
	"contracts": "Стойка Кирилла / Зона за лаунджем",
}
const STAFF_NAMES: Dictionary = {
	"kitchen": "Влад Су-шеф",
	"computers": "Илья Парижка",
	"housekeeping": "Александр Мебельщик",
	"contracts": "Кирилл Брат",
	"vip": "Руслан",
	"bar": "Артём",
	"shop": "Таня",
	"lounge": "Лиза",
}
const STAFF_SPECIAL: Dictionary = {
	"vlad": {"strength": 8, "perception": 8, "endurance": 10, "charisma": 12, "intelligence": 8, "agility": 8, "luck": 12},
	"ilya": {"strength": 5, "perception": 16, "endurance": 7, "charisma": 12, "intelligence": 17, "agility": 9, "luck": 10},
	"furniture": {"strength": 14, "perception": 10, "endurance": 12, "charisma": 7, "intelligence": 8, "agility": 6, "luck": 8},
	"kirill": {"strength": 10, "perception": 10, "endurance": 10, "charisma": 15, "intelligence": 12, "agility": 11, "luck": 13},
}
const ALLY_IDS: Array[String] = ["tanya", "liza", "rita", "zhenya", "artem", "ruslan"]
const DEFAULT_PARTY: Array[String] = ["newcomer", "tanya", "liza", "rita"]
const EXPEDITION_EVENTS: Array[Dictionary] = [
	{
		"id": "phone_call",
		"title": "Звонок из сотовой связи",
		"text": "Неизвестный номер. В трубке хрипят, кашляют и обещают «серьёзный заказ» у Немировича. Похоже, кто-то перепутал тебя с курьером. Или наоборот.",
		"choices": [
			{"id": "answer", "label": "Ответить"},
			{"id": "drop", "label": "Сбросить"},
		],
	},
	{
		"id": "dzen_sink",
		"title": "Раковина Дзена",
		"text": "У стены во дворе кто-то оставил раковину с надписью «Дзен». Внутри — засохшая жижа, монета и странное чувство, что это не просто мусор.",
		"choices": [
			{"id": "fix", "label": "Починить и забрать"},
			{"id": "spit", "label": "Плюнуть и уйти"},
		],
	},
]

var config: CombatBalanceConfig
var wallet: CurrencyWallet
var materials: Dictionary = {"wood": 0, "building_materials": 0, "stone": 0}
var roster: Array[CharacterData] = []
var roster_by_id: Dictionary = {}
var character_states: Dictionary = {}
var active_party_ids: Array[String] = []
var consumables: Dictionary = {}
var hub_state: Dictionary = {}
var expedition_buffer: Dictionary = {}
var current_encounter: Dictionary = {}
var last_summary: Dictionary = {}
var initialized: bool = false

func _ready() -> void:
	if not initialized:
		initialize()

func initialize() -> void:
	if initialized:
		return
	config = CombatBalanceConfig.new()
	wallet = CurrencyWallet.new(config)
	roster = RosterLoader.load_roster()
	roster_by_id.clear()
	for character in roster:
		roster_by_id[character.id] = character
	_reset_character_states()
	_reset_hub()
	_reset_buffer()
	consumables = {"food_shaurma": 2, "drink_energy": 2, "medkit": 1}
	active_party_ids.assign(DEFAULT_PARTY)
	initialized = true

func new_game(start_weapon: String = "blunt") -> void:
	config = CombatBalanceConfig.new()
	wallet = CurrencyWallet.new(config)
	wallet.add("tugriki", config.hub_new_game_tugriki)
	materials = {
		"wood": config.hub_new_game_wood,
		"building_materials": config.hub_new_game_materials,
		"stone": config.hub_new_game_stone,
	}
	roster = RosterLoader.load_roster()
	roster_by_id.clear()
	for character in roster:
		roster_by_id[character.id] = character
	_reset_character_states()
	var weapon := WeaponProficiency.normalize_key(StringName(start_weapon))
	if not WeaponProficiency.CATEGORY_KEYS.has(weapon):
		weapon = &"blunt"
	var newcomer_state: Dictionary = character_states["newcomer"]
	var levels: Dictionary = newcomer_state["weapon_levels"]
	for category in WeaponProficiency.CATEGORY_KEYS:
		levels[String(category)] = 50
	levels[String(weapon)] = 60
	newcomer_state["weapon_levels"] = levels
	_reset_hub()
	_reset_buffer()
	consumables = {"food_shaurma": 2, "drink_energy": 2, "medkit": 1}
	active_party_ids.assign(DEFAULT_PARTY)
	initialized = true
	last_summary = {}

func _reset_character_states() -> void:
	character_states.clear()
	for character in roster:
		var levels: Dictionary = character.weapon_levels.duplicate(true)
		for category in WeaponProficiency.CATEGORY_KEYS:
			if not levels.has(String(category)):
				levels[String(category)] = 50
		character_states[character.id] = {
			"level": 1,
			"xp": 0,
			"unspent_special_points": 0,
			"unspent_passive_points": 0,
			"weapon_levels": levels,
			"unlocked_passives": ["root"],
			"ult_charge": 0.0,
			"boss_points_claimed": [],
		}

func _reset_hub() -> void:
	var levels: Dictionary = {}
	var assigned: Dictionary = {}
	var queues: Dictionary = {}
	for building_id in BUILDING_IDS:
		levels[building_id] = 1
		assigned[building_id] = _default_staff_for(building_id)
		queues[building_id] = []
	hub_state = {
		"levels": levels,
		"assigned": assigned,
		"queues": queues,
		"expedition_day": 1,
		"wanted_runs_left": config.hub_wanted_runs,
		"wanted_reason": "Патрули НСК",
		"prison_cycles_skipped": 0,
		"prison_fine": 0,
		"prison_debuff": 0,
	}

func _reset_buffer() -> void:
	expedition_buffer = {
		"active": false,
		"loot": {"tugriki": 0, "zhizha": 0},
		"materials": {"wood": 0, "building_materials": 0, "stone": 0},
		"xp_earned": 0,
		"defeated_groups": [],
		"crates_looted": [],
		"temp_buffs": [],
		"event": {},
		"player_position": {"x": 0.0, "y": 0.0},
	}
	current_encounter = {}

func _default_staff_for(building_id: String) -> String:
	match building_id:
		"kitchen": return "vlad"
		"computers": return "ilya"
		"housekeeping": return "furniture"
		"contracts": return "kirill"
		"vip": return "ruslan"
		"bar": return "artem"
		"shop": return "tanya"
		"lounge": return "liza"
	return ""

func get_character(id: String) -> CharacterData:
	return roster_by_id.get(id)

func get_state(id: String) -> Dictionary:
	return character_states.get(id, {})

func get_active_party() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for id in active_party_ids:
		var character: CharacterData = get_character(id)
		if character != null:
			result.append(character)
	return result

func set_active_party(ids: Array) -> bool:
	var selected: Array[String] = ["newcomer"]
	for raw in ids:
		var id := String(raw)
		if id == "newcomer" or not ALLY_IDS.has(id) or selected.has(id):
			continue
		selected.append(id)
	for id in ALLY_IDS:
		if selected.size() >= 4:
			break
		if not selected.has(id):
			selected.append(id)
	if selected.size() > 4:
		selected.resize(4)
	active_party_ids = selected
	return true

func get_ult_charge(id: String) -> float:
	return float(get_state(id).get("ult_charge", 0.0))

func set_ult_charge(id: String, value: float) -> void:
	var state := get_state(id)
	if not state.is_empty():
		state["ult_charge"] = clampf(value, 0.0, 100.0)

func reset_ult_charges() -> void:
	for id in character_states:
		character_states[id]["ult_charge"] = 0.0

func get_passive_points(id: String) -> int:
	return int(get_state(id).get("unspent_passive_points", 0))

func grant_passive_points(id: String, amount: int) -> void:
	var state := get_state(id)
	if not state.is_empty():
		state["unspent_passive_points"] = maxi(0, get_passive_points(id) + amount)

func unlock_passive(id: String, node_id: String, tree: PassiveTreeData) -> bool:
	var state := get_state(id)
	if state.is_empty() or tree == null or get_passive_points(id) <= 0:
		return false
	var unlocked: Array = state.get("unlocked_passives", ["root"])
	if not tree.can_unlock(node_id, unlocked):
		return false
	if not tree.unlock(node_id, unlocked):
		return false
	state["unlocked_passives"] = unlocked
	state["unspent_passive_points"] = get_passive_points(id) - 1
	return true

func reset_passives(id: String) -> bool:
	var state := get_state(id)
	if state.is_empty():
		return false
	var unlocked: Array = state.get("unlocked_passives", ["root"])
	var refund := maxi(0, unlocked.size() - 1)
	if not wallet.perform_reset(CurrencyWallet.ResetCategory.PASSIVES):
		return false
	state["unlocked_passives"] = ["root"]
	state["unspent_passive_points"] = get_passive_points(id) + refund
	return true

func claim_boss_points(id: String, boss_id: String) -> bool:
	var state := get_state(id)
	if state.is_empty():
		return false
	var claimed: Array = state.get("boss_points_claimed", [])
	if claimed.has(boss_id):
		return false
	claimed.append(boss_id)
	state["boss_points_claimed"] = claimed
	state["unspent_passive_points"] = get_passive_points(id) + 1
	return true

func add_character_xp(id: String, amount: int) -> Dictionary:
	var state := get_state(id)
	if state.is_empty() or amount <= 0:
		return {}
	var progression := LevelProgression.new(config)
	progression.from_dict(state)
	var result := progression.add_xp(amount)
	state["level"] = progression.level
	state["xp"] = progression.xp
	state["unspent_special_points"] = progression.unspent_special_points
	state["unspent_passive_points"] = progression.unspent_passive_points
	return result

func get_building_level(building_id: String) -> int:
	return int(hub_state.get("levels", {}).get(building_id, 1))

func get_assigned_npc(building_id: String) -> String:
	return String(hub_state.get("assigned", {}).get(building_id, ""))

func get_upgrade_cost(building_id: String) -> Dictionary:
	var level := get_building_level(building_id)
	if level >= config.hub_max_building_level:
		return {}
	var next_level := level + 1
	return {
		"tugriki": config.hub_upgrade_base_tugriki + (next_level - 1) * config.hub_upgrade_step_tugriki,
		"wood": config.hub_upgrade_wood_base + (next_level - 1) * config.hub_upgrade_wood_step,
		"building_materials": config.hub_upgrade_materials_base + (next_level - 1) * config.hub_upgrade_materials_step,
		"stone": config.hub_upgrade_stone_base + maxi(0, next_level - 2) * config.hub_upgrade_stone_step,
	}

func can_upgrade_building(building_id: String) -> bool:
	var cost := get_upgrade_cost(building_id)
	if cost.is_empty():
		return false
	if not wallet.can_afford("tugriki", int(cost["tugriki"])):
		return false
	for key in ["wood", "building_materials", "stone"]:
		if int(materials.get(key, 0)) < int(cost.get(key, 0)):
			return false
	return true

func upgrade_building(building_id: String) -> bool:
	if not can_upgrade_building(building_id):
		return false
	var cost := get_upgrade_cost(building_id)
	wallet.spend("tugriki", int(cost["tugriki"]))
	for key in ["wood", "building_materials", "stone"]:
		materials[key] = maxi(0, int(materials.get(key, 0)) - int(cost.get(key, 0)))
	var levels: Dictionary = hub_state["levels"]
	levels[building_id] = clampi(get_building_level(building_id) + 1, 1, config.hub_max_building_level)
	return true

func assign_npc(building_id: String, character_id: String) -> bool:
	if not BUILDING_IDS.has(building_id):
		return false
	if (
		character_id != ""
		and roster_by_id.get(character_id) == null
		and not STAFF_SPECIAL.has(character_id)
	):
		return false
	hub_state["assigned"][building_id] = character_id
	return true

func get_npc_boost(building_id: String) -> Dictionary:
	var npc_id := get_assigned_npc(building_id)
	if npc_id == "":
		return {"npc": "", "speed": 1.0, "quality": 1.0, "quantity": 1.0, "score": 0.0}
	var special: Dictionary = {}
	var character: CharacterData = roster_by_id.get(npc_id)
	if character != null:
		special = character.base_stats.get_all_values()
	else:
		special = STAFF_SPECIAL.get(npc_id, {})
	var score := 0.0
	match building_id:
		"shop":
			score = float(special.get("charisma", 10) + special.get("luck", 10))
		"kitchen":
			score = float(special.get("intelligence", 10) + special.get("luck", 10) + special.get("charisma", 10))
		"bar":
			score = float(special.get("charisma", 10) + special.get("agility", 10))
		"lounge":
			score = float(special.get("charisma", 10) + special.get("endurance", 10))
		"vip":
			score = float(special.get("strength", 10) + special.get("endurance", 10) + special.get("agility", 10))
		"computers":
			score = float(special.get("intelligence", 10) + special.get("perception", 10))
		"housekeeping":
			score = float(special.get("intelligence", 10) + special.get("perception", 10) + special.get("strength", 10))
		"contracts":
			score = float(special.get("charisma", 10) + special.get("luck", 10) + special.get("perception", 10))
	var speed := 1.0 + score * config.hub_npc_speed_per_point
	var quality := 1.0 + score * config.hub_npc_quality_per_point
	var quantity := 1.0 + score * config.hub_npc_quantity_per_point
	var cap := 1.0 + config.hub_npc_boost_cap
	return {
		"npc": npc_id,
		"speed": minf(cap, speed),
		"quality": minf(cap, quality),
		"quantity": minf(cap, quantity),
		"score": score,
	}

func start_building_job(building_id: String, action: String = "auto") -> Dictionary:
	if not BUILDING_IDS.has(building_id):
		return {}
	var boost := get_npc_boost(building_id)
	var ticks := maxi(1, 3 - int(floor((float(boost["speed"]) - 1.0) * 4.0)))
	var job := {
		"building": building_id,
		"action": action,
		"remaining": ticks,
		"speed": boost["speed"],
		"quality": boost["quality"],
		"quantity": boost["quantity"],
	}
	match building_id:
		"kitchen":
			job["kind"] = "food"
			job["item"] = "food_shaurma"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		"bar":
			job["kind"] = "drink"
			job["item"] = "drink_energy"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		"housekeeping":
			job["kind"] = "craft"
			job["item"] = "material_kit"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		"vip":
			job["kind"] = "physical_training"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		"computers":
			job["kind"] = "mental_training"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		"contracts":
			job["kind"] = "background_expedition"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		"lounge":
			job["kind"] = "rest_xp"
			job["amount"] = maxi(1, roundi(1.0 * float(boost["quantity"])))
		_:
			job["kind"] = "passive"
			job["amount"] = 1
	hub_state["queues"][building_id].append(job)
	return job

func tick_hub() -> Dictionary:
	var summary := {
		"tugriki": 0,
		"materials": {"wood": 0, "building_materials": 0, "stone": 0},
		"consumables": {},
		"xp": 0,
		"completed": [],
		"prison_skipped": false,
	}
	if int(hub_state.get("prison_cycles_skipped", 0)) > 0:
		hub_state["prison_cycles_skipped"] = int(hub_state["prison_cycles_skipped"]) - 1
		summary["prison_skipped"] = true
		last_summary = summary.duplicate(true)
		return summary
	var shop_level := get_building_level("shop")
	var shop_boost := get_npc_boost("shop")
	var income := roundi(float(shop_level * config.hub_shop_income_per_level) * float(shop_boost["quantity"]))
	wallet.add("tugriki", income)
	summary["tugriki"] = income
	var lounge_xp := get_building_level("lounge") * config.hub_lounge_xp_per_level
	for character_id in ALLY_IDS:
		if character_id != "":
			add_character_xp(character_id, lounge_xp)
	summary["xp"] = lounge_xp
	for building_id in BUILDING_IDS:
		var queue: Array = hub_state["queues"].get(building_id, [])
		var remaining_jobs: Array = []
		for job in queue:
			if typeof(job) != TYPE_DICTIONARY:
				continue
			job["remaining"] = int(job.get("remaining", 1)) - 1
			if int(job["remaining"]) > 0:
				remaining_jobs.append(job)
				continue
			_complete_job(job, summary)
			summary["completed"].append(building_id)
		hub_state["queues"][building_id] = remaining_jobs
	last_summary = summary.duplicate(true)
	return summary

func _complete_job(job: Dictionary, summary: Dictionary) -> void:
	var kind := String(job.get("kind", ""))
	var amount := int(job.get("amount", 1))
	match kind:
		"food", "drink", "craft":
			var item := String(job.get("item", "food_shaurma"))
			add_consumable(item, amount)
			summary["consumables"][item] = int(summary["consumables"].get(item, 0)) + amount
		"physical_training", "mental_training":
			var building := String(job.get("building", "vip"))
			var npc_id := get_assigned_npc(building)
			if roster_by_id.has(npc_id):
				var state := get_state(npc_id)
				state["unspent_special_points"] = int(state.get("unspent_special_points", 0)) + amount
		"background_expedition":
			var wood := maxi(1, amount)
			materials["wood"] = int(materials.get("wood", 0)) + wood
			materials["building_materials"] = int(materials.get("building_materials", 0)) + maxi(1, amount - 1)
			summary["materials"]["wood"] += wood
			summary["materials"]["building_materials"] += maxi(1, amount - 1)
		"rest_xp":
			for id in ALLY_IDS:
				add_character_xp(id, maxi(1, amount * 2))
		_:
			pass

func add_consumable(id: String, amount: int) -> void:
	if id.is_empty() or amount <= 0:
		return
	consumables[id] = int(consumables.get(id, 0)) + amount

func consume_consumable(id: String) -> bool:
	var count := int(consumables.get(id, 0))
	if count <= 0:
		return false
	if count == 1:
		consumables.erase(id)
	else:
		consumables[id] = count - 1
	return true

func start_expedition(event_seed: int = -1) -> void:
	_reset_buffer()
	expedition_buffer["active"] = true
	expedition_buffer["event"] = roll_expedition_event(event_seed)
	current_encounter = {}

func roll_expedition_event(event_seed: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if event_seed >= 0:
		rng.seed = event_seed
	else:
		rng.randomize()
	var event: Dictionary = EXPEDITION_EVENTS[rng.randi_range(0, EXPEDITION_EVENTS.size() - 1)].duplicate(true)
	event["resolved"] = false
	event["choice"] = ""
	event["position"] = {"x": 1050.0, "y": 650.0}
	return event

func get_expedition_event() -> Dictionary:
	return expedition_buffer.get("event", {})

func resolve_expedition_event(choice_id: String) -> Dictionary:
	var event: Dictionary = get_expedition_event()
	if event.is_empty() or bool(event.get("resolved", false)):
		return {}
	var choices: Array = event.get("choices", [])
	var chosen: Dictionary = {}
	for choice in choices:
		if String(choice.get("id", "")) == choice_id:
			chosen = choice
			break
	if chosen.is_empty():
		return {}
	var reward := {"tugriki": 0, "zhizha": 0, "materials": {"wood": 0, "building_materials": 0, "stone": 0}, "buff": ""}
	match String(event.get("id", "")):
		"phone_call":
			if choice_id == "answer":
				reward["tugriki"] = config.expedition_event_phone_tugriki
				reward["materials"]["wood"] = config.expedition_event_phone_wood
				reward["buff"] = "Связи на районе"
			else:
				reward["tugriki"] = config.expedition_event_phone_drop_tugriki
				reward["materials"]["stone"] = config.expedition_event_phone_drop_stone
				reward["buff"] = "Тишина в трубке"
		"dzen_sink":
			if choice_id == "fix":
				reward["zhizha"] = config.expedition_event_dzen_zhizha
				reward["materials"]["stone"] = config.expedition_event_dzen_stone
				reward["buff"] = "Дзен"
			else:
				reward["tugriki"] = config.expedition_event_dzen_tugriki
				reward["buff"] = "Раздражение"
		_:
			return {}
	expedition_buffer["loot"]["tugriki"] = int(expedition_buffer["loot"].get("tugriki", 0)) + int(reward["tugriki"])
	expedition_buffer["loot"]["zhizha"] = int(expedition_buffer["loot"].get("zhizha", 0)) + int(reward["zhizha"])
	for key in ["wood", "building_materials", "stone"]:
		expedition_buffer["materials"][key] = int(expedition_buffer["materials"].get(key, 0)) + int(reward["materials"][key])
	var buff := String(reward["buff"])
	if not buff.is_empty():
		expedition_buffer["temp_buffs"].append({
			"id": String(event.get("id", "")),
			"name": buff,
			"runs": config.expedition_event_buff_runs,
		})
	event["resolved"] = true
	event["choice"] = choice_id
	expedition_buffer["event"] = event
	return reward

func set_expedition_position(position: Vector2) -> void:
	expedition_buffer["player_position"] = {"x": position.x, "y": position.y}

func get_expedition_position(default_value: Vector2 = Vector2(180, 360)) -> Vector2:
	var stored: Dictionary = expedition_buffer.get("player_position", {})
	return Vector2(float(stored.get("x", default_value.x)), float(stored.get("y", default_value.y)))

func begin_encounter(encounter: Dictionary) -> void:
	current_encounter = encounter.duplicate(true)

func resolve_battle(victory: bool) -> void:
	if current_encounter.is_empty():
		return
	if victory:
		var group_id := String(current_encounter.get("id", ""))
		var defeated: Array = expedition_buffer.get("defeated_groups", [])
		if not defeated.has(group_id):
			defeated.append(group_id)
		expedition_buffer["defeated_groups"] = defeated
		expedition_buffer["xp_earned"] = int(expedition_buffer.get("xp_earned", 0)) + int(current_encounter.get("xp", 0))
		expedition_buffer["loot"]["tugriki"] = int(expedition_buffer["loot"].get("tugriki", 0)) + int(current_encounter.get("tugriki", 0))
		var enc_materials: Dictionary = current_encounter.get("materials", {})
		for key in ["wood", "building_materials", "stone"]:
			expedition_buffer["materials"][key] = int(expedition_buffer["materials"].get(key, 0)) + int(enc_materials.get(key, 0))
	else:
		reset_ult_charges()
		expedition_buffer["defeated_groups"] = expedition_buffer.get("defeated_groups", [])
	current_encounter = {}

func complete_expedition(success: bool) -> Dictionary:
	var summary := {
		"success": success,
		"tugriki": 0,
		"materials": {"wood": 0, "building_materials": 0, "stone": 0},
		"xp": 0,
		"hub": {},
	}
	var xp := int(expedition_buffer.get("xp_earned", 0))
	if success:
		var loot: Dictionary = expedition_buffer.get("loot", {})
		var payout := int(loot.get("tugriki", 0))
		wallet.add("tugriki", payout)
		wallet.add("zhizha", int(loot.get("zhizha", 0)))
		summary["tugriki"] = payout
		var buffer_materials: Dictionary = expedition_buffer.get("materials", {})
		for key in ["wood", "building_materials", "stone"]:
			var amount := int(buffer_materials.get(key, 0))
			materials[key] = int(materials.get(key, 0)) + amount
			summary["materials"][key] = amount
		summary["xp"] = xp
	else:
		xp = roundi(float(xp) * 0.30)
		summary["xp"] = xp
	for id in active_party_ids:
		if xp > 0:
			add_character_xp(id, xp)
		set_ult_charge(id, 0.0)
	hub_state["expedition_day"] = int(hub_state.get("expedition_day", 1)) + 1
	if success:
		hub_state["wanted_runs_left"] = maxi(0, int(hub_state.get("wanted_runs_left", 0)) - 1)
		if int(hub_state["wanted_runs_left"]) == 0:
			hub_state["wanted_reason"] = ""
	summary["wanted_runs_left"] = int(hub_state.get("wanted_runs_left", 0))
	summary["prison_debuff"] = int(hub_state.get("prison_debuff", 0))
	summary["hub"] = tick_hub()
	var debuff := int(hub_state.get("prison_debuff", 0))
	if debuff > 0:
		hub_state["prison_debuff"] = debuff - 1
	last_summary = summary.duplicate(true)
	_reset_buffer()
	return summary

func is_vanjilov_available() -> bool:
	var day := int(hub_state.get("expedition_day", 1))
	return day % config.hub_vanjilov_cycle == 0

func start_wanted(runs: int = -1, reason: String = "Полицейский супербосс") -> void:
	hub_state["wanted_runs_left"] = config.hub_wanted_runs if runs < 0 else maxi(0, runs)
	hub_state["wanted_reason"] = reason if int(hub_state["wanted_runs_left"]) > 0 else ""

func get_wanted_status() -> Dictionary:
	return {
		"active": int(hub_state.get("wanted_runs_left", 0)) > 0,
		"runs_left": int(hub_state.get("wanted_runs_left", 0)),
		"reason": String(hub_state.get("wanted_reason", "")),
		"bribe_cost": config.hub_wanted_bribe_tugriki,
	}

func pay_wanted_bribe(cost: int = -1) -> bool:
	var amount := config.hub_wanted_bribe_tugriki if cost < 0 else maxi(0, cost)
	if int(hub_state.get("wanted_runs_left", 0)) <= 0:
		return false
	if not wallet.spend("tugriki", amount):
		return false
	hub_state["wanted_runs_left"] = 0
	hub_state["wanted_reason"] = ""
	return true

func clear_wanted() -> void:
	hub_state["wanted_runs_left"] = 0
	hub_state["wanted_reason"] = ""

func get_prison_status() -> Dictionary:
	return {
		"active": int(hub_state.get("prison_cycles_skipped", 0)) > 0
			or int(hub_state.get("prison_debuff", 0)) > 0,
		"cycles_left": int(hub_state.get("prison_cycles_skipped", 0)),
		"fine": int(hub_state.get("prison_fine", 0)),
		"debuff_runs": int(hub_state.get("prison_debuff", 0)),
		"bail_cost": config.hub_prison_bail_tugriki,
	}

func apply_prison(cycles: int = -1, fine: int = -1, debuff_runs: int = -1) -> void:
	var skipped := config.hub_prison_cycles if cycles < 0 else maxi(0, cycles)
	var penalty := config.hub_prison_fine_tugriki if fine < 0 else maxi(0, fine)
	var debuff := config.hub_prison_debuff_runs if debuff_runs < 0 else maxi(0, debuff_runs)
	hub_state["prison_cycles_skipped"] = int(hub_state.get("prison_cycles_skipped", 0)) + skipped
	hub_state["prison_fine"] = int(hub_state.get("prison_fine", 0)) + penalty
	hub_state["prison_debuff"] = maxi(int(hub_state.get("prison_debuff", 0)), debuff)
	wallet.spend("tugriki", mini(wallet.tugriki, penalty))

func pay_prison_bail(cost: int = -1) -> bool:
	var amount := config.hub_prison_bail_tugriki if cost < 0 else maxi(0, cost)
	if int(hub_state.get("prison_cycles_skipped", 0)) <= 0 and int(hub_state.get("prison_debuff", 0)) <= 0:
		return false
	if not wallet.spend("tugriki", amount):
		return false
	hub_state["prison_cycles_skipped"] = 0
	hub_state["prison_fine"] = 0
	hub_state["prison_debuff"] = 0
	return true

func to_dict() -> Dictionary:
	return {
		"wallet": wallet.to_dict(),
		"materials": materials.duplicate(true),
		"character_states": character_states.duplicate(true),
		"active_party_ids": active_party_ids.duplicate(),
		"consumables": consumables.duplicate(true),
		"hub_state": hub_state.duplicate(true),
		"expedition_buffer": expedition_buffer.duplicate(true),
		"current_encounter": current_encounter.duplicate(true),
	}

func from_dict(data: Dictionary) -> void:
	initialize()
	wallet.from_dict(data.get("wallet", {}))
	var stored_materials: Variant = data.get("materials", {})
	if typeof(stored_materials) == TYPE_DICTIONARY:
		for key in ["wood", "building_materials", "stone"]:
			materials[key] = int(stored_materials.get(key, 0))
	var stored_states: Variant = data.get("character_states", {})
	if typeof(stored_states) == TYPE_DICTIONARY:
		for id in stored_states:
			if character_states.has(id) and typeof(stored_states[id]) == TYPE_DICTIONARY:
				var defaults: Dictionary = character_states[id]
				var incoming: Dictionary = stored_states[id]
				for key in incoming:
					defaults[key] = incoming[key]
	var stored_party: Variant = data.get("active_party_ids", [])
	if typeof(stored_party) == TYPE_ARRAY:
		set_active_party(stored_party)
	var stored_consumables: Variant = data.get("consumables", {})
	if typeof(stored_consumables) == TYPE_DICTIONARY:
		consumables = stored_consumables.duplicate(true)
	var stored_hub: Variant = data.get("hub_state", {})
	if typeof(stored_hub) == TYPE_DICTIONARY:
		for key in stored_hub:
			hub_state[key] = stored_hub[key]
		for building_id in BUILDING_IDS:
			if not hub_state["levels"].has(building_id):
				hub_state["levels"][building_id] = 1
			if not hub_state["assigned"].has(building_id):
				hub_state["assigned"][building_id] = _default_staff_for(building_id)
			if not hub_state["queues"].has(building_id):
				hub_state["queues"][building_id] = []
	var stored_buffer: Variant = data.get("expedition_buffer", {})
	if typeof(stored_buffer) == TYPE_DICTIONARY:
		expedition_buffer = stored_buffer.duplicate(true)
	var stored_encounter: Variant = data.get("current_encounter", {})
	if typeof(stored_encounter) == TYPE_DICTIONARY:
		current_encounter = stored_encounter.duplicate(true)

func save_game() -> bool:
	return SaveManager.save_game_data(to_dict())

func load_game() -> bool:
	var data := SaveManager.load_game_data()
	if data.is_empty():
		return false
	from_dict(data)
	return true

func has_save() -> bool:
	return SaveManager.has_game_save()

func delete_save() -> void:
	SaveManager.delete_game_save()
