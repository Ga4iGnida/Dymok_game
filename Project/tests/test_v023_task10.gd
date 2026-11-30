extends SceneTree

## Task 10 regressions: canonical lounge mapping, high-resolution expedition
## walkability/foreground, and separated battle visual/target contracts.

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
	_test_canonical_assets()
	await _test_lounge()
	await _test_expedition()
	await _test_battle()
	_finish()

func _finish() -> void:
	print("---")
	print("v0.23 checks: %d / Failures: %d" % [checks, failures])
	if failures == 0:
		print("ALL V023 TESTS PASSED")
		quit(0)
	else:
		printerr("V023 TESTS FAILED")
		quit(1)

func _test_canonical_assets() -> void:
	var raw := Image.load_from_file(ProjectSettings.globalize_path(
		"res://assets/generated/lounge_clean_wide_raw.png"
	))
	var runtime := Image.load_from_file(ProjectSettings.globalize_path(
		"res://assets/generated/lounge_clean.png"
	))
	_check(raw.get_width() == 1365 and raw.get_height() == 768, "canonical lounge source size")
	_check(runtime.get_width() == raw.get_width() and runtime.get_height() == raw.get_height(),
		"runtime lounge is the source derivative")
	var file := FileAccess.get_file_as_string("res://assets/generated/lounge_clean.png.import")
	_check(file.contains("mipmaps/generate=false"), "lounge has no mipmaps")
	_check(file.contains("compress/mode=0"), "lounge is lossless")
	for id in ["crate_stack", "barrels", "phone_booth", "kiosk", "car"]:
		var path := "res://assets/generated/foreground/%s.png" % id
		_check(ResourceLoader.exists(path), "foreground cutout exists: " + id)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(image.detect_alpha() != Image.ALPHA_NONE, "foreground cutout has alpha: " + id)

func _test_lounge() -> void:
	var packed := load("res://src/world/LoungeHub.tscn") as PackedScene
	_check(packed != null, "lounge scene loads")
	if packed == null:
		return
	var hub := packed.instantiate()
	root.add_child(hub)
	await process_frame
	await process_frame
	_check(hub.zones.size() == 8, "eight room-sized zones")
	_check(hub._zone_panels.size() == 8, "eight room labels")
	_check(hub._zone_labels.size() == 8, "eight readable labels")
	_check(hub._zone_portraits.size() == 8, "eight zone portrait sources")
	_check(hub.find_children("*", "PortraitView", true, false).size() >= 9,
		"lounge still provides portraits through labels and inspector")
	for zone in hub.zones:
		var id := String(zone["id"])
		var rect: Rect2 = zone["rect"]
		_check(rect.size.x > 200.0 and rect.size.y > 80.0, "zone has room-sized bounds: " + id)
		_check(hub._zone_at(rect.get_center()).get("id", "") == id, "room click resolves: " + id)
		var areas: Array = zone.get("areas", [])
		_check(areas.size() >= 1, "zone has composite areas: " + id)
		_check(zone.has("label"), "zone has label anchor: " + id)
	_check(hub._info_card != null and hub._info_portrait != null, "compact inspector exists")
	hub._selected_zone_id = "shop"
	hub._refresh_info()
	_check(hub._info_card.visible, "inspector opens for a selected room")
	_check(hub._info_name.text == "МАГАЗИН", "inspector names the room")
	for zone in hub.zones:
		var id := String(zone["id"])
		var portrait: PortraitView = hub._zone_portraits[id]
		_check(not portrait.visible, "room portrait does not cover furniture: " + id)
	_check(hub.find_children("*", "CharacterBody2D", true, false).is_empty(),
		"lounge has no free-walking body")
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
	_check(map.WORLD_SIZE == Vector2(1800, 900), "expedition world size")
	_check(map._blocked.size() == 450, "coarse compatibility grid")
	_check(map._walk_blocked.size() == 4050, "90x45 walkability mask")
	_check(map._walk_blocked.count(true) > 0, "walkability has visible obstacles")
	_check(map._walk_point_free(map.DEFAULT_START), "default start is on walkable floor")
	_check(map._fine_free(map._fine_of(map.DEFAULT_START)), "fine start cell is free")
	_check(map.player != null and map.player.keyboard_enabled == false,
		"expedition remains tap/grid driven")
	_check(map.player.actor.height == map.PLAYER_HEIGHT, "readable player height")
	_check(map.player.camera.zoom.x >= 0.95, "expedition camera is not zoomed out")
	_check(map._foreground_nodes.size() == 5, "five foreground cutout props")
	_check(map._obstacle_defs().size() == 10, "ten visible-geometry obstacle definitions")
	for def in map._obstacle_defs():
		_check((def["points"] as PackedVector2Array).size() >= 4, "obstacle is a polygon")
		_check(bool(def["blocks_movement"]), "obstacle blocks movement")
	var used: Dictionary = {}
	for crate in map.crates:
		var rect: Rect2 = crate["rect"]
		var cell: Vector2i = map._cell_of(rect.get_center())
		_check(map._cell_free(cell), "loot crate outside props: " + String(crate["id"]))
		_check(map._footprint_free(rect.get_center(), 20.0), "crate footprint clear: " + String(crate["id"]))
		used[cell] = String(crate["id"])
	for group in map.groups:
		var cell: Vector2i = group["cell"]
		_check(map._cell_free(cell), "group outside props: " + String(group["id"]))
		_check(map._footprint_free(map._cell_center(cell), 30.0), "group footprint clear: " + String(group["id"]))
		_check(not used.has(cell), "group spawn distinct: " + String(group["id"]))
		used[cell] = String(group["id"])
		for enemy_cell in group["enemy_cells"]:
			_check(map._cell_free(enemy_cell), "enemy outside props: " + String(group["id"]))
			_check(map._footprint_free(map._cell_center(enemy_cell), 20.0),
				"enemy footprint clear: " + String(group["id"]))
	var gs := root.get_node_or_null("GameState")
	var event: Dictionary = gs.get_expedition_event() if gs != null else {}
	var event_position: Dictionary = event.get("position", {})
	_check(not event_position.is_empty(), "event has a position")
	if not event_position.is_empty():
		var event_point := Vector2(float(event_position["x"]), float(event_position["y"]))
		_check(map._fine_free(map._fine_of(event_point)), "event is on walkable floor")
		_check(event_point.distance_to(map.EVENT_SPAWN) < 260.0, "event stays in the visible yard")
	var start_cell: Vector2i = map._cell_of(map.DEFAULT_START)
	var exit_cell: Vector2i = map._cell_of(map._exit_rect.get_center())
	_check(not map._find_path(start_cell, exit_cell).is_empty(), "start-to-exit coarse path")
	_check(not map._find_walk_path(map.DEFAULT_START, map._exit_rect.get_center()).is_empty(),
		"start-to-exit fine path")
	_check(map.find_children("*", "StaticBody2D", true, false).is_empty(),
		"legacy broad rectangles are gone")
	map.queue_free()
	await process_frame
	await process_frame

func _test_battle() -> void:
	var sandbox_script := load("res://src/combat/grid/TacticalSandbox.gd")
	var sandbox = sandbox_script.new()
	root.add_child(sandbox)
	await process_frame
	await process_frame
	await process_frame
	_check(sandbox.grid.width == 10 and sandbox.grid.height == 10, "battle grid remains 10x10")
	var foreground := Vector2i(8, 6)
	_check(sandbox.grid.is_foreground_occluder(foreground), "foreground prop is marked")
	_check(sandbox.grid.blocks_movement(foreground), "foreground prop blocks movement")
	_check(sandbox.grid.blocks_los(foreground), "foreground prop blocks LOS")
	sandbox.grid.set_obstacle_flags(Vector2i(1, 1), false, false, true)
	_check(sandbox.grid.is_foreground_occluder(Vector2i(1, 1)), "visual-only occluder flag")
	_check(not sandbox.grid.blocks_movement(Vector2i(1, 1)), "visual-only occluder does not block movement")
	_check(not sandbox.grid.blocks_shot(Vector2i(1, 1)), "visual-only occluder does not block LOS")
	_check(sandbox.grid.blocks_shot(Vector2i(8, 6)), "LOS blocker independent from foreground")
	for unit in sandbox.units:
		_check(sandbox.grid.has_unit(unit.cell), "unit spawned on a real cell: " + unit.unit_id)
		_check(not sandbox.grid.blocks_movement(unit.cell) or sandbox.grid.has_unit(unit.cell),
			"unit does not spawn inside a prop: " + unit.unit_id)
	var foe: GridUnit = sandbox._unit_by_id.get("foe_1")
	var current: GridUnit = sandbox.current_unit
	if foe != null and current != null:
		sandbox._select_enemy(foe)
		_check(sandbox.selected_enemy == foe, "enemy can be selected")
		_check(foe._selected, "selected enemy receives a visible ring")
		sandbox._clear_target_selection()
		_check(not foe._selected, "enemy ring clears with target selection")
	_check(GridUnit.SPRITE_SCALE >= 0.70, "battle sprites are readable")
	_check(sandbox.hud._info_label.visible == false, "description is hidden by default")
	_check(sandbox.hud._info_extra == 0.0, "no permanent empty description height")
	sandbox.hud.show_info("Отчёт за чистоту\nУрон 10 · дальность 2")
	_check(sandbox.hud._info_label.visible, "description appears on demand")
	_check(sandbox.hud._info_extra > 0.0, "description grows the compact card")
	sandbox.hud.hide_info()
	_check(not sandbox.hud._info_label.visible, "description closes")
	_check(sandbox.hud._info_extra == 0.0, "description releases its height")
	sandbox.queue_free()
	await process_frame
	await process_frame
