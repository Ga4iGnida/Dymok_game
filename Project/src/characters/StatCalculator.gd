class_name StatCalculator
extends RefCounted

## Линейная модель SPECIAL -> производные параметры (GDD v0.17, 8.3).
## Коэффициенты — только из CombatBalanceConfig.

var config: CombatBalanceConfig

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

func calculate(
	base: SpecialStats,
	base_move_range: int,
	equipment_bonuses: Dictionary = {},
	status: StatusManager = null,
	proficiency: WeaponProficiency = null,
	weapon_type: StringName = &"unarmed"
) -> Dictionary:
	var strength := base.get_value(&"strength")
	var perception := base.get_value(&"perception")
	var endurance := base.get_value(&"endurance")
	var charisma := base.get_value(&"charisma")
	var intelligence := base.get_value(&"intelligence")
	var agility := base.get_value(&"agility")
	var luck := base.get_value(&"luck")

	var attack := (
		config.attack_base
		+ strength * config.attack_per_strength
		+ float(equipment_bonuses.get("attack", 0.0))
	)
	if proficiency != null:
		attack *= proficiency.get_multiplier(weapon_type)
	if status != null:
		attack *= 1.0 + status.get_parameter_modifier(&"attack")
		attack *= status.get_outgoing_damage_multiplier()

	var accuracy := (
		config.accuracy_base
		+ perception * config.accuracy_per_perception
		+ float(equipment_bonuses.get("accuracy", 0.0))
	)
	if status != null:
		accuracy += status.get_accuracy_modifier() + status.get_parameter_modifier(&"accuracy")
	accuracy = clampf(accuracy, 0.0, config.accuracy_cap)

	var evasion := (
		config.evasion_base
		+ agility * config.evasion_per_agility
		+ float(equipment_bonuses.get("evasion", 0.0))
	)
	if status != null:
		evasion += status.get_parameter_modifier(&"evasion")
	evasion = clampf(evasion, 0.0, config.evasion_cap)

	var max_hp := maxi(
		1,
		config.base_hp
		+ endurance * config.hp_per_endurance
		+ int(equipment_bonuses.get("max_hp", 0))
	)
	var max_energy := maxi(
		0,
		config.base_energy
		+ intelligence * config.energy_per_intelligence
		+ int(equipment_bonuses.get("max_energy", 0))
	)
	var energy_regen := maxi(
		0,
		config.energy_regen_base
		+ roundi(intelligence * config.energy_regen_per_intelligence)
		+ int(equipment_bonuses.get("energy_regen", 0))
	)
	var initiative := (
		config.initiative_base
		+ agility * config.initiative_per_agility
		+ float(equipment_bonuses.get("initiative", 0.0))
	)
	if status != null:
		initiative *= maxf(0.0, 1.0 + status.get_parameter_modifier(&"initiative"))
	var move_range := (
		base_move_range
		+ int(equipment_bonuses.get("move_range", 0))
	)
	move_range = maxi(0, move_range)

	var heal_power := (
		config.heal_power_base
		+ charisma * config.heal_power_per_charisma
		+ float(equipment_bonuses.get("heal_power", 0.0))
	)
	if status != null:
		heal_power += status.get_parameter_modifier(&"heal_power")
	var penetration := (
		config.penetration_base
		+ perception * config.penetration_per_perception
		+ float(equipment_bonuses.get("penetration", 0.0))
	)
	var resistance_penalty := 0.0
	if status != null:
		resistance_penalty = status.get_resistance_penalty()
	var resistance_value := clampf(
		endurance * config.resistance_base_per_endurance
		+ float(equipment_bonuses.get("resistance_physical", 0.0))
		+ (status.get_parameter_modifier(&"resistance") if status != null else 0.0)
		- resistance_penalty,
		0.0,
		config.resistance_cap
	)
	var crit_chance := clampf(
		config.crit_chance_base
		+ luck * config.crit_chance_per_luck
		+ float(equipment_bonuses.get("crit_chance", 0.0))
		+ (status.get_parameter_modifier(&"crit_chance") if status != null else 0.0),
		0.0,
		1.0
	)
	var crit_damage := (
		config.crit_damage_base
		+ luck * config.crit_damage_per_luck
		+ float(equipment_bonuses.get("crit_damage", 0.0))
	)

	return {
		"attack": attack,
		"accuracy": accuracy,
		"evasion": evasion,
		"max_hp": max_hp,
		"max_energy": max_energy,
		"energy_regen": energy_regen,
		"initiative": initiative,
		"move_range": move_range,
		"heal_power": heal_power,
		"penetration": penetration,
		"resistance_physical": resistance_value,
		"resistance_dot": resistance_value,
		"crit_chance": crit_chance,
		"crit_damage": crit_damage,
	}
