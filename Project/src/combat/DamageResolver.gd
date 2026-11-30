class_name DamageResolver
extends RefCounted

## Фланкинг и прямая процентная модель сопротивлений (GDD v0.14, 6.2 и 6.6.1).

static func flank_multiplier(angle: int, config: CombatBalanceConfig) -> float:
	match angle:
		GridModel.AttackDirection.SIDE:
			return 1.0 + config.flank_side_damage_bonus
		GridModel.AttackDirection.BACK:
			return 1.0 + config.flank_back_damage_bonus
		_:
			return 1.0

## Ближняя атака со спины попадает гарантированно; дальняя — обычная проверка.
static func is_guaranteed_hit(angle: int, is_melee: bool, skill_guaranteed: bool = false) -> bool:
	return skill_guaranteed or (is_melee and angle == GridModel.AttackDirection.BACK)

static func effective_resistance(
	target_resistance: float,
	penetration: float,
	resistance_penalty: float,
	config: CombatBalanceConfig
) -> float:
	return clampf(target_resistance - penetration - resistance_penalty, 0.0, config.resistance_cap)

static func resolve(
	base_damage: float,
	angle: int,
	is_melee: bool,
	accuracy: float,
	evasion: float,
	target_resistance: float = 0.0,
	penetration: float = 0.0,
	resistance_penalty: float = 0.0,
	incoming_multiplier: float = 1.0,
	guaranteed_hit: bool = false,
	roll: float = 0.0,
	config: CombatBalanceConfig = null
) -> Dictionary:
	var cfg: CombatBalanceConfig = config if config != null else CombatBalanceConfig.new()
	var guaranteed := is_guaranteed_hit(angle, is_melee, guaranteed_hit)
	var chance := StatusManager.hit_chance(accuracy, evasion, guaranteed, cfg)
	var hit := guaranteed or roll < chance
	var flank := flank_multiplier(angle, cfg)
	var resistance := effective_resistance(
		target_resistance, penetration, resistance_penalty, cfg
	)
	var damage := 0.0
	if hit:
		damage = base_damage * flank * (1.0 - resistance) * incoming_multiplier
	return {
		"hit": hit,
		"guaranteed": guaranteed,
		"damage": damage,
		"flank_multiplier": flank,
		"effective_resistance": resistance,
		"hit_chance": chance,
	}
