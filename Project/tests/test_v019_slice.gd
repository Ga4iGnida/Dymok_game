extends SceneTree

## GDD v0.19 vertical slice: passive tree, hub economy, expedition buffer, persistence,
## and Ultimate charge transfer between expedition battles.

var checks: int = 0
var failures: int = 0
var gs: Node

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	gs = root.get_node_or_null("GameState")
	_check(gs != null, "GameState autoload present")
	if gs == null:
		_finish()
		return
	gs.delete_save()
	gs.new_game("blade")
	_test_passive_tree()
	_test_hub()
	_test_expedition_buffer()
	_test_persistence()
	await _test_battle_transfer()
	gs.delete_save()
	_finish()

func _finish() -> void:
	print("---")
	print("v0.19 checks: %d / Failures: %d" % [checks, failures])
	if failures == 0:
		print("ALL V019 TESTS PASSED")
		quit(0)
	else:
		printerr("V019 TESTS FAILED")
		quit(1)

func _test_passive_tree() -> void:
	var tree: PassiveTreeData = PassiveTreeData.build("tanya")
	_check(tree.nodes.size() == 72, "72 passive nodes")
	var counts: Dictionary = tree.unlocked_count_by_type(["root"])
	_check(int(counts["small"]) == 1, "root is a small node")
	var has_keystone := false
	var has_notable := false
	for node in tree.nodes:
		has_keystone = has_keystone or String(node["type"]) == PassiveTreeData.NODE_KEYSTONE
		has_notable = has_notable or String(node["type"]) == PassiveTreeData.NODE_NOTABLE
	_check(has_keystone, "keystone exists")
	_check(has_notable, "notable exists")
	_check(tree.connected(["root"]), "tree connects from root")
	_check(not tree.can_unlock("c0_r1_0", ["root"]), "unlock requires a neighbor")
	_check(tree.can_unlock("c0_0", ["root"]), "cluster anchor is adjacent to root")
	var unlocked: Array = ["root"]
	_check(tree.unlock("c0_0", unlocked), "unlock cluster anchor")
	_check(tree.unlock("c0_r1_0", unlocked), "unlock next node")
	_check(not tree.can_refund("c0_0", unlocked), "refund would orphan child")
	_check(tree.can_refund("c0_r1_0", unlocked), "leaf can be refunded")
	_check(tree.refund("c0_r1_0", unlocked), "refund leaf")
	_check(tree.can_refund("c0_0", unlocked), "anchor refundable after child")
	_check(tree.connected(unlocked), "remaining path connected")

	gs.grant_passive_points("tanya", 5)
	var before: int = int(gs.get_passive_points("tanya"))
	_check(gs.unlock_passive("tanya", "c0_0", tree), "GameState unlock spends a point")
	var spent: Dictionary = gs.get_state("tanya")
	_check((spent["unlocked_passives"] as Array).has("c0_0"), "unlocked persisted in state")
	_check(gs.get_passive_points("tanya") == before - 1, "point spent")
	_check(gs.reset_passives("tanya"), "passive reset succeeds")
	_check((gs.get_state("tanya")["unlocked_passives"] as Array) == ["root"], "reset leaves root")
	_check(gs.get_passive_points("tanya") == before, "reset refunds spent point")
	gs.wallet.zhizha = 100
	var second_reset: bool = bool(gs.reset_passives("tanya"))
	_check(second_reset, "second reset accepted")
	_check(gs.wallet.zhizha < 100, "second reset costs Zhizha")

func _test_hub() -> void:
	var initial_tugriki: int = gs.wallet.tugriki
	_check(initial_tugriki == gs.config.hub_new_game_tugriki, "new game wallet")
	_check(gs.get_building_level("shop") == 1, "buildings start at level 1")
	gs.wallet.add("tugriki", 10000)
	gs.materials["wood"] = 200
	gs.materials["building_materials"] = 200
	gs.materials["stone"] = 200
	var upgraded := 0
	while gs.upgrade_building("shop"):
		upgraded += 1
	_check(gs.get_building_level("shop") == 10, "shop reaches level 10")
	_check(upgraded == 9, "nine upgrades performed")
	_check(not gs.can_upgrade_building("shop"), "level cap blocks upgrades")
	_check(gs.get_upgrade_cost("shop").is_empty(), "max level has no cost")
	var boost: Dictionary = gs.get_npc_boost("computers")
	_check(String(boost["npc"]) == "ilya", "default computer NPC")
	_check(float(boost["speed"]) >= 1.0 and float(boost["quality"]) >= 1.0, "NPC gives a triple boost")
	_check(float(boost["speed"]) <= 1.75, "NPC boost is capped")
	_check(gs.assign_npc("kitchen", "zhenya"), "ally can be assigned to a building")
	_check(gs.get_assigned_npc("kitchen") == "zhenya", "assigned NPC persisted")
	var job: Dictionary = gs.start_building_job("kitchen")
	_check(not job.is_empty(), "building job starts")
	var consumables_before := int(gs.consumables.get("food_shaurma", 0))
	for _i in range(4):
		gs.tick_hub()
	_check(int(gs.consumables.get("food_shaurma", 0)) > consumables_before, "job completes into consumables")
	gs.grant_passive_points("newcomer", 0)
	_check(gs.claim_boss_points("newcomer", "boss_alpha"), "first boss point claimed")
	_check(not gs.claim_boss_points("newcomer", "boss_alpha"), "boss point cannot be claimed twice")
	gs.hub_state["expedition_day"] = 6
	_check(not gs.is_vanjilov_available(), "Vanjilov absent before day 7")
	gs.hub_state["expedition_day"] = 7
	_check(gs.is_vanjilov_available(), "Vanjilov available every 7 days")
	gs.hub_state["wanted_runs_left"] = 3
	_check(int(gs.hub_state["wanted_runs_left"]) == gs.config.hub_wanted_runs, "wanted starts at 3")

func _test_expedition_buffer() -> void:
	gs.start_expedition()
	_check(bool(gs.expedition_buffer["active"]), "expedition starts active")
	gs.set_ult_charge("newcomer", 64.0)
	gs.begin_encounter({
		"id": "clients", "xp": 45, "tugriki": 35,
		"materials": {"wood": 2, "building_materials": 1, "stone": 0},
	})
	gs.resolve_battle(true)
	_check((gs.expedition_buffer["defeated_groups"] as Array).has("clients"), "victory records group")
	_check(int(gs.expedition_buffer["xp_earned"]) == 45, "victory adds XP to buffer")
	_check(int(gs.expedition_buffer["loot"]["tugriki"]) == 35, "victory adds loot to buffer")
	_check(gs.get_ult_charge("newcomer") == 64.0, "victory preserves Ultimate charge")
	var wanted_before: int = int(gs.hub_state["wanted_runs_left"])
	var day_before: int = int(gs.hub_state["expedition_day"])
	var summary: Dictionary = gs.complete_expedition(true)
	_check(int(summary["tugriki"]) == 35, "success pays out Tugriki")
	_check(int(summary["xp"]) == 45, "success summary includes XP")
	_check(int(gs.hub_state["wanted_runs_left"]) == wanted_before - 1, "success consumes wanted run")
	_check(int(gs.hub_state["expedition_day"]) == day_before + 1, "success advances day")
	_check(gs.get_ult_charge("newcomer") == 0.0, "success resets Ultimate charge for expedition")
	_check(not bool(gs.expedition_buffer["active"]), "complete clears active buffer")

	gs.start_expedition()
	gs.begin_encounter({"id": "first", "xp": 100, "tugriki": 10, "materials": {}})
	gs.resolve_battle(true)
	gs.begin_encounter({"id": "second", "xp": 999, "tugriki": 999, "materials": {}})
	gs.set_ult_charge("newcomer", 80.0)
	gs.resolve_battle(false)
	_check(gs.get_ult_charge("newcomer") == 0.0, "battle defeat resets Ultimate charge")
	var fail: Dictionary = gs.complete_expedition(false)
	_check(int(fail["xp"]) == 30, "failure keeps 30% accumulated XP")
	_check(int(fail["tugriki"]) == 0, "failure pays no loot")
	_check((gs.expedition_buffer["loot"] as Dictionary)["tugriki"] == 0, "failure clears buffer")

func _test_persistence() -> void:
	gs.new_game("unarmed")
	gs.wallet.add("zhizha", 9)
	gs.materials["stone"] = 17
	gs.set_active_party(["newcomer", "zhenya", "artem", "ruslan"])
	gs.set_ult_charge("zhenya", 42.0)
	gs.hub_state["expedition_day"] = 5
	_check(gs.save_game(), "game save writes")
	gs.new_game("blunt")
	gs.wallet.zhizha = 0
	gs.materials["stone"] = 0
	gs.set_ult_charge("zhenya", 0.0)
	_check(gs.load_game(), "game save reads")
	_check(gs.wallet.zhizha == 9, "wallet restored")
	_check(int(gs.materials["stone"]) == 17, "materials restored")
	_check(gs.active_party_ids == ["newcomer", "zhenya", "artem", "ruslan"], "party restored")
	_check(gs.get_ult_charge("zhenya") == 42.0, "Ultimate charge restored")
	_check(int(gs.hub_state["expedition_day"]) == 5, "hub day restored")
	_check(gs.to_dict().has("character_states"), "save dictionary has roster states")

func _test_battle_transfer() -> void:
	gs.new_game("blunt")
	gs.start_expedition()
	gs.set_ult_charge("newcomer", 64.0)
	gs.begin_encounter({
		"id": "transfer", "xp": 10, "tugriki": 1, "materials": {},
		"enemies": [
			{"id": "t1", "name": "Тест 1", "cell": Vector2i(7, 2)},
			{"id": "t2", "name": "Тест 2", "cell": Vector2i(8, 3)},
		],
	})
	var sm: Node = root.get_node_or_null("SceneManager")
	_check(sm != null, "SceneManager autoload present")
	if sm == null:
		return
	var old_mode := String(sm.battle_mode)
	sm.battle_mode = "EXPEDITION"
	var sandbox = load("res://src/combat/grid/TacticalSandbox.gd").new()
	root.add_child(sandbox)
	await process_frame
	_check(sandbox.battle_mode == "EXPEDITION", "battle enters expedition mode")
	var economy: TurnEconomy = sandbox.economies.get("newcomer")
	_check(economy != null, "expedition battle creates newcomer economy")
	if economy != null:
		_check(economy.ultimate.charge == 64.0, "battle loads Ultimate charge from GameState")
		economy.ultimate.from_dict({"charge": 77.0})
		sandbox._persist_expedition_ults()
		_check(gs.get_ult_charge("newcomer") == 77.0, "battle persists Ultimate charge back to GameState")
	var enemy_ids: Array = []
	for unit in sandbox.units:
		if not unit.is_ally:
			enemy_ids.append(unit.unit_id)
	_check(enemy_ids.has("t1") and enemy_ids.has("t2"), "encounter enemies replace demo foes")
	sandbox.queue_free()
	await process_frame
	sm.battle_mode = old_mode
