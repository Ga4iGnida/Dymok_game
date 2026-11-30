class_name UltimateSystem
extends RefCounted

## Шкала Ульты 0..100 (GDD v0.18, 6.4/7.3).
## Заряд живёт между боями одной вылазки; reset_expedition() сбрасывает его.

const ACTION_ATTACK := &"attack"
const ACTION_SKILL := &"skill"
const ACTION_ITEM := &"item"
const ACTION_REST := &"rest"
const ACTION_MOVE := &"move"
const ACTION_DAMAGE_TAKEN := &"damage_taken"

var config: CombatBalanceConfig
var charge: float = 0.0

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

func gain(action: StringName, amount: float = -1.0) -> float:
	var value := amount
	if value < 0.0:
		value = _gain_for(action)
	charge = clampf(charge + maxf(0.0, value), 0.0, config.ultimate_max_charge)
	return charge

func _gain_for(action: StringName) -> float:
	match action:
		ACTION_ATTACK:
			return config.ultimate_gain_attack
		ACTION_SKILL:
			return config.ultimate_gain_skill
		ACTION_ITEM:
			return config.ultimate_gain_item
		ACTION_REST:
			return config.ultimate_gain_rest
		ACTION_MOVE:
			return config.ultimate_gain_move
		ACTION_DAMAGE_TAKEN:
			return config.ultimate_gain_damage_taken
	return 0.0

func get_percent() -> int:
	return clampi(roundi(charge), 0, roundi(config.ultimate_max_charge))

func is_ready() -> bool:
	return charge >= config.ultimate_max_charge - 0.001

func can_use() -> bool:
	return is_ready()

func consume() -> bool:
	if not can_use():
		return false
	charge = 0.0
	return true

## Возврат части шкалы (джекпот Жени).
func refund(amount: float) -> void:
	charge = clampf(charge + maxf(0.0, amount), 0.0, config.ultimate_max_charge)

func reset_expedition() -> void:
	charge = 0.0

func to_dict() -> Dictionary:
	return {"charge": charge}

func from_dict(data: Dictionary) -> void:
	charge = clampf(float(data.get("charge", 0.0)), 0.0, config.ultimate_max_charge)
