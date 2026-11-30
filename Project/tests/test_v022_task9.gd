extends SceneTree

## Task 9: gritty pixels, click-only lounge, expedition grid and battle UX gates.

var checks: int = 0
var failures: int = 0

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_assets()
	_test_action_gate()
	await _test_lounge()
	await _test_expedition()
	await _test_battle()
	_finish()

func _finish() -> void:
	print("---")
	print("v0.22 checks: %d / Failures: %d" % [checks, failures])
	if failures == 0:
		print("ALL V022 TESTS PASSED")
		quit(0)
	else:
		printerr("V022 TESTS FAILED")
		quit(1)

func _test_assets() -> void:
	var portraits := [
		"newcomer", "tanya", "liza", "rita", "zhenya", "artem",
		"ruslan", "vanjilov", "ilya", "vlad", "furniture", "kirill",
	]
	for id in portraits:
		var path := "res://assets/generated/portraits/%s.png" % id
		_check(ResourceLoader.exists(path), "portrait exists: " + id)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(image.get_width() == 512 and image.get_height() == 512, "portrait 512: " + id)
	var import_path := "res://assets/generated/portraits/newcomer.png.import"
	var import_text := FileAccess.get_file_as_string(import_path)
	_check(import_text.contains("mipmaps/generate=false"), "portraits have no mipmaps")
	_check(import_text.contains("compress/mode=0"), "portraits imported lossless")

	var icons := [
		"skill_melee", "skill_ranged", "skill_support", "skill_control",
		"skill_ultimate", "item_food", "item_drink", "item_medkit",
		"item_backpack", "passive", "status_buff", "status_dot",
	]
	for id in icons:
		var path := "res://assets/generated/icons/%s.png" % id
		_check(ResourceLoader.exists(path), "icon exists: " + id)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(image.get_width() == 96 and image.get_height() == 96, "icon 96: " + id)
		_check(image.detect_alpha() != Image.ALPHA_NONE, "icon has alpha: " + id)
		_check(image.get_pixel(0, 0).a < 0.02, "icon transparent edges: " + id)

	for path in [
		"res://assets/generated/lounge_clean.png",
		"res://assets/generated/expedition_bg.png",
		"res://assets/generated/battle_bg.png",
	]:
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(image.get_width() >= 1280 and image.get_height() >= 720, "background scale: " + path)

func _test_action_gate() -> void:
	var economy := TurnEconomy.new()
	economy.start_turn()
	_check(economy.try_basic_attack(), "basic attack starts a turn action")
	_check(not economy.commit_ability(0), "ability blocked after basic attack")
	_check(not economy.can_rest(), "rest blocked after a basic attack")
	economy.start_turn()
	_check(economy.commit_ability(0), "ability starts a turn action")
	_check(not economy.try_basic_attack(), "basic attack blocked after ability")
	economy.start_turn()
	_check(economy.can_rest(), "rest available before first action")
	_check(economy.spend_move(), "move is allowed")
	_check(not economy.can_rest(), "rest blocked after movement")
	economy.start_turn()
	economy.ultimate.gain(UltimateSystem.ACTION_ATTACK, 100.0)
	_check(economy.commit_ultimate(), "ultimate can be committed at full charge")
	_check(not economy.turn_active, "ultimate ends the turn")
	_check(economy.ultimate.get_percent() == 0, "ultimate resets to zero")
	economy.start_turn()
	economy.rest()
	_check(not economy.turn_active, "rest ends the turn")

func _test_lounge() -> void:
	var packed := load("res://src/world/LoungeHub.tscn") as PackedScene
	_check(packed != null, "lounge scene loads")
	if packed == null:
		return
	var hub := packed.instantiate()
	root.add_child(hub)
	await process_frame
	await process_frame
	_check(hub.zones.size() == 8, "eight clickable lounge zones")
	_check(hub._zone_panels.size() == 8, "eight zone portrait panels")
	for zone in hub.zones:
		var id := String(zone["id"])
		_check(String(hub._zone_at((zone["rect"] as Rect2).get_center()).get("id", "")) == id,
			"zone click resolves: " + id)
	_check(hub.find_children("*", "CharacterBody2D", true, false).is_empty(),
		"lounge has no free-walking body")
	_check(hub.find_children("*", "PortraitView", true, false).size() >= 9,
		"lounge uses portraits")
	hub.queue_free()
	await process_frame
	await process_frame

func _test_expedition() -> void:
	var packed := load("res://src/world/ExpeditionMap.tscn") as PackedScene
	_check(packed != null, "expedition scene loads")
	if packed == null:
		return
	var map := packed.instantiate()
	root.add_child(map)
	await process_frame
	await process_frame
	await process_frame
	_check(map.GRID_SIZE == Vector2i(30, 15), "expedition grid is 30x15")
	_check(map.CELL == 60.0, "expedition cell is 60")
	_check(map._blocked.size() == 450, "grid has one state per cell")
	_check(map._blocked.has(true), "grid has high-object blockers")
	_check(map.player != null and map.player.keyboard_enabled == false,
		"expedition uses grid taps, not keyboard walk")
	var backdrop: TextureRect = null
	for child in map.get_children():
		if child is TextureRect and child.z_index == -100:
			backdrop = child
			break
	_check(backdrop != null, "expedition backdrop is a world sprite")
	if backdrop != null:
		_check(backdrop.size == map.WORLD_SIZE, "expedition backdrop fills the grid")

	var used: Dictionary = {}
	for crate in map.crates:
		var rect: Rect2 = crate["rect"]
		_check(rect.position.x >= 0 and rect.end.x <= map.WORLD_SIZE.x
			and rect.position.y >= 0 and rect.end.y <= map.WORLD_SIZE.y,
			"crate inside bounds: " + String(crate["id"]))
		var cell: Vector2i = map._cell_of(rect.get_center())
		_check(map._cell_free(cell), "crate on free cell: " + String(crate["id"]))
		used[map._cell_key(cell)] = String(crate["id"])
	for group in map.groups:
		var cell: Vector2i = group["cell"]
		_check(map._cell_free(cell), "group on free cell: " + String(group["id"]))
		_check(not used.has(map._cell_key(cell)), "group spawn distinct: " + String(group["id"]))
		used[map._cell_key(cell)] = String(group["id"])
		for enemy_cell in group["enemy_cells"]:
			_check(map._cell_free(enemy_cell), "enemy on free cell: " + String(group["id"]))
			if enemy_cell == cell:
				continue
			_check(not used.has(map._cell_key(enemy_cell)), "enemy spawn distinct: " + String(group["id"]))
			used[map._cell_key(enemy_cell)] = String(group["id"])
	var gs: Node = root.get_node_or_null("GameState")
	var event: Dictionary = gs.get_expedition_event() if gs != null else {}
	var event_pos: Dictionary = event.get("position", {})
	_check(not event_pos.is_empty(), "expedition event has a spawn")
	if not event_pos.is_empty():
		var event_cell: Vector2i = map._cell_of(Vector2(float(event_pos["x"]), float(event_pos["y"])))
		_check(map._cell_free(event_cell), "event on free cell")
		_check(not used.has(map._cell_key(event_cell)), "event spawn distinct")
	var start_cell: Vector2i = map._cell_of(map.DEFAULT_START)
	var exit_cell: Vector2i = map._cell_of(map._exit_rect.get_center())
	_check(map._cell_free(start_cell), "player start is free")
	_check(not map._find_path(start_cell, exit_cell).is_empty(), "path from start to exit exists")
	map.queue_free()
	await process_frame
	await process_frame

func _test_battle() -> void:
	var packed := load("res://src/main.tscn") as PackedScene
	_check(packed != null, "battle scene loads")
	if packed == null:
		return
	var battle := packed.instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame
	await process_frame
	_check(battle.camera != null, "battle camera exists")
	if battle.camera != null:
		_check(battle.camera.zoom.x >= 0.74 and battle.camera.zoom.x <= 2.21,
			"battle camera starts in zoom bounds")
		var before: float = battle.camera.zoom.x
		battle._apply_zoom(1)
		_check(battle.camera.zoom.x > before, "battle zoom-in changes scale")
		battle._reset_zoom()
		_check(is_equal_approx(battle.camera.zoom.x, 1.0), "battle zoom resets")
	_check(battle.hud != null, "battle HUD exists")
	if battle.hud != null:
		_check(battle.hud.has_method("open_backpack"), "backpack API exists")
		_check(battle.hud.has_method("close_backpack"), "backpack close API exists")
		battle.hud.open_backpack()
		_check(battle.hud._backpack_open, "backpack opens")
		battle.hud.close_backpack()
		_check(not battle.hud._backpack_open, "backpack closes")
		_check(battle.hud.has_signal("zoom_delta_requested"), "zoom buttons are wired")
	_check(battle.skills_by_unit.size() > 0, "battle skills are loaded")
	if battle.current_unit != null and not battle.skills_by_unit.is_empty():
		var skills: Array = battle.skills_by_unit.get(battle.current_unit.unit_id, [])
		if not skills.is_empty():
			var description: String = battle._describe_skill(skills[0])
			_check(description.contains("дальность"), "skill description has range")
			_check(description.contains("Энергия"), "skill description has energy")
			var icon_id: String = battle._skill_icon_id(skills[0])
			_check(ResourceLoader.exists("res://assets/generated/icons/%s.png" % icon_id),
				"skill icon file resolves: " + icon_id)
			_check(ResourceLoader.exists(
				"res://assets/generated/icons/%s.png" % battle._item_icon_id("food_shaurma")),
				"item icon file resolves")
	battle.queue_free()
	await process_frame
	await process_frame
