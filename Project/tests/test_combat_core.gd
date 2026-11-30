extends SceneTree

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	_test_initiative()
	_test_turn_economy()
	_test_status_rules()
	_test_control_and_dot()
	_test_shields_and_cleanse()
	_test_damage_and_hit()
	_test_knockout_cleanup()
	print("---")
	print("Combat checks: ", _checks, " / Failures: ", _failures)
	if _failures == 0:
		print("ALL COMBAT TESTS PASSED")
		quit(0)
	else:
		printerr("COMBAT TESTS FAILED")
		quit(1)

func _test_initiative() -> void:
	var config := CombatBalanceConfig.new()
	var tracker := InitiativeTracker.new(config)
	tracker.add_combatant("fast", 30)
	tracker.add_combatant("slow", 10)
	_check(tracker.advance_to_next_turn() == "fast", "faster combatant acts first")

	var fast_turns := 0
	var slow_turns := 0
	for _i in range(12):
		var actor := tracker.advance_to_next_turn()
		if actor == "fast":
			fast_turns += 1
		elif actor == "slow":
			slow_turns += 1
	_check(fast_turns > slow_turns, "fast combatant gets more turns than slow")

	var progress_before := tracker.get_progress("fast")
	tracker.predict_timeline(8)
	tracker.get_current_actor()
	_check(
		is_equal_approx(tracker.get_progress("fast"), progress_before),
		"timeline prediction does not advance the scale"
	)
	tracker.set_speed_multiplier("slow", 0.0)
	_check(tracker.get_speed("slow") > 0.0, "initiative speed is strictly > 0")

	var timeline := tracker.predict_timeline(4)
	_check(timeline.size() == 4, "predict_timeline returns requested count")

func _test_turn_economy() -> void:
	var economy := TurnEconomy.new(CombatBalanceConfig.new())
	economy.start_turn()
	_check(economy.ap == 1, "base 1 hidden AP per turn")
	_check(economy.spend_move(), "move spends 1 AP")
	_check(not economy.can_move(), "second move disabled without AP")
	_check(not economy.can_use_item(), "item disabled after AP spent")
	_check(economy.can_basic_attack(), "basic attack does not need AP")
	_check(economy.mark_basic_attack(), "basic attack usable once")
	_check(not economy.can_basic_attack(), "basic attack not usable twice")
	_check(economy.can_use_ability(5), "ability available regardless of AP")
	_check(economy.spend_energy(5), "ability spends energy")

	economy.start_turn()
	_check(economy.mark_basic_attack(), "free order: attack first")
	_check(economy.spend_move(), "free order: move after attack")

	economy.start_turn()
	economy.energy = 15
	_check(
		economy.spend_energy(5) and economy.spend_energy(5) and economy.spend_energy(5),
		"multiple ability casts while energy lasts"
	)
	_check(not economy.spend_energy(5), "energy gate stops further casts")

	economy.start_turn()
	economy.end_turn()
	_check(not economy.can_move() and not economy.can_basic_attack(), "turn ends only manually")

	economy.start_turn()
	_check(not economy.surrender_confirmed, "surrender is not confirmed by default")
	economy.request_surrender()
	_check(economy.confirm_surrender(), "surrender requires explicit confirmation")
	_check(economy.surrender_confirmed, "surrender becomes confirmed")

func _test_status_rules() -> void:
	var config := CombatBalanceConfig.new()
	var status := StatusManager.new(config)
	status.apply_debuff(&"ATK_DOWN", 5, 0.30)
	status.apply_debuff(&"ATK_DOWN", 10, 0.20)
	_check(status.get_remaining(&"ATK_DOWN") == 5, "weaker debuff cannot extend strong timer")
	status.apply_debuff(&"ATK_DOWN", 3, 0.30)
	_check(status.get_remaining(&"ATK_DOWN") == 5, "equal strength shorter does not extend")
	status.apply_debuff(&"ATK_DOWN", 7, 0.30)
	_check(status.get_remaining(&"ATK_DOWN") == 7, "equal strength longer refreshes timer")
	status.apply_debuff(&"ATK_DOWN", 1, 0.40)
	_check(status.get_remaining(&"ATK_DOWN") == 1, "stronger effect fully replaces")

	status.apply_parameter_modifier(&"ATK_BUFF", StatusEffectData.Category.BUFF, 3, &"attack", 0.30)
	status.apply_parameter_modifier(&"ATK_DEBUFF", StatusEffectData.Category.DEBUFF, 3, &"attack", -0.20)
	_check(
		is_equal_approx(status.get_parameter_modifier(&"attack"), 0.10),
		"buffs and debuffs stack algebraically (+30% -20% = +10%)"
	)

func _test_control_and_dot() -> void:
	var config := CombatBalanceConfig.new()
	var status := StatusManager.new(config)
	status.apply_control(StatusManager.STUN, 2)
	status.apply_control(StatusManager.STUN, 2)
	status.apply_control(StatusManager.FEAR, 2)
	_check(
		is_equal_approx(status.get_adaptation(StatusManager.STUN), 0.2),
		"control adaptation is per control type (stun 0.2)"
	)
	_check(
		is_equal_approx(status.get_adaptation(StatusManager.FEAR), 0.1),
		"control adaptation is per control type (fear 0.1)"
	)
	status.apply_debuff(&"ATK_DOWN", 2, 0.2)
	_check(
		is_equal_approx(status.get_adaptation(&"ATK_DOWN"), 0.0),
		"numeric debuffs do not build control adaptation"
	)

	var shielded := StatusManager.new(config)
	shielded.add_shield(100.0, 3)
	shielded.apply_control(StatusManager.FEAR, 3)
	shielded.apply_control(StatusManager.SLEEP, 3)
	var absorbed := shielded.apply_damage(10.0)
	_check(is_equal_approx(float(absorbed["shield_damage"]), 10.0), "full shield absorbs hit")
	_check(
		not shielded.has_effect(StatusManager.FEAR) and not shielded.has_effect(StatusManager.SLEEP),
		"fear and sleep are removed by damage even through a full shield"
	)

	var coexist := StatusManager.new(config)
	coexist.apply_control(StatusManager.STUN, 1)
	coexist.apply_control(StatusManager.FEAR, 3)
	coexist.on_turn_end()
	_check(not coexist.has_effect(StatusManager.STUN), "stun expires after its turn")
	_check(coexist.get_remaining(StatusManager.FEAR) == 2, "fear timer ticks while stunned")

	var slow := StatusManager.new(config)
	slow.apply_control(StatusManager.SLOW, 3)
	_check(slow.get_move_range(4) == 3, "slow reduces move range")
	var slow_multiplier := slow.get_initiative_multiplier()
	_check(slow_multiplier < 1.0 and slow_multiplier > 0.0, "slow reduces initiative but stays > 0")

	var burn := StatusManager.new(config)
	for index in range(5):
		burn.add_burn_charge(1.0, index + 1)
	burn.add_burn_charge(9.0, 9)
	_check(burn.get_burn_count() == 5, "burn is capped at 5 charges")
	var refreshed := false
	for charge in burn.get_burn_charges():
		if int(charge.get("duration", 0)) == 9 and is_equal_approx(float(charge.get("damage", 0.0)), 9.0):
			refreshed = true
	_check(refreshed, "6th burn charge refreshes the oldest charge")

	var poison := StatusManager.new(config)
	poison.add_toxicity(50.0)
	var poison_tick := poison.tick_turn_start()
	_check(is_equal_approx(poison.get_toxicity(), 40.0), "toxicity decays before damage")
	_check(is_equal_approx(float(poison_tick["hp_damage"]), 4.0), "poison damage uses post-decay toxicity")

func _test_shields_and_cleanse() -> void:
	var config := CombatBalanceConfig.new()
	var bleed := StatusManager.new(config)
	bleed.add_bleed_charge(60.0, 3)
	bleed.add_bleed_charge(60.0, 5)
	_check(is_equal_approx(bleed.get_bleed_level(), 100.0), "bleed invariant caps at 100")
	var excess := bleed.add_bleed_charge(10.0, 4)
	_check(excess == 0.0 and is_equal_approx(bleed.get_bleed_level(), 100.0), "excess bleed weight is dropped")

	var heal := bleed.apply_heal_hp(20.0, 0.0)
	_check(is_equal_approx(float(heal["bleed_removed"]), 10.0), "heal reduces bleed proportionally")
	_check(is_equal_approx(bleed.get_bleed_level(), 90.0), "bleed invariant holds after heal")

	bleed.apply_special_debuff(StatusManager.ANTI_HEAL, 3, 1.0)
	var blocked := bleed.apply_heal_hp(20.0, 0.0)
	_check(bool(blocked["blocked"]), "ANTI_HEAL blocks HP healing")
	_check(is_equal_approx(bleed.get_bleed_level(), 90.0), "blocked heal does not reduce bleed")

	var shields := StatusManager.new(config)
	shields.add_shield(10.0, 5, "a")
	shields.add_shield(10.0, 2, "b")
	shields.add_shield(10.0, 3, "c")
	var hit := shields.apply_damage(15.0)
	_check(is_equal_approx(float(hit["shield_damage"]), 15.0), "shields absorb damage before HP")
	_check(is_equal_approx(shields.get_total_shield(), 15.0), "shield total after absorption")
	_check(shields.get_shield_layers().size() == 2, "nearest-expiry shield layer is consumed first")

	var cleaner := StatusManager.new(config)
	cleaner.apply_debuff(&"ATK_DOWN", 3, 0.2)
	cleaner.apply_control(StatusManager.STUN, 2)
	cleaner.add_burn_charge(3.0, 2)
	cleaner.apply_buff(&"ATK_UP", 3, 0.2)
	_check(
		cleaner.cleanse(StatusManager.CleanseLevel.SINGLE, -1, &"ATK_DOWN") == 1,
		"single cleanse removes one effect"
	)
	_check(
		cleaner.cleanse(
			StatusManager.CleanseLevel.CATEGORY, int(StatusEffectData.Category.CONTROL)
		) == 1,
		"category cleanse removes all control"
	)
	_check(cleaner.cleanse(StatusManager.CleanseLevel.FULL) >= 1, "full cleanse removes remaining negatives")
	_check(cleaner.get_burn_count() == 0, "full cleanse clears DoT gauges")
	_check(cleaner.has_effect(&"ATK_UP"), "cleanse does not remove buffs")

	var dispeller := StatusManager.new(config)
	dispeller.apply_buff(&"ATK_UP", 3, 0.2)
	dispeller.apply_buff(&"DEF_UP", 3, 0.2)
	dispeller.add_shield(10.0, 3, "shield")
	_check(
		dispeller.dispel(StatusManager.CleanseLevel.SINGLE, -1, &"ATK_UP") == 1,
		"single dispel removes one buff"
	)
	_check(not dispeller.has_effect(&"ATK_UP"), "single dispel actually removes the buff")
	_check(dispeller.dispel(StatusManager.CleanseLevel.FULL) >= 2, "full dispel removes buffs and shields")
	_check(dispeller.get_total_shield() == 0.0, "full dispel clears shields")

func _test_damage_and_hit() -> void:
	var config := CombatBalanceConfig.new()
	var status := StatusManager.new(config)
	status.apply_control(StatusManager.FREEZE, 2)
	_check(status.get_incoming_damage_multiplier() > 1.0, "freeze increases incoming damage")
	status.apply_special_debuff(StatusManager.VULNERABILITY, 2, 25.0)
	_check(
		is_equal_approx(status.get_incoming_damage_multiplier(), 1.5),
		"vulnerability stacks with freeze"
	)

	_check(is_equal_approx(StatusManager.hit_chance(1.5, 0.0, false, config), 0.95), "accuracy cap 95%")
	_check(
		is_equal_approx(StatusManager.hit_chance(0.95, 0.5, false, config), 0.475),
		"hit chance = accuracy * (1 - evasion)"
	)
	_check(
		is_equal_approx(StatusManager.hit_chance(0.95, 0.95, false, config), 0.0475),
		"both caps 95% applied"
	)
	_check(StatusManager.hit_chance(0.1, 0.9, true, config) == 1.0, "guaranteed hit ignores evasion")

	var economy := TurnEconomy.new(config)
	economy.start_turn()
	economy.apply_damage(5)
	var fear := StatusManager.new(config)
	fear.apply_control(StatusManager.FEAR, 5)
	economy.set_max_hp(10)
	_check(economy.hp == 10, "current HP clamps to a lowered max")
	_check(fear.has_effect(StatusManager.FEAR), "max-HP clamp is not damage and keeps fear")

func _test_knockout_cleanup() -> void:
	var config := CombatBalanceConfig.new()
	var status := StatusManager.new(config)
	status.set_permanent_resistance("physical", 0.3)
	status.apply_buff(&"ATK_UP", 3, 0.2)
	status.apply_control(StatusManager.STUN, 2)
	status.add_shield(10.0, 2)
	status.add_burn_charge(3.0, 2)
	status.add_toxicity(30.0)
	status.add_bleed_charge(20.0, 2)
	status.apply_control(StatusManager.FEAR, 2)
	status.on_knockout()
	_check(status.get_effect_ids().is_empty(), "knockout clears all temporary effects")
	_check(status.get_total_shield() == 0.0, "knockout clears shields")
	_check(status.get_burn_count() == 0, "knockout clears burn")
	_check(status.get_toxicity() == 0.0, "knockout clears toxicity")
	_check(status.get_bleed_level() == 0.0, "knockout clears bleed")
	_check(status.get_adaptation(StatusManager.FEAR) == 0.0, "knockout clears control adaptation")
	_check(
		is_equal_approx(status.get_permanent_resistance("physical"), 0.3),
		"permanent resistances survive knockout"
	)
