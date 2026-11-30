class_name LevelProgression
extends RefCounted

## Бесконечная прокачка уровней (GDD v0.17, 6.7 и 8.2).
## Кривая задаётся конфигом; максимального уровня нет.

var config: CombatBalanceConfig
var level: int = 1
var xp: int = 0
var unspent_special_points: int = 0
var unspent_passive_points: int = 0

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

## Опыт, необходимый для перехода с `level` на `level + 1`.
func xp_required_for_level(level_value: int) -> int:
	var exponent := maxi(0, level_value - 1)
	return maxi(1, roundi(float(config.level_xp_base) * pow(config.level_xp_growth, exponent)))

func xp_required_for_next_level() -> int:
	return xp_required_for_level(level)

func grant_levels(amount: int = 1) -> Dictionary:
	var gained := maxi(0, amount)
	level += gained
	unspent_special_points += gained * config.special_points_per_level
	unspent_passive_points += gained * config.passive_points_per_level
	return {
		"levels_gained": gained,
		"level": level,
		"special_points": unspent_special_points,
		"passive_points": unspent_passive_points,
	}

func add_xp(amount: int) -> Dictionary:
	xp += maxi(0, amount)
	var gained := 0
	while xp >= xp_required_for_level(level):
		xp -= xp_required_for_level(level)
		level += 1
		gained += 1
	unspent_special_points += gained * config.special_points_per_level
	unspent_passive_points += gained * config.passive_points_per_level
	return {
		"levels_gained": gained,
		"level": level,
		"xp": xp,
		"xp_to_next": xp_required_for_next_level(),
		"special_points": unspent_special_points,
		"passive_points": unspent_passive_points,
	}

## Опыт с врага: сильный враг даёт бонус, слабый — прогрессивный штраф,
## но результат никогда не опускается ниже 1 XP.
func calculate_enemy_xp(base_xp: int, hero_level: int, enemy_level: int) -> int:
	if base_xp <= 0:
		return 1
	var difference := enemy_level - hero_level
	var multiplier := 1.0
	if difference > 0:
		multiplier = 1.0 + float(difference) * config.enemy_xp_bonus_per_level
	elif difference < 0:
		multiplier = maxf(
			config.enemy_xp_min_multiplier,
			1.0 - float(-difference) * config.enemy_xp_penalty_per_level
		)
	return maxi(1, roundi(float(base_xp) * multiplier))

func to_dict() -> Dictionary:
	return {
		"level": level,
		"xp": xp,
		"unspent_special_points": unspent_special_points,
		"unspent_passive_points": unspent_passive_points,
	}

func from_dict(data: Dictionary) -> void:
	level = maxi(1, int(data.get("level", 1)))
	xp = maxi(0, int(data.get("xp", 0)))
	unspent_special_points = maxi(0, int(data.get("unspent_special_points", 0)))
	unspent_passive_points = maxi(0, int(data.get("unspent_passive_points", 0)))
