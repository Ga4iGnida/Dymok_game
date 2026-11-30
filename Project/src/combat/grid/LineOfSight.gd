class_name LineOfSight
extends RefCounted

## Брезенхэм по клеткам: концы линии не считаются блокирующими.
static func line_cells(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [from]
	var x: int = from.x
	var y: int = from.y
	var dx: int = absi(to.x - x)
	var dy: int = absi(to.y - y)
	var sx: int = 1 if to.x > x else -1
	var sy: int = 1 if to.y > y else -1
	var err: int = dx - dy
	while x != to.x or y != to.y:
		var e2: int = 2 * err
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
		cells.append(Vector2i(x, y))
	return cells

static func get_blocking_cell(grid: GridModel, from: Vector2i, to: Vector2i) -> Vector2i:
	var cells := line_cells(from, to)
	for i in range(1, cells.size() - 1):
		var cell: Vector2i = cells[i]
		if grid.blocks_shot(cell):
			return cell
	return GridModel.NO_CELL

static func has_line_of_sight(grid: GridModel, from: Vector2i, to: Vector2i) -> bool:
	return get_blocking_cell(grid, from, to) == GridModel.NO_CELL

## Положение атакующего относительно цели: спереди / сбоку / сзади (GDD 6.2).
static func get_attack_direction(
	attacker: Vector2i,
	target: Vector2i,
	target_facing: GridModel.Facing
) -> GridModel.AttackDirection:
	var rel := attacker - target
	var facing_vec := GridModel.facing_vector(target_facing)
	var primary := Vector2i.ZERO
	if absi(rel.x) >= absi(rel.y):
		primary = Vector2i(signi(rel.x), 0)
	else:
		primary = Vector2i(0, signi(rel.y))
	if primary == facing_vec:
		return GridModel.AttackDirection.FRONT
	if primary == -facing_vec:
		return GridModel.AttackDirection.BACK
	return GridModel.AttackDirection.SIDE
