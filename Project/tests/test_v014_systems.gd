extends SceneTree

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	_test_damage_resolver()
	_test_stat_calculator()
	_test_turn_economy()
	_test_knockout_cycle()
	_test_currency_wallet()
	_test_weapon_proficiency()
	_test_equipment_and_enchanting()
	_test_skill_fusion()
	_test_enemy_ai()
	print("---")
	print("v0.14 checks: ", _checks, " / Failures: ", _failures)
	if _failures == 0:
		print("ALL V014 TESTS PASSED")
		quit(0)
	else:
		printerr("V014 TESTS FAILED")
		quit(1)

func _test_damage_resolver() -> void:
	var config := CombatBalanceConfig.new()
	var front := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.FRONT, false, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, 0.0, config
	)
	_check(is_equal_approx(float(front["damage"]), 100.0), "FRONT +0% damage")
	var side := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.SIDE, false, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, 0.0, config
	)
	_check(is_equal_approx(float(side["damage"]), 115.0), "SIDE +15% damage")
	var back := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.BACK, false, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, 0.0, config
	)
	_check(is_equal_approx(float(back["damage"]), 130.0), "BACK +30% damage")

	var melee_back := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.BACK, true, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false, 0.99, config
	)
	_check(bool(melee_back["guaranteed"]) and bool(melee_back["hit"]), "melee BACK is guaranteed")
	_check(is_equal_approx(float(melee_back["damage"]), 130.0), "guaranteed melee BACK deals damage")

	var ranged_back_miss := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.BACK, false, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, 0.99, config
	)
	_check(not bool(ranged_back_miss["hit"]), "ranged BACK still checks hit")
	var ranged_back_hit := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.BACK, false, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, 0.5, config
	)
	_check(bool(ranged_back_hit["hit"]), "ranged BACK can hit")

	var resistant := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.FRONT, false, 1.0, 0.0, 0.5, 0.2, 0.0, 1.0, false, 0.0, config
	)
	_check(is_equal_approx(float(resistant["effective_resistance"]), 0.3), "penetration reduces resistance")
	_check(is_equal_approx(float(resistant["damage"]), 70.0), "damage after direct resistance")

	var capped := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.FRONT, false, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, false, 0.0, config
	)
	_check(is_equal_approx(float(capped["effective_resistance"]), 0.95), "resistance cap 95%")
	_check(is_equal_approx(float(capped["damage"]), 5.0), "cap leaves 5% damage")

	var floored := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.FRONT, false, 1.0, 0.0, 0.1, 0.5, 0.0, 1.0, false, 0.0, config
	)
	_check(is_equal_approx(float(floored["effective_resistance"]), 0.0), "effective resistance floors at 0")

	var vulnerable := DamageResolver.resolve(
		100.0, GridModel.AttackDirection.FRONT, false, 1.0, 0.0, 0.5, 0.0, 0.1, 1.5, false, 0.0, config
	)
	_check(is_equal_approx(float(vulnerable["damage"]), 90.0), "bleed penalty + incoming multiplier")

func _test_stat_calculator() -> void:
	var config := CombatBalanceConfig.new()
	var stats := SpecialStats.new()
	stats.strength = 10
	stats.perception = 10
	stats.endurance = 10
	stats.charisma = 10
	stats.intelligence = 10
	stats.agility = 10
	stats.luck = 10
	var calculator := StatCalculator.new(config)
	var proficiency := WeaponProficiency.new(config)
	var result := calculator.calculate(
		stats, 3, {"attack": 2.0, "max_hp": 4.0}, null, proficiency, &"blade"
	)
	_check(is_equal_approx(float(result["attack"]), 12.0), "v1 attack Sx1 + equipment")
	_check(int(result["max_hp"]) == 104, "v1 max HP 50 + 5E")
	_check(is_equal_approx(float(result["accuracy"]), 0.79), "v1 accuracy 0.75 + 0.004P")
	_check(int(result["energy_regen"]) == 12, "v1 energy regen 10 + 0.2I")
	_check(is_equal_approx(float(result["initiative"]), 60.0), "v1 initiative 50 + A")
	_check(int(result["move_range"]) == 3, "base move range")
	_check(is_equal_approx(float(result["resistance_physical"]), 0.025), "v1 resistance 0.0025E")

	proficiency.set_level(&"blade", 60)
	result = calculator.calculate(stats, 3, {}, null, proficiency, &"blade")
	_check(is_equal_approx(float(result["attack"]), 11.0), "proficiency 60 gives 1.1x")

	var status := StatusManager.new(config)
	status.apply_parameter_modifier(
		&"ATK_BUFF", StatusEffectData.Category.BUFF, 3, &"attack", 0.30
	)
	status.apply_parameter_modifier(
		&"ATK_DEBUFF", StatusEffectData.Category.DEBUFF, 3, &"attack", -0.20
	)
	result = calculator.calculate(stats, 3, {}, status, proficiency, &"blade")
	_check(
		is_equal_approx(float(result["attack"]), 10.0 * 1.1 * 1.1),
		"buff +30% and debuff -20% stack to +10%"
	)

	var capped_stats := SpecialStats.new()
	capped_stats.perception = 100
	result = calculator.calculate(capped_stats, 3, {}, null, proficiency, &"blade")
	_check(is_equal_approx(float(result["accuracy"]), config.accuracy_cap), "accuracy cap 95%")

	var poisoned := StatusManager.new(config)
	poisoned.add_toxicity(50.0)
	result = calculator.calculate(stats, 3, {}, poisoned, proficiency, &"blade")
	_check(
		is_equal_approx(float(result["accuracy"]), 0.79 - config.poison_50_accuracy_penalty),
		"poison 50 reduces accuracy"
	)

	var bleeding := StatusManager.new(config)
	bleeding.add_bleed_charge(75.0, 3)
	result = calculator.calculate(stats, 3, {}, bleeding, proficiency, &"blade")
	_check(
		is_equal_approx(float(result["resistance_physical"]), 0.0),
		"bleed 75 reduces resistance"
	)

func _test_turn_economy() -> void:
	var config := CombatBalanceConfig.new()
	var economy := TurnEconomy.new(config)
	economy.energy = 10
	economy.start_turn(-1, 5)
	_check(int(economy.energy) == 15, "passive energy regen at turn start")
	_check(economy.can_rest(), "rest available before first action")

	economy.start_turn(-1, 0)
	economy.mark_basic_attack()
	_check(not economy.can_rest(), "rest disabled after an action")
	_check(not bool(economy.rest().get("performed", true)), "rest refuses after action")

	var resting := TurnEconomy.new(config)
	resting.max_hp = 50
	resting.hp = 20
	resting.max_energy = 30
	resting.energy = 10
	resting.start_turn(-1, 0)
	var rest_result := resting.rest(StatusManager.new(config))
	_check(bool(rest_result.get("performed", false)), "rest performed before action")
	_check(int(rest_result.get("healed", 0)) == 10, "rest restores 20% max HP")
	_check(int(rest_result.get("energy_restored", 0)) == 11, "rest restores 35% max Energy")
	_check(not resting.turn_active, "rest ends the turn immediately")

	var anti := TurnEconomy.new(config)
	anti.max_hp = 50
	anti.hp = 20
	anti.max_energy = 30
	anti.energy = 10
	var anti_status := StatusManager.new(config)
	anti_status.apply_special_debuff(StatusManager.ANTI_HEAL, 3, 1.0)
	anti.start_turn(-1, 0)
	var anti_result := anti.rest(anti_status)
	_check(bool(anti_result.get("blocked", false)), "ANTI_HEAL blocks rest HP")
	_check(int(anti_result.get("healed", 0)) == 0, "blocked rest gives no HP")
	_check(int(anti_result.get("energy_restored", 0)) == 11, "ANTI_HEAL does not block energy")

func _test_knockout_cycle() -> void:
	var config := CombatBalanceConfig.new()
	_check(KnockoutSystem.initial_bar(config) == 3, "knockout bar starts at 3")
	_check(KnockoutSystem.apply_dot_ticks(3, 2) == 1, "poison + burn remove 2 bar segments")
	_check(KnockoutSystem.apply_hit(1) == 0, "third hit finishes the bar")
	_check(KnockoutSystem.is_finished(0), "zero bar is finished")
	_check(KnockoutSystem.revive_hp(config) == 1, "manual revive gives 1 HP")

	_check(
		KnockoutSystem.has_combat_capable([
			{"state": int(KnockoutSystem.State.KNOCKED_OUT)},
			{"state": int(KnockoutSystem.State.ACTIVE)},
		]),
		"battle continues after one hero is knocked out"
	)
	_check(
		KnockoutSystem.is_defeated([
			{"state": int(KnockoutSystem.State.KNOCKED_OUT)},
			{"state": int(KnockoutSystem.State.FINISHED)},
		]),
		"defeat only when all heroes are out"
	)

	var status := StatusManager.new(config)
	status.apply_buff(&"ATK_UP", 3, 0.2)
	status.apply_control(StatusManager.STUN, 2)
	status.add_shield(10.0, 3)
	status.add_burn_charge(3.0, 3)
	status.add_toxicity(40.0)
	status.add_bleed_charge(20.0, 3)
	status.on_knockout()
	_check(status.get_effect_ids().is_empty(), "knockout clears old buffs/control")
	_check(status.get_total_shield() == 0.0, "knockout clears old shields")
	_check(status.get_burn_count() == 0, "knockout clears old burn")
	_check(status.get_toxicity() == 0.0, "knockout clears old poison")
	_check(status.get_bleed_level() == 0.0, "knockout clears old bleed")
	_check(status.get_adaptation(StatusManager.STUN) == 0.0, "knockout clears adaptation")

	status.add_burn_charge(3.0, 2)
	status.add_toxicity(30.0)
	status.add_bleed_charge(20.0, 2)
	var tick := status.tick_turn_start(true)
	_check(int(tick.get("dot_sources", 0)) == 3, "new burn + poison + bleed tick on knocked out")
	_check(is_equal_approx(float(tick.get("hp_damage", -1.0)), 0.0), "knocked-out DoT deals no HP damage")
	_check(is_equal_approx(status.get_toxicity(), 20.0), "poison still decays on knocked out")

	var grid := GridModel.new(5, 1)
	grid.set_unit(Vector2i(2, 0), GridModel.Facing.SE, true, GridModel.STATE_KNOCKED_OUT)
	_check(not grid.is_walkable(Vector2i(2, 0)), "cannot end turn on knocked-out cell")
	_check(grid.is_traversable(Vector2i(2, 0)), "can pass through knocked-out cell")
	_check(not grid.blocks_shot(Vector2i(2, 0)), "knocked-out unit does not block LOS")
	_check(
		LineOfSight.has_line_of_sight(grid, Vector2i(0, 0), Vector2i(4, 0)),
		"can shoot over knocked-out unit"
	)
	var path := GridPathfinder.find_path(grid, Vector2i(1, 0), Vector2i(3, 0))
	_check(path.size() == 3 and path.has(Vector2i(2, 0)), "path goes through knocked-out cell")
	_check(
		GridPathfinder.find_path(grid, Vector2i(1, 0), Vector2i(2, 0)).is_empty(),
		"path cannot end on knocked-out cell"
	)

func _test_currency_wallet() -> void:
	var config := CombatBalanceConfig.new()
	var wallet := CurrencyWallet.new(config)
	_check(wallet.get_reset_cost(CurrencyWallet.ResetCategory.SPECIAL) == 0, "first reset is free")
	_check(wallet.perform_reset(CurrencyWallet.ResetCategory.SPECIAL), "first reset succeeds")
	_check(
		wallet.get_reset_cost(CurrencyWallet.ResetCategory.SPECIAL) == config.reset_base_cost_zhizha,
		"second reset costs base"
	)
	_check(not wallet.perform_reset(CurrencyWallet.ResetCategory.SPECIAL), "reset fails without zhizha")
	wallet.add("zhizha", 100)
	_check(wallet.perform_reset(CurrencyWallet.ResetCategory.SPECIAL), "paid reset succeeds")
	_check(
		wallet.get_reset_cost(CurrencyWallet.ResetCategory.SPECIAL)
		== config.reset_base_cost_zhizha + config.reset_cost_step_zhizha,
		"reset cost grows linearly"
	)
	_check(wallet.perform_reset(CurrencyWallet.ResetCategory.PASSIVES), "passives first reset is free")

	var restored := CurrencyWallet.new(config)
	restored.from_dict(wallet.to_dict())
	_check(restored.zhizha == wallet.zhizha, "wallet serializes zhizha")
	_check(
		restored.get_reset_cost(CurrencyWallet.ResetCategory.SPECIAL)
		== wallet.get_reset_cost(CurrencyWallet.ResetCategory.SPECIAL),
		"wallet serializes reset counters"
	)

func _test_weapon_proficiency() -> void:
	var config := CombatBalanceConfig.new()
	var proficiency := WeaponProficiency.new(config)
	_check(proficiency.get_level(&"blade") == 50, "weapon proficiency defaults to neutral 50")
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 1.0), "50 is 1.0x")
	proficiency.set_level(&"blade", 0)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 0.5), "0 is maximum penalty")
	proficiency.set_level(&"blade", 60)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 1.1), "60 is 1.1x")
	proficiency.set_level(&"blade", 100)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 1.5), "100 is 1.5x")
	proficiency.apply_newcomer_start(&"bow")
	_check(proficiency.get_level(&"bow") == 60, "Newcomer starts at 60 in chosen weapon")

	var restored := WeaponProficiency.new(config)
	restored.from_dict(proficiency.to_dict())
	_check(restored.get_level(&"bow") == 60, "weapon proficiency serializes")

func _test_equipment_and_enchanting() -> void:
	var config := CombatBalanceConfig.new()
	_check(EquipmentSystem.GRADE_NAMES.size() == 5, "five rarity grades")
	_check(EquipmentSystem.SLOT_NAMES.size() == 7, "six combat slots + cosmetic")

	var equipment := EquipmentSystem.new(config)
	equipment.add_item({
		"id": "w1", "name": "Меч 1", "grade": 0,
		"slot": int(EquipmentSystem.Slot.WEAPON), "stats": {"attack": 2.0},
	})
	equipment.add_item({
		"id": "w2", "name": "Меч 2", "grade": 2,
		"slot": int(EquipmentSystem.Slot.WEAPON), "stats": {"attack": 3.0},
	})
	equipment.equip("hero", "w1")
	var enchanter := SlotEnchanter.new(equipment, config)
	var first := enchanter.attempt("hero", int(EquipmentSystem.Slot.WEAPON), 0.0)
	_check(bool(first.get("success", false)), "enchant succeeds on low roll")
	_check(equipment.get_enchant_level("hero", int(EquipmentSystem.Slot.WEAPON)) == 1, "slot level 1")

	equipment.equip("hero", "w2")
	_check(
		equipment.get_enchant_level("hero", int(EquipmentSystem.Slot.WEAPON)) == 1,
		"enchant lives on the slot after item swap"
	)
	var bonuses := equipment.get_stat_bonuses("hero")
	_check(is_equal_approx(float(bonuses.get("attack", 0.0)), 4.0), "item + slot enchant attack")

	var failure := enchanter.attempt("hero", int(EquipmentSystem.Slot.WEAPON), 0.99)
	_check(not bool(failure.get("success", true)), "high roll fails")
	_check(not bool(failure.get("destroyed", true)), "failed enchant never destroys")
	_check(
		equipment.get_enchant_level("hero", int(EquipmentSystem.Slot.WEAPON)) == 1,
		"failed enchant keeps level"
	)
	var chance_after_fail := float(failure.get("next_chance", 0.0))
	_check(chance_after_fail > float(failure.get("chance", 0.0)), "failure linearly raises next chance")

	var cosmetic := enchanter.attempt("hero", int(EquipmentSystem.Slot.COSMETIC), 0.0)
	_check(String(cosmetic.get("reason", "")) == "not_enchantable", "cosmetic slot is not enchantable")

	equipment.set_enchant_level("hero", int(EquipmentSystem.Slot.WEAPON), config.enchant_max_level)
	var maxed := enchanter.attempt("hero", int(EquipmentSystem.Slot.WEAPON), 0.0)
	_check(String(maxed.get("reason", "")) == "max_level", "enchant max level is enforced")

	var restored := EquipmentSystem.new(config)
	restored.from_dict(equipment.to_dict())
	_check(
		restored.get_enchant_level("hero", int(EquipmentSystem.Slot.WEAPON))
		== config.enchant_max_level,
		"equipment/enchant serializes"
	)

func _test_skill_fusion() -> void:
	var first := SkillData.new()
	first.id = "knife"
	first.display_name = "Удар ножом"
	first.damage = 5
	first.energy_cost = 3
	first.skill_type = &"melee"
	first.effects = [{"id": "BLEED", "duration": 2, "strength": 0.3}]

	var second := SkillData.new()
	second.id = "chair"
	second.display_name = "Удар стулом"
	second.damage = 18
	second.energy_cost = 4
	second.guaranteed_hit = true
	second.skill_type = &"melee"
	second.effects = [{"id": "STUN", "duration": 1, "strength": 1.0}]

	var fused := SkillFusion.fuse(first, second, "knife_chair", "Нож + стул", true)
	_check(fused != null, "two base skills fuse")
	_check(fused.damage == 23, "fused damage is summed")
	_check(fused.effects.size() == 2, "fused effects are combined")
	_check(fused.is_fused, "fused skill is marked")
	_check(fused.guaranteed_hit, "guaranteed hit is combined")
	_check(not SkillFusion.can_fuse(fused, first, true), "fused skill cannot be fused again")
	_check(SkillFusion.fuse(fused, first, "", "", true) == null, "re-fusion returns null")

	var restored := SkillData.from_dict(fused.to_dict())
	_check(restored.damage == 23 and restored.is_fused, "skill serializes")

func _test_enemy_ai() -> void:
	var config := CombatBalanceConfig.new()
	var grid := GridModel.new(6, 6)
	var actor := {
		"id": "foe", "cell": Vector2i(1, 1), "facing": int(GridModel.Facing.SE),
		"is_ally": false, "state": int(KnockoutSystem.State.ACTIVE),
		"hp": 40, "max_hp": 40, "move_range": 2, "attack_range": 3,
		"is_melee": false, "energy": 20, "skill_energy_cost": 5, "attack_damage": 10,
	}
	var hero := {
		"id": "hero", "cell": Vector2i(3, 1), "facing": int(GridModel.Facing.SE),
		"is_ally": true, "state": int(KnockoutSystem.State.ACTIVE),
		"hp": 30, "max_hp": 30,
	}
	grid.set_unit(Vector2i(1, 1), GridModel.Facing.SE, false)
	grid.set_unit(Vector2i(3, 1), GridModel.Facing.SE, true)

	var statuses := {"foe": StatusManager.new(config), "hero": StatusManager.new(config)}
	var ai := BasicEnemyAI.new(config, 123)
	var plan := ai.plan(actor, [actor, hero], grid, statuses)
	_check(
		String(plan.get("action", "")) in ["attack", "move_attack"],
		"AI attacks a reachable living target"
	)
	_check(String(plan.get("target_id", "")) == "hero", "AI selects the hero target")

	statuses["foe"].apply_control(StatusManager.STUN, 2)
	plan = ai.plan(actor, [actor, hero], grid, statuses)
	_check(String(plan.get("action", "")) == "skip", "STUN makes AI skip")

	statuses["foe"] = StatusManager.new(config)
	statuses["foe"].apply_control(StatusManager.FEAR, 2)
	plan = ai.plan(actor, [actor, hero], grid, statuses)
	_check(String(plan.get("action", "")) == "flee", "FEAR makes AI flee")

	# Нокаутированный союзник рядом: приоритет добивания/DoT, SILENCE запрещает скилл.
	var ko_hero := {
		"id": "ko_hero", "cell": Vector2i(2, 1), "facing": int(GridModel.Facing.SE),
		"is_ally": true, "state": int(KnockoutSystem.State.KNOCKED_OUT),
		"hp": 0, "max_hp": 30,
	}
	grid.set_unit(Vector2i(2, 1), GridModel.Facing.SE, true, GridModel.STATE_KNOCKED_OUT)
	statuses["foe"] = StatusManager.new(config)
	plan = ai.plan(actor, [actor, hero, ko_hero], grid, statuses)
	_check(String(plan.get("target_id", "")) == "ko_hero", "AI prefers knocked-out target")
	_check(bool(plan.get("use_skill", false)), "AI uses a DoT skill on knocked-out target")

	statuses["foe"].apply_control(StatusManager.SILENCE, 2)
	plan = ai.plan(actor, [actor, hero, ko_hero], grid, statuses)
	_check(String(plan.get("target_id", "")) == "ko_hero", "SILENCE keeps the target choice")
	_check(not bool(plan.get("use_skill", true)), "SILENCE forbids the skill")

	# ROOT: без шага.
	var far_hero := {
		"id": "far_hero", "cell": Vector2i(5, 5), "facing": int(GridModel.Facing.SE),
		"is_ally": true, "state": int(KnockoutSystem.State.ACTIVE),
		"hp": 30, "max_hp": 30,
	}
	grid = GridModel.new(6, 6)
	grid.set_unit(Vector2i(1, 1), GridModel.Facing.SE, false)
	grid.set_unit(Vector2i(5, 5), GridModel.Facing.SE, true)
	statuses["foe"] = StatusManager.new(config)
	statuses["foe"].apply_control(StatusManager.ROOT, 2)
	plan = ai.plan(actor, [actor, far_hero], grid, statuses)
	_check(String(plan.get("action", "")) == "skip", "ROOT prevents movement toward a far target")
