extends Node2D

## Courtyard expedition: high-resolution walkability, readable actors, loot,
## two groups and an exit. The painted background remains a single world layer;
## props with visual depth are separate foreground sprites.

const WORLD_SIZE := Vector2(1800, 900)
const BG_SIZE := Vector2(1365, 768)
const DEFAULT_START := Vector2(989, 527)
const ICON_DIR := "res://assets/generated/sprites/"
const FOREGROUND_DIR := "res://assets/generated/foreground/"
const CELL := 60.0
const GRID_SIZE := Vector2i(30, 15)
const FINE_CELL := 20.0
const FINE_SIZE := Vector2i(90, 45)
const SPAWN_SPACING := 2
const PLAYER_HEIGHT := 88.0
const ENEMY_HEIGHT := 72.0
const EVENT_SPAWN := Vector2(1050, 650)

var player: WorldPlayer
var hud: WorldHUD
var event_modal: ExpeditionEventModal
var crates: Array[Dictionary] = [
	{"id": "crate_a", "rect": _bg_rect(700, 430, 70, 55), "tugriki": 30, "wood": 2, "materials": 1, "stone": 0},
	{"id": "crate_b", "rect": _bg_rect(780, 430, 70, 55), "tugriki": 45, "wood": 3, "materials": 2, "stone": 1},
]
var groups: Array[Dictionary] = [
	{
		"id": "aggressive_clients", "name": "Агрессивные клиенты",
		"rect": _bg_rect(730, 390, 92, 90), "xp": 45, "tugriki": 35,
		"materials": {"wood": 2, "building_materials": 1, "stone": 0},
		"enemies": [
			{"id": "client_1", "name": "Клиент с претензией", "cell": Vector2i(13, 7), "hp": 5},
		],
	},
	{
		"id": "resellers", "name": "Перекупы палёнки",
		"rect": _bg_rect(800, 560, 96, 92), "xp": 60, "tugriki": 55,
		"materials": {"wood": 1, "building_materials": 2, "stone": 1},
		"enemies": [
			{"id": "dealer_1", "name": "Перекуп", "cell": Vector2i(17, 9)},
			{"id": "dealer_2", "name": "Палёный логист", "cell": Vector2i(18, 9)},
			{"id": "dealer_3", "name": "Ночной барыга", "cell": Vector2i(17, 10)},
		],
	},
]
var _exit_rect := _bg_rect(850, 550, 92, 70)
var _crate_nodes: Dictionary = {}
var _group_nodes: Dictionary = {}
var _foreground_nodes: Array[Sprite2D] = []
var _event_node: Sprite2D
var _active_marker: Dictionary = {}
var _active_key: String = ""
var _last_refresh_ms: int = 0
var _blocked: Array[bool] = []
var _walk_blocked: Array[bool] = []
var _occupied: Array[Vector2i] = []
var _path: Array[Vector2i] = []
var _path_points: Array[Vector2] = []
var _last_published_mask: int = -1

func _ready() -> void:
	GameState.initialize()
	if not bool(GameState.expedition_buffer.get("active", false)):
		GameState.start_expedition()
	elif GameState.get_expedition_event().is_empty():
		GameState.expedition_buffer["event"] = GameState.roll_expedition_event()
	_build_grid()
	_place_markers()
	_build_backdrop()
	_build_foreground()
	_build_world()
	_build_player()
	_build_markers()
	_build_hud()
	_build_event_modal()
	_refresh_markers()
	if GameState.last_summary.is_empty():
		hud.show_toast("Двор у Немировича 147. Собери лут и зачисти группы.", 4.0)
	queue_redraw()

func _bg_point(x: float, y: float) -> Vector2:
	return Vector2(x * WORLD_SIZE.x / BG_SIZE.x, y * WORLD_SIZE.y / BG_SIZE.y)

func _bg_rect(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_bg_point(x, y), Vector2(w, h) * WORLD_SIZE / BG_SIZE)

func _bg_poly(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(_bg_point(float(point[0]), float(point[1])))
	return result

func _obstacle_defs() -> Array[Dictionary]:
	# Source-space silhouettes of the visible courtyard props. They are scaled
	# through _bg_point so the mask and the stretched backdrop share geometry.
	return [
		{"name": "left_sheds", "points": _bg_poly([Vector2(0, 215), Vector2(690, 215), Vector2(690, 505), Vector2(0, 505)]),
			"blocks_movement": true, "blocks_los": true, "foreground": false},
		{"name": "shed_annex", "points": _bg_poly([Vector2(680, 230), Vector2(820, 230), Vector2(820, 430), Vector2(680, 430)]),
			"blocks_movement": true, "blocks_los": true, "foreground": false},
		{"name": "lower_stairs", "points": _bg_poly([Vector2(0, 600), Vector2(350, 600), Vector2(350, 780), Vector2(0, 780)]),
			"blocks_movement": true, "blocks_los": true, "foreground": false},
		{"name": "crate_stack", "points": _bg_poly([Vector2(380, 500), Vector2(710, 500), Vector2(710, 735), Vector2(380, 735)]),
			"blocks_movement": true, "blocks_los": true, "foreground": true},
		{"name": "barrels", "points": _bg_poly([Vector2(285, 540), Vector2(375, 540), Vector2(375, 710), Vector2(285, 710)]),
			"blocks_movement": true, "blocks_los": true, "foreground": true},
		{"name": "right_building", "points": _bg_poly([Vector2(820, 240), Vector2(1050, 240), Vector2(1050, 510), Vector2(820, 510)]),
			"blocks_movement": true, "blocks_los": true, "foreground": false},
		{"name": "phone_booth", "points": _bg_poly([Vector2(860, 240), Vector2(955, 240), Vector2(955, 515), Vector2(860, 515)]),
			"blocks_movement": true, "blocks_los": true, "foreground": true},
		{"name": "kiosk", "points": _bg_poly([Vector2(955, 320), Vector2(1135, 320), Vector2(1135, 545), Vector2(955, 545)]),
			"blocks_movement": true, "blocks_los": true, "foreground": true},
		{"name": "car", "points": _bg_poly([Vector2(1060, 630), Vector2(1320, 630), Vector2(1320, 775), Vector2(1060, 775)]),
			"blocks_movement": true, "blocks_los": true, "foreground": true},
		{"name": "right_wall", "points": _bg_poly([Vector2(1300, 200), Vector2(1365, 200), Vector2(1365, 700), Vector2(1300, 700)]),
			"blocks_movement": true, "blocks_los": true, "foreground": false},
	]

func _cell_key(cell: Vector2i) -> int:
	return cell.x + cell.y * GRID_SIZE.x

func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(point.x / CELL)), 0, GRID_SIZE.x - 1),
		clampi(int(floor(point.y / CELL)), 0, GRID_SIZE.y - 1)
	)

func _cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL

func _fine_of(point: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(point.x / FINE_CELL)), 0, FINE_SIZE.x - 1),
		clampi(int(floor(point.y / FINE_CELL)), 0, FINE_SIZE.y - 1)
	)

func _fine_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * FINE_CELL

func _fine_key(cell: Vector2i) -> int:
	return cell.x + cell.y * FINE_SIZE.x

func _walk_point_free(point: Vector2) -> bool:
	if point.x < FINE_CELL or point.y < _bg_point(0, 230).y \
		or point.x > WORLD_SIZE.x - FINE_CELL or point.y > _bg_point(0, 760).y:
		return false
	for def in _obstacle_defs():
		if bool(def.get("blocks_movement", false)) and Geometry2D.is_point_in_polygon(point, def["points"]):
			return false
	return true

func _build_grid() -> void:
	_walk_blocked.clear()
	for y in range(FINE_SIZE.y):
		for x in range(FINE_SIZE.x):
			_walk_blocked.append(not _walk_point_free(_fine_center(Vector2i(x, y))))
	_blocked.clear()
	for y in range(GRID_SIZE.y):
		for x in range(GRID_SIZE.x):
			_blocked.append(not _walk_point_free(_cell_center(Vector2i(x, y))))
	_last_published_mask = -1

func _cell_free(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_SIZE.x or cell.y >= GRID_SIZE.y:
		return false
	return not _blocked[_cell_key(cell)]

func _fine_free(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= FINE_SIZE.x or cell.y >= FINE_SIZE.y:
		return false
	return not _walk_blocked[_fine_key(cell)]

func _spacing_ok(cell: Vector2i, occupied: Array[Vector2i], spacing: int) -> bool:
	for other in occupied:
		if maxi(absi(cell.x - other.x), absi(cell.y - other.y)) < spacing:
			return false
	return true

func _footprint_free(center: Vector2, radius: float) -> bool:
	for y in range(-2, 3):
		for x in range(-2, 3):
			if Vector2(x, y).length() * FINE_CELL > radius:
				continue
			if not _fine_free(_fine_of(center + Vector2(x, y) * FINE_CELL)):
				return false
	return true

func _nearest_free_cell(preferred: Vector2, occupied: Array[Vector2i], spacing: int, footprint: float = 18.0) -> Vector2i:
	var origin := _cell_of(preferred)
	var max_radius := maxi(GRID_SIZE.x, GRID_SIZE.y)
	for pass_index in range(2):
		var required_spacing := spacing if pass_index == 0 else 0
		for radius in range(max_radius):
			var best := Vector2i(-1, -1)
			var best_distance := INF
			for dx in range(-radius, radius + 1):
				for dy in range(-radius, radius + 1):
					if maxi(abs(dx), abs(dy)) != radius:
						continue
					var cell := origin + Vector2i(dx, dy)
					if not _cell_free(cell) or not _spacing_ok(cell, occupied, required_spacing):
						continue
					var center := _cell_center(cell)
					if not _footprint_free(center, footprint):
						continue
					var distance := center.distance_squared_to(preferred)
					if distance < best_distance:
						best_distance = distance
						best = cell
			if best.x >= 0:
				return best
	return Vector2i(1, 1)

func _place_markers() -> void:
	_occupied = [_cell_of(_exit_rect.get_center())]
	for crate in crates:
		var rect: Rect2 = crate["rect"]
		var cell := _nearest_free_cell(rect.get_center(), _occupied, SPAWN_SPACING, 28.0)
		_occupied.append(cell)
		crate["rect"] = Rect2(_cell_center(cell) - rect.size * 0.5, rect.size)
	for group in groups:
		var rect: Rect2 = group["rect"]
		var cell := _nearest_free_cell(rect.get_center(), _occupied, SPAWN_SPACING, 34.0)
		_occupied.append(cell)
		group["cell"] = cell
		var enemy_cells: Array[Vector2i] = []
		var enemy_count := (group["enemies"] as Array).size()
		if enemy_count == 1:
			enemy_cells.append(cell)
		else:
			var offsets := [Vector2(CELL, 0), Vector2(-CELL, 0), Vector2(0, CELL), Vector2(0, -CELL)]
			for i in range(enemy_count):
				var preferred: Vector2 = _cell_center(cell) + offsets[i % offsets.size()]
				var enemy_cell := _nearest_free_cell(preferred, _occupied, 1, 24.0)
				enemy_cells.append(enemy_cell)
				_occupied.append(enemy_cell)
		group["enemy_cells"] = enemy_cells
		var union := Rect2(_cell_center(cell) - Vector2(CELL * 0.35, CELL * 0.35), Vector2(CELL * 0.7, CELL * 0.7))
		for enemy_cell in enemy_cells:
			union = union.merge(Rect2(
				_cell_center(enemy_cell) - Vector2(CELL * 0.35, CELL * 0.35),
				Vector2(CELL * 0.7, CELL * 0.7)
			))
		group["rect"] = union.grow(14.0)
	var event := GameState.get_expedition_event()
	if not event.is_empty():
		# Keep the event in the visible middle-right yard. Old saves may contain
		# the pre-Task10 point in the crate stack or under the mobile HUD.
		var event_cell := _cell_of(EVENT_SPAWN)
		if not _cell_free(event_cell):
			event_cell = _nearest_free_cell(EVENT_SPAWN, _occupied, SPAWN_SPACING, 28.0)
		_occupied.append(event_cell)
		var center := _cell_center(event_cell)
		event["position"] = {"x": center.x, "y": center.y}
		GameState.expedition_buffer["event"] = event
	var saved_start := GameState.get_expedition_position(DEFAULT_START)
	if saved_start.length() < CELL:
		saved_start = DEFAULT_START
	var start_cell := _nearest_free_cell(saved_start, _occupied, 1, 30.0)
	GameState.set_expedition_position(_cell_center(start_cell))

func _build_backdrop() -> void:
	var rect := TextureRect.new()
	var path := "res://assets/generated/expedition_bg.png"
	if ResourceLoader.exists(path):
		rect.texture = load(path) as Texture2D
	rect.position = Vector2.ZERO
	rect.size = WORLD_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.z_index = -100
	add_child(rect)

func _build_foreground() -> void:
	# Transparent cut-outs of the baked props. Each sprite uses its foot point as
	# z-index, so a player in front draws over it and a player behind is hidden.
	var props := [
		{"id": "crate_stack", "rect": _bg_rect(380, 490, 335, 255), "foot": _bg_point(650, 735)},
		{"id": "barrels", "rect": _bg_rect(280, 530, 100, 190), "foot": _bg_point(350, 710)},
		{"id": "phone_booth", "rect": _bg_rect(850, 230, 115, 295), "foot": _bg_point(925, 515)},
		{"id": "kiosk", "rect": _bg_rect(945, 310, 200, 245), "foot": _bg_point(1110, 545)},
		{"id": "car", "rect": _bg_rect(1050, 620, 280, 165), "foot": _bg_point(1290, 775)},
	]
	for prop in props:
		var path := FOREGROUND_DIR + String(prop["id"]) + ".png"
		if not ResourceLoader.exists(path):
			continue
		var sprite := Sprite2D.new()
		sprite.texture = load(path) as Texture2D
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.centered = false
		var rect: Rect2 = prop["rect"]
		sprite.position = rect.position
		sprite.scale = Vector2(WORLD_SIZE.x / BG_SIZE.x, WORLD_SIZE.y / BG_SIZE.y)
		sprite.z_as_relative = false
		sprite.z_index = int((prop["foot"] as Vector2).y)
		add_child(sprite)
		_foreground_nodes.append(sprite)

func _build_world() -> void:
	# Walkability is the collision contract here. The previous broad static
	# bodies disagreed with the painted props and could trap the capsule.
	pass

func _build_player() -> void:
	player = WorldPlayer.new()
	player.global_position = GameState.get_expedition_position(DEFAULT_START)
	player.keyboard_enabled = false
	add_child(player)
	player.actor.height = PLAYER_HEIGHT
	player.actor.set_character("newcomer")
	player.camera.zoom = Vector2(1.35, 1.35) if WorldHUD.is_mobile_layout() else Vector2(1.0, 1.0)
	player.camera.limit_left = 0
	player.camera.limit_top = 0
	player.camera.limit_right = int(WORLD_SIZE.x)
	player.camera.limit_bottom = int(WORLD_SIZE.y)
	player.camera.reset_smoothing()

func _make_icon(id: String, height: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	var path := ICON_DIR + id + ".png"
	if ResourceLoader.exists(path):
		sprite.texture = load(path) as Texture2D
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = true
	var factor := height / 96.0
	sprite.scale = Vector2(factor, factor)
	return sprite

func _build_markers() -> void:
	for crate in crates:
		var id := String(crate["id"])
		var icon := _make_icon("icon_crate", 66.0)
		icon.position = (crate["rect"] as Rect2).get_center()
		icon.z_index = int(icon.position.y)
		add_child(icon)
		_crate_nodes[id] = icon
	for group in groups:
		var id := String(group["id"])
		var cell: Vector2i = group["cell"]
		var center := _cell_center(cell)
		var root := Node2D.new()
		root.position = center
		root.z_index = int(center.y)
		var icon := _make_icon("icon_group", 58.0)
		icon.position = Vector2(0, -78)
		icon.z_index = 1
		root.add_child(icon)
		var enemy_ids: Array[String] = ["enemy_client"]
		if id != "aggressive_clients":
			enemy_ids = ["enemy_reseller", "enemy_reseller", "enemy_dumydym"]
		var enemy_cells: Array[Vector2i] = group["enemy_cells"]
		for i in range(enemy_ids.size()):
			var actor := WorldActor.new(enemy_ids[i], ENEMY_HEIGHT)
			actor.position = _cell_center(enemy_cells[i]) - center
			root.add_child(actor)
		add_child(root)
		_group_nodes[id] = root
	_event_node = _make_icon("icon_phone", 72.0)
	_event_node.z_index = int(_event_rect().get_center().y)
	add_child(_event_node)

func _refresh_markers() -> void:
	var looted: Array = GameState.expedition_buffer.get("crates_looted", [])
	for id in _crate_nodes:
		var icon: Sprite2D = _crate_nodes[id]
		icon.modulate = Color(0.40, 0.40, 0.38, 0.85) if looted.has(String(id)) else Color.WHITE
	var defeated: Array = GameState.expedition_buffer.get("defeated_groups", [])
	for id in _group_nodes:
		var root: Node2D = _group_nodes[id]
		root.visible = not defeated.has(String(id))
	if is_instance_valid(_event_node):
		var event: Dictionary = GameState.get_expedition_event()
		var icon_id := "icon_sink" if String(event.get("id", "")) == "dzen_sink" else "icon_phone"
		var path := ICON_DIR + icon_id + ".png"
		if ResourceLoader.exists(path):
			_event_node.texture = load(path) as Texture2D
		_event_node.position = _event_rect().get_center()
		_event_node.z_index = int(_event_node.position.y)
		_event_node.modulate = Color(0.52, 0.52, 0.48, 0.9) if bool(event.get("resolved", false)) else Color.WHITE

func _build_event_modal() -> void:
	event_modal = ExpeditionEventModal.new()
	add_child(event_modal)
	event_modal.choice_selected.connect(_on_event_choice)

func _on_event_choice(choice_id: String) -> void:
	var reward: Dictionary = GameState.resolve_expedition_event(choice_id)
	if reward.is_empty():
		return
	hud.show_toast(
		"Событие решено: +%d Тугриков, +%d Жижи." % [
			int(reward.get("tugriki", 0)), int(reward.get("zhizha", 0))
		], 3.5
	)
	_refresh_markers()
	queue_redraw()

func _build_hud() -> void:
	hud = WorldHUD.new()
	add_child(hud)
	hud.set_context("ДВОР У НЕМИРОВИЧА 147", "Вылазка · лут и уличные группы", true)
	hud.party_requested.connect(func() -> void: hud.show_toast("Отряд меняется в Лаундж-баре."))
	hud.passive_requested.connect(func() -> void: SceneManager.goto_passive_tree(SceneManager.EXPEDITION))
	hud.save_requested.connect(_on_save)
	hud.menu_requested.connect(func() -> void: _return_to_hub(true))
	hud.return_requested.connect(func() -> void: _return_to_hub(true))

func _process(_delta: float) -> void:
	_advance_path()
	_update_focus()
	var now := Time.get_ticks_msec()
	if now - _last_refresh_ms > 400:
		_last_refresh_ms = now
		_refresh_markers()
		if hud != null:
			hud.refresh_state()
			_publish_web()
	if hud != null and hud._buttons.has("return"):
		hud._buttons["return"].disabled = SceneManager.transitioning

func _advance_path() -> void:
	if not is_instance_valid(player):
		return
	if not _fine_free(_fine_of(player.global_position)):
		var safe := _nearest_walkable_point(player.global_position)
		player.global_position = safe
		_path_points.clear()
		player.stop()
	if _path_points.is_empty():
		return
	var target: Vector2 = _path_points[0]
	if player.global_position.distance_to(target) <= 8.0:
		player.global_position = target
		player.stop()
		_path_points.remove_at(0)
		if _path_points.is_empty():
			return
		target = _path_points[0]
	player.move_to(target)

func _find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if from == to or not _cell_free(to):
		return result
	var visited: Dictionary = {}
	var parent: Dictionary = {}
	var queue: Array[Vector2i] = [from]
	visited[_cell_key(from)] = true
	var directions := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var head := 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for direction in directions:
			var next: Vector2i = current + direction
			if not _cell_free(next):
				continue
			var key := _cell_key(next)
			if visited.has(key):
				continue
			visited[key] = true
			parent[key] = current
			if next == to:
				var cursor := next
				while cursor != from:
					result.push_front(cursor)
					cursor = parent[_cell_key(cursor)]
				return result
			queue.append(next)
	return result

func _nearest_walkable_point(preferred: Vector2) -> Vector2:
	var start := _fine_of(preferred)
	if _fine_free(start):
		return preferred
	for radius in range(1, 30):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(abs(dx), abs(dy)) != radius:
					continue
				var candidate := start + Vector2i(dx, dy)
				if _fine_free(candidate):
					return _fine_center(candidate)
	return _fine_center(_fine_of(DEFAULT_START))

func _find_walk_path(from_point: Vector2, to_point: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var from := _fine_of(from_point)
	var to := _fine_of(to_point)
	if not _fine_free(to):
		to = _fine_of(_nearest_walkable_point(to_point))
	if from == to:
		return [ _fine_center(to) ]
	var visited: Dictionary = {}
	var parent: Dictionary = {}
	var queue: Array[Vector2i] = [from]
	visited[_fine_key(from)] = true
	var directions := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var head := 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for direction in directions:
			var next: Vector2i = current + direction
			if not _fine_free(next):
				continue
			var key := _fine_key(next)
			if visited.has(key):
				continue
			visited[key] = true
			parent[key] = current
			if next == to:
				var cursor := next
				while cursor != from:
					result.push_front(_fine_center(cursor))
					cursor = parent[_fine_key(cursor)]
				return result
			queue.append(next)
	return result

func _move_to_cell(point: Vector2) -> void:
	if not is_instance_valid(player):
		return
	var destination := point
	if not _fine_free(_fine_of(destination)):
		destination = _nearest_walkable_point(destination)
	_path_points = _find_walk_path(player.global_position, destination)
	if not _path_points.is_empty():
		player.move_to(_path_points[0])

func _update_focus() -> void:
	if player == null or hud == null:
		return
	var marker := _marker_at(get_global_mouse_position())
	_active_marker = marker
	_active_key = String(marker.get("key", ""))
	if marker.is_empty():
		hud.set_hint("")
	else:
		hud.set_hint(_marker_hint(marker))

func _marker_hint(marker: Dictionary) -> String:
	var kind := String(marker.get("kind", ""))
	var id := String(marker.get("id", ""))
	match kind:
		"crate":
			return "Ящик · ЛКМ/тап — обыскать"
		"group":
			var defeated: Array = GameState.expedition_buffer.get("defeated_groups", [])
			if defeated.has(id):
				return "Группа зачищена"
			return "Группа · ЛКМ/тап — начать бой"
		"event":
			var event := GameState.get_expedition_event()
			return "Событие · %s" % String(event.get("title", "Звонок"))
		"exit":
			return "Выход · завершить вылазку"
	return ""

func _marker_at(point: Vector2) -> Dictionary:
	var event := GameState.get_expedition_event()
	if not event.is_empty() and _event_rect().grow(24.0).has_point(point):
		return {"kind": "event", "id": String(event.get("id", "event")), "rect": _event_rect()}
	for crate in crates:
		if (crate["rect"] as Rect2).grow(24.0).has_point(point):
			return {"kind": "crate", "id": String(crate["id"]), "rect": crate["rect"]}
	for group in groups:
		if (group["rect"] as Rect2).grow(20.0).has_point(point):
			return {"kind": "group", "id": String(group["id"]), "rect": group["rect"]}
	if _exit_rect.grow(32.0).has_point(point):
		return {"kind": "exit", "id": "exit", "rect": _exit_rect}
	return {}

func _unhandled_input(event: InputEvent) -> void:
	var point := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		point = get_global_mouse_position()
	elif event is InputEventScreenTouch and event.pressed:
		point = get_canvas_transform().affine_inverse() * event.position
	else:
		return
	if event_modal != null and event_modal._root.visible:
		return
	var marker := _marker_at(point)
	if not marker.is_empty():
		_activate_marker(marker)
		return
	_move_to_cell(point)

func _activate_marker(marker: Dictionary) -> void:
	match String(marker.get("kind", "")):
		"crate":
			_open_crate(String(marker.get("id", "")))
		"group":
			_open_group(String(marker.get("id", "")))
		"event":
			_open_event()
		"exit":
			_return_to_hub(true)

func _open_crate(id: String) -> void:
	var looted: Array = GameState.expedition_buffer.get("crates_looted", [])
	if looted.has(id):
		hud.show_toast("Ящик уже пуст.")
		return
	for crate in crates:
		if String(crate["id"]) != id:
			continue
		looted.append(id)
		GameState.expedition_buffer["crates_looted"] = looted
		GameState.expedition_buffer["loot"]["tugriki"] = int(GameState.expedition_buffer["loot"].get("tugriki", 0)) + int(crate.get("tugriki", 0))
		GameState.expedition_buffer["materials"]["wood"] = int(GameState.expedition_buffer["materials"].get("wood", 0)) + int(crate.get("wood", 0))
		GameState.expedition_buffer["materials"]["building_materials"] = int(GameState.expedition_buffer["materials"].get("building_materials", 0)) + int(crate.get("materials", 0))
		GameState.expedition_buffer["materials"]["stone"] = int(GameState.expedition_buffer["materials"].get("stone", 0)) + int(crate.get("stone", 0))
		hud.show_toast("Ящик: +%d Тугриков, +%d дерева." % [int(crate.get("tugriki", 0)), int(crate.get("wood", 0))])
		break
	_refresh_markers()
	queue_redraw()

func _open_group(id: String) -> void:
	var defeated: Array = GameState.expedition_buffer.get("defeated_groups", [])
	if defeated.has(id):
		hud.show_toast("Эта группа уже зачищена.")
		return
	for group in groups:
		if String(group["id"]) != id:
			continue
		GameState.begin_encounter(group)
		GameState.set_expedition_position(player.global_position)
		SceneManager.goto_battle("EXPEDITION")
		return

func _open_event() -> void:
	var event := GameState.get_expedition_event()
	if event.is_empty() or bool(event.get("resolved", false)):
		hud.show_toast("Событие уже решено.")
		return
	event_modal.open(event)

func _return_to_hub(success: bool) -> void:
	if is_instance_valid(player):
		GameState.set_expedition_position(player.global_position)
	if success:
		GameState.complete_expedition(true)
	SceneManager.goto_lounge()

func _on_save() -> void:
	if GameState.save_game():
		hud.show_toast("Сохранено: двор, день %d" % int(GameState.hub_state.get("expedition_day", 1)))
	else:
		hud.show_toast("Ошибка сохранения")

func _event_rect() -> Rect2:
	var event := GameState.get_expedition_event()
	var position: Dictionary = event.get("position", {})
	if position.is_empty():
		return Rect2(0, 0, 0, 0)
	return Rect2(Vector2(float(position["x"]), float(position["y"])) - Vector2(44, 44), Vector2(88, 88))

func _css_scale() -> Vector2:
	if not OS.has_feature("web"):
		return Vector2.ONE
	var vp := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if vp.x <= 0.0 or vp.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / vp.x, ch / vp.y)

func _screen_point(world: Vector2, css: Vector2) -> Dictionary:
	var screen := get_global_transform_with_canvas() * world
	return {"x": screen.x * css.x, "y": screen.y * css.y}

func _publish_web() -> void:
	if not OS.has_feature("web"):
		return
	var css := _css_scale()
	var data := {
		"crates": {}, "groups": {}, "defeated": GameState.expedition_buffer.get("defeated_groups", []),
		"buffer": GameState.expedition_buffer.duplicate(true),
		"grid": {"cell": CELL, "cols": GRID_SIZE.x, "rows": GRID_SIZE.y,
			"fine_cell": FINE_CELL, "fine_cols": FINE_SIZE.x, "fine_rows": FINE_SIZE.y,
			"player_cell": _cell_of(player.global_position) if is_instance_valid(player) else Vector2i(-1, -1),
			"blocked": _walk_blocked.count(true)},
	}
	if is_instance_valid(player):
		data["player"] = _screen_point(player.global_position, css)
		data["player_screen_height"] = PLAYER_HEIGHT * player.camera.zoom.y * css.y
	for crate in crates:
		var rect: Rect2 = crate["rect"]
		var point := _screen_point(rect.get_center(), css)
		point["looted"] = (GameState.expedition_buffer.get("crates_looted", []) as Array).has(String(crate["id"]))
		data["crates"][String(crate["id"])] = point
	for group in groups:
		var center := _cell_center(group["cell"])
		var point := _screen_point(center, css)
		point["name"] = String(group.get("name", ""))
		point["defeated"] = (GameState.expedition_buffer.get("defeated_groups", []) as Array).has(String(group["id"]))
		data["groups"][String(group["id"])] = point
	data["exit"] = _screen_point(_exit_rect.get_center(), css)
	var event := GameState.get_expedition_event()
	if not event.is_empty():
		var ep := _screen_point(_event_rect().get_center(), css)
		data["event"] = {
			"id": String(event.get("id", "")), "title": String(event.get("title", "")),
			"resolved": bool(event.get("resolved", false)),
			"choice": String(event.get("choice", "")),
			"x": ep["x"], "y": ep["y"],
		}
	data["foreground"] = _foreground_nodes.size()
	JavaScriptBridge.eval("window.__dymok_expedition = " + JSON.stringify(data))

func _draw() -> void:
	# A small stencilled exit sign, not a full-screen green pad.
	var sign_rect := Rect2(_exit_rect.position + Vector2(20, 22), Vector2(82, 38))
	draw_rect(sign_rect, Color(0.045, 0.085, 0.065, 0.82))
	draw_rect(sign_rect, Color(0.62, 0.74, 0.42, 0.88), false, 1.5)
	var font := ThemeDB.fallback_font
	draw_string(font, sign_rect.position + Vector2(9, 24), "ВЫХОД", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.80, 0.88, 0.66))
	if not _active_marker.is_empty():
		var rect: Rect2 = _active_marker.get("rect", Rect2())
		if rect.size.x > 0.0:
			draw_rect(rect.grow(6.0), Color(0.95, 0.75, 0.32, 0.12))
			draw_rect(rect.grow(6.0), Color(0.95, 0.75, 0.32, 0.82), false, 2.0)
