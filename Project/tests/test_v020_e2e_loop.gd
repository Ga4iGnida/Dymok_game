extends SceneTree

## GDD v0.19 Task 7: reference portraits, prison/wanted consequences,
## expedition event and the complete victory/defeat economy.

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
	_test_reference_assets()
	_test_prison()
	_test_wanted()
	_test_expedition_event()
	_test_battle_outcomes()
	gs.delete_save()
	_finish()

func _finish() -> void:
	print("---")
	print("v0.20 checks: %d / Failures: %d" % [checks, failures])
	if failures == 0:
		print("ALL V020 TESTS PASSED")
		quit(0)
	else:
		printerr("V020 TESTS FAILED")
		quit(1)

func _test_reference_assets() -> void:
	var assets := [
		"res://assets/refs/Lounge.jpg",
		"res://assets/refs/Characters.jpg",
		"res://assets/generated/portraits/newcomer.png",
		"res://assets/generated/portraits/tanya.png",
		"res://assets/generated/portraits/liza.png",
		"res://assets/generated/portraits/rita.png",
		"res://assets/generated/portraits/zhenya.png",
		"res://assets/generated/portraits/artem.png",
		"res://assets/generated/portraits/ruslan.png",
		"res://assets/generated/portraits/ilya.png",
	]
	for path in assets:
		_check(ResourceLoader.exists(path), "asset exists: " + path)
	var import_file := FileAccess.open("res://assets/generated/portraits/newcomer.png.import", FileAccess.READ)
	if import_file != null:
		var import_text := import_file.get_as_text()
		import_file.close()
		_check(import_text.contains("mipmaps/generate=false"), "portrait mipmaps disabled")
		_check(import_text.contains("compress/mode=0"), "portrait imported lossless")

func _test_prison() -> void:
	gs.new_game("blunt")
	gs.wallet.add("tugriki", 1000)
	var before: int = gs.wallet.tugriki
	var job: Dictionary = gs.start_building_job("kitchen")
	_check(not job.is_empty(), "building job queued before prison")
	gs.apply_prison(2, 300, 2)
	_check(int(gs.hub_state["prison_cycles_skipped"]) == 2, "prison stores skipped cycles")
	_check(int(gs.hub_state["prison_fine"]) == 300, "prison stores fine")
	_check(int(gs.hub_state["prison_debuff"]) == 2, "prison applies Suдимost")
	_check(gs.wallet.tugriki == before - 300, "prison fine is charged")
	var queue_before: int = int((gs.hub_state["queues"]["kitchen"] as Array)[0]["remaining"])
	var frozen: Dictionary = gs.tick_hub()
	_check(bool(frozen["prison_skipped"]), "prison freezes the hub tick")
	_check(int(gs.hub_state["prison_cycles_skipped"]) == 1, "one prison cycle consumed")
	_check(int((gs.hub_state["queues"]["kitchen"] as Array)[0]["remaining"]) == queue_before, "queue does not progress in prison")
	gs.tick_hub()
	_check(int(gs.hub_state["prison_cycles_skipped"]) == 0, "all prison cycles consumed")
	gs.tick_hub()
	_check(int((gs.hub_state["queues"]["kitchen"] as Array)[0]["remaining"]) < queue_before, "queue resumes after prison")
	gs.wallet.add("tugriki", 1000)
	_check(gs.pay_prison_bail(), "prison bail succeeds")
	_check(int(gs.hub_state["prison_debuff"]) == 0 and int(gs.hub_state["prison_cycles_skipped"]) == 0, "bail clears prison")
	var service: Dictionary = gs.get_prison_status()
	_check(not bool(service["active"]), "prison status is inactive after bail")

func _test_wanted() -> void:
	gs.new_game("unarmed")
	gs.wallet.add("tugriki", 2000)
	gs.start_wanted(3, "Полицейский супербосс")
	_check(int(gs.hub_state["wanted_runs_left"]) == 3, "wanted starts at 3")
	_check(bool(gs.get_wanted_status()["active"]), "wanted status active")
	gs.start_expedition(10)
	gs.begin_encounter({"id": "won", "xp": 10, "tugriki": 1, "materials": {}})
	gs.resolve_battle(true)
	gs.complete_expedition(true)
	_check(int(gs.hub_state["wanted_runs_left"]) == 2, "successful run reduces wanted")
	gs.start_expedition(11)
	gs.begin_encounter({"id": "lost", "xp": 10, "tugriki": 1, "materials": {}})
	gs.resolve_battle(false)
	gs.complete_expedition(false)
	_check(int(gs.hub_state["wanted_runs_left"]) == 2, "failed run does not reduce wanted")
	_check(gs.pay_wanted_bribe(), "wanted bribe succeeds")
	_check(int(gs.hub_state["wanted_runs_left"]) == 0, "bribe clears wanted")

func _test_expedition_event() -> void:
	gs.new_game("thrown")
	gs.start_expedition(0)
	var event: Dictionary = gs.get_expedition_event()
	_check(not event.is_empty(), "expedition rolls an event")
	_check(not bool(event.get("resolved", true)), "event starts unresolved")
	var choices: Array = event.get("choices", [])
	_check(choices.size() == 2, "event has two choices")
	var first_choice := String(choices[0].get("id", ""))
	var reward: Dictionary = gs.resolve_expedition_event(first_choice)
	_check(not reward.is_empty(), "event choice resolves")
	_check(bool(gs.get_expedition_event().get("resolved", false)), "event state persists in buffer")
	_check((gs.expedition_buffer["temp_buffs"] as Array).size() == 1, "event grants a temporary buff")
	_check(
		int(gs.expedition_buffer["loot"]["tugriki"]) > 0
		or int(gs.expedition_buffer["loot"]["zhizha"]) > 0
		or int(gs.expedition_buffer["materials"]["wood"]) > 0
		or int(gs.expedition_buffer["materials"]["stone"]) > 0,
		"event changes loot or materials"
	)
	_check(gs.resolve_expedition_event(first_choice).is_empty(), "event cannot be resolved twice")
	gs.complete_expedition(false)
	_check(gs.get_expedition_event().is_empty(), "event is cleared with the failed run")

func _test_battle_outcomes() -> void:
	gs.new_game("ranged")
	var start_xp := int(gs.get_state("newcomer").get("xp", 0))
	gs.start_expedition(20)
	gs.set_ult_charge("newcomer", 55.0)
	gs.begin_encounter({
		"id": "victory", "xp": 100, "tugriki": 50,
		"materials": {"wood": 2, "building_materials": 1, "stone": 0},
	})
	gs.resolve_battle(true)
	_check((gs.expedition_buffer["defeated_groups"] as Array).has("victory"), "victory records defeated group")
	_check(int(gs.expedition_buffer["xp_earned"]) == 100, "victory accumulates XP")
	_check(int(gs.expedition_buffer["loot"]["tugriki"]) == 50, "victory accumulates loot")
	_check(gs.get_ult_charge("newcomer") == 55.0, "victory keeps ultimate charge")
	var success: Dictionary = gs.complete_expedition(true)
	_check(int(success["xp"]) == 100, "success grants full XP")
	_check(int(success["tugriki"]) == 50, "success pays full loot")
	_check(gs.wallet.tugriki > 0, "success credits wallet")

	gs.start_expedition(21)
	gs.begin_encounter({"id": "first", "xp": 100, "tugriki": 10, "materials": {}})
	gs.resolve_battle(true)
	gs.begin_encounter({"id": "defeat", "xp": 999, "tugriki": 999, "materials": {}})
	gs.set_ult_charge("newcomer", 80.0)
	gs.resolve_battle(false)
	_check(gs.get_ult_charge("newcomer") == 0.0, "defeat resets ultimate charge")
	var fail: Dictionary = gs.complete_expedition(false)
	_check(int(fail["xp"]) == 30, "defeat keeps only 30% accumulated XP")
	_check(int(fail["tugriki"]) == 0, "defeat pays no loot")
	_check(not bool(gs.expedition_buffer["active"]), "defeat clears the expedition")
	_check(int(gs.get_state("newcomer").get("xp", 0)) >= start_xp, "XP never goes negative")
