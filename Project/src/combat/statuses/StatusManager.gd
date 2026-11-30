class_name StatusManager
extends RefCounted

## Полная инфраструктура боевых статусов по GDD v0.11, разд. 6.6.
## Один экземпляр — на одного юнита. Числа берутся из CombatBalanceConfig.

const STUN := &"STUN"
const FEAR := &"FEAR"
const SLOW := &"SLOW"
const ROOT := &"ROOT"
const FREEZE := &"FREEZE"
const SLEEP := &"SLEEP"
const SILENCE := &"SILENCE"

const BURN := &"BURN"
const POISON := &"POISON"
const BLEED := &"BLEED"

const VULNERABILITY := &"VULNERABILITY"
const ANTI_HEAL := &"ANTI_HEAL"
const HEAL_REDUCTION := &"HEAL_REDUCTION"
const BUFF_SUPPRESSION := &"BUFF_SUPPRESSION"
const SHIELD_SUPPRESSION := &"SHIELD_SUPPRESSION"
const ENERGY_DRAIN := &"ENERGY_DRAIN"
const ENERGY_OVERLOAD := &"ENERGY_OVERLOAD"
const SHIELD_BREAK := &"SHIELD_BREAK"

const BUFF_ATTACK := &"ATTACK_BUFF"
const BUFF_INITIATIVE_HASTE := &"INITIATIVE_HASTE"
const BUFF_HEAL_POWER := &"HEAL_POWER"

enum CleanseLevel { SINGLE, CATEGORY, FULL }

var config: CombatBalanceConfig

var _effects: Dictionary = {}
var _shields: Array = []
var _adaptation: Dictionary = {}
var _adaptation_age: Dictionary = {}
var _burn: Array = []
var _toxicity: float = 0.0
var _bleed: Array = []

## Постоянные сопротивления не снимаются нокаутом/концом боя.
var permanent_resistances: Dictionary = {}

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

# --- Общие эффекты -----------------------------------------------------------

## Однослойное наложение: слабый не продлевает сильный, равный обновляет таймер только если дольше.
func apply_effect(
	id: StringName,
	category: int,
	duration: int,
	strength: float,
	dispellable: bool = true
) -> bool:
	if duration <= 0:
		return false
	if _effects.has(id):
		var existing: Dictionary = _effects[id]
		var old_strength: float = float(existing.get("strength", 0.0))
		if strength < old_strength - 0.0001:
			return false
		if is_equal_approx(strength, old_strength):
			var old_duration: int = int(existing.get("duration", 0))
			if duration <= old_duration:
				return false
	_effects[id] = {
		"category": category,
		"duration": duration,
		"strength": strength,
		"dispellable": dispellable,
	}
	return true

func apply_buff(id: StringName, duration: int, strength: float, dispellable: bool = true) -> bool:
	var modified := strength
	if has_effect(BUFF_SUPPRESSION):
		modified *= maxf(0.0, 1.0 - get_strength(BUFF_SUPPRESSION) * config.buff_suppression_per_strength)
	return apply_effect(id, StatusEffectData.Category.BUFF, duration, modified, dispellable)

func apply_debuff(id: StringName, duration: int, strength: float, dispellable: bool = true) -> bool:
	return apply_effect(id, StatusEffectData.Category.DEBUFF, duration, strength, dispellable)

func apply_special_debuff(id: StringName, duration: int, strength: float, dispellable: bool = true) -> bool:
	return apply_effect(id, StatusEffectData.Category.SPECIAL_DEBUFF, duration, strength, dispellable)

func has_effect(id: StringName) -> bool:
	return _effects.has(id)

func get_effect(id: StringName) -> Dictionary:
	return _effects.get(id, {})

func get_remaining(id: StringName) -> int:
	if not _effects.has(id):
		return 0
	return int(_effects[id].get("duration", 0))

func get_strength(id: StringName) -> float:
	if not _effects.has(id):
		return 0.0
	return float(_effects[id].get("strength", 0.0))

func get_effect_ids() -> Array:
	return _effects.keys()

## Модификатор параметра с алгебраическим сложением бафов и дебафов (GDD 6.6.1).
func apply_parameter_modifier(
	id: StringName,
	category: int,
	duration: int,
	parameter: StringName,
	value: float,
	dispellable: bool = true
) -> bool:
	# Сила слоя сравнивается по модулю, а для стека хранится знаковый модификатор.
	var applied := apply_effect(id, category, duration, absf(value), dispellable)
	if applied:
		_effects[id]["parameter"] = parameter
		_effects[id]["modifier"] = value
	return applied

func get_parameter_modifier(parameter: StringName) -> float:
	var total := 0.0
	for id in _effects:
		var effect: Dictionary = _effects[id]
		if StringName(effect.get("parameter", &"")) == parameter:
			total += float(effect.get("modifier", effect.get("strength", 0.0)))
	return total

func remove_effect(id: StringName) -> bool:
	return _effects.erase(id)

func get_active_categories() -> Array[int]:
	var seen: Dictionary = {}
	for id in _effects:
		var effect: Dictionary = _effects[id]
		seen[int(effect.get("category", StatusEffectData.Category.DEBUFF))] = true
	if not _shields.is_empty():
		seen[int(StatusEffectData.Category.BUFF)] = true
	if not _burn.is_empty() or _toxicity > 0.0 or get_bleed_level() > 0.0:
		seen[int(StatusEffectData.Category.DOT)] = true
	var result: Array[int] = []
	for category in [
		StatusEffectData.Category.BUFF,
		StatusEffectData.Category.DEBUFF,
		StatusEffectData.Category.CONTROL,
		StatusEffectData.Category.DOT,
		StatusEffectData.Category.SPECIAL_DEBUFF,
	]:
		if seen.has(int(category)):
			result.append(int(category))
	return result

# --- Контроль ----------------------------------------------------------------

## Успешное наложение повышает временную адаптацию только к этому типу контроля.
func apply_control(control_id: StringName, duration: int) -> bool:
	var applied := apply_effect(control_id, StatusEffectData.Category.CONTROL, duration, 1.0)
	_increase_adaptation(control_id)
	return applied

func try_apply_control(
	control_id: StringName,
	duration: int,
	base_chance: float,
	resistance: float,
	roll: float
) -> bool:
	var resistance_clamped := clampf(
		resistance + get_parameter_modifier(&"control_resistance"), 0.0, config.resistance_cap
	)
	var effective := clampf(
		base_chance * (1.0 - resistance_clamped) * (1.0 - get_adaptation(control_id)), 0.0, 1.0
	)
	if roll >= effective:
		return false
	apply_control(control_id, duration)
	return true

func get_adaptation(control_id: StringName) -> float:
	return float(_adaptation.get(control_id, 0.0))

func _increase_adaptation(control_id: StringName) -> void:
	_adaptation[control_id] = minf(
		config.control_adaptation_cap, get_adaptation(control_id) + config.control_adaptation_step
	)
	_adaptation_age[control_id] = 0

func _decay_adaptations() -> void:
	for control_id in _adaptation.keys():
		_adaptation_age[control_id] = int(_adaptation_age.get(control_id, 0)) + 1
		if int(_adaptation_age[control_id]) >= config.control_adaptation_decay_turns:
			_adaptation[control_id] = maxf(
				0.0, float(_adaptation[control_id]) - config.control_adaptation_decay_step
			)
			_adaptation_age[control_id] = 0

func is_action_blocked() -> bool:
	return has_effect(STUN) or has_effect(FREEZE) or has_effect(SLEEP)

func must_act_automatically() -> bool:
	return has_effect(FEAR) or is_action_blocked()

func can_use_ability() -> bool:
	return not is_action_blocked() and not has_effect(SILENCE)

func is_rooted() -> bool:
	return has_effect(ROOT) or is_action_blocked()

func get_move_range(base_range: int) -> int:
	if is_rooted():
		return 0
	var value := base_range
	if has_effect(SLOW):
		value -= roundi(get_strength(SLOW))
	value -= get_bleed_move_penalty()
	return maxi(0, value)

func get_initiative_multiplier() -> float:
	var multiplier := 1.0
	if has_effect(STUN):
		multiplier *= config.stun_initiative_multiplier
	if has_effect(FREEZE):
		multiplier *= config.freeze_initiative_multiplier
	if has_effect(SLOW):
		multiplier *= maxf(
			config.min_initiative_multiplier,
			1.0 - get_strength(SLOW) * config.slow_initiative_penalty_per_point
		)
	if has_effect(BUFF_INITIATIVE_HASTE):
		multiplier *= 1.0 + get_strength(BUFF_INITIATIVE_HASTE) * config.haste_initiative_bonus_per_point
	if get_bleed_level() >= 50.0:
		multiplier *= maxf(
			config.min_initiative_multiplier, 1.0 - config.bleed_50_initiative_penalty
		)
	multiplier *= maxf(0.0, 1.0 + get_parameter_modifier(&"initiative"))
	return maxf(config.min_initiative_multiplier, multiplier)

# --- Урон, лечение, попадание ------------------------------------------------

func get_incoming_damage_multiplier() -> float:
	var multiplier := 1.0
	if has_effect(FREEZE):
		multiplier += config.freeze_incoming_bonus
	if has_effect(VULNERABILITY):
		multiplier += get_strength(VULNERABILITY) * config.vulnerability_per_strength
	if _toxicity >= 100.0:
		multiplier += config.poison_100_incoming_bonus
	if get_bleed_level() >= 100.0:
		multiplier += config.bleed_100_incoming_bonus
	return multiplier

## Возвращает разбивку урона. ХП применяет вызывающая сторона (TurnEconomy).
func apply_damage(amount: float, resistance: float = 0.0, ignore_shield: bool = false) -> Dictionary:
	var result := {"hp_damage": 0.0, "shield_damage": 0.0, "incoming": 0.0}
	if amount <= 0.0:
		return result
	var mitigated := amount * (1.0 - clampf(resistance, 0.0, config.resistance_cap))
	mitigated *= get_incoming_damage_multiplier()
	result["incoming"] = mitigated
	var absorbed := 0.0 if ignore_shield else _absorb_shields(mitigated)
	result["shield_damage"] = absorbed
	result["hp_damage"] = maxf(0.0, mitigated - absorbed)
	# Любой входящий урон снимает Страх и Сон, даже если щит поглотил всё.
	_effects.erase(FEAR)
	_effects.erase(SLEEP)
	return result

func apply_heal_hp(requested: float, missing_hp: float) -> Dictionary:
	var result := {"healed": 0.0, "bleed_removed": 0.0, "blocked": false}
	if requested <= 0.0:
		return result
	if has_effect(ANTI_HEAL):
		result["blocked"] = true
		return result
	var effective := requested
	if has_effect(HEAL_REDUCTION):
		effective *= maxf(0.0, 1.0 - get_strength(HEAL_REDUCTION) * config.heal_reduction_per_strength)
	if has_effect(BUFF_HEAL_POWER):
		effective *= 1.0 + get_strength(BUFF_HEAL_POWER) * config.heal_power_per_strength
	effective *= get_heal_received_multiplier()
	result["healed"] = minf(effective, maxf(0.0, missing_hp))
	# Снижение кровопотери пропорционально рассчитанному лечению, включая оверхил.
	result["bleed_removed"] = _reduce_bleed(effective * config.heal_bleed_reduction_ratio)
	return result

func apply_heal_energy(requested: float, missing_energy: float) -> Dictionary:
	var result := {"restored": 0.0}
	if requested <= 0.0:
		return result
	var effective := requested
	if has_effect(HEAL_REDUCTION):
		effective *= maxf(0.0, 1.0 - get_strength(HEAL_REDUCTION) * config.heal_reduction_per_strength)
	if has_effect(BUFF_HEAL_POWER):
		effective *= 1.0 + get_strength(BUFF_HEAL_POWER) * config.heal_power_per_strength
	effective *= get_heal_received_multiplier()
	result["restored"] = minf(effective, maxf(0.0, missing_energy))
	return result

static func hit_chance(
	accuracy: float,
	evasion: float,
	guaranteed_hit: bool = false,
	balance: CombatBalanceConfig = null
) -> float:
	if guaranteed_hit:
		return 1.0
	var cfg: CombatBalanceConfig = balance if balance != null else CombatBalanceConfig.new()
	var acc := clampf(accuracy, 0.0, minf(1.0, cfg.accuracy_cap))
	var eva := clampf(evasion, 0.0, minf(1.0, cfg.evasion_cap))
	return clampf(acc * (1.0 - eva), 0.0, 1.0)

static func roll_hit(
	accuracy: float,
	evasion: float,
	roll: float,
	guaranteed_hit: bool = false,
	balance: CombatBalanceConfig = null
) -> bool:
	return roll < hit_chance(accuracy, evasion, guaranteed_hit, balance)

# --- Щиты --------------------------------------------------------------------

func add_shield(amount: float, duration: int, id: String = "shield") -> float:
	if amount <= 0.0 or duration <= 0:
		return 0.0
	var actual := amount
	if has_effect(SHIELD_SUPPRESSION):
		actual *= maxf(0.0, 1.0 - get_strength(SHIELD_SUPPRESSION) * config.shield_suppression_per_strength)
	if actual <= 0.0:
		return 0.0
	_shields.append({"amount": actual, "duration": duration, "id": id})
	return actual

func get_total_shield() -> float:
	var total := 0.0
	for layer in _shields:
		total += float(layer.get("amount", 0.0))
	return total

func get_shield_layers() -> Array:
	return _shields.duplicate(true)

## Расходует слой с ближайшим временем истечения; возвращает поглощённую сумму.
func _absorb_shields(amount: float) -> float:
	if amount <= 0.0 or _shields.is_empty():
		return 0.0
	_shields.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("duration", 0)) < int(b.get("duration", 0))
	)
	var remaining := amount
	var absorbed := 0.0
	var index := 0
	while index < _shields.size() and remaining > 0.0001:
		var layer: Dictionary = _shields[index]
		var take: float = minf(float(layer.get("amount", 0.0)), remaining)
		layer["amount"] = float(layer.get("amount", 0.0)) - take
		remaining -= take
		absorbed += take
		if float(layer.get("amount", 0.0)) <= 0.0001:
			_shields.remove_at(index)
		else:
			index += 1
	return absorbed

func apply_shield_break(amount: float) -> float:
	return _absorb_shields(amount)

# --- Периодический урон ------------------------------------------------------

func add_burn_charge(damage: float, duration: int) -> void:
	if duration <= 0:
		return
	if _burn.size() < config.burn_charge_limit:
		_burn.append({"damage": damage, "duration": duration})
		return
	var oldest_index := 0
	for index in range(1, _burn.size()):
		if int(_burn[index].get("duration", 0)) < int(_burn[oldest_index].get("duration", 0)):
			oldest_index = index
	var oldest: Dictionary = _burn[oldest_index]
	oldest["duration"] = duration
	if damage > float(oldest.get("damage", 0.0)):
		oldest["damage"] = damage

func get_burn_charges() -> Array:
	return _burn.duplicate(true)

func get_burn_count() -> int:
	return _burn.size()

func add_toxicity(amount: float, resistance: float = 0.0) -> float:
	if amount <= 0.0:
		return 0.0
	var applied := amount * (1.0 - clampf(resistance, 0.0, config.resistance_cap))
	var before := _toxicity
	_toxicity = clampf(_toxicity + applied, 0.0, float(config.toxicity_cap))
	return _toxicity - before

func get_toxicity() -> float:
	return _toxicity

func add_bleed_charge(weight: float, duration: int, resistance: float = 0.0) -> float:
	if weight <= 0.0 or duration <= 0:
		return 0.0
	var calculated := weight * (1.0 - clampf(resistance, 0.0, config.resistance_cap))
	var free_space := maxf(0.0, float(config.bleed_cap) - get_bleed_level())
	var actual := minf(calculated, free_space)
	if actual > 0.0:
		_bleed.append({"weight": actual, "duration": duration})
	return actual

func get_bleed_level() -> float:
	var total := 0.0
	for charge in _bleed:
		total += float(charge.get("weight", 0.0))
	return total

func get_bleed_charges() -> Array:
	return _bleed.duplicate(true)

func _reduce_bleed(amount: float) -> float:
	if amount <= 0.0 or _bleed.is_empty():
		return 0.0
	_bleed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("duration", 0)) < int(b.get("duration", 0))
	)
	var remaining := amount
	var removed := 0.0
	var index := 0
	while index < _bleed.size() and remaining > 0.0001:
		var charge: Dictionary = _bleed[index]
		var take: float = minf(float(charge.get("weight", 0.0)), remaining)
		charge["weight"] = float(charge.get("weight", 0.0)) - take
		remaining -= take
		removed += take
		if float(charge.get("weight", 0.0)) <= 0.0001:
			_bleed.remove_at(index)
		else:
			index += 1
	return removed

func get_toxicity_thresholds() -> Array[int]:
	return _active_thresholds(_toxicity)

func get_bleed_thresholds() -> Array[int]:
	return _active_thresholds(get_bleed_level())

func _active_thresholds(value: float) -> Array[int]:
	var result: Array[int] = []
	for threshold in config.dot_thresholds:
		if value >= float(threshold):
			result.append(threshold)
	return result

func get_poison_threshold_level() -> int:
	return int(get_toxicity_thresholds().back()) if not get_toxicity_thresholds().is_empty() else 0

func get_bleed_threshold_level() -> int:
	return int(get_bleed_thresholds().back()) if not get_bleed_thresholds().is_empty() else 0

## Порог 25: снижение наносимого урона.
func get_outgoing_damage_multiplier() -> float:
	var multiplier := 1.0
	if _toxicity >= 25.0:
		multiplier *= 1.0 - config.poison_25_attack_penalty
	return multiplier

## Порог 50: снижение точности (складывается с модификатором параметра).
func get_accuracy_modifier() -> float:
	var modifier := 0.0
	if _toxicity >= 50.0:
		modifier -= config.poison_50_accuracy_penalty
	return modifier

## Порог 75: снижение получаемого лечения ХП и Энергии.
func get_heal_received_multiplier() -> float:
	var multiplier := 1.0
	if _toxicity >= 75.0:
		multiplier *= 1.0 - config.poison_75_heal_penalty
	return multiplier

## Порог кровопотери 75: снижение сопротивлений урону.
func get_resistance_penalty() -> float:
	if get_bleed_level() >= 75.0:
		return config.bleed_75_resistance_penalty
	return 0.0

## Порог кровопотери 25: -1 клетка перемещения.
func get_bleed_move_penalty() -> int:
	if get_bleed_level() >= 25.0:
		return config.bleed_25_move_penalty
	return 0

## Порог кровопотери 50: замедление шкалы инициативы.
func get_bleed_initiative_penalty() -> float:
	if get_bleed_level() >= 50.0:
		return config.bleed_50_initiative_penalty
	return 0.0

## Начало хода цели: тик DoT. В нокауте урон по ХП не наносится,
## но каждый сработавший источник снимает 1 деление полоски добивания.
func tick_turn_start(knocked_out: bool = false) -> Dictionary:
	var report := {
		"hp_damage": 0.0,
		"shield_damage": 0.0,
		"energy_drain": 0,
		"dot_sources": 0,
		"thresholds": {},
	}
	if not _burn.is_empty():
		report["dot_sources"] = int(report["dot_sources"]) + 1
		if not knocked_out:
			var burn_damage := 0.0
			for charge in _burn:
				burn_damage += float(charge.get("damage", 0.0))
			var burn_result := apply_damage(burn_damage)
			report["hp_damage"] = float(report["hp_damage"]) + float(burn_result["hp_damage"])
			report["shield_damage"] = float(report["shield_damage"]) + float(
				burn_result["shield_damage"]
			)
		for index in range(_burn.size() - 1, -1, -1):
			_burn[index]["duration"] = int(_burn[index].get("duration", 0)) - 1
			if int(_burn[index].get("duration", 0)) <= 0:
				_burn.remove_at(index)

	if _toxicity > 0.0:
		# Порядок GDD: сначала спад токсичности, затем урон по текущему значению.
		_toxicity = maxf(0.0, _toxicity - config.poison_decay_per_turn)
		if _toxicity > 0.0:
			report["dot_sources"] = int(report["dot_sources"]) + 1
			if not knocked_out:
				var poison_damage := _toxicity * config.poison_damage_per_toxicity
				var poison_result := apply_damage(poison_damage)
				report["hp_damage"] = float(report["hp_damage"]) + float(
					poison_result["hp_damage"]
				)
				report["shield_damage"] = float(report["shield_damage"]) + float(
					poison_result["shield_damage"]
				)
		if _toxicity <= 0.0:
			_toxicity = 0.0

	var bleed_level := get_bleed_level()
	if bleed_level > 0.0:
		report["dot_sources"] = int(report["dot_sources"]) + 1
		if not knocked_out:
			var bleed_damage := bleed_level * config.bleed_damage_per_weight
			var bleed_result := apply_damage(bleed_damage)
			report["hp_damage"] = float(report["hp_damage"]) + float(bleed_result["hp_damage"])
			report["shield_damage"] = float(report["shield_damage"]) + float(
				bleed_result["shield_damage"]
			)
		for index in range(_bleed.size() - 1, -1, -1):
			_bleed[index]["duration"] = int(_bleed[index].get("duration", 0)) - 1
			if int(_bleed[index].get("duration", 0)) <= 0:
				_bleed.remove_at(index)

	if has_effect(ENERGY_DRAIN):
		report["energy_drain"] = int(get_strength(ENERGY_DRAIN))
	report["thresholds"] = {
		"poison": get_toxicity_thresholds(),
		"bleed": get_bleed_thresholds(),
	}
	return report

func get_ability_cost(base_cost: int) -> int:
	if has_effect(ENERGY_OVERLOAD):
		return ceili(base_cost * config.energy_overload_multiplier)
	return base_cost

# --- Очищение и развеивание -------------------------------------------------

func cleanse(level: int, category: int = -1, specific_id: StringName = &"") -> int:
	match level:
		CleanseLevel.SINGLE:
			if specific_id == BURN:
				if _burn.is_empty():
					return 0
				_burn.clear()
				return 1
			if specific_id == POISON:
				if _toxicity <= 0.0:
					return 0
				_toxicity = 0.0
				return 1
			if specific_id == BLEED:
				if _bleed.is_empty():
					return 0
				_bleed.clear()
				return 1
			if _effects.has(specific_id):
				var effect: Dictionary = _effects[specific_id]
				if bool(effect.get("dispellable", true)) and _is_negative(int(effect.get("category", -1))):
					_effects.erase(specific_id)
					return 1
			return 0
		CleanseLevel.CATEGORY:
			var removed := 0
			for id in _effects.keys():
				var effect: Dictionary = _effects[id]
				if int(effect.get("category", -1)) == category and bool(effect.get("dispellable", true)):
					if _is_negative(category):
						_effects.erase(id)
						removed += 1
			if category == int(StatusEffectData.Category.DOT):
				if not _burn.is_empty():
					_burn.clear()
					removed += 1
				if _toxicity > 0.0:
					_toxicity = 0.0
					removed += 1
				if not _bleed.is_empty():
					_bleed.clear()
					removed += 1
			return removed
		CleanseLevel.FULL:
			var removed := 0
			for id in _effects.keys():
				var effect: Dictionary = _effects[id]
				if bool(effect.get("dispellable", true)) and _is_negative(int(effect.get("category", -1))):
					_effects.erase(id)
					removed += 1
			if not _burn.is_empty():
				_burn.clear()
				removed += 1
			if _toxicity > 0.0:
				_toxicity = 0.0
				removed += 1
			if not _bleed.is_empty():
				_bleed.clear()
				removed += 1
			return removed
	return 0

func dispel(level: int, category: int = -1, specific_id: StringName = &"") -> int:
	match level:
		CleanseLevel.SINGLE:
			if _effects.has(specific_id):
				var effect: Dictionary = _effects[specific_id]
				if bool(effect.get("dispellable", true)) and not _is_negative(
					int(effect.get("category", -1))
				):
					_effects.erase(specific_id)
					return 1
			var shield_removed := _remove_shield_by_id(String(specific_id))
			return 1 if shield_removed else 0
		CleanseLevel.CATEGORY:
			var removed := 0
			for id in _effects.keys():
				var effect: Dictionary = _effects[id]
				if int(effect.get("category", -1)) == category and bool(effect.get("dispellable", true)):
					if not _is_negative(category):
						_effects.erase(id)
						removed += 1
			if category == int(StatusEffectData.Category.BUFF):
				removed += _shields.size()
				_shields.clear()
			return removed
		CleanseLevel.FULL:
			var removed := 0
			for id in _effects.keys():
				var effect: Dictionary = _effects[id]
				if bool(effect.get("dispellable", true)) and not _is_negative(
					int(effect.get("category", -1))
				):
					_effects.erase(id)
					removed += 1
			removed += _shields.size()
			_shields.clear()
			return removed
	return 0

func _remove_shield_by_id(id: String) -> bool:
	for index in range(_shields.size()):
		if String(_shields[index].get("id", "")) == id:
			_shields.remove_at(index)
			return true
	return false

func _is_negative(category: int) -> bool:
	return category in [
		int(StatusEffectData.Category.DEBUFF),
		int(StatusEffectData.Category.CONTROL),
		int(StatusEffectData.Category.DOT),
		int(StatusEffectData.Category.SPECIAL_DEBUFF),
	]

# --- Завершение хода, нокаут, конец боя --------------------------------------

func on_turn_end() -> void:
	for id in _effects.keys():
		var effect: Dictionary = _effects[id]
		effect["duration"] = int(effect.get("duration", 0)) - 1
		if int(effect.get("duration", 0)) <= 0:
			_effects.erase(id)
	for index in range(_shields.size() - 1, -1, -1):
		_shields[index]["duration"] = int(_shields[index].get("duration", 0)) - 1
		if int(_shields[index].get("duration", 0)) <= 0:
			_shields.remove_at(index)
	_decay_adaptations()

func on_knockout() -> void:
	_clear_temporary()

func on_combat_end() -> void:
	_clear_temporary()

func _clear_temporary() -> void:
	_effects.clear()
	_shields.clear()
	_adaptation.clear()
	_adaptation_age.clear()
	_burn.clear()
	_toxicity = 0.0
	_bleed.clear()

func set_permanent_resistance(damage_type: String, value: float) -> void:
	permanent_resistances[damage_type] = clampf(value, 0.0, config.resistance_cap)

func get_permanent_resistance(damage_type: String) -> float:
	return float(permanent_resistances.get(damage_type, 0.0))
