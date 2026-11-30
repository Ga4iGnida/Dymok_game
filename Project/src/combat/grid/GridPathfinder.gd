class_name GridPathfinder
extends RefCounted

## BFS по 4 ортогональным соседям. Нокаутированные клетки — транзит, но не финиш.

const DIRECTIONS: Array = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

static func get_reachable_cells(grid: GridModel, start: Vector2i, move_range: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var visited: Dictionary = {start: true}
	var frontier: Array[Vector2i] = [start]
	for _step in range(maxi(0, move_range)):
		var next_frontier: Array[Vector2i] = []
		for cell in frontier:
			for direction in DIRECTIONS:
				var neighbor: Vector2i = cell + direction
				if visited.has(neighbor) or not grid.is_traversable(neighbor):
					continue
				visited[neighbor] = true
				next_frontier.append(neighbor)
				if grid.is_walkable(neighbor):
					result.append(neighbor)
		frontier = next_frontier
	return result

## Путь включает старт и цель. Пустой массив — путь невозможен.
static func find_path(grid: GridModel, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if start == goal or not grid.in_bounds(goal) or not grid.is_walkable(goal):
		return path
	var parents: Dictionary = {start: GridModel.NO_CELL}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for direction in DIRECTIONS:
			var neighbor: Vector2i = current + direction
			if parents.has(neighbor) or not grid.is_traversable(neighbor):
				continue
			parents[neighbor] = current
			if neighbor == goal:
				var cursor: Vector2i = goal
				while cursor != GridModel.NO_CELL:
					path.append(cursor)
					cursor = parents[cursor]
				path.reverse()
				return path
			queue.append(neighbor)
	return path
