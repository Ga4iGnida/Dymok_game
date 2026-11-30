extends SceneTree

## GDD v0.18: ростер, 5-й слот Ульты, крафт Ульт, сигнатурные механики.

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	_test_roster()
	_test_ultimate_system()
	_test_turn_economy_ultimate()
	_test_ultimate_fusion()
	_test_signature_mechanics()
	_test_skill_serialization()
	_test_sandbox_ultimate.call_deferred()

func _finish() -> void:
	print("---")
	print("v0.18 checks: ", _checks, " / Failures: ", _failures)
	if _failures == 0:
		print("ALL V018 TESTS PASSED")
		quit(0)
	else:
		printerr("V018 TESTS FAILED")
		quit(1)

func _test_roster() -> void:
	var roster := RosterLoader.load_roster()
	_check(roster.size() == 7, "roster loads 1 hero + 6 allies")
	var by_id: Dictionary = {}
	for character in roster:
		by_id[character.id] = character
	for required in ["newcomer", "tanya", "liza", "rita", "zhenya", "artem", "ruslan"]:
		_check(by_id.has(required), "roster has %s" % required)
	var tanya: CharacterData = by_id.get("tanya")
	_check(tanya != null, "Tanya loaded")
	_check(tanya.display_name == "Таня", "Tanya name preserved")
	_check(tanya.passive_name == "Дикое похмелье", "Tanya signature passive")
	_check(int(tanya.weapon_levels.get("blunt", 0)) == 75, "Tanya blunt 75")
	_check(int(tanya.weapon_levels.get("blade", 0)) == 65, "Tanya blade 65")
	_check(tanya.base_skills.size() == 4, "Tanya has 4 base skills")
	_check(tanya.ultimate != null and tanya.ultimate.is_ultimate, "Tanya has Ultimate")
	_check(tanya.ultimate.display_name == "ПГВГ: Разъёб стулом", "uncensored Ultimate name")
	_check(tanya.base_skills[2].display_name == "Факт в ебало", "uncensored skill name")
	var rita: CharacterData = by_id.get("rita")
	_check(rita.display_name == "Марго (Рита)", "Margo/Rita alias preserved")
	_check(rita.base_skills.size() == 4 and rita.ultimate != null, "Rita kit complete")
	var ruslan: CharacterData = by_id.get("ruslan")
	_check(ruslan.ultimate.display_name == "Инвентаризация", "Ruslan Ultimate")
	_check(ruslan.ultimate.targets_all_enemies, "Inventory hits all enemies")
	for character in roster:
		_check(character.base_skills.size() == 4, "%s has 4 base skills" % character.id)
		_check(character.ultimate != null, "%s has an Ultimate" % character.id)
		_check(character.base_stats.get_value(&"strength") >= 1, "%s has SPECIAL" % character.id)
	_check(by_id["liza"].passive_name == "Суслик на стрёме", "Liza passive loaded")
	_check(by_id["zhenya"].passive_name == "Додеп", "Zhenya passive loaded")
	_check(by_id["artem"].passive_name == "Пять литров на одного", "Artem passive loaded")

func _test_ultimate_system() -> void:
	var config := CombatBalanceConfig.new()
	var ultimate := UltimateSystem.new(config)
	_check(ultimate.charge == 0.0, "Ultimate starts empty")
	ultimate.gain(UltimateSystem.ACTION_ATTACK)
	_check(is_equal_approx(ultimate.charge, 18.0), "attack charges 18")
	ultimate.gain(UltimateSystem.ACTION_SKILL)
	_check(is_equal_approx(ultimate.charge, 40.0), "skill charges +22")
	ultimate.gain(UltimateSystem.ACTION_MOVE)
	_check(is_equal_approx(ultimate.charge, 45.0), "move charges +5")
	ultimate.gain(UltimateSystem.ACTION_DAMAGE_TAKEN)
	_check(is_equal_approx(ultimate.charge, 57.0), "damage taken charges +12")
	ultimate.gain(UltimateSystem.ACTION_ITEM)
	ultimate.gain(UltimateSystem.ACTION_REST)
	_check(is_equal_approx(ultimate.charge, 87.0), "item/rest charges")
	_check(not ultimate.can_use(), "not ready before 100")
	ultimate.gain(&"attack", 100.0)
	_check(ultimate.get_percent() == 100, "charge clamps to 100")
	_check(ultimate.can_use(), "ready at 100")
	var before := ultimate.to_dict()
	_check(before.has("charge"), "Ultimate serializes charge")
	ultimate.consume()
	_check(ultimate.charge == 0.0, "using Ultimate resets charge")
	ultimate.from_dict({"charge": 55.0})
	_check(ultimate.get_percent() == 55, "Ultimate restores charge")
	ultimate.reset_expedition()
	_check(ultimate.charge == 0.0, "expedition reset clears charge")
	ultimate.from_dict({"charge": 90.0})
	ultimate.refund(20.0)
	_check(ultimate.get_percent() == 100, "refund clamps at max")

func _test_turn_economy_ultimate() -> void:
	var config := CombatBalanceConfig.new()
	var economy := TurnEconomy.new(config)
	economy.start_turn(2)
	_check(economy.mark_basic_attack(), "basic attack marked")
	_check(economy.ultimate.get_percent() == 18, "basic attack gives Ultimate charge")
	economy.spend_energy(5)
	_check(economy.ultimate.get_percent() == 40, "skill gives Ultimate charge")
	economy.spend_item()
	_check(economy.ultimate.get_percent() == 55, "item gives Ultimate charge")
	economy.spend_move()
	_check(economy.ultimate.get_percent() == 60, "move gives Ultimate charge")
	economy.apply_damage(4)
	_check(economy.ultimate.get_percent() == 72, "damage taken gives Ultimate charge")
	var rest_economy := TurnEconomy.new(config)
	rest_economy.start_turn()
	rest_economy.rest()
	_check(rest_economy.ultimate.get_percent() == 15, "rest gives Ultimate charge")
	_check(not rest_economy.turn_active, "rest ends turn")
	var ready_economy := TurnEconomy.new(config)
	ready_economy.start_turn()
	ready_economy.ultimate.from_dict({"charge": 100.0})
	_check(ready_economy.can_use_ultimate(), "Ultimate usable at 100")
	_check(ready_economy.commit_ultimate(), "Ultimate commits")
	_check(ready_economy.ultimate.charge == 0.0, "commit consumes charge")
	_check(not ready_economy.turn_active, "Ultimate immediately ends turn")
	_check(not ready_economy.commit_ultimate(), "cannot use twice")

func _test_ultimate_fusion() -> void:
	var first := _skill("a", &"ultimate", true)
	var second := _skill("b", &"ultimate", true)
	var base := _skill("c", &"melee", false)
	_check(not SkillFusion.can_fuse(first, second, true, [], false), "Ultimate fusion locked")
	_check(SkillFusion.can_fuse(first, second, true, [], true), "Ultimate fusion unlocked")
	var fused := SkillFusion.fuse(first, second, "ab", "Ульта+", true, [], true)
	_check(fused != null, "Ultimate fusion produces skill")
	_check(fused.is_ultimate, "fused skill remains Ultimate")
	_check(fused.energy_cost == 4, "fused Ultimate sums energy")
	_check(not SkillFusion.can_fuse(first, base, true, [], true), "cannot mix Ultimate and base")
	_check(not SkillFusion.can_fuse(fused, second, true, [], true), "cannot fuse already fused")
	var existing: Array = [fused]
	_check(not SkillFusion.can_fuse(first, second, true, existing, true), "duplicate Ultimate rejected")
	_check(not SkillFusion.can_fuse(first, second, false, [], true), "allies cannot fuse")
	var base_a := _skill("d", &"melee", false)
	var base_b := _skill("e", &"melee", false)
	var base_fused := SkillFusion.fuse(base_a, base_b, "de", "", true)
	_check(base_fused != null and not base_fused.is_ultimate, "base fusion unchanged")

func _skill(id: String, type: StringName, is_ultimate: bool) -> SkillData:
	var skill := SkillData.new()
	skill.id = id
	skill.display_name = id
	skill.skill_type = type
	skill.damage = 5
	skill.energy_cost = 2
	skill.is_ultimate = is_ultimate
	return skill

func _test_signature_mechanics() -> void:
	var config := CombatBalanceConfig.new()
	var tanya_status := StatusManager.new(config)
	tanya_status.apply_control(StatusManager.STUN, 2)
	tanya_status.add_bleed_charge(50.0, 2)
	tanya_status.add_toxicity(25.0)
	var count := SignatureMechanics.negative_effect_count(tanya_status)
	_check(count >= 3, "Tanya counts debuffs and DoT sources")
	_check(SignatureMechanics.tanya_damage_multiplier(tanya_status, config) > 1.0, "Tanya damage passive")
	_check(SignatureMechanics.tanya_initiative_multiplier(tanya_status, config) > 1.0, "Tanya initiative passive")
	var liza_charge := SignatureMechanics.liza_add_control_charge(0.0, config)
	_check(liza_charge > 0.0, "Liza builds control charge")
	_check(SignatureMechanics.liza_heal_multiplier(liza_charge, config) > 1.0, "Liza charge boosts heal")
	var gambler := SignatureMechanics.zhenya_after_roll(0, 0.1, false, config)
	_check(int(gambler["stacks"]) == 1, "Zhenya gains Azart on bad roll")
	_check(float(gambler["crit_bonus"]) > 0.0, "Azart gives crit bonus")
	var jackpot := SignatureMechanics.zhenya_after_roll(
		config.zhenya_gambler_max_stacks, 0.99, true, config
	)
	_check(bool(jackpot["jackpot"]), "Zhenya jackpot at max stacks")
	var margo := SignatureMechanics.margo_threat_bonus(1, false, config)
	_check(bool(margo["guaranteed_crit"]), "Margo close threat guarantees crit")
	_check(float(margo["evasion_bonus"]) > 0.0, "Margo threat gives evasion")
	var artem := SignatureMechanics.artem_drink_bonus(config, true)
	_check(int(artem["extra_duration"]) == 1, "Artem drink lasts +1 turn")
	_check(float(artem["shield"]) > 0.0, "Artem drink gives shield")
	var enemy := StatusManager.new(config)
	enemy.apply_buff(&"ENEMY_BUFF", 2, 1.0)
	enemy.add_shield(20.0, 2, "test")
	enemy.apply_control(StatusManager.SLOW, 2)
	var ally := StatusManager.new(config)
	var inventory := SignatureMechanics.ruslan_inventory([enemy], [ally], config)
	_check(int(inventory["removed"]) > 0, "Inventory removes enemy buffs/shields")
	_check(not enemy.has_effect(&"ENEMY_BUFF"), "Inventory strips buffs")
	_check(enemy.get_total_shield() == 0.0, "Inventory cuts shields")
	_check(enemy.has_effect(StatusManager.SLOW), "Inventory applies Slow")
	_check(enemy.get_parameter_modifier(&"attack") < 0.0, "Inventory lowers attack")
	_check(ally.get_parameter_modifier(&"attack") > 0.0, "Inventory buffs team attack")

func _test_sandbox_ultimate() -> void:
	var sandbox_script := load("res://src/combat/grid/TacticalSandbox.gd")
	var sandbox = sandbox_script.new()
	root.add_child(sandbox)
	await process_frame
	await process_frame
	sandbox._combat_over = true
	await create_timer(0.45).timeout
	sandbox._combat_over = false
	sandbox._auto_turn_pending = false
	sandbox._start_turn("newcomer")
	var economy: TurnEconomy = sandbox.economies["newcomer"]
	economy.ultimate.from_dict({"charge": 100.0})
	var foe_before: int = sandbox.economies["foe_1"].hp
	_check(economy.can_use_ultimate(), "sandbox Ultimate is ready at 100%")
	_check(sandbox._current_ultimate() != null, "sandbox has 5th-slot Ultimate")
	sandbox._on_ultimate()
	_check(economy.ultimate.charge == 0.0, "sandbox Ultimate resets charge")
	_check(not economy.turn_active, "sandbox Ultimate ends turn")
	_check(sandbox.economies["foe_1"].hp < foe_before, "sandbox Ultimate hits enemies")
	sandbox.queue_free()
	await process_frame
	_finish()

func _test_skill_serialization() -> void:
	var skill := _skill("ult", &"ultimate", true)
	skill.targets_all_enemies = true
	skill.hits = 3
	var data := skill.to_dict()
	_check(bool(data["is_ultimate"]), "SkillData serializes Ultimate flag")
	_check(bool(data["targets_all_enemies"]), "SkillData serializes AoE flag")
	_check(int(data["hits"]) == 3, "SkillData serializes hits")
	var restored := SkillData.from_dict(data)
	_check(restored.is_ultimate and restored.targets_all_enemies, "SkillData restores Ultimate fields")
	_check(restored.hits == 3, "SkillData restores hits")
