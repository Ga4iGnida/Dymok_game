class_name GridModel
extends RefCounted

## GDD v0.14, разд. 6.2: ромбическая изометрия, один уровень высоты, без укрытий.
enum CellType { EMPTY, WALL, LOW_OBSTACLE, HIGH_OBSTACLE, PIT, UNIT }
enum Facing { NE, SE, SW, NW }
enum AttackDirection { FRONT, SIDE, BACK }

const TILE_WIDTH: float = 72.0
const TILE_HEIGHT: float = 36.0
const NO_CELL: Vector2i = Vector2i(-1, -1)

## Нокаутированный юнит: сквозь клетку можно пройти транзитом и стрелять поверх.
const STATE_ACTIVE: int = 0
const STATE_KNOCKED_OUT: int = 1
const STATE_FINISHED: int = 2

var width: int
var height: int
var origin: Vector2 = Vector2.ZERO
var tile_width: float = TILE_WIDTH
var tile_height: float = TILE_HEIGHT

var _cells: Dictionary = {}
var _unit_facing: Dictionary = {}
var _unit_ally: Dictionary = {}
var _unit_state: Dictionary = {}

func _init(p_width: int = 10, p_height: int = 10, p_origin: Vector2 = Vector2.ZERO) -> void:
	width = maxi(1, p_width)
	height = maxi(1, p_height)
	origin = p_origin

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func get_cell(cell: Vector2i) -> CellType:
	if not in_bounds(cell):
		return CellType.WALL
	return int(_cells.get(cell, int(CellType.EMPTY)))

func set_cell(cell: Vector2i, value: CellType) -> void:
	if not in_bounds(cell):
		return
	_cells[cell] = int(value)
	if value != CellType.UNIT:
		_unit_facing.erase(cell)
		_unit_ally.erase(cell)
		_unit_state.erase(cell)

func clear_cells() -> void:
	_cells.clear()
	_unit_facing.clear()
	_unit_ally.clear()
	_unit_state.clear()

## Завершить ход можно только на пустой клетке; нокаутированный — не пустая.
func is_walkable(cell: Vector2i) -> bool:
	return in_bounds(cell) and get_cell(cell) == CellType.EMPTY

## Транзит: пустая клетка или нокаутированный юнит (но не активный).
func is_traversable(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return false
	if get_cell(cell) == CellType.EMPTY:
		return true
	return get_cell(cell) == CellType.UNIT and is_unit_knocked_out(cell)

## Стена, высокая мебель и стоящие юниты перекрывают выстрел; стол, яма и KO — нет.
func blocks_shot(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return true
	var value := get_cell(cell)
	if value == CellType.WALL or value == CellType.HIGH_OBSTACLE:
		return true
	if value == CellType.UNIT:
		return not is_unit_knocked_out(cell)
	return false

func set_unit(cell: Vector2i, facing: Facing, is_ally: bool, state: int = STATE_ACTIVE) -> void:
	if not in_bounds(cell):
		return
	set_cell(cell, CellType.UNIT)
	_unit_facing[cell] = int(facing)
	_unit_ally[cell] = is_ally
	_unit_state[cell] = state

func remove_unit(cell: Vector2i) -> void:
	_unit_facing.erase(cell)
	_unit_ally.erase(cell)
	_unit_state.erase(cell)
	if in_bounds(cell) and get_cell(cell) == CellType.UNIT:
		_cells[cell] = int(CellType.EMPTY)

func has_unit(cell: Vector2i) -> bool:
	return get_cell(cell) == CellType.UNIT

func get_unit_facing(cell: Vector2i) -> Facing:
	return int(_unit_facing.get(cell, int(Facing.SE)))

func is_unit_ally(cell: Vector2i) -> bool:
	return bool(_unit_ally.get(cell, false))

func get_unit_state(cell: Vector2i) -> int:
	return int(_unit_state.get(cell, STATE_ACTIVE))

func set_unit_state(cell: Vector2i, state: int) -> void:
	if has_unit(cell):
		_unit_state[cell] = state

func is_unit_knocked_out(cell: Vector2i) -> bool:
	return has_unit(cell) and get_unit_state(cell) == STATE_KNOCKED_OUT

## Центр ромба в world. Масштаб 2:1, поэтому |fx-cx|<=0.5, |fy-cy|<=0.5 — это и есть ромб.
func grid_to_world(cell: Vector2i) -> Vector2:
	var x := float(cell.x - cell.y) * tile_width * 0.5
	var y := float(cell.x + cell.y) * tile_height * 0.5
	return origin + Vector2(x, y)

func world_to_grid(pos: Vector2) -> Vector2i:
	var local := pos - origin
	var gx := local.x / (tile_width * 0.5)
	var gy := local.y / (tile_height * 0.5)
	return Vector2i(roundi((gx + gy) * 0.5), roundi((gy - gx) * 0.5))

static func facing_vector(facing: Facing) -> Vector2i:
	match facing:
		Facing.NE:
			return Vector2i(0, -1)
		Facing.SE:
			return Vector2i(1, 0)
		Facing.SW:
			return Vector2i(0, 1)
		Facing.NW:
			return Vector2i(-1, 0)
		_:
			return Vector2i(1, 0)

## Автоповорот: доминирующая ось сетки определяет один из четырёх углов ромба.
static func facing_toward(from: Vector2i, to: Vector2i) -> Facing:
	var delta := to - from
	if absi(delta.x) >= absi(delta.y):
		return Facing.SE if delta.x > 0 else Facing.NW
	return Facing.SW if delta.y > 0 else Facing.NE
