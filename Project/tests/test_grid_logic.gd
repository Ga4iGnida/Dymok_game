extends SceneTree

var _checks: int = 0
var _failures: int = 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	_test_special_stats()
	_test_cell_passability()
	_test_line_of_sight()
	_test_attack_direction()
	_test_save_manager()
	print("---")
	print("Checks: ", _checks, " / Failures: ", _failures)
	if _failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		printerr("TESTS FAILED")
		quit(1)

func _test_special_stats() -> void:
	var stats := SpecialStats.new()
	stats.strength = 200
	_check(stats.strength == 100, "SPECIAL base clamp upper (100)")
	stats.strength = -10
	_check(stats.strength == 1, "SPECIAL base clamp lower (1)")

	stats.strength = 60
	stats.set_modifier(&"strength", 50)
	_check(stats.get_value(&"strength") == 110, "SPECIAL buff may exceed 100")

	stats.set_modifier(&"strength", -500)
	_check(stats.get_value(&"strength") == 1, "SPECIAL debuff never drops below 1")

	var values := stats.get_all_values()
	_check(values.size() == 7, "SPECIAL has 7 parameters")

func _test_cell_passability() -> void:
	var grid := GridModel.new(5, 5)
	var cell := Vector2i(2, 2)
	var cases: Array = [
		[GridModel.CellType.EMPTY, true, false],
		[GridModel.CellType.WALL, false, true],
		[GridModel.CellType.LOW_OBSTACLE, false, false],
		[GridModel.CellType.HIGH_OBSTACLE, false, true],
		[GridModel.CellType.PIT, false, false],
		[GridModel.CellType.UNIT, false, true],
	]
	for case in cases:
		grid.set_cell(cell, case[0])
		_check(grid.is_walkable(cell) == case[1], "walkability of cell type %d" % int(case[0]))
		_check(grid.blocks_shot(cell) == case[2], "shot blocking of cell type %d" % int(case[0]))

func _test_line_of_sight() -> void:
	var grid := GridModel.new(9, 1)
	var from := Vector2i(0, 0)
	var to := Vector2i(8, 0)
	var middle := Vector2i(4, 0)
	for cell_type in [GridModel.CellType.LOW_OBSTACLE, GridModel.CellType.PIT]:
		grid.set_cell(middle, cell_type)
		_check(LineOfSight.has_line_of_sight(grid, from, to), "LOS through type %d" % int(cell_type))
		_check(
			LineOfSight.get_blocking_cell(grid, from, to) == GridModel.NO_CELL,
			"no blocker through type %d" % int(cell_type)
		)
	for cell_type in [GridModel.CellType.WALL, GridModel.CellType.HIGH_OBSTACLE, GridModel.CellType.UNIT]:
		grid.set_cell(middle, cell_type)
		_check(not LineOfSight.has_line_of_sight(grid, from, to), "LOS blocked by type %d" % int(cell_type))
		_check(
			LineOfSight.get_blocking_cell(grid, from, to) == middle,
			"blocker reported for type %d" % int(cell_type)
		)

func _test_attack_direction() -> void:
	var target := Vector2i(4, 4)
	for facing in [GridModel.Facing.NE, GridModel.Facing.SE, GridModel.Facing.SW, GridModel.Facing.NW]:
		var direction := GridModel.facing_vector(facing)
		var front := target + direction
		var back := target - direction
		var side_a := target + Vector2i(-direction.y, direction.x)
		var side_b := target + Vector2i(direction.y, -direction.x)
		_check(
			LineOfSight.get_attack_direction(front, target, facing) == GridModel.AttackDirection.FRONT,
			"FRONT for facing %d" % int(facing)
		)
		_check(
			LineOfSight.get_attack_direction(back, target, facing) == GridModel.AttackDirection.BACK,
			"BACK for facing %d" % int(facing)
		)
		_check(
			LineOfSight.get_attack_direction(side_a, target, facing) == GridModel.AttackDirection.SIDE,
			"SIDE A for facing %d" % int(facing)
		)
		_check(
			LineOfSight.get_attack_direction(side_b, target, facing) == GridModel.AttackDirection.SIDE,
			"SIDE B for facing %d" % int(facing)
		)

func _test_save_manager() -> void:
	var manager: Node = load("res://src/core/SaveManager.gd").new()
	manager.delete_save()
	_check((manager.call("load_data") as Dictionary).is_empty(), "missing save returns empty dictionary")

	var payload := {"foo": "bar", "n": 7}
	_check(bool(manager.call("save_data", payload)), "save writes slot 1")
	_check(bool(manager.call("has_save")), "save slot exists")
	var loaded: Dictionary = manager.call("load_data")
	_check(String(loaded.get("foo", "")) == "bar", "load string value")
	_check(int(loaded.get("n", -1)) == 7, "load int value")

	var broken := FileAccess.open("user://save_slot_1.json", FileAccess.WRITE)
	if broken != null:
		broken.store_string("{ this is not json")
		broken.close()
	_check((manager.call("load_data") as Dictionary).is_empty(), "broken save returns empty dictionary")

	manager.delete_save()
	manager.free()
