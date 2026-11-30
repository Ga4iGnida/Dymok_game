class_name SignatureMechanics
extends RefCounted

## Сигнатурные пассивки и особые Ульты GDD v0.18, §4.5.
## Числовые коэффициенты берутся только из CombatBalanceConfig.

static func negative_effect_count(status: StatusManager) -> int:
	if status == null:
		return 0
	var count := 0
	for id in status.get_effect_ids():
		var category := int(status.get_effect(id).get("category", -1))
		if category in [
			int(StatusEffectData.Category.DEBUFF),
			int(StatusEffectData.Category.CONTROL),
			int(StatusEffectData.Category.SPECIAL_DEBUFF),
		]:
			count += 1
	if status.get_burn_count() > 0:
		count += 1
	if status.get_toxicity() > 0.0:
		count += 1
	if status.get_bleed_level() > 0.0:
		count += 1
	return count

## Таня: дебафы/DoT на ней усиливают урон и скорость инициативы.
static func tanya_damage_multiplier(status: StatusManager, config: CombatBalanceConfig) -> float:
	return 1.0 + float(negative_effect_count(status)) * config.tanya_debuff_damage_bonus_per_effect

static func tanya_initiative_multiplier(status: StatusManager, config: CombatBalanceConfig) -> float:
	return 1.0 + float(negative_effect_count(status)) * config.tanya_debuff_initiative_bonus_per_effect

## Лиза: попытка контроля по союзнику копит заряд до следующего лечения/рассеивания.
static func liza_add_control_charge(current: float, config: CombatBalanceConfig) -> float:
	return clampf(
		current + config.liza_control_charge_per_attempt, 0.0, config.liza_charge_max
	)

static func liza_heal_multiplier(charge: float, config: CombatBalanceConfig) -> float:
	return 1.0 + maxf(0.0, charge) * config.liza_charge_heal_bonus

## Женя: слабый ролл или отсутствие крита добавляет «Азарт».
static func zhenya_after_roll(
	stacks: int,
	roll: float,
	was_crit: bool,
	config: CombatBalanceConfig
) -> Dictionary:
	var gained := 0
	if roll < config.zhenya_bad_roll_threshold or not was_crit:
		gained = 1
	var next := mini(config.zhenya_gambler_max_stacks, stacks + gained)
	return {
		"stacks": next,
		"gained": gained,
		"crit_bonus": float(next) * config.zhenya_gambler_stack_crit_bonus,
		"jackpot": roll >= 0.98 and next >= config.zhenya_gambler_max_stacks,
	}

## Марго: страх или угроза вплотную дают уклонение и гарантированный крит.
static func margo_threat_bonus(
	distance_to_nearest_enemy: int,
	has_fear: bool,
	config: CombatBalanceConfig
) -> Dictionary:
	var threatened := has_fear or (
		distance_to_nearest_enemy >= 0
		and distance_to_nearest_enemy <= config.margo_close_threat_distance
	)
	return {
		"threatened": threatened,
		"evasion_bonus": config.margo_evasion_bonus if threatened else 0.0,
		"guaranteed_crit": threatened,
	}

## Артём: напиток даёт дополнительный ход и щит.
static func artem_drink_bonus(config: CombatBalanceConfig, is_drink: bool) -> Dictionary:
	if not is_drink:
		return {"extra_duration": 0, "shield": 0.0}
	return {
		"extra_duration": config.artem_drink_extra_duration,
		"shield": config.artem_drink_shield,
	}

## Руслан: «Инвентаризация» снимает бафы/щиты врагов и разгоняет отряд.
static func ruslan_inventory(
	enemy_statuses: Array,
	ally_statuses: Array,
	config: CombatBalanceConfig
) -> Dictionary:
	var removed_total := 0
	for status in enemy_statuses:
		if status is StatusManager:
			var removed: int = status.dispel(StatusManager.CleanseLevel.FULL)
			removed_total += removed
			status.apply_parameter_modifier(
				&"RUSLAN_ATTACK_DOWN",
				int(StatusEffectData.Category.DEBUFF),
				2,
				&"attack",
				-0.20
			)
			status.apply_parameter_modifier(
				&"RUSLAN_RESIST_DOWN",
				int(StatusEffectData.Category.DEBUFF),
				2,
				&"resistance",
				-0.15
			)
			status.apply_control(StatusManager.SLOW, 2)
	if removed_total > 0:
		for status in ally_statuses:
			if status is StatusManager:
				var buff := float(removed_total) * config.ruslan_team_combo_haste
				status.apply_buff(StatusManager.BUFF_INITIATIVE_HASTE, 2, buff * 20.0)
				status.apply_parameter_modifier(
					&"RUSLAN_TEAM_ATTACK",
					int(StatusEffectData.Category.BUFF),
					2,
					&"attack",
					buff
				)
	return {
		"removed": removed_total,
		"allies_buffed": ally_statuses.size() if removed_total > 0 else 0,
	}
