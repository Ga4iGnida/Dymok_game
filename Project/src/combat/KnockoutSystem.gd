class_name KnockoutSystem
extends RefCounted

## Нокаут, полоска добивания и условие поражения (GDD v0.17, 6.4).

enum State { ACTIVE, KNOCKED_OUT, FINISHED }

static func initial_bar(config: CombatBalanceConfig = null) -> int:
	var cfg: CombatBalanceConfig = config if config != null else CombatBalanceConfig.new()
	return cfg.knockout_bar_max

## Каждый новый нокаут в том же бою начинается с полной полоски.
static func new_knockout_bar(config: CombatBalanceConfig = null) -> int:
	return initial_bar(config)

static func apply_hit(bar: int) -> int:
	return maxi(0, bar - 1)

static func apply_dot_ticks(bar: int, sources: int) -> int:
	return maxi(0, bar - maxi(0, sources))

static func is_finished(bar: int) -> bool:
	return bar <= 0

static func can_revive(state: int, bar: int) -> bool:
	return state == int(State.KNOCKED_OUT) and bar > 0

static func revive_hp(config: CombatBalanceConfig = null) -> int:
	var cfg: CombatBalanceConfig = config if config != null else CombatBalanceConfig.new()
	return cfg.knockout_revive_hp

## Бой продолжается, пока хотя бы один герой не в нокауте и не добит.
static func has_combat_capable(allies: Array) -> bool:
	for ally in allies:
		if typeof(ally) != TYPE_DICTIONARY:
			continue
		if int(ally.get("state", int(State.ACTIVE))) == int(State.ACTIVE):
			return true
	return false

static func is_defeated(allies: Array) -> bool:
	return not has_combat_capable(allies)
