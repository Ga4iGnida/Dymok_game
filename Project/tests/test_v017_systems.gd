extends SceneTree

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	_test_working_preset()
	_test_weapon_categories()
	_test_rest_percentages()
	_test_skill_fusion_v017()
	_test_knockout_repeat()
	_test_level_progression()
	_test_currency_name()
	_test_sandbox_targeting.call_deferred()

func _finish() -> void:
	print("---")
	print("v0.17 checks: ", _checks, " / Failures: ", _failures)
	if _failures == 0:
		print("ALL V017 TESTS PASSED")
		quit(0)
	else:
		printerr("V017 TESTS FAILED")
		quit(1)

func _test_working_preset() -> void:
	var config := CombatBalanceConfig.new()
	var stats := SpecialStats.new()
	stats.strength = 10
	stats.perception = 10
	stats.endurance = 10
	stats.charisma = 10
	stats.intelligence = 10
	stats.agility = 10
	stats.luck = 10
	var result := StatCalculator.new(config).calculate(stats, 3)
	_check(is_equal_approx(float(result["attack"]), 10.0), "S adds +1 attack")
	_check(is_equal_approx(float(result["accuracy"]), 0.79), "accuracy 0.75 + 0.004P")
	_check(is_equal_approx(float(result["evasion"]), 0.085), "evasion 0.05 + 0.0035A")
	_check(int(result["max_hp"]) == 100, "HP 50 + 5E")
	_check(int(result["max_energy"]) == 60, "Energy 40 + 2I")
	_check(int(result["energy_regen"]) == 12, "regen 10 + 0.2I")
	_check(is_equal_approx(float(result["initiative"]), 60.0), "initiative 50 + A")
	_check(is_equal_approx(float(result["crit_chance"]), 0.09), "crit 0.05 + 0.004L")
	_check(is_equal_approx(float(result["crit_damage"]), 1.5), "base crit damage 1.5")
	_check(is_equal_approx(float(result["heal_power"]), 1.05), "heal power 1.0 + 0.005C")
	_check(is_equal_approx(float(result["resistance_dot"]), 0.025), "DoT resistance 0.0025E")

func _test_weapon_categories() -> void:
	var config := CombatBalanceConfig.new()
	var proficiency := WeaponProficiency.new(config)
	_check(WeaponProficiency.CATEGORY_NAMES.size() == 6, "six weapon categories")
	_check(WeaponProficiency.category_name(WeaponProficiency.WeaponCategory.BLUNT) == "Тупое", "BLUNT name")
	_check(WeaponProficiency.category_key(WeaponProficiency.WeaponCategory.RANGED) == &"ranged", "RANGED key")
	_check(WeaponProficiency.normalize_key(&"bow") == &"ranged", "legacy bow maps to ranged")
	proficiency.set_level(&"blade", 0)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 0.5), "0 -> 0.5x")
	proficiency.set_level(&"blade", 50)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 1.0), "50 -> 1.0x")
	proficiency.set_level(&"blade", 60)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 1.1), "60 -> 1.1x")
	proficiency.set_level(&"blade", 100)
	_check(is_equal_approx(proficiency.get_multiplier(&"blade"), 1.5), "100 -> 1.5x")

func _test_rest_percentages() -> void:
	var config := CombatBalanceConfig.new()
	var economy := TurnEconomy.new(config)
	economy.max_hp = 100
	economy.hp = 50
	economy.max_energy = 60
	economy.energy = 10
	economy.start_turn(-1, 0)
	var result := economy.rest(null, 1.05)
	_check(bool(result.get("performed", false)), "rest performed")
	_check(int(result.get("healed", 0)) == 21, "rest HP = 20% max * 1.05")
	_check(int(result.get("energy_restored", 0)) == 22, "rest Energy = 35% max * 1.05")

	var anti := TurnEconomy.new(config)
	anti.max_hp = 100
	anti.hp = 50
	anti.max_energy = 60
	anti.energy = 10
	anti.start_turn(-1, 0)
	var status := StatusManager.new(config)
	status.apply_special_debuff(StatusManager.ANTI_HEAL, 3, 1.0)
	var anti_result := anti.rest(status, 1.0)
	_check(bool(anti_result.get("blocked", false)), "ANTI_HEAL blocks rest HP")
	_check(int(anti_result.get("healed", 0)) == 0, "ANTI_HEAL rest HP is 0")
	_check(int(anti_result.get("energy_restored", 0)) == 21, "ANTI_HEAL does not block Energy")

func _test_skill_fusion_v017() -> void:
	var first := SkillData.new()
	first.id = "a"
	first.display_name = "A"
	first.damage = 5
	first.energy_cost = 3
	first.skill_type = &"melee"
	first.effects = [{"id": "BLEED", "duration": 2, "strength": 25.0}]
	var second := SkillData.new()
	second.id = "b"
	second.display_name = "B"
	second.damage = 18
	second.energy_cost = 4
	second.skill_type = &"melee"
	second.effects = [{"id": "STUN", "duration": 1, "strength": 1.0}]

	_check(not SkillFusion.can_fuse(first, second, false), "only protagonist can fuse")
	var fused := SkillFusion.fuse(first, second, "ab", "A+B", true)
	_check(fused != null, "protagonist fuses same-type skills")
	_check(fused.damage == 23, "fused damage summed")
	_check(fused.energy_cost == 7, "fused energy summed")
	_check(fused.effects.size() == 2, "fused effects combined")
	_check(fused.source_skill_ids == ["a", "b"], "fused remembers sources")
	_check(first.damage == 5 and second.damage == 18, "source skills stay untouched")
	_check(not SkillFusion.can_fuse(fused, first, true), "fused skill cannot be fused again")
	_check(
		not SkillFusion.can_fuse(first, second, true, [fused]),
		"duplicate combination is rejected"
	)

	var different := SkillData.new()
	different.id = "c"
	different.skill_type = &"ranged"
	_check(not SkillFusion.can_fuse(first, different, true), "different types cannot fuse")

func _test_knockout_repeat() -> void:
	var config := CombatBalanceConfig.new()
	_check(KnockoutSystem.new_knockout_bar(config) == 3, "new knockout starts at 3")
	_check(KnockoutSystem.apply_hit(3) == 2, "one hit removes one segment")
	_check(KnockoutSystem.new_knockout_bar(config) == 3, "second knockout is fresh 3 again")

func _test_level_progression() -> void:
	var config := CombatBalanceConfig.new()
	var progression := LevelProgression.new(config)
	_check(progression.level == 1, "starts at level 1")
	_check(progression.xp_required_for_level(1) == 100, "level 1 requires base XP")
	_check(
		progression.xp_required_for_level(2) > progression.xp_required_for_level(1),
		"XP curve grows"
	)
	_check(
		progression.xp_required_for_level(10) > progression.xp_required_for_level(5),
		"XP curve grows further"
	)
	var grant := progression.grant_levels(3)
	_check(int(grant["level"]) == 4, "levels increase without cap")
	_check(int(grant["special_points"]) == 15, "+5 SPECIAL per level")
	_check(int(grant["passive_points"]) == 3, "+1 passive per level")

	var fresh := LevelProgression.new(config)
	var level_up := fresh.add_xp(100)
	_check(int(level_up["levels_gained"]) == 1 and fresh.level == 2, "XP levels up")
	_check(fresh.unspent_special_points == 5, "level-up grants 5 SPECIAL")
	_check(fresh.unspent_passive_points == 1, "level-up grants 1 passive")

	_check(fresh.calculate_enemy_xp(100, 5, 8) == 175, "stronger enemy gives bonus")
	_check(fresh.calculate_enemy_xp(100, 10, 8) == 70, "weaker enemy gives penalty")
	_check(fresh.calculate_enemy_xp(1, 100, 1) >= 1, "weak enemy XP never zero")
	_check(fresh.calculate_enemy_xp(100, 1, 1000) > 100, "high enemy level scales up")
	fresh.grant_levels(1000)
	_check(fresh.level == 1002, "no level cap")

func _test_currency_name() -> void:
	var wallet := CurrencyWallet.new(CombatBalanceConfig.new())
	wallet.add("zhizha", 7)
	_check(wallet.zhizha == 7, "second currency is stored as zhizha")
	_check(wallet.to_dict().has("zhizha"), "serialization uses zhizha key")

func _place_unit(sandbox, unit, cell: Vector2i) -> void:
	sandbox.grid.remove_unit(unit.cell)
	unit.cell = cell
	unit.position = sandbox.grid.grid_to_world(cell) + Vector2(0, -12)
	unit.state = KnockoutSystem.State.ACTIVE
	unit.ko_bar = 0
	unit.set_state(unit.state, 0)
	sandbox.grid.set_unit(cell, unit.facing, unit.is_ally, unit.state)

func _test_sandbox_targeting() -> void:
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
	var newcomer: GridUnit = sandbox._unit_by_id["newcomer"]
	var foe: GridUnit = sandbox._unit_by_id["foe_1"]
	var foe_economy: TurnEconomy = sandbox.economies["foe_1"]
	_place_unit(sandbox, newcomer, Vector2i(6, 1))
	_place_unit(sandbox, foe, Vector2i(7, 1))
	foe_economy.hp = 40
	foe_economy.max_hp = 40
	sandbox._select_unit(newcomer)
	# Верхняя часть спрайта должна попадать в юнита, а не в соседнюю клетку.
	_check(sandbox._unit_at_screen(foe.position + Vector2(0, -24)) == foe, "upper sprite hitbox")
	_check(sandbox._unit_at_screen(sandbox.grid.grid_to_world(foe.cell)) == foe, "cell hitbox")

	# Порядок А: кнопка скилла -> подсветка -> клик по врагу.
	var energy_before: int = sandbox.economies["newcomer"].energy
	sandbox._on_skill_slot(0)
	_check(sandbox.targeting_mode == sandbox.TARGETING_SKILL, "skill enters targeting mode")
	_check(sandbox.targeting_units.has(foe), "valid enemy is highlighted")
	sandbox._handle_pointer(sandbox.grid.grid_to_world(foe.cell))
	_check(foe_economy.hp < 40, "targeting click deals damage")
	_check(sandbox.targeting_mode == sandbox.TARGETING_NONE, "targeting resets after hit")
	_check(sandbox.economies["newcomer"].energy < energy_before, "skill spends energy")

	# Порядок Б: предвыбор врага -> кнопка скилла -> немедленный удар.
	sandbox._start_turn("newcomer")
	sandbox.economies["newcomer"].energy = sandbox.economies["newcomer"].max_energy
	foe_economy.hp = 40
	sandbox._handle_pointer(sandbox.grid.grid_to_world(foe.cell))
	_check(sandbox.selected_enemy == foe, "enemy preselected by click")
	var hp_before := foe_economy.hp
	sandbox._on_skill_slot(0)
	_check(foe_economy.hp < hp_before, "preselected target is hit immediately")
	_check(sandbox.targeting_mode == sandbox.TARGETING_NONE, "preselected hit does not need mode")

	# Отмена прицеливания повторным нажатием того же слота.
	sandbox._start_turn("newcomer")
	sandbox.economies["newcomer"].energy = sandbox.economies["newcomer"].max_energy
	var energy_cancel: int = sandbox.economies["newcomer"].energy
	sandbox._on_skill_slot(1)
	_check(sandbox.targeting_mode == sandbox.TARGETING_SKILL, "second skill enters targeting")
	sandbox._on_skill_slot(1)
	_check(sandbox.targeting_mode == sandbox.TARGETING_NONE, "same slot cancels targeting")
	_check(sandbox.economies["newcomer"].energy == energy_cancel, "cancel spends no energy")

	# Понятная причина при цели вне дальности.
	_place_unit(sandbox, foe, Vector2i(9, 3))
	sandbox._start_turn("newcomer")
	sandbox._select_unit(newcomer)
	var reason: String = sandbox._target_invalid_reason(foe, sandbox._current_skill(0))
	_check(reason.begins_with("Вне дальности"), "out-of-range reason is explicit")

	sandbox.queue_free()
	await process_frame
	_finish()
