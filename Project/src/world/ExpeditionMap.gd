extends Node2D

## 2D expedition courtyard: invisible grid movement, loot, two groups, and the exit.

const WORLD_SIZE := Vector2(1800, 900)
const DEFAULT_START := Vector2(850, 620)
const ICON_DIR := "res://assets/generated/sprites/"
const CELL := 60.0
const GRID_SIZE := Vector2i(30, 15)
const SPAWN_SPACING := 2

var player: WorldPlayer
var hud: WorldHUD
var event_modal: ExpeditionEventModal
var crates: Array[Dictionary] = [
	{"id": "crate_a", "rect": Rect2(768, 624, 64, 52), "tugriki": 30, "wood": 2, "materials": 1, "stone": 0},
	{"id": "crate_b", "rect": Rect2(900, 655, 64, 52), "tugriki": 45, "wood": 3, "materials": 2, "stone": 1},
]
var groups: Array[Dictionary] = [
	{
		"id": "aggressive_clients", "name": "Агрессивные клиенты",
		"rect": Rect2(854, 515, 92, 90), "xp": 45, "tugriki": 35,
		"materials": {"wood": 2, "building_materials": 1, "stone": 0},
		"enemies": [
			{"id": "client_1", "name": "Клиент с претензией", "cell": Vector2i(13, 7), "hp": 5},
		],
	},
	{
		"id": "resellers", "name": "Перекупы палёнки",
		"rect": Rect2(1005, 525, 96, 92), "xp": 60, "tugriki": 55,
		"materials": {"wood": 1, "building_materials": 2, "stone": 1},
		"enemies": [
			{"id": "dealer_1", "name": "Перекуп", "cell": Vector2i(17, 9)},
			{"id": "dealer_2", "name": "Палёный логист", "cell": Vector2i(18, 9)},
			{"id": "dealer_3", "name": "Ночной барыга", "cell": Vector2i(17, 10)},
		],
	},
]
var _exit_rect := Rect2(1130, 600, 140, 90)
var _crate_nodes: Dictionary = {}
var _group_nodes: Dictionary = {}
var _event_node: Sprite2D
var _active_marker: Dictionary = {}
var _active_key: String = ""
var _last_refresh_ms: int = 0
var _blocked: Array[bool] = []
var _occupied: Array[Vector2i] = []
var _path: Array[Vector2i] = []

func _ready() -> void:
	GameState.initialize()
	if not bool(GameState.expedition_buffer.get("active", false)):
		GameState.start_expedition()
	elif GameState.get_expedition_event().is_empty():
		GameState.expedition_buffer["event"] = GameState.roll_expedition_event()
	_build_grid()
	_place_markers()
	_build_backdrop()
	_build_world()
	_build_player()
	_build_markers()
	_build_hud()
	_build_event_modal()
	_refresh_markers()
	if GameState.last_summary.is_empty():
		hud.show_toast("Двор у Немировича 147. Собери лут и зачисти группы.", 4.0)
	queue_redraw()

func _blocker_rects() -> Array[Rect2]:
	# World-space silhouettes of the painted courtyard. The backdrop is a world
	# sprite, so these stay aligned while the camera follows the player.
	return [
		Rect2(0, 210, 820, 390),       # left sheds
		Rect2(1550, 0, 250, 520),      # right yard wall
		Rect2(1320, 200, 240, 280),    # right stairs
		Rect2(1230, 330, 230, 270),    # kiosk
		Rect2(1110, 340, 120, 280),    # phone booth
		Rect2(1360, 670, 350, 200),    # parked car
		Rect2(550, 720, 420, 180),     # crate stack
		Rect2(430, 650, 130, 200),     # barrels
		Rect2(0, 720, 330, 180),       # lower stairs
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

func _build_grid() -> void:
	_blocked.clear()
	var blockers := _blocker_rects()
	for y in range(GRID_SIZE.y):
		for x in range(GRID_SIZE.x):
			var center := _cell_center(Vector2i(x, y))
			var blocked := center.x < CELL * 0.5 or center.x > WORLD_SIZE.x - CELL * 0.5 \
				or center.y < CELL * 0.5 or center.y > WORLD_SIZE.y - CELL * 0.5
			if not blocked:
				for rect in blockers:
					if rect.grow(8.0).has_point(center):
						blocked = true
						break
			_blocked.append(blocked)

func _cell_free(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_SIZE.x or cell.y >= GRID_SIZE.y:
		return false
	return not _blocked[_cell_key(cell)]

func _spacing_ok(cell: Vector2i, occupied: Array[Vector2i], spacing: int) -> bool:
	for other in occupied:
		if maxi(absi(cell.x - other.x), absi(cell.y - other.y)) < spacing:
			return false
	return true

func _nearest_free_cell(preferred: Vector2, occupied: Array[Vector2i], spacing: int) -> Vector2i:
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
					var distance := _cell_center(cell).distance_squared_to(preferred)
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
		var cell := _nearest_free_cell(rect.get_center(), _occupied, SPAWN_SPACING)
		_occupied.append(cell)
		crate["rect"] = Rect2(_cell_center(cell) - rect.size * 0.5, rect.size)
	for group in groups:
		var rect: Rect2 = group["rect"]
		var cell := _nearest_free_cell(rect.get_center(), _occupied, SPAWN_SPACING)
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
				var enemy_cell := _nearest_free_cell(preferred, _occupied, 1)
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
		var event_cell := _nearest_free_cell(_event_rect().get_center(), _occupied, SPAWN_SPACING)
		_occupied.append(event_cell)
		var center := _cell_center(event_cell)
		event["position"] = {"x": center.x, "y": center.y}
		GameState.expedition_buffer["event"] = event
	var saved_start := GameState.get_expedition_position(DEFAULT_START)
	if saved_start.length() < CELL:
		saved_start = DEFAULT_START
	var start_cell := _nearest_free_cell(saved_start, _occupied, 1)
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

func _build_world() -> void:
	for rect in _blocker_rects():
		_add_wall(rect)

func _add_wall(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	shape.position = rect.position + rect.size * 0.5
	body.add_child(shape)
	add_child(body)

func _build_player() -> void:
	player = WorldPlayer.new()
	player.global_position = GameState.get_expedition_position(DEFAULT_START)
	player.keyboard_enabled = false
	add_child(player)
	player.camera.zoom = Vector2(0.62, 0.62) if WorldHUD.is_mobile_layout() else Vector2(0.78, 0.78)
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
		var icon := _make_icon("icon_crate", 56.0)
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
		var icon := _make_icon("icon_group", 60.0)
		icon.position = Vector2(0, -34)
		icon.z_index = 1
		root.add_child(icon)
		var enemy_ids: Array[String] = ["enemy_client"]
		if id != "aggressive_clients":
			enemy_ids = ["enemy_reseller", "enemy_reseller", "enemy_dumydym"]
		var enemy_cells: Array[Vector2i] = group["enemy_cells"]
		for i in range(enemy_ids.size()):
			var actor := WorldActor.new(enemy_ids[i], 52.0)
			actor.position = _cell_center(enemy_cells[i]) - center
			root.add_child(actor)
		add_child(root)
		_group_nodes[id] = root
	_event_node = _make_icon("icon_phone", 64.0)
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
	if not _cell_free(_cell_of(player.global_position)):
		var safe := _nearest_free_cell(player.global_position, [], 0)
		player.global_position = _cell_center(safe)
		_path.clear()
		player.stop()
	if _path.is_empty():
		return
	var target := _cell_center(_path[0])
	if player.global_position.distance_to(target) <= 8.0:
		player.global_position = target
		player.stop()
		_path.remove_at(0)
		if _path.is_empty():
			return
		target = _cell_center(_path[0])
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

func _move_to_cell(point: Vector2) -> void:
	if not is_instance_valid(player):
		return
	var from := _cell_of(player.global_position)
	if not _cell_free(from):
		from = _nearest_free_cell(player.global_position, [], 0)
		player.global_position = _cell_center(from)
	var to := _cell_of(point)
	if not _cell_free(to):
		to = _nearest_free_cell(point, [], 0)
	_path = _find_path(from, to)
	if not _path.is_empty():
		player.move_to(_cell_center(_path[0]))

func _update_focus() -> void:
	if player == null or hud == null:
		return
	var hovered := _marker_at(get_global_mouse_position())
	var near := _nearest_marker(player.global_position, 120.0)
	var next := hovered if not hovered.is_empty() else near
	var next_key := String(next.get("key", ""))
	if next_key != _active_key:
		_active_marker = next
		_active_key = next_key
		queue_redraw()
	hud.set_hint(_marker_hint(next))

func _marker_at(point: Vector2) -> Dictionary:
	if _event_rect().grow(24.0).has_point(point):
		return {"key": "event", "rect": _event_rect()}
	for crate in crates:
		var rect: Rect2 = crate["rect"]
		if rect.grow(24.0).has_point(point):
			return {"key": "crate", "rect": rect, "data": crate}
	for group in groups:
		var rect: Rect2 = group["rect"]
		if rect.grow(20.0).has_point(point):
			return {"key": "group", "rect": rect, "data": group}
	if _exit_rect.grow(32.0).has_point(point):
		return {"key": "exit", "rect": _exit_rect}
	return {}

func _rect_distance(rect: Rect2, point: Vector2) -> float:
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)
	return point.distance_to(closest)

func _nearest_marker(point: Vector2, radius: float) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := radius
	for crate in crates:
		var rect: Rect2 = crate["rect"]
		var distance := _rect_distance(rect, point)
		if distance < best_distance:
			best_distance = distance
			best = {"key": "crate", "rect": rect, "data": crate}
	for group in groups:
		var rect: Rect2 = group["rect"]
		var distance := _rect_distance(rect, point)
		if distance < best_distance:
			best_distance = distance
			best = {"key": "group", "rect": rect, "data": group}
	var event_rect := _event_rect()
	var event_distance := _rect_distance(event_rect, point)
	if event_distance < best_distance:
		best_distance = event_distance
		best = {"key": "event", "rect": event_rect}
	if _rect_distance(_exit_rect, point) < best_distance:
		best = {"key": "exit", "rect": _exit_rect}
	return best

func _marker_hint(marker: Dictionary) -> String:
	if marker.is_empty():
		return ""
	match String(marker.get("key", "")):
		"crate":
			var crate: Dictionary = marker["data"]
			var looted: bool = GameState.expedition_buffer.get("crates_looted", []).has(String(crate["id"]))
			return "Ящик · +%d Тугриков%s" % [
				int(crate["tugriki"]), " · пуст" if looted else " · можно взять"
			]
		"group":
			var group: Dictionary = marker["data"]
			var defeated: bool = GameState.expedition_buffer.get("defeated_groups", []).has(String(group["id"]))
			return "%s · +%d XP · +%d Тугриков%s" % [
				String(group["name"]), int(group["xp"]), int(group["tugriki"]),
				" · разбита" if defeated else ""
			]
		"event":
			var event: Dictionary = GameState.get_expedition_event()
			if event.is_empty():
				return ""
			return "%s%s" % [
				String(event.get("title", "Событие")),
				" · решено" if bool(event.get("resolved", false)) else " · нажмите, чтобы открыть"
			]
		"exit":
			return "Выход · вернуться в Лаундж-бар"
	return ""

func _unhandled_input(event: InputEvent) -> void:
	var click_position := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		click_position = get_global_mouse_position()
	elif event is InputEventScreenTouch and event.pressed:
		click_position = get_canvas_transform().affine_inverse() * event.position
	else:
		return
	if not GameState.get_expedition_event().is_empty() and _event_rect().grow(24.0).has_point(click_position):
		event_modal.open(GameState.get_expedition_event())
		return
	for crate in crates:
		if (crate["rect"] as Rect2).grow(24.0).has_point(click_position):
			_loot_crate(crate)
			return
	for group in groups:
		if (group["rect"] as Rect2).grow(20.0).has_point(click_position):
			_enter_group(group)
			return
	if _exit_rect.grow(32.0).has_point(click_position):
		_return_to_hub(true)
		return
	_move_to_cell(click_position)

func _loot_crate(crate: Dictionary) -> void:
	var looted: Array = GameState.expedition_buffer.get("crates_looted", [])
	if looted.has(String(crate["id"])):
		hud.show_toast("Ящик уже пуст.")
		return
	looted.append(String(crate["id"]))
	GameState.expedition_buffer["crates_looted"] = looted
	GameState.expedition_buffer["loot"]["tugriki"] = int(
		GameState.expedition_buffer["loot"].get("tugriki", 0)
	) + int(crate["tugriki"])
	var mats: Dictionary = GameState.expedition_buffer["materials"]
	for key in ["wood", "building_materials", "stone"]:
		var amount := int(crate.get(key if key != "building_materials" else "materials", 0))
		mats[key] = int(mats.get(key, 0)) + amount
	hud.show_toast("Ящик: +%d Тугриков, +%d дерева." % [int(crate["tugriki"]), int(crate["wood"])], 3.0)
	_refresh_markers()
	queue_redraw()

func _enter_group(group: Dictionary) -> void:
	var defeated: Array = GameState.expedition_buffer.get("defeated_groups", [])
	if defeated.has(String(group["id"])):
		hud.show_toast("Эта группа уже разбита.")
		return
	GameState.set_expedition_position(player.global_position)
	GameState.begin_encounter(group)
	SceneManager.goto_battle("EXPEDITION")

func _event_rect() -> Rect2:
	var event: Dictionary = GameState.get_expedition_event()
	var pos: Dictionary = event.get("position", {"x": 650.0, "y": 300.0})
	var center := Vector2(float(pos.get("x", 650.0)), float(pos.get("y", 300.0)))
	return Rect2(center - Vector2(44, 44), Vector2(88, 88))

func _return_to_hub(success: bool) -> void:
	GameState.set_expedition_position(player.global_position)
	var summary := GameState.complete_expedition(success)
	SceneManager.goto_lounge()

func _on_save() -> void:
	if GameState.save_game():
		hud.show_toast("Сохранено: вылазка №%d" % int(GameState.hub_state.get("expedition_day", 1)))
	else:
		hud.show_toast("Ошибка сохранения")

func _publish_web() -> void:
	if not OS.has_feature("web") or player == null:
		return
	var scale := _css_scale()
	var player_screen := get_global_transform_with_canvas() * player.global_position
	var player_cell := _cell_of(player.global_position)
	var data := {
		"player": {"x": player_screen.x * scale.x, "y": player_screen.y * scale.y},
		"crates": {}, "groups": {}, "exit": {}, "defeated": GameState.expedition_buffer.get("defeated_groups", []),
		"buffer": GameState.expedition_buffer.duplicate(true),
		"grid": {
			"cell": CELL, "cols": GRID_SIZE.x, "rows": GRID_SIZE.y,
			"player_cell": {"x": player_cell.x, "y": player_cell.y},
		},
	}
	for crate in crates:
		var r: Rect2 = crate["rect"]
		var p := get_global_transform_with_canvas() * r.get_center()
		data["crates"][String(crate["id"])] = {"x": p.x * scale.x, "y": p.y * scale.y, "looted": GameState.expedition_buffer.get("crates_looted", []).has(String(crate["id"]))}
	for group in groups:
		var r: Rect2 = group["rect"]
		var p := get_global_transform_with_canvas() * r.get_center()
		data["groups"][String(group["id"])] = {"x": p.x * scale.x, "y": p.y * scale.y, "name": String(group["name"]), "defeated": GameState.expedition_buffer.get("defeated_groups", []).has(String(group["id"]))}
	var exit_p := get_global_transform_with_canvas() * _exit_rect.get_center()
	data["exit"] = {"x": exit_p.x * scale.x, "y": exit_p.y * scale.y}
	var event_rect := _event_rect()
	var event_p := get_global_transform_with_canvas() * event_rect.get_center()
	var event: Dictionary = GameState.get_expedition_event()
	data["event"] = {
		"id": String(event.get("id", "")),
		"title": String(event.get("title", "")),
		"resolved": bool(event.get("resolved", false)),
		"choice": String(event.get("choice", "")),
		"x": event_p.x * scale.x, "y": event_p.y * scale.y,
	}
	JavaScriptBridge.eval("window.__dymok_expedition = " + JSON.stringify(data))

func _css_scale() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if vp.x <= 0.0 or vp.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / vp.x, ch / vp.y)

func _draw() -> void:
	# Restrained marker frame and exit mark; no bright neon wash.
	if not _active_marker.is_empty():
		var rect: Rect2 = _active_marker["rect"]
		draw_rect(rect.grow(4), Color(0.45, 0.36, 0.21, 0.07))
		var edge := Color(0.72, 0.58, 0.33, 0.62)
		var tick := 18.0
		draw_line(rect.position, rect.position + Vector2(tick, 0), edge, 2.0)
		draw_line(rect.position, rect.position + Vector2(0, tick), edge, 2.0)
		var top_right := rect.position + Vector2(rect.size.x, 0)
		draw_line(top_right, top_right + Vector2(-tick, 0), edge, 2.0)
		draw_line(top_right, top_right + Vector2(0, tick), edge, 2.0)
		var bottom_left := rect.position + Vector2(0, rect.size.y)
		draw_line(bottom_left, bottom_left + Vector2(tick, 0), edge, 2.0)
		draw_line(bottom_left, bottom_left + Vector2(0, -tick), edge, 2.0)
		var bottom_right := rect.end
		draw_line(bottom_right, bottom_right + Vector2(-tick, 0), edge, 2.0)
		draw_line(bottom_right, bottom_right + Vector2(0, -tick), edge, 2.0)
	var center := _exit_rect.get_center()
	draw_circle(center, 56.0, Color(0.36, 0.28, 0.16, 0.08))
	draw_rect(_exit_rect, Color(0.24, 0.18, 0.11, 0.20))
	draw_rect(_exit_rect, Color(0.68, 0.53, 0.29, 0.64), false, 2.0)
	for i in range(2):
		var x := center.x - 12.0 + float(i) * 18.0
		draw_line(Vector2(x + 8, center.y - 18), Vector2(x - 6, center.y), Color(0.78, 0.65, 0.40, 0.86), 3.0)
		draw_line(Vector2(x - 6, center.y), Vector2(x + 8, center.y + 18), Color(0.78, 0.65, 0.40, 0.86), 3.0)
