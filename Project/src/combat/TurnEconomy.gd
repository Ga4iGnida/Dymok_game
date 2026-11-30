class_name TurnEconomy
extends RefCounted

## ХП, Энергия, скрытые ОД, пассивный реген и «Отдохнуть» (GDD v0.14, 6.4).

var config: CombatBalanceConfig

var hp: int = 30
var max_hp: int = 30
var energy: int = 20
var max_energy: int = 20
var ap: int = 0
var ultimate: UltimateSystem

var turn_active: bool = false
var basic_attack_used: bool = false
## One ability OR one basic attack per turn; movement/items/rest stay separate.
var ability_used: bool = false
var action_used: bool = false
var actions_taken_this_turn: int = 0
var surrender_pending: bool = false
var surrender_confirmed: bool = false

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()
	ultimate = UltimateSystem.new(config)
	max_hp = config.base_hp
	hp = max_hp
	max_energy = config.base_energy
	energy = max_energy

func start_turn(ap_override: int = -1, energy_regen: int = -1) -> void:
	turn_active = true
	basic_attack_used = false
	ability_used = false
	action_used = false
	actions_taken_this_turn = 0
	surrender_pending = false
	ap = config.base_ap_per_turn if ap_override < 0 else maxi(0, ap_override)
	var regen := config.energy_regen_base if energy_regen < 0 else maxi(0, energy_regen)
	energy = mini(max_energy, energy + regen)

func end_turn() -> void:
	turn_active = false

func skip_turn() -> void:
	end_turn()

func can_move() -> bool:
	return turn_active and ap >= config.move_ap_cost

func spend_move() -> bool:
	if not can_move():
		return false
	ap -= config.move_ap_cost
	actions_taken_this_turn += 1
	ultimate.gain(UltimateSystem.ACTION_MOVE)
	return true

func can_use_item() -> bool:
	return turn_active and ap >= config.item_ap_cost

func spend_item() -> bool:
	if not can_use_item():
		return false
	ap -= config.item_ap_cost
	actions_taken_this_turn += 1
	ultimate.gain(UltimateSystem.ACTION_ITEM)
	return true

func can_basic_attack() -> bool:
	return turn_active and not basic_attack_used and not action_used

func mark_basic_attack() -> bool:
	if not can_basic_attack():
		return false
	basic_attack_used = true
	action_used = true
	actions_taken_this_turn += 1
	ultimate.gain(UltimateSystem.ACTION_ATTACK)
	return true

## Legacy energy/turn gate; gameplay uses can_take_action for the one-action rule.
func can_use_ability(cost: int) -> bool:
	return turn_active and energy >= cost

func spend_energy(cost: int) -> bool:
	if not can_use_ability(cost):
		return false
	energy -= cost
	ability_used = true
	action_used = true
	actions_taken_this_turn += 1
	ultimate.gain(UltimateSystem.ACTION_SKILL)
	return true

## Combined gate used by the sandbox: no second ability/attack in the same turn.
## A negative cost skips the energy check (basic attack).
func can_take_action(cost: int = -1) -> bool:
	return (
		turn_active and not action_used
		and (cost < 0 or can_use_ability(cost))
	)

func try_basic_attack() -> bool:
	if not can_take_action():
		return false
	return mark_basic_attack()

func commit_ability(cost: int) -> bool:
	if not can_take_action(cost):
		return false
	return spend_energy(cost)

func can_rest() -> bool:
	return turn_active and actions_taken_this_turn == 0

## «Отдохнуть»: только до первого действия, сразу завершает ход.
func rest(status: StatusManager = null, heal_power: float = 1.0) -> Dictionary:
	var result := {"performed": false, "healed": 0, "energy_restored": 0, "blocked": false}
	if not can_rest():
		return result
	var power := maxf(0.0, heal_power)
	var hp_amount := roundi(float(max_hp) * config.rest_hp_percent * power)
	var energy_amount := roundi(float(max_energy) * config.rest_energy_percent * power)
	var hp_result: Dictionary
	if status != null:
		hp_result = status.apply_heal_hp(hp_amount, max_hp - hp)
	else:
		hp_result = {
			"healed": mini(hp_amount, max_hp - hp),
			"blocked": false,
		}
	var energy_result: Dictionary
	if status != null:
		energy_result = status.apply_heal_energy(energy_amount, max_energy - energy)
	else:
		energy_result = {
			"restored": mini(energy_amount, max_energy - energy),
			"blocked": false,
		}
	result["healed"] = restore_hp(roundi(float(hp_result.get("healed", 0.0))))
	result["energy_restored"] = restore_energy(roundi(float(energy_result.get("restored", 0.0))))
	result["blocked"] = bool(hp_result.get("blocked", false))
	result["hp_requested"] = hp_amount
	result["energy_requested"] = energy_amount
	result["performed"] = true
	ultimate.gain(UltimateSystem.ACTION_REST)
	turn_active = false
	return result

func apply_damage(amount: int) -> int:
	var actual: int = clampi(amount, 0, hp)
	hp -= actual
	ultimate.gain(UltimateSystem.ACTION_DAMAGE_TAKEN)
	return actual

func can_use_ultimate() -> bool:
	return turn_active and ultimate != null and ultimate.can_use()

## Применение Ульты не тратит ОД/Энергию и сразу завершает ход (GDD 6.4).
func commit_ultimate() -> bool:
	if not can_use_ultimate():
		return false
	ultimate.consume()
	actions_taken_this_turn += 1
	turn_active = false
	return true

func restore_hp(amount: int) -> int:
	var actual: int = clampi(amount, 0, max_hp - hp)
	hp += actual
	return actual

func restore_energy(amount: int) -> int:
	var actual: int = clampi(amount, 0, max_energy - energy)
	energy += actual
	return actual

## Обрезка максимума не является получением урона и не снимает Страх/Сон.
func set_max_hp(value: int) -> bool:
	max_hp = maxi(1, value)
	var before: int = hp
	hp = mini(hp, max_hp)
	return hp != before

func set_max_energy(value: int) -> bool:
	max_energy = maxi(0, value)
	var before: int = energy
	energy = mini(energy, max_energy)
	return energy != before

func request_surrender() -> void:
	surrender_pending = true

func confirm_surrender() -> bool:
	if not surrender_pending:
		return false
	surrender_pending = false
	surrender_confirmed = true
	return true

func cancel_surrender() -> void:
	surrender_pending = false
