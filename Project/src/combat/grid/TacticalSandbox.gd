extends Node2D

## Интерактивная песочница v0.18: изометрия, динамическая инициатива, экономика хода,
## статусы, нокаут, тактический AI, 4 базовых скилла + 5-й слот Ульты.
## Ростер и имена загружаются из src/data/roster.json (GDD v0.18, §4.5).

const UNIT_OFFSET: Vector2 = Vector2(0, -12)
const TARGETING_NONE: int = 0
const TARGETING_BASIC: int = 1
const TARGETING_SKILL: int = 2
const TARGETING_ULTIMATE: int = 3
const TEAM_PRESETS: Array = [
	{"name": "Таня / Лиза / Рита", "ids": ["tanya", "rita", "liza"]},
	{"name": "Женя / Артём / Руслан", "ids": ["zhenya", "artem", "ruslan"]},
]

var config: CombatBalanceConfig
var grid: GridModel
var units: Array[GridUnit] = []
var selected_unit: GridUnit = null
var current_unit: GridUnit = null
var selected_enemy: GridUnit = null
var reachable: Array[Vector2i] = []
var skills_by_unit: Dictionary = {}
var ultimates_by_unit: Dictionary = {}
var targeting_mode: int = TARGETING_NONE
var targeting_slot: int = -1
var targeting_units: Array[GridUnit] = []
var targeting_cells: Array[Vector2i] = []
var roster: Array[CharacterData] = []
var roster_by_id: Dictionary = {}
var team_preset: int = 0
var inspect_mode: bool = false
var auto_mode: bool = false
var speed_multiplier: int = 1
var _margo_crit_ready: Dictionary = {}
var _zhenya_stacks: Dictionary = {}
var _liza_charge: Dictionary = {}
var quick_items: Array = [
	{"id": "drink_energy", "name": "Энерг.", "count": 3, "energy": 14, "heal": 0, "is_drink": true, "description": "Энергия +14; у Артёма добавляет Щит"},
	{"id": "food_shaurma", "name": "Шаурма", "count": 2, "energy": 0, "heal": 12, "is_drink": false, "description": "Восстанавливает 12 ХП"},
	{"id": "medkit", "name": "Аптеч.", "count": 2, "energy": 0, "heal": 20, "is_drink": false, "description": "Восстанавливает 20 ХП"},
]
var battle_mode: String = "SANDBOX"
var _expedition_encounter: Dictionary = {}
var _battle_return_started: bool = false

var initiative: InitiativeTracker
var economies: Dictionary = {}
var statuses: Dictionary = {}
var _unit_by_id: Dictionary = {}

var equipment: EquipmentSystem
var proficiency: WeaponProficiency
var proficiencies_by_unit: Dictionary = {}
var enchanter: SlotEnchanter
var wallet: CurrencyWallet
var ai: BasicEnemyAI

var _los_target: Vector2i = GridModel.NO_CELL
var _los_blocker: Vector2i = GridModel.NO_CELL
var _los_ok: bool = false
var _is_moving: bool = false
var _move_origin: Vector2i = GridModel.NO_CELL
var _last_touch_msec: int = -1000
var _current_id: String = ""
var _combat_over: bool = false
var _auto_turn_pending: bool = false
var _status_hold_until: int = 0
var _mobile: bool = false
var hud
var background: Sprite2D = null
var vfx = null

var camera: Camera2D
const ZOOM_MIN: float = 0.75
const ZOOM_MAX: float = 2.2
const ZOOM_STEP: float = 1.18
var _pan_button: int = -1
var _pan_last: Vector2 = Vector2.ZERO
var _touch_start: Vector2 = Vector2.ZERO
var _touch_last: Vector2 = Vector2.ZERO
var _touch_dragging: bool = false
var _touch_over_ui: bool = false

func _ready() -> void:
	Engine.time_scale = 1.0
	if has_node("/root/SceneManager"):
		battle_mode = SceneManager.battle_mode
	if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
		GameState.initialize()
		_expedition_encounter = GameState.current_encounter.duplicate(true)
	config = CombatBalanceConfig.new()
	wallet = CurrencyWallet.new(config)
	equipment = EquipmentSystem.new(config)
	proficiency = WeaponProficiency.new(config)
	enchanter = SlotEnchanter.new(equipment, config)
	ai = BasicEnemyAI.new(config, 424242)
	roster = GameState.roster if battle_mode == "EXPEDITION" and has_node("/root/GameState") else RosterLoader.load_roster()
	for character in roster:
		roster_by_id[character.id] = character
	_mobile = _is_mobile_layout()
	_setup_battlefield()
	_setup_background()
	_setup_camera()
	vfx = preload("res://src/combat/CombatVFX.gd").new()
	add_child(vfx)
	vfx.bind_target(self)
	hud = preload("res://src/ui/SandboxHUD.gd").new()
	add_child(hud)
	hud.set_sandbox_mode(battle_mode == "SANDBOX")
	hud.save_requested.connect(_on_save)
	hud.load_requested.connect(_on_load)
	hud.reset_requested.connect(_on_reset)
	hud.basic_attack_requested.connect(_on_basic_attack)
	hud.skill_slot_requested.connect(_on_skill_slot)
	hud.item_requested.connect(_on_item)
	hud.rest_requested.connect(_on_rest)
	hud.revive_requested.connect(_on_revive)
	hud.end_turn_requested.connect(_on_end_turn)
	hud.surrender_confirmed.connect(_on_surrender_confirmed)
	hud.restart_requested.connect(_on_reset)
	if hud.has_signal("ultimate_requested"):
		hud.ultimate_requested.connect(_on_ultimate)
	if hud.has_signal("party_member_requested"):
		hud.party_member_requested.connect(_on_party_member_requested)
	if hud.has_signal("quick_item_requested"):
		hud.quick_item_requested.connect(_on_quick_item)
	if hud.has_signal("inspect_toggled"):
		hud.inspect_toggled.connect(_on_inspect_toggled)
	if hud.has_signal("auto_toggled"):
		hud.auto_toggled.connect(_on_auto_toggled)
	if hud.has_signal("speed_cycled"):
		hud.speed_cycled.connect(_on_speed_cycled)
	if hud.has_signal("team_preset_requested"):
		hud.team_preset_requested.connect(_on_team_preset_requested)
	if hud.has_signal("zoom_delta_requested"):
		hud.zoom_delta_requested.connect(_on_zoom_delta)
	if hud.has_signal("zoom_reset_requested"):
		hud.zoom_reset_requested.connect(_on_zoom_reset)
	if hud.has_signal("backpack_item_requested"):
		hud.backpack_item_requested.connect(_on_backpack_item)
	_start_combat()
	if OS.has_feature("web"):
		_publish_web_debug_deferred()

func _is_mobile_layout() -> bool:
	var size := get_viewport().get_visible_rect().size
	if OS.has_feature("web"):
		var css_width := float(JavaScriptBridge.eval("window.innerWidth"))
		if css_width > 0.0 and css_width < 1000.0:
			return true
	return size.y < 660.0 or size.x < 1000.0

func _grid_metrics() -> Dictionary:
	var size := get_viewport().get_visible_rect().size
	if _mobile:
		return {
			"tile_w": 76.0,
			"tile_h": 38.0,
			"origin": Vector2(size.x * 0.5, size.y * 0.28),
			"unit_scale": 1.65,
		}
	return {
		"tile_w": 64.0,
		"tile_h": 32.0,
		"origin": Vector2(600, 300),
		"unit_scale": 1.2,
	}

# --- Сборка поля -------------------------------------------------------------

func _setup_battlefield() -> void:
	selected_unit = null
	current_unit = null
	selected_enemy = null
	reachable.clear()
	targeting_mode = TARGETING_NONE
	targeting_slot = -1
	targeting_units.clear()
	targeting_cells.clear()
	_los_target = GridModel.NO_CELL
	_los_blocker = GridModel.NO_CELL
	_los_ok = false
	_is_moving = false
	_current_id = ""
	_combat_over = false
	_auto_turn_pending = false
	for unit in units:
		unit.queue_free()
	units.clear()

	var metrics := _grid_metrics()
	grid = GridModel.new(10, 10, metrics["origin"])
	grid.tile_width = float(metrics["tile_w"])
	grid.tile_height = float(metrics["tile_h"])
	for cell_type in [
		GridModel.CellType.WALL,
		GridModel.CellType.LOW_OBSTACLE,
		GridModel.CellType.HIGH_OBSTACLE,
		GridModel.CellType.PIT,
	]:
		for position in _terrain_cells(cell_type):
			grid.set_cell(position, cell_type)
	# The baked dumpster and barrels are visual foreground props. Their
	# movement/LOS flags stay explicit so selection never depends on the art.
	for cell in [Vector2i(8, 6), Vector2i(8, 7)]:
		grid.set_obstacle_flags(cell, true, true, true)
	grid.set_obstacle_flags(Vector2i(2, 4), true, false, true)

	_setup_roster_equipment()
	_load_expedition_consumables()
	var ally_cells: Array[Vector2i] = [Vector2i(3, 5), Vector2i(4, 5), Vector2i(3, 4), Vector2i(5, 4)]
	var ally_colors: Array[Color] = [
		Color(0.36, 0.64, 0.95), Color(0.94, 0.45, 0.58), Color(0.55, 0.84, 0.45), Color(0.96, 0.76, 0.32)
	]
	var ally_ids: Array = []
	if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
		ally_ids.assign(GameState.active_party_ids)
	else:
		var preset: Dictionary = TEAM_PRESETS[team_preset]
		ally_ids = ["newcomer"]
		ally_ids.append_array(preset["ids"])
	for index in range(ally_ids.size()):
		var character: CharacterData = roster_by_id.get(String(ally_ids[index]))
		if character == null:
			continue
		_add_unit(
			character.id,
			character.display_name,
			true,
			ally_cells[index],
			GridModel.Facing.NE,
			ally_colors[index],
			character,
			float(metrics["unit_scale"])
		)
	var enemy_defs: Array = _expedition_encounter.get("enemies", [])
	if enemy_defs.is_empty():
		enemy_defs = [
			{"id": "foe_1", "name": "Враг 1", "cell": Vector2i(7, 2)},
			{"id": "foe_2", "name": "Враг 2", "cell": Vector2i(8, 3)},
			{"id": "foe_3", "name": "Враг 3", "cell": Vector2i(7, 4)},
		]
	var foe_stats: Array = [[5, 5, 5, 4, 4, 5, 4], [5, 4, 6, 4, 4, 5, 4], [4, 6, 5, 4, 5, 6, 4]]
	var foe_colors: Array[Color] = [Color(0.86, 0.24, 0.24), Color(0.72, 0.18, 0.30), Color(0.92, 0.35, 0.18)]
	for index in range(mini(3, enemy_defs.size())):
		var enemy_data: Dictionary = enemy_defs[index]
		var foe_id := String(enemy_data.get("id", "foe_%d" % (index + 1)))
		var foe_name := String(enemy_data.get("name", "Враг %d" % (index + 1)))
		var foe := _make_character(foe_id, foe_name, false, foe_stats[index], 3)
		var cell: Vector2i = enemy_data.get("cell", Vector2i(7, 2))
		_add_unit(
			foe_id, foe_name, false, cell, GridModel.Facing.SW,
			foe_colors[index], foe, float(metrics["unit_scale"])
		)
	_setup_roster_skills()
	_init_combat_state()
	queue_redraw()

func _setup_background() -> void:
	var path := "res://assets/generated/battle_bg.png"
	if not ResourceLoader.exists(path):
		return
	var texture := load(path) as Texture2D
	if texture == null:
		return
	background = Sprite2D.new()
	background.texture = texture
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	background.centered = true
	background.z_as_relative = false
	background.z_index = -100
	var size := get_viewport().get_visible_rect().size
	var texture_size := Vector2(texture.get_width(), texture.get_height())
	# Oversize so the backdrop still covers the field at minimum zoom.
	var factor := maxf(size.x / maxf(1.0, texture_size.x), size.y / maxf(1.0, texture_size.y)) / ZOOM_MIN
	background.scale = Vector2(factor, factor)
	background.position = size * 0.5
	add_child(background)

func _setup_camera() -> void:
	if camera != null:
		return
	camera = Camera2D.new()
	camera.enabled = true
	camera.zoom = Vector2.ONE
	# At zoom 1 this keeps the original screen-to-world mapping unchanged.
	camera.position = get_viewport().get_visible_rect().size * 0.5
	add_child(camera)
	_clamp_camera()

func _field_bounds() -> Rect2:
	if grid == null:
		return Rect2()
	var left := grid.grid_to_world(Vector2i(0, grid.height - 1)).x - grid.tile_width * 0.5
	var right := grid.grid_to_world(Vector2i(grid.width - 1, 0)).x + grid.tile_width * 0.5
	var top := grid.grid_to_world(Vector2i(0, 0)).y - grid.tile_height * 0.5
	var bottom := grid.grid_to_world(Vector2i(grid.width - 1, grid.height - 1)).y + grid.tile_height * 0.5
	return Rect2(left, top, right - left, bottom - top)

func _clamp_camera() -> void:
	if camera == null or grid == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var visible := viewport_size / maxf(0.01, camera.zoom.x)
	# Padding keeps panning useful even when the board is smaller than the viewport.
	var padding := viewport_size * 0.35 / maxf(0.01, camera.zoom.x)
	var field := _field_bounds()
	var bounds := Rect2(field.position - padding, field.size + padding * 2.0)
	var min_x := bounds.position.x + visible.x * 0.5
	var max_x := bounds.end.x - visible.x * 0.5
	var min_y := bounds.position.y + visible.y * 0.5
	var max_y := bounds.end.y - visible.y * 0.5
	if min_x > max_x:
		max_x = bounds.get_center().x
		min_x = max_x
	if min_y > max_y:
		max_y = bounds.get_center().y
		min_y = max_y
	camera.position = Vector2(
		clampf(camera.position.x, min_x, max_x),
		clampf(camera.position.y, min_y, max_y)
	)

func _screen_to_world(pos: Vector2) -> Vector2:
	var canvas := get_viewport().get_canvas_transform()
	return canvas.affine_inverse() * pos

func _world_to_screen(pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * pos

func _apply_zoom(direction: int) -> void:
	if camera == null:
		return
	var factor := ZOOM_STEP if direction > 0 else 1.0 / ZOOM_STEP
	var zoom := clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(zoom, zoom)
	_clamp_camera()
	_publish_web_debug()

func _reset_zoom() -> void:
	if camera == null:
		return
	camera.zoom = Vector2.ONE
	camera.position = get_viewport().get_visible_rect().size * 0.5
	_clamp_camera()
	_publish_web_debug()

func _pan_by(screen_delta: Vector2) -> void:
	if camera == null:
		return
	camera.position -= screen_delta / maxf(0.01, camera.zoom.x)
	_clamp_camera()
	_publish_web_debug()

func _on_zoom_delta(direction: int) -> void:
	_apply_zoom(direction)

func _on_zoom_reset() -> void:
	_reset_zoom()

func _fx_center(unit: GridUnit) -> Vector2:
	if unit == null:
		return Vector2.ZERO
	return unit.position + Vector2(0.0, -22.0 * unit.visual_scale)

func _status_category_color(effect_id: String) -> Color:
	var buffs := [
		"HEAL", "GROUP_HEAL", "SHIELD", "CLEANSE_DOT", "CLEANSE_ALL", "ENERGY_RESTORE",
		"ATTACK_UP", "RESIST_UP", "EVASION_UP", "CRIT_UP", "HASTE",
		"CONTROL_RESIST", "PENETRATION", "AP_BONUS",
	]
	if buffs.has(effect_id):
		return StatusEffectData.category_color(int(StatusEffectData.Category.BUFF))
	var dots := ["BURN", "POISON", "TOXICITY", "BLEED"]
	if dots.has(effect_id):
		return StatusEffectData.category_color(int(StatusEffectData.Category.DOT))
	var controls := ["STUN", "SLOW", "FREEZE", "ROOT", "SILENCE", "FEAR", "SLEEP"]
	if controls.has(effect_id):
		return StatusEffectData.category_color(int(StatusEffectData.Category.CONTROL))
	var specials := ["SELF_HP_COST", "VULNERABILITY", "BUFF_SUPPRESSION"]
	if specials.has(effect_id):
		return StatusEffectData.category_color(int(StatusEffectData.Category.SPECIAL_DEBUFF))
	return StatusEffectData.category_color(int(StatusEffectData.Category.DEBUFF))

func _make_character(
	id: String,
	display_name: String,
	is_protagonist: bool,
	values: Array,
	move_range: int
) -> CharacterData:
	var stats := SpecialStats.new()
	stats.strength = int(values[0])
	stats.perception = int(values[1])
	stats.endurance = int(values[2])
	stats.charisma = int(values[3])
	stats.intelligence = int(values[4])
	stats.agility = int(values[5])
	stats.luck = int(values[6])
	return CharacterData.new(id, display_name, is_protagonist, stats, move_range)

func _terrain_cells(cell_type: GridModel.CellType) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	match cell_type:
		GridModel.CellType.WALL:
			result = [Vector2i(4, 0), Vector2i(5, 0), Vector2i(0, 2), Vector2i(0, 3), Vector2i(9, 6)]
		GridModel.CellType.LOW_OBSTACLE:
			result = [Vector2i(3, 3), Vector2i(6, 2), Vector2i(4, 6), Vector2i(2, 4)]
		GridModel.CellType.HIGH_OBSTACLE:
			result = [Vector2i(5, 5), Vector2i(5, 6), Vector2i(8, 6), Vector2i(8, 7)]
		GridModel.CellType.PIT:
			result = [Vector2i(7, 7), Vector2i(7, 8), Vector2i(8, 8)]
	return result

func _setup_roster_equipment() -> void:
	equipment.inventory.clear()
	equipment.equipped.clear()
	equipment.enchant_levels.clear()
	proficiencies_by_unit.clear()
	var weapons := {
		"newcomer": {"name": "Стартовая дубинка", "type": "blunt", "range": 1, "melee": true, "attack": 2.0},
		"tanya": {"name": "Ножка стула", "type": "blunt", "range": 1, "melee": true, "attack": 3.0},
		"rita": {"name": "Рабочий нож", "type": "blade", "range": 1, "melee": true, "attack": 2.0},
		"liza": {"name": "Сумочка с примочками", "type": "thrown", "range": 3, "melee": false, "attack": 2.0},
		"zhenya": {"name": "Колода с метками", "type": "thrown", "range": 4, "melee": false, "attack": 2.0},
		"artem": {"name": "Складская паллета", "type": "blunt", "range": 1, "melee": true, "attack": 3.0},
		"ruslan": {"name": "Кулаки управляющего", "type": "unarmed", "range": 1, "melee": true, "attack": 3.0},
	}
	var items: Array = [
		{"id": "w_foe_melee", "name": "Ржавая труба", "grade": 0, "slot": int(EquipmentSystem.Slot.WEAPON), "stats": {"attack": 1.0}, "weapon_type": "blunt", "is_melee": true, "range": 1},
		{"id": "w_foe_ranged", "name": "Самодельный арбалет", "grade": 0, "slot": int(EquipmentSystem.Slot.WEAPON), "stats": {"attack": 1.0}, "weapon_type": "ranged", "is_melee": false, "range": 4},
		{"id": "body_foe", "name": "Грязная роба", "grade": 0, "slot": int(EquipmentSystem.Slot.BODY), "stats": {"max_hp": 4.0, "resistance_physical": 0.02}},
	]
	for character in roster:
		var weapon: Dictionary = weapons.get(character.id, weapons["newcomer"])
		var weapon_id := "w_%s" % character.id
		items.append({
			"id": weapon_id,
			"name": String(weapon["name"]),
			"grade": 1,
			"slot": int(EquipmentSystem.Slot.WEAPON),
			"stats": {"attack": float(weapon["attack"])},
			"weapon_type": String(weapon["type"]),
			"is_melee": bool(weapon["melee"]),
			"range": int(weapon["range"]),
		})
		items.append({
			"id": "body_%s" % character.id,
			"name": "Куртка %s" % character.display_name,
			"grade": 0,
			"slot": int(EquipmentSystem.Slot.BODY),
			"stats": {"max_hp": 4.0, "resistance_physical": 0.02},
		})
		var unit_proficiency := WeaponProficiency.new(config)
		var weapon_levels: Dictionary = character.weapon_levels
		if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
			var saved_levels: Dictionary = GameState.get_state(character.id).get("weapon_levels", {})
			if not saved_levels.is_empty():
				weapon_levels = saved_levels
		for category in weapon_levels:
			unit_proficiency.set_level(StringName(category), int(weapon_levels[category]))
		proficiencies_by_unit[character.id] = unit_proficiency
	for item in items:
		equipment.add_item(item)
	for character in roster:
		equipment.equip(character.id, "w_%s" % character.id)
		equipment.equip(character.id, "body_%s" % character.id)
	var foe_ids: Array = ["foe_1", "foe_2", "foe_3"]
	if battle_mode == "EXPEDITION" and not _expedition_encounter.is_empty():
		foe_ids.clear()
		for enemy in _expedition_encounter.get("enemies", []):
			foe_ids.append(String(enemy.get("id", "foe_1")))
	for index in range(foe_ids.size()):
		var foe_id := String(foe_ids[index])
		equipment.equip(foe_id, "w_foe_melee" if index != 1 else "w_foe_ranged")
		equipment.equip(foe_id, "body_foe")
	proficiency.set_level("blunt", 60)
	proficiency.set_level("blade", 60)
	proficiency.set_level("ranged", 50)
	proficiency.set_level("thrown", 60)
	proficiency.set_level("unarmed", 60)

func _setup_roster_skills() -> void:
	skills_by_unit.clear()
	ultimates_by_unit.clear()
	for character in roster:
		skills_by_unit[character.id] = character.base_skills.duplicate()
		ultimates_by_unit[character.id] = character.ultimate

func _load_expedition_consumables() -> void:
	if battle_mode != "EXPEDITION" or not has_node("/root/GameState"):
		return
	var definitions := {
		"food_shaurma": {"name": "Шаурма", "energy": 0, "heal": 12, "is_drink": false, "description": "Восстанавливает 12 ХП"},
		"drink_energy": {"name": "Энерг.", "energy": 14, "heal": 0, "is_drink": true, "description": "Энергия +14; у Артёма добавляет Щит"},
		"medkit": {"name": "Аптеч.", "energy": 0, "heal": 20, "is_drink": false, "description": "Восстанавливает 20 ХП"},
	}
	var loaded: Array = []
	for id in GameState.consumables:
		var count := int(GameState.consumables[id])
		if count <= 0 or not definitions.has(id):
			continue
		var entry: Dictionary = definitions[id].duplicate(true)
		entry["id"] = id
		entry["count"] = count
		loaded.append(entry)
	quick_items = loaded
	if quick_items.is_empty():
		quick_items = [{
			"id": "food_shaurma", "name": "Шаурма", "count": 1,
			"energy": 0, "heal": 12, "is_drink": false,
			"description": "Восстанавливает 12 ХП",
		}]

func _make_skill(
	id: String,
	display_name: String,
	skill_type: StringName,
	damage: int,
	energy_cost: int,
	skill_range: int,
	is_melee: bool,
	guaranteed_hit: bool,
	effects: Array,
	targets_allies: bool = false
) -> SkillData:
	var skill := SkillData.new()
	skill.id = id
	skill.display_name = display_name
	skill.skill_type = skill_type
	skill.damage = damage
	skill.energy_cost = energy_cost
	skill.range = skill_range
	skill.is_melee = is_melee
	skill.guaranteed_hit = guaranteed_hit
	skill.targets_allies = targets_allies
	skill.effects = effects
	match id:
		"lz_shot":
			skill.short_name = "Залп"
		"nc_heal", "rt_heal":
			skill.short_name = "Хил"
		_:
			skill.short_name = display_name
	return skill

func _add_unit(
	p_id: String,
	p_name: String,
	p_ally: bool,
	p_cell: Vector2i,
	p_facing: GridModel.Facing,
	p_color: Color,
	p_character: CharacterData,
	p_visual_scale: float
) -> void:
	var cell := _safe_spawn_cell(p_cell)
	var unit := GridUnit.new()
	unit.setup(p_id, p_name, p_ally, cell, p_facing, p_color, p_character.move_range, p_character)
	unit.set_visual_scale(p_visual_scale)
	unit.position = grid.grid_to_world(cell) + UNIT_OFFSET
	add_child(unit)
	units.append(unit)
	grid.set_unit(cell, p_facing, p_ally, GridModel.STATE_ACTIVE)

## Never place a unit on a wall, prop, pit or occupied cell because a scene
## spawn point drifted away from the art. This is also the E2E contract.
func _safe_spawn_cell(requested: Vector2i) -> Vector2i:
	if grid.in_bounds(requested) and grid.is_walkable(requested) and not grid.has_unit(requested):
		return requested
	for radius in range(1, 5):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var candidate := requested + Vector2i(dx, dy)
				if grid.in_bounds(candidate) and grid.is_walkable(candidate) and not grid.has_unit(candidate):
					return candidate
	return requested

func _weapon_item(character_id: String) -> Dictionary:
	return equipment.get_equipped_item(character_id, int(EquipmentSystem.Slot.WEAPON))

func _weapon_type(character_id: String) -> StringName:
	return StringName(_weapon_item(character_id).get("weapon_type", "unarmed"))

func _is_melee(character_id: String) -> bool:
	return bool(_weapon_item(character_id).get("is_melee", true))

func _weapon_range(character_id: String) -> int:
	return int(_weapon_item(character_id).get("range", config.attack_range))

func _derived(character_id: String) -> Dictionary:
	var unit: GridUnit = _unit_by_id.get(character_id)
	if unit == null or unit.character == null:
		return {}
	var calculator := StatCalculator.new(config)
	var result := calculator.calculate(
		unit.character.base_stats,
		unit.character.move_range,
		equipment.get_stat_bonuses(character_id),
		statuses.get(character_id),
		proficiencies_by_unit.get(character_id, proficiency),
		_weapon_type(character_id)
	)
	if (
		battle_mode == "EXPEDITION" and unit.is_ally
		and has_node("/root/GameState")
		and int(GameState.hub_state.get("prison_debuff", 0)) > 0
	):
		result["accuracy"] = maxf(0.05, float(result.get("accuracy", 0.75)) + config.hub_prison_debuff_accuracy)
		result["initiative"] = maxi(1.0, float(result.get("initiative", 50.0)) + config.hub_prison_debuff_initiative)
	return result

func _init_combat_state() -> void:
	initiative = InitiativeTracker.new(config)
	economies.clear()
	statuses.clear()
	_unit_by_id.clear()
	for unit in units:
		_unit_by_id[unit.unit_id] = unit
		var status := StatusManager.new(config)
		statuses[unit.unit_id] = status
		var economy := TurnEconomy.new(config)
		economies[unit.unit_id] = economy
		var derived := _derived(unit.unit_id)
		economy.max_hp = int(derived.get("max_hp", config.base_hp))
		var encounter_hp := _encounter_enemy_hp(unit.unit_id)
		if encounter_hp > 0:
			economy.max_hp = encounter_hp
		economy.hp = economy.max_hp
		economy.max_energy = int(derived.get("max_energy", config.base_energy))
		economy.energy = economy.max_energy
		unit.move_range = int(derived.get("move_range", unit.move_range))
		unit.state = KnockoutSystem.State.ACTIVE
		unit.ko_bar = 0
		unit.set_state(unit.state, 0)
		if battle_mode == "EXPEDITION" and unit.is_ally and has_node("/root/GameState"):
			economy.ultimate.from_dict({"charge": GameState.get_ult_charge(unit.unit_id)})
		var initiative_value := float(derived.get("initiative", config.initiative_base))
		if unit.unit_id == "ruslan":
			initiative_value += config.ruslan_advanced_initiative_bonus
		if not unit.is_ally:
			initiative_value += config.enemy_initiative_bonus
		initiative.add_combatant(unit.unit_id, roundi(initiative_value))

func _encounter_enemy_hp(unit_id: String) -> int:
	if battle_mode != "EXPEDITION":
		return 0
	for enemy in _expedition_encounter.get("enemies", []):
		if String(enemy.get("id", "")) == unit_id:
			return int(enemy.get("hp", 0))
	return 0

func _start_combat() -> void:
	_combat_over = false
	var first := initiative.advance_to_next_turn()
	_start_turn(first)

# --- Пошаговый цикл ----------------------------------------------------------

func _start_turn(actor_id: String) -> void:
	if _combat_over:
		return
	if actor_id == "" or not _unit_by_id.has(actor_id):
		_end_combat(false)
		return
	_current_id = actor_id
	current_unit = _unit_by_id[actor_id]
	var status: StatusManager = statuses.get(actor_id)
	var economy: TurnEconomy = economies.get(actor_id)

	if current_unit.state == KnockoutSystem.State.KNOCKED_OUT:
		var ko_tick: Dictionary = status.tick_turn_start(true)
		var sources := int(ko_tick.get("dot_sources", 0))
		if sources > 0:
			current_unit.ko_bar = KnockoutSystem.apply_dot_ticks(current_unit.ko_bar, sources)
			_set_status(
				"%s в нокауте: DoT снял %d дел., осталось %d" % [
					current_unit.display_name, sources, current_unit.ko_bar
				]
			)
			if KnockoutSystem.is_finished(current_unit.ko_bar):
				_finish_unit(current_unit)
				_check_end_and_advance()
				return
		_refresh_all()
		_schedule_auto_end(config.knockout_ai_pause_sec)
		return

	var derived := _derived(actor_id)
	economy.start_turn(-1, int(derived.get("energy_regen", config.energy_regen_base)))
	if actor_id == "rita":
		var threat := SignatureMechanics.margo_threat_bonus(
			_nearest_enemy_distance(current_unit), status.has_effect(StatusManager.FEAR), config
		)
		if bool(threat.get("threatened", false)):
			status.apply_parameter_modifier(
				&"MARGO_THREAT_EVASION",
				int(StatusEffectData.Category.BUFF),
				2,
				&"evasion",
				float(threat.get("evasion_bonus", 0.0))
			)
			_margo_crit_ready[actor_id] = bool(threat.get("guaranteed_crit", false))
	var tick: Dictionary = status.tick_turn_start(false)
	if float(tick.get("hp_damage", 0.0)) > 0.0:
		economy.apply_damage(roundi(float(tick.get("hp_damage", 0.0))))
	if int(tick.get("energy_drain", 0)) > 0:
		economy.energy = maxi(0, economy.energy - int(tick.get("energy_drain", 0)))
	if economy.hp <= 0:
		_knock_down(current_unit)
		_check_end_and_advance()
		return

	_sync_initiative_all()
	_clear_targeting(true)
	_clear_los_preview()
	if current_unit.is_ally:
		_select_unit(current_unit)
		_set_status("Ваш ход: %s" % current_unit.display_name)
	else:
		if selected_unit != null:
			selected_unit.set_selected(false)
		selected_unit = null
		reachable.clear()
		_set_status("Ход врага: %s…" % current_unit.display_name)
	_refresh_all()

	if not current_unit.is_ally:
		_run_enemy_turn(actor_id)
	elif status.must_act_automatically() or auto_mode:
		_schedule_auto_end(config.knockout_ai_pause_sec)

func _check_end_and_advance() -> void:
	if _check_battle_end():
		return
	_advance_turn()

func _advance_turn() -> void:
	if _combat_over:
		return
	_auto_turn_pending = false
	if _check_battle_end():
		return
	var next := initiative.advance_to_next_turn()
	if next == "":
		_end_combat(false)
		return
	_start_turn(next)

func _finish_turn() -> void:
	if _current_id == "" or _combat_over:
		return
	_auto_turn_pending = false
	var status: StatusManager = statuses.get(_current_id)
	if status != null:
		status.on_turn_end()
	var economy: TurnEconomy = economies.get(_current_id)
	if economy != null:
		economy.end_turn()
	_sync_initiative_all()
	_clear_targeting(true)
	_clear_los_preview()
	if selected_unit != null:
		selected_unit.set_selected(false)
	selected_unit = null
	reachable.clear()
	_advance_turn()

func _schedule_auto_end(delay: float) -> void:
	_auto_turn_pending = true
	var watched := _current_id
	await get_tree().create_timer(delay).timeout
	if not _auto_turn_pending or _combat_over or _current_id != watched:
		return
	_auto_turn_pending = false
	_finish_turn()

func _sync_initiative_all() -> void:
	for id in statuses:
		if initiative.has_combatant(id):
			var multiplier: float = statuses[id].get_initiative_multiplier()
			if id == "tanya":
				multiplier *= SignatureMechanics.tanya_initiative_multiplier(statuses[id], config)
			initiative.set_speed_multiplier(id, multiplier)

func _nearest_enemy_distance(unit: GridUnit) -> int:
	if unit == null:
		return -1
	var best := 999
	for other in units:
		if other.is_ally or other.state == KnockoutSystem.State.FINISHED:
			continue
		best = mini(best, _distance(unit.cell, other.cell))
	return best if best < 999 else -1

func _check_battle_end() -> bool:
	if _combat_over:
		return true
	var allies: Array = []
	var enemies_left := false
	for unit in units:
		if unit.is_ally:
			allies.append({"state": unit.state})
		elif unit.state != KnockoutSystem.State.FINISHED:
			enemies_left = true
	if not enemies_left:
		_end_combat(true)
		return true
	if KnockoutSystem.is_defeated(allies):
		_end_combat(false)
		return true
	return false

func _end_combat(victory: bool) -> void:
	if _combat_over:
		return
	_combat_over = true
	_auto_turn_pending = false
	for unit in units:
		var status: StatusManager = statuses.get(unit.unit_id)
		if status != null:
			status.on_combat_end()
	if not victory:
		for economy in economies.values():
			economy.ultimate.reset_expedition()
	if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
		_persist_expedition_ults()
		GameState.resolve_battle(victory)
	if hud != null:
		hud.show_result(victory)
	_set_status("ПОБЕДА" if victory else "ПОРАЖЕНИЕ", 5000)
	if battle_mode == "EXPEDITION" and has_node("/root/SceneManager"):
		_schedule_expedition_return(victory)

func _persist_expedition_ults() -> void:
	for unit in units:
		if not unit.is_ally:
			continue
		var economy: TurnEconomy = economies.get(unit.unit_id)
		if economy != null:
			GameState.set_ult_charge(unit.unit_id, economy.ultimate.charge)

func _schedule_expedition_return(victory: bool) -> void:
	if _battle_return_started:
		return
	_battle_return_started = true
	await get_tree().create_timer(1.4).timeout
	SceneManager.finish_battle(victory)

func _knock_down(unit: GridUnit) -> void:
	if unit == null:
		return
	if not unit.is_ally:
		_finish_unit(unit)
		return
	var status: StatusManager = statuses.get(unit.unit_id)
	if status != null:
		status.on_knockout()
	var economy: TurnEconomy = economies.get(unit.unit_id)
	if economy != null:
		economy.hp = 0
	unit.state = KnockoutSystem.State.KNOCKED_OUT
	unit.ko_bar = KnockoutSystem.new_knockout_bar(config)
	unit.set_state(unit.state, unit.ko_bar)
	grid.set_unit_state(unit.cell, GridModel.STATE_KNOCKED_OUT)
	_set_status("%s в нокауте: 3 деления добивания" % unit.display_name)

func _finish_unit(unit: GridUnit) -> void:
	if unit == null:
		return
	var status: StatusManager = statuses.get(unit.unit_id)
	if status != null:
		status.on_combat_end()
	initiative.remove_combatant(unit.unit_id)
	grid.remove_unit(unit.cell)
	units.erase(unit)
	_unit_by_id.erase(unit.unit_id)
	unit.state = KnockoutSystem.State.FINISHED
	if selected_unit == unit:
		selected_unit = null
	if selected_enemy == unit:
		selected_enemy = null
		_clear_los_preview()
	if current_unit == unit:
		current_unit = null
	targeting_units.erase(unit)
	targeting_cells.erase(unit.cell)
	unit.queue_free()
	_set_status("%s добит" % unit.display_name)

## Публичное поднятие (ручное, скиллом или предметом).
func revive_unit(unit_id: String, hp_amount: int) -> bool:
	var unit: GridUnit = _unit_by_id.get(unit_id)
	if unit == null or unit.state != KnockoutSystem.State.KNOCKED_OUT:
		return false
	if not KnockoutSystem.can_revive(unit.state, unit.ko_bar):
		return false
	var economy: TurnEconomy = economies.get(unit_id)
	if economy == null:
		return false
	unit.state = KnockoutSystem.State.ACTIVE
	unit.ko_bar = 0
	unit.set_state(unit.state, 0)
	economy.hp = clampi(hp_amount, 1, economy.max_hp)
	grid.set_unit_state(unit.cell, GridModel.STATE_ACTIVE)
	_set_status("%s поднят с %d ХП" % [unit.display_name, economy.hp])
	_refresh_all()
	return true

func _find_adjacent_ko_ally(unit: GridUnit) -> GridUnit:
	if unit == null:
		return null
	for other in units:
		if other == unit or not other.is_ally:
			continue
		if other.state == KnockoutSystem.State.KNOCKED_OUT and _distance(unit.cell, other.cell) == 1:
			return other
	return null

# --- AI ----------------------------------------------------------------------

func _actor_dict(unit: GridUnit) -> Dictionary:
	var economy: TurnEconomy = economies.get(unit.unit_id)
	return {
		"id": unit.unit_id,
		"cell": unit.cell,
		"facing": unit.facing,
		"is_ally": unit.is_ally,
		"state": unit.state,
		"hp": economy.hp if economy != null else 0,
		"max_hp": economy.max_hp if economy != null else 1,
		"move_range": unit.move_range,
		"attack_range": _weapon_range(unit.unit_id),
		"is_melee": _is_melee(unit.unit_id),
		"energy": economy.energy if economy != null else 0,
		"skill_energy_cost": config.ability_energy_cost,
		"attack_damage": roundi(float(_derived(unit.unit_id).get("attack", config.basic_attack_damage))),
	}

func _unit_dicts() -> Array:
	var result: Array = []
	for unit in units:
		result.append(_actor_dict(unit))
	return result

func _run_enemy_turn(actor_id: String) -> void:
	var actor: GridUnit = _unit_by_id.get(actor_id)
	if actor == null:
		return
	var plan := ai.plan(_actor_dict(actor), _unit_dicts(), grid, statuses)
	await get_tree().create_timer(0.2).timeout
	if _combat_over or _current_id != actor_id or actor.state != KnockoutSystem.State.ACTIVE:
		return
	var action := String(plan.get("action", "skip"))
	match action:
		"skip":
			_set_status("%s пропускает ход" % actor.display_name)
			await get_tree().create_timer(config.knockout_ai_pause_sec).timeout
		"flee":
			await _animate_move(actor, plan.get("move_to", actor.cell))
			_set_status("%s в страхе убегает" % actor.display_name)
			await get_tree().create_timer(config.knockout_ai_pause_sec).timeout
		"move":
			await _animate_move(actor, plan.get("move_to", actor.cell))
			_set_status("%s меняет позицию" % actor.display_name)
			await get_tree().create_timer(config.knockout_ai_pause_sec).timeout
		"attack", "move_attack":
			if plan.get("move_to", actor.cell) != actor.cell:
				await _animate_move(actor, plan.get("move_to", actor.cell))
				await get_tree().create_timer(config.knockout_ai_pause_sec).timeout
			if _combat_over or _current_id != actor_id or actor.state != KnockoutSystem.State.ACTIVE:
				return
			var target: GridUnit = _unit_by_id.get(String(plan.get("target_id", "")))
			if target != null and target.state != KnockoutSystem.State.FINISHED:
				_execute_ai_attack(actor, target, plan)
				await get_tree().create_timer(config.knockout_ai_pause_sec).timeout
	if _combat_over:
		return
	if _current_id == actor_id:
		_finish_turn()

func _execute_ai_attack(actor: GridUnit, target: GridUnit, plan: Dictionary) -> void:
	var status: StatusManager = statuses.get(actor.unit_id)
	var economy: TurnEconomy = economies.get(actor.unit_id)
	if status == null or economy == null:
		return
	if bool(plan.get("use_skill", false)):
		var cost := status.get_ability_cost(config.ability_energy_cost)
		if status.can_use_ability() and economy.can_take_action(cost) and economy.spend_energy(cost):
			statuses[target.unit_id].add_burn_charge(
				config.skill_burn_damage, config.default_status_duration
			)
			_set_status(
				"%s применяет скилл: %s получает BURN" % [actor.display_name, target.display_name]
			)
			return
	if not economy.mark_basic_attack():
		return
	var angle := LineOfSight.get_attack_direction(actor.cell, target.cell, target.facing)
	var base_damage := float(_derived(actor.unit_id).get("attack", config.basic_attack_damage))
	_resolve_attack(actor, target, angle, base_damage, _is_melee(actor.unit_id))

func _animate_move(unit: GridUnit, to_cell: Vector2i) -> void:
	if unit.cell == to_cell or not grid.is_walkable(to_cell):
		return
	var path := GridPathfinder.find_path(grid, unit.cell, to_cell)
	if path.is_empty():
		return
	var from_cell := unit.cell
	grid.remove_unit(from_cell)
	_is_moving = true
	unit.set_moving(true)
	var tween := create_tween()
	for step in path:
		tween.tween_property(unit, "position", grid.grid_to_world(step) + UNIT_OFFSET, 0.08)
	await tween.finished
	unit.set_moving(false)
	unit.cell = to_cell
	unit.facing = GridModel.facing_toward(from_cell, to_cell)
	unit.position = grid.grid_to_world(to_cell) + UNIT_OFFSET
	grid.set_unit(to_cell, unit.facing, unit.is_ally, unit.state)
	unit.queue_redraw()
	_is_moving = false

# --- Игрок: действия ---------------------------------------------------------

func _resolve_attack(
	attacker: GridUnit,
	target: GridUnit,
	angle: int,
	base_damage: float,
	melee: bool,
	skill_guaranteed: bool = false
) -> bool:
	attacker.play_attack()
	if vfx != null and not melee:
		var fx_color := Color(0.36, 0.74, 1.0) if attacker.is_ally else Color(1.0, 0.42, 0.30)
		vfx.play_projectile(_fx_center(attacker), _fx_center(target), fx_color)
	if target.state == KnockoutSystem.State.KNOCKED_OUT:
		target.ko_bar = KnockoutSystem.apply_hit(target.ko_bar)
		target.play_hit()
		if vfx != null:
			vfx.play_hit(_fx_center(target), Color(1.0, 0.35, 0.30), true)
			vfx.shake(2.0)
		target.show_floating_text("-1", Color(1.0, 0.35, 0.30))
		_set_status(
			"%s бьёт лежачего %s: осталось %d дел." % [
				attacker.display_name, target.display_name, target.ko_bar
			]
		)
		if KnockoutSystem.is_finished(target.ko_bar):
			_finish_unit(target)
		_check_battle_end()
		return true
	var target_status: StatusManager = statuses.get(target.unit_id)
	var attacker_status: StatusManager = statuses.get(attacker.unit_id)
	if attacker.unit_id == "tanya" and attacker_status != null:
		base_damage *= SignatureMechanics.tanya_damage_multiplier(attacker_status, config)
	var attacker_derived := _derived(attacker.unit_id)
	var target_derived := _derived(target.unit_id)
	var target_resistance := float(target_derived.get("resistance_physical", 0.0))
	var resistance_penalty := target_status.get_resistance_penalty() if target_status != null else 0.0
	var incoming := target_status.get_incoming_damage_multiplier() if target_status != null else 1.0
	var result := DamageResolver.resolve(
		base_damage,
		angle,
		melee,
		float(attacker_derived.get("accuracy", 0.0)),
		float(target_derived.get("evasion", 0.0)),
		target_resistance,
		float(attacker_derived.get("penetration", 0.0)),
		resistance_penalty,
		incoming,
		skill_guaranteed,
		randf(),
		config
	)
	if not bool(result.get("hit", false)):
		if vfx != null:
			vfx.play_miss(_fx_center(target))
		target.show_floating_text("ПРОМАХ", Color(0.70, 0.74, 0.82))
		_set_status("%s промахнулся по %s" % [attacker.display_name, target.display_name])
		return false
	var economy: TurnEconomy = economies.get(target.unit_id)
	if economy == null:
		return false
	var damage := float(result.get("damage", 0.0))
	var crit_chance := float(attacker_derived.get("crit_chance", 0.0))
	if attacker_status != null:
		crit_chance += float(_zhenya_stacks.get(attacker.unit_id, 0)) * config.zhenya_gambler_stack_crit_bonus
	var is_crit := randf() < clampf(crit_chance, 0.0, 1.0)
	if bool(_margo_crit_ready.get(attacker.unit_id, false)):
		is_crit = true
		_margo_crit_ready[attacker.unit_id] = false
	if is_crit:
		damage *= maxf(1.0, float(attacker_derived.get("crit_damage", 1.5)))
	if attacker.unit_id == "zhenya":
		var gambler := SignatureMechanics.zhenya_after_roll(
			int(_zhenya_stacks.get(attacker.unit_id, 0)), randf(), is_crit, config
		)
		_zhenya_stacks[attacker.unit_id] = int(gambler["stacks"])
		if bool(gambler.get("jackpot", false)):
			_zhenya_stacks[attacker.unit_id] = 0
	var final_damage := roundi(damage)
	economy.apply_damage(final_damage)
	target.play_hit()
	if vfx != null:
		var heavy := is_crit or final_damage >= 8
		vfx.play_hit(
			_fx_center(target),
			Color(1.0, 0.82, 0.25) if is_crit else Color(1.0, 0.42, 0.30),
			heavy
		)
		if is_crit:
			vfx.shake(3.5)
	target.show_floating_text(
		("КРИТ -%d" if is_crit else "-%d") % final_damage,
		Color(1.0, 0.82, 0.25) if is_crit else Color(1.0, 0.95, 0.90)
	)
	var names := ["FRONT", "SIDE", "BACK"]
	_set_status(
		"%s -> %s: %d урона (%s%s%s)" % [
			attacker.display_name,
			target.display_name,
			final_damage,
			names[int(angle)],
			", КРИТ" if is_crit else "",
			", гарант." if bool(result.get("guaranteed", false)) else ""
		]
	)
	if economy.hp <= 0:
		_knock_down(target)
	_check_battle_end()
	return true

func _current_skill(index: int) -> SkillData:
	var list: Array = skills_by_unit.get(_current_id, [])
	if index < 0 or index >= list.size():
		return null
	return list[index]

func _current_ultimate() -> SkillData:
	return ultimates_by_unit.get(_current_id)

func _can_control_actor() -> bool:
	return (
		not _combat_over
		and current_unit != null
		and current_unit.is_ally
		and current_unit.state == KnockoutSystem.State.ACTIVE
	)

func _on_basic_attack() -> void:
	if not _can_control_actor():
		return
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if economy == null or status == null:
		return
	if status.is_action_blocked():
		_set_status("Действия заблокированы контролем")
		return
	if not economy.can_take_action():
		_set_status("Действие уже использовано: атака или способность — один раз за ход")
		return
	if targeting_mode == TARGETING_BASIC:
		_clear_targeting()
		_set_status("Прицеливание отменено")
		return
	if selected_enemy != null:
		var reason := _target_invalid_reason(selected_enemy, null)
		if reason == "":
			_perform_basic_attack(selected_enemy)
			return
		_set_status(reason)
	if not _enter_targeting(TARGETING_BASIC, -1):
		_set_status("Нет врагов в радиусе и с линией огня")

func _on_skill_slot(index: int) -> void:
	if not _can_control_actor():
		return
	var skill := _current_skill(index)
	if skill == null:
		return
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if economy == null or status == null:
		return
	if status.is_action_blocked():
		_set_status("Действия заблокированы контролем")
		return
	if not status.can_use_ability():
		_set_status("Способности заблокированы (Безмолвие/контроль)")
		return
	var cost := status.get_ability_cost(skill.energy_cost)
	if not economy.can_take_action(cost):
		_set_status(
			"Действие уже использовано: атака или способность — один раз за ход"
			if economy.action_used else "Не хватает Энергии: нужно %d" % cost
		)
		return
	if targeting_mode == TARGETING_SKILL and targeting_slot == index:
		_clear_targeting()
		_set_status("Прицеливание отменено")
		return
	if targeting_mode == TARGETING_ULTIMATE:
		_clear_targeting()
		_set_status("Прицеливание отменено")
		return
	if selected_enemy != null:
		var reason := _target_invalid_reason(selected_enemy, skill)
		if reason == "":
			_cast_skill(skill, selected_enemy)
			return
		_set_status(reason)
	if not _enter_targeting(TARGETING_SKILL, index):
		_set_status("Нет подходящих целей в радиусе и с линией огня")

func _on_ultimate() -> void:
	if not _can_control_actor():
		return
	var ultimate := _current_ultimate()
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if ultimate == null or economy == null or status == null:
		return
	if status.is_action_blocked():
		_set_status("Действия заблокированы контролем")
		return
	if not economy.ultimate.can_use():
		_set_status("Ульта не готова: %d%%" % economy.ultimate.get_percent())
		return
	if targeting_mode == TARGETING_ULTIMATE:
		_clear_targeting()
		_set_status("Прицеливание отменено")
		return
	if ultimate.targets_allies:
		_cast_ultimate(current_unit)
		return
	if ultimate.targets_all_enemies:
		_cast_ultimate(selected_enemy)
		return
	if selected_enemy != null:
		_cast_ultimate(selected_enemy)
		return
	if not _enter_targeting(TARGETING_ULTIMATE, -1):
		_set_status("Нет подходящей цели для Ульты")

func _cast_ultimate(target: GridUnit = null) -> void:
	if not _can_control_actor():
		return
	var ultimate := _current_ultimate()
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if ultimate == null or economy == null or status == null:
		return
	if not economy.ultimate.can_use():
		_set_status("Ульта не готова: %d%%" % economy.ultimate.get_percent())
		return
	var targets := _ultimate_targets(ultimate, target)
	if targets.is_empty():
		_set_status("Нет целей в радиусе Ульты")
		return
	if not economy.commit_ultimate():
		return
	current_unit.play_cast()
	if vfx != null:
		var ult_color := Color(0.36, 0.95, 0.58) if ultimate.targets_allies else Color(1.0, 0.70, 0.24)
		vfx.play_ultimate(
			_fx_center(current_unit),
			150.0 if ultimate.targets_all_enemies or ultimate.targets_allies else 90.0,
			ult_color
		)
		vfx.shake(5.0, 0.32)
	if ultimate.id == "ruslan_ult":
		SignatureMechanics.ruslan_inventory(
			_enemy_statuses(), _ally_statuses(), config
		)
	if ultimate.targets_allies:
		_apply_ultimate_support(ultimate, targets)
	else:
		var hits := maxi(1, ultimate.hits)
		for unit in targets:
			if unit == null or not _unit_by_id.has(unit.unit_id):
				continue
			for _hit in range(hits):
				if unit.state == KnockoutSystem.State.FINISHED:
					break
				var angle := LineOfSight.get_attack_direction(
					current_unit.cell, unit.cell, unit.facing
				)
				_resolve_attack(
					current_unit,
					unit,
					angle,
					float(ultimate.damage),
					ultimate.is_melee,
					ultimate.guaranteed_hit
				)
				if unit.state == KnockoutSystem.State.KNOCKED_OUT:
					break
			if _unit_by_id.has(unit.unit_id):
				_apply_skill_effects(current_unit, unit, ultimate)
		if ultimate.id == "zhenya_ult" and randf() < 0.25:
			economy.ultimate.refund(config.zhenya_jackpot_ult_refund)
			_set_status("ДЖЕКПОТ ЖЕНИ: двойной крит и возврат половины Ульты!", 2500)
	_clear_targeting(true)
	_refresh_all()
	if _combat_over:
		return
	_set_status("Ульта «%s» — ход завершён" % ultimate.display_name, 1800)
	_finish_turn()

func _ultimate_targets(ultimate: SkillData, target: GridUnit) -> Array[GridUnit]:
	var result: Array[GridUnit] = []
	if ultimate.targets_allies:
		for unit in units:
			if unit.is_ally and unit.state == KnockoutSystem.State.ACTIVE:
				result.append(unit)
		return result
	if ultimate.targets_all_enemies:
		for unit in units:
			if not unit.is_ally and unit.state != KnockoutSystem.State.FINISHED:
				result.append(unit)
		return result
	if target != null and _target_invalid_reason(target, ultimate) == "":
		result.append(target)
	elif not ultimate.targets_allies and selected_enemy != null:
		if _target_invalid_reason(selected_enemy, ultimate) == "":
			result.append(selected_enemy)
	elif ultimate.targets_allies and current_unit != null:
		result.append(current_unit)
	return result

func _apply_ultimate_support(ultimate: SkillData, targets: Array[GridUnit]) -> void:
	for unit in targets:
		if unit == null or unit.state == KnockoutSystem.State.FINISHED:
			continue
		var target_status: StatusManager = statuses.get(unit.unit_id)
		if target_status == null:
			continue
		if ultimate.id == "liza_ult":
			target_status.cleanse(StatusManager.CleanseLevel.FULL)
			var economy: TurnEconomy = economies.get(unit.unit_id)
			if economy != null:
				var heal_amount := 14.0
				for effect in ultimate.effects:
					if String(effect.get("id", "")) == "GROUP_HEAL":
						heal_amount = float(effect.get("strength", heal_amount))
				var heal := target_status.apply_heal_hp(
					heal_amount,
					economy.max_hp - economy.hp
				)
				economy.restore_hp(roundi(float(heal.get("healed", 0.0))))
			unit.show_floating_text("ОЧИЩЕН", Color(0.40, 0.95, 0.70))
		else:
			_apply_skill_effects(current_unit, unit, ultimate)
	if ultimate.id == "liza_ult":
		var dangerous := _most_dangerous_enemy()
		if dangerous != null:
			var enemy_status: StatusManager = statuses.get(dangerous.unit_id)
			if enemy_status != null:
				enemy_status.apply_parameter_modifier(
					&"LIZA_ULT_ATTACK_DOWN",
					int(StatusEffectData.Category.DEBUFF),
					2,
					&"attack",
					-0.25
				)
				dangerous.show_floating_text("ОСЛАБЛЕН", Color(1.0, 0.45, 0.35))

func _most_dangerous_enemy() -> GridUnit:
	var best: GridUnit = null
	var best_attack := -1.0
	for unit in units:
		if unit.is_ally or unit.state == KnockoutSystem.State.FINISHED:
			continue
		var attack := float(_derived(unit.unit_id).get("attack", 0.0))
		if attack > best_attack:
			best_attack = attack
			best = unit
	return best

func _enemy_statuses() -> Array:
	var result: Array = []
	for unit in units:
		if not unit.is_ally and statuses.has(unit.unit_id):
			result.append(statuses[unit.unit_id])
	return result

func _ally_statuses() -> Array:
	var result: Array = []
	for unit in units:
		if unit.is_ally and statuses.has(unit.unit_id):
			result.append(statuses[unit.unit_id])
	return result

func _enter_targeting(mode: int, slot: int) -> bool:
	targeting_mode = mode
	targeting_slot = slot
	_rebuild_targeting()
	if targeting_units.is_empty():
		_clear_targeting()
		return false
	if selected_enemy != null and not targeting_units.has(selected_enemy):
		selected_enemy = null
		_clear_los_preview()
	if hud != null:
		var hint := "Выберите цель Ульты" if mode == TARGETING_ULTIMATE else "Выберите цель"
		hud.set_targeting(true, slot if mode == TARGETING_SKILL else -1, hint)
	if selected_enemy != null:
		_select_enemy(selected_enemy)
	_refresh_actions()
	queue_redraw()
	return true

func _clear_targeting(clear_enemy: bool = false) -> void:
	targeting_mode = TARGETING_NONE
	targeting_slot = -1
	targeting_units.clear()
	targeting_cells.clear()
	if clear_enemy:
		selected_enemy = null
		_clear_los_preview()
	if hud != null:
		hud.set_targeting(false, -1, "")
		if clear_enemy:
			hud.set_attack_info(-1, false, "", GridModel.NO_CELL)
	_refresh_actions()
	queue_redraw()

func _rebuild_targeting() -> void:
	targeting_units.clear()
	targeting_cells.clear()
	if current_unit == null or not current_unit.is_ally:
		return
	var skill := _current_skill(targeting_slot) if targeting_mode == TARGETING_SKILL else null
	if targeting_mode == TARGETING_ULTIMATE:
		skill = _current_ultimate()
	for unit in units:
		if _target_invalid_reason(unit, skill) == "":
			targeting_units.append(unit)
			targeting_cells.append(unit.cell)

func _target_invalid_reason(unit: GridUnit, skill: SkillData) -> String:
	if unit == null or unit.state == KnockoutSystem.State.FINISHED:
		return "Цель недоступна"
	var support := skill != null and skill.targets_allies
	if support:
		if not unit.is_ally:
			return "Нужен союзник"
		if unit.state != KnockoutSystem.State.ACTIVE and not _skill_has_effect(skill, "REVIVE"):
			return "Союзник вне сознания"
		var support_range := skill.range
		if _distance(current_unit.cell, unit.cell) > support_range:
			return "Вне дальности: %d/%d" % [_distance(current_unit.cell, unit.cell), support_range]
		return ""
	if unit.is_ally:
		return "Это союзник"
	var attack_range := skill.range if skill != null else _weapon_range(_current_id)
	var distance := _distance(current_unit.cell, unit.cell)
	if distance > attack_range:
		return "Вне дальности: %d/%d" % [distance, attack_range]
	if unit.state == KnockoutSystem.State.KNOCKED_OUT:
		return ""
	if not LineOfSight.has_line_of_sight(grid, current_unit.cell, unit.cell):
		return "Нет линии огня"
	return ""

func _skill_has_effect(skill: SkillData, effect_id: String) -> bool:
	if skill == null:
		return false
	for effect in skill.effects:
		if typeof(effect) == TYPE_DICTIONARY and String(effect.get("id", "")).to_upper() == effect_id:
			return true
	return false

func _select_enemy(unit: GridUnit) -> void:
	if unit == null or unit.is_ally:
		return
	if selected_enemy != null and selected_enemy != unit:
		selected_enemy.set_selected(false)
	selected_enemy = unit
	unit.set_selected(true)
	_los_target = unit.cell
	_los_blocker = LineOfSight.get_blocking_cell(grid, current_unit.cell, unit.cell)
	_los_ok = _los_blocker == GridModel.NO_CELL
	var distance := _distance(current_unit.cell, unit.cell)
	var angle := LineOfSight.get_attack_direction(current_unit.cell, unit.cell, unit.facing)
	if hud != null:
		var names := ["FRONT", "SIDE", "BACK"]
		hud.set_attack_info(distance, _los_ok, names[int(angle)], _los_blocker)
	_set_status("Цель: %s · %d кл. · %s" % [unit.display_name, distance, "LOS есть" if _los_ok else "нет LOS"])
	_refresh_actions()
	queue_redraw()

func _perform_basic_attack(target: GridUnit) -> void:
	if target == null:
		return
	var economy: TurnEconomy = economies.get(_current_id)
	if economy == null or not economy.try_basic_attack():
		return
	var angle := LineOfSight.get_attack_direction(current_unit.cell, target.cell, target.facing)
	var base_damage := float(_derived(_current_id).get("attack", config.basic_attack_damage))
	var hit := _resolve_attack(current_unit, target, angle, base_damage, _is_melee(_current_id))
	_clear_targeting(true)
	_refresh_all()
	if hit:
		_set_status("Атака: %s" % target.display_name)

func _cast_skill(skill: SkillData, target: GridUnit) -> void:
	if skill == null or target == null:
		return
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if economy == null or status == null:
		return
	var cost := status.get_ability_cost(skill.energy_cost)
	if not economy.commit_ability(cost):
		_set_status(
			"Действие уже использовано: атака или способность — один раз за ход"
			if economy.action_used else "Не хватает Энергии"
		)
		return
	if current_unit != null:
		current_unit.play_cast()
	if vfx != null:
		vfx.play_cast(
			_fx_center(current_unit),
			Color(0.36, 0.95, 0.58) if skill.targets_allies else Color(0.36, 0.74, 1.0)
		)
		if skill.targets_all_enemies:
			vfx.play_aoe(_fx_center(current_unit), 110.0, Color(1.0, 0.55, 0.15))
	var hit := true
	if skill.targets_all_enemies:
		for unit in units:
			if unit.is_ally or unit.state == KnockoutSystem.State.FINISHED:
				continue
			var angle := LineOfSight.get_attack_direction(current_unit.cell, unit.cell, unit.facing)
			_resolve_attack(
				current_unit, unit, angle, float(skill.damage), skill.is_melee, skill.guaranteed_hit
			)
			if _unit_by_id.has(unit.unit_id):
				_apply_skill_effects(current_unit, unit, skill)
	elif not skill.targets_allies:
		var angle := LineOfSight.get_attack_direction(current_unit.cell, target.cell, target.facing)
		hit = _resolve_attack(
			current_unit, target, angle, float(skill.damage), skill.is_melee, skill.guaranteed_hit
		)
	if hit:
		_apply_skill_effects(current_unit, target, skill)
		_set_status("Скилл «%s»: %s" % [skill.display_name, target.display_name])
	_clear_targeting(true)
	_refresh_all()

func _apply_skill_effects(user: GridUnit, target: GridUnit, skill: SkillData) -> void:
	var status: StatusManager = statuses.get(target.unit_id)
	var economy: TurnEconomy = economies.get(target.unit_id)
	if status == null or economy == null:
		return
	if target.state == KnockoutSystem.State.KNOCKED_OUT and _skill_has_effect(skill, "REVIVE"):
		revive_unit(target.unit_id, config.knockout_revive_hp)
	var heal_power := float(_derived(user.unit_id).get("heal_power", 1.0))
	if user.unit_id == "liza":
		heal_power *= SignatureMechanics.liza_heal_multiplier(
			float(_liza_charge.get(user.unit_id, 0.0)), config
		)
		_liza_charge[user.unit_id] = 0.0
	for effect in skill.effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		var effect_id := String(effect.get("id", "")).to_upper()
		var duration := int(effect.get("duration", config.default_status_duration))
		var strength := float(effect.get("strength", 0.0))
		var category := int(StatusEffectData.Category.BUFF)
		if vfx != null and effect_id != "REVIVE" and effect_id != "MAX_ROLL":
			vfx.play_status(_fx_center(target), _status_category_color(effect_id))
		match effect_id:
			"HEAL", "GROUP_HEAL":
				var heal_result := status.apply_heal_hp(strength * heal_power, economy.max_hp - economy.hp)
				if bool(heal_result.get("blocked", false)):
					target.show_floating_text("АНТИХИЛ", Color(0.8, 0.4, 0.9))
				else:
					var healed := economy.restore_hp(roundi(float(heal_result.get("healed", 0.0))))
					target.show_floating_text("+%d" % healed, Color(0.35, 0.95, 0.45))
			"SHIELD":
				var added := status.add_shield(strength, duration, skill.id)
				target.show_floating_text("+%d ЩИТ" % roundi(added), Color(0.30, 0.90, 0.95))
			"BURN":
				status.add_burn_charge(strength if strength > 0.0 else float(config.skill_burn_damage), duration)
				target.show_floating_text("ГОРЕНИЕ", Color(1.0, 0.55, 0.15))
			"POISON", "TOXICITY":
				status.add_toxicity(strength if strength > 0.0 else config.skill_poison_amount)
				target.show_floating_text("ЯД", Color(0.45, 0.90, 0.35))
			"BLEED":
				status.add_bleed_charge(strength if strength > 0.0 else config.skill_bleed_weight, duration)
				target.show_floating_text("КРОВЬ", Color(0.95, 0.25, 0.25))
			"STUN", "SLOW", "FREEZE", "ROOT", "SILENCE", "FEAR", "SLEEP":
				status.apply_control(StringName(effect_id), duration)
				target.show_floating_text(effect_id, Color(0.95, 0.80, 0.30))
			"CLEANSE_DOT":
				var removed_dot := status.cleanse(
					StatusManager.CleanseLevel.CATEGORY, int(StatusEffectData.Category.DOT)
				)
				if removed_dot > 0:
					target.show_floating_text("DoT СНЯТ", Color(0.35, 0.90, 0.55))
			"CLEANSE_ALL":
				var removed_all := status.cleanse(StatusManager.CleanseLevel.FULL)
				if removed_all > 0:
					target.show_floating_text("ОЧИЩЕН", Color(0.40, 0.95, 0.70))
			"DISPEL_BUFF":
				status.dispel(StatusManager.CleanseLevel.FULL)
				target.show_floating_text("БАФЫ СНЯТЫ", Color(0.75, 0.55, 1.0))
			"SHIELD_BREAK":
				status.apply_shield_break(strength)
				target.show_floating_text("ЩИТ ПРОБИТ", Color(0.30, 0.85, 1.0))
			"REVIVE":
				pass
			"ENERGY_RESTORE":
				var energy_result := status.apply_heal_energy(
					strength, economy.max_energy - economy.energy
				)
				economy.restore_energy(roundi(float(energy_result.get("restored", 0.0))))
				target.show_floating_text("+ЭНЕРГИЯ", Color(0.40, 0.70, 1.0))
			"ATTACK_UP":
				status.apply_parameter_modifier(&"ATTACK_UP", category, duration, &"attack", strength)
			"ATTACK_DOWN":
				status.apply_parameter_modifier(&"ATTACK_DOWN", int(StatusEffectData.Category.DEBUFF), duration, &"attack", -strength)
			"ACCURACY_DOWN":
				status.apply_parameter_modifier(&"ACCURACY_DOWN", int(StatusEffectData.Category.DEBUFF), duration, &"accuracy", -strength)
			"RESIST_UP":
				status.apply_parameter_modifier(&"RESIST_UP", category, duration, &"resistance", strength)
			"RESIST_DOWN":
				status.apply_parameter_modifier(&"RESIST_DOWN", int(StatusEffectData.Category.DEBUFF), duration, &"resistance", -strength)
			"EVASION_UP":
				status.apply_parameter_modifier(&"EVASION_UP", category, duration, &"evasion", strength)
			"CRIT_UP":
				status.apply_parameter_modifier(&"CRIT_UP", category, duration, &"crit_chance", strength)
			"HASTE":
				status.apply_parameter_modifier(&"HASTE", category, duration, &"initiative", strength)
			"CONTROL_RESIST":
				status.apply_parameter_modifier(&"CONTROL_RESIST", category, duration, &"control_resistance", strength)
			"VULNERABILITY":
				status.apply_debuff(&"VULNERABILITY", duration, strength * 100.0)
			"BUFF_SUPPRESSION":
				status.apply_special_debuff(&"BUFF_SUPPRESSION", duration, strength)
			"PENETRATION":
				status.apply_parameter_modifier(&"PENETRATION", category, duration, &"penetration", strength)
			"SELF_HP_COST":
				if user.unit_id == target.unit_id:
					economy.apply_damage(roundi(strength))
			"AP_BONUS":
				economy.ap += int(strength)
			"MAX_ROLL":
				pass

## Legacy item_requested now opens the backpack instead of applying a one-shot heal.
func _on_item() -> void:
	if _combat_over:
		return
	if hud != null and hud.has_method("open_backpack"):
		hud.open_backpack()

func _on_rest() -> void:
	if _combat_over or current_unit == null or not current_unit.is_ally:
		return
	if current_unit.state != KnockoutSystem.State.ACTIVE:
		return
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if economy == null or status == null:
		return
	var heal_power := float(_derived(_current_id).get("heal_power", 1.0))
	var result := economy.rest(status, heal_power)
	if not bool(result.get("performed", false)):
		_set_status("Отдых доступен только до первого действия в ходу")
		return
	_set_status(
		"Отдых: +%d ХП, +%d Энергии (ход завершён)" % [
			int(result.get("healed", 0)), int(result.get("energy_restored", 0))
		],
		1500
	)
	_finish_turn()

func _on_revive() -> void:
	if _combat_over or current_unit == null or not current_unit.is_ally:
		return
	if current_unit.state != KnockoutSystem.State.ACTIVE:
		return
	var target := _find_adjacent_ko_ally(current_unit)
	if target == null:
		_set_status("Рядом нет союзника в нокауте")
		return
	if not revive_unit(target.unit_id, config.knockout_revive_hp):
		return
	_finish_turn()

func _on_end_turn() -> void:
	_finish_turn()

func _on_surrender_confirmed() -> void:
	var economy: TurnEconomy = economies.get(_current_id)
	if economy != null:
		economy.confirm_surrender()
	_set_status("Сдался — провал вылазки")
	_end_combat(false)

func _on_party_member_requested(unit_id: String) -> void:
	var unit: GridUnit = _unit_by_id.get(unit_id)
	if unit == null or not unit.is_ally:
		return
	if unit.state == KnockoutSystem.State.KNOCKED_OUT:
		_set_status("%s в нокауте" % unit.display_name)
		return
	if unit != current_unit:
		_set_status("Сейчас ходит: %s" % (current_unit.display_name if current_unit != null else "—"))
		return
	_select_unit(unit)

func _on_quick_item(index: int) -> void:
	_use_item(index)

func _on_backpack_item(index: int) -> void:
	if _use_item(index) and hud != null and hud.has_method("close_backpack"):
		hud.close_backpack()

## Shared by quick items and the backpack modal; consumes expedition inventory.
func _use_item(index: int) -> bool:
	if not _can_control_actor() or index < 0 or index >= quick_items.size():
		return false
	var item: Dictionary = quick_items[index]
	if int(item.get("count", 0)) <= 0:
		_set_status("Расходник закончился")
		return false
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	if economy == null or status == null:
		return false
	if not economy.can_use_item():
		_set_status("Скрытый ОД на предмет уже потрачен")
		return false
	var item_id := String(item.get("id", ""))
	if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
		if not GameState.consume_consumable(item_id):
			item["count"] = 0
			_refresh_all()
			_set_status("Расходник закончился")
			return false
	if not economy.spend_item():
		if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
			GameState.add_consumable(item_id, 1)
		_set_status("Скрытый ОД на предмет уже потрачен")
		return false
	var healed := 0
	var restored := 0
	if int(item.get("heal", 0)) > 0:
		var result := status.apply_heal_hp(float(item.get("heal", 0)), economy.max_hp - economy.hp)
		if not bool(result.get("blocked", false)):
			healed = economy.restore_hp(roundi(float(result.get("healed", 0.0))))
	if int(item.get("energy", 0)) > 0:
		var energy_result := status.apply_heal_energy(
			float(item.get("energy", 0)), economy.max_energy - economy.energy
		)
		restored = economy.restore_energy(roundi(float(energy_result.get("restored", 0.0))))
	if _current_id == "artem":
		var bonus := SignatureMechanics.artem_drink_bonus(config, bool(item.get("is_drink", false)))
		if float(bonus.get("shield", 0.0)) > 0.0:
			status.add_shield(float(bonus["shield"]), 2, "artem_drink")
	if battle_mode == "EXPEDITION" and has_node("/root/GameState"):
		item["count"] = int(GameState.consumables.get(item_id, 0))
	else:
		item["count"] = int(item.get("count", 0)) - 1
	var gained: Array[String] = []
	if healed > 0:
		gained.append("+%d ХП" % healed)
	if restored > 0:
		gained.append("+%d Энергии" % restored)
	if gained.is_empty():
		gained.append("эффект применён")
	_set_status("Расходник «%s»: %s" % [
		String(item.get("name", "")), ", ".join(gained)
	], 1500)
	_refresh_all()
	return true

func _on_inspect_toggled(enabled: bool) -> void:
	inspect_mode = enabled
	_set_status("Инспект включён" if enabled else "Инспект выключен", 1200)
	queue_redraw()

func _on_auto_toggled(enabled: bool) -> void:
	auto_mode = enabled
	_set_status("Автобой включён" if enabled else "Автобой выключен", 1200)
	if first_controlled_turn():
		_schedule_auto_end(0.7)

func _on_speed_cycled(multiplier: int) -> void:
	speed_multiplier = clampi(multiplier, 1, 3)
	Engine.time_scale = float(speed_multiplier)
	_set_status("Скорость боя x%d" % speed_multiplier, 1200)

func _on_team_preset_requested() -> void:
	team_preset = (team_preset + 1) % TEAM_PRESETS.size()
	_setup_battlefield()
	_start_combat()
	_set_status("Состав: %s" % String(TEAM_PRESETS[team_preset]["name"]), 1800)

func first_controlled_turn() -> bool:
	return (
		not _combat_over and current_unit != null and current_unit.is_ally
		and current_unit.state == KnockoutSystem.State.ACTIVE
	)

# --- Ввод --------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var press := event as InputEventMouseButton
		if hud != null and hud.is_pointer_over_ui(press.position):
			return
		if press.pressed and press.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom(1)
			return
		if press.pressed and press.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom(-1)
			return
		if press.button_index == MOUSE_BUTTON_RIGHT or press.button_index == MOUSE_BUTTON_MIDDLE:
			if press.pressed:
				_pan_button = press.button_index
				_pan_last = press.position
			elif _pan_button == press.button_index:
				_pan_button = -1
			return
		if press.button_index != MOUSE_BUTTON_LEFT or not press.pressed:
			return
		if Time.get_ticks_msec() - _last_touch_msec < 250:
			return
		_handle_pointer(_screen_to_world(press.position))
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _pan_button != -1:
			var bit := 1 << (_pan_button - 1)
			if (motion.button_mask & bit) != 0:
				_pan_by(motion.relative)
				return
			_pan_button = -1
		if Time.get_ticks_msec() - _last_touch_msec < 250:
			return
		_handle_hover(_screen_to_world(motion.position))
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_last_touch_msec = Time.get_ticks_msec()
		if touch.pressed:
			_touch_start = touch.position
			_touch_last = touch.position
			_touch_dragging = false
			_touch_over_ui = hud != null and hud.is_pointer_over_ui(touch.position)
		else:
			if not _touch_dragging and not _touch_over_ui:
				_handle_pointer(_screen_to_world(touch.position))
			_touch_dragging = false
			_touch_over_ui = false
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_last_touch_msec = Time.get_ticks_msec()
		if _touch_over_ui:
			return
		if _touch_start.distance_to(drag.position) > 8.0:
			_touch_dragging = true
		if _touch_dragging:
			_pan_by(drag.position - _touch_last)
		_touch_last = drag.position

func _handle_pointer(pos: Vector2) -> void:
	if _is_moving or _combat_over or hud == null or hud.is_pointer_over_ui(pos):
		return
	var unit := _unit_at_screen(pos)
	if targeting_mode != TARGETING_NONE:
		if unit == null:
			_clear_targeting()
			_set_status("Прицеливание отменено")
			return
		if targeting_units.has(unit):
			if targeting_mode == TARGETING_BASIC:
				_perform_basic_attack(unit)
			elif targeting_mode == TARGETING_ULTIMATE:
				_cast_ultimate(unit)
			else:
				_cast_skill(_current_skill(targeting_slot), unit)
			return
		var skill := _current_skill(targeting_slot) if targeting_mode == TARGETING_SKILL else null
		if targeting_mode == TARGETING_ULTIMATE:
			skill = _current_ultimate()
		var reason := _target_invalid_reason(unit, skill)
		_set_status(reason if reason != "" else "Цель недоступна")
		return
	if unit != null:
		if unit.state == KnockoutSystem.State.KNOCKED_OUT:
			_set_status("%s в нокауте. Подойдите и нажмите «Поднять»" % unit.display_name)
			_select_enemy(unit)
			return
		if unit.is_ally:
			if current_unit != null and unit == current_unit:
				_select_unit(unit)
			else:
				_set_status("Сейчас ходит: %s" % (current_unit.display_name if current_unit != null else "—"))
		elif current_unit != null and current_unit.is_ally:
			_select_enemy(unit)
		return
	var cell := grid.world_to_grid(pos)
	if selected_unit != null and selected_unit == current_unit and reachable.has(cell):
		_move_selected(cell)
	elif selected_enemy != null:
		_clear_target_selection()

func _handle_hover(pos: Vector2) -> void:
	if _is_moving or _combat_over or hud == null or hud.is_pointer_over_ui(pos):
		return
	if targeting_mode != TARGETING_NONE:
		return
	if current_unit == null or not current_unit.is_ally or selected_unit != current_unit:
		return
	if current_unit.state != KnockoutSystem.State.ACTIVE:
		return
	var unit := _unit_at_screen(pos)
	if unit != null and not unit.is_ally:
		if selected_enemy == null:
			_preview_attack(unit.cell, false)
	else:
		if selected_enemy == null:
			_clear_los_preview()

func _clear_target_selection() -> void:
	if selected_enemy != null:
		selected_enemy.set_selected(false)
	selected_enemy = null
	_clear_los_preview()
	_refresh_actions()
	queue_redraw()

func _select_unit(unit: GridUnit) -> void:
	if unit.state != KnockoutSystem.State.ACTIVE:
		return
	if targeting_mode != TARGETING_NONE:
		targeting_mode = TARGETING_NONE
		targeting_slot = -1
		targeting_units.clear()
		targeting_cells.clear()
		if hud != null:
			hud.set_targeting(false, -1, "")
	if selected_enemy != null:
		selected_enemy.set_selected(false)
		selected_enemy = null
		_clear_los_preview()
	if selected_unit != null:
		selected_unit.set_selected(false)
	selected_unit = unit
	unit.set_selected(true)
	reachable.clear()
	var status: StatusManager = statuses.get(unit.unit_id)
	var economy: TurnEconomy = economies.get(unit.unit_id)
	if status != null and economy != null and economy.can_move() and not status.is_action_blocked():
		reachable = GridPathfinder.get_reachable_cells(
			grid, unit.cell, status.get_move_range(unit.move_range)
		)
	if hud != null:
		hud.set_selection("Выбран: %s · клеток для шага: %d" % [unit.display_name, reachable.size()])
	_refresh_actions()
	queue_redraw()

func _preview_attack(cell: Vector2i, commit: bool) -> void:
	var target := _unit_at(cell)
	if target == null or target.is_ally or selected_unit == null:
		return
	_los_target = cell
	_los_blocker = LineOfSight.get_blocking_cell(grid, selected_unit.cell, cell)
	_los_ok = _los_blocker == GridModel.NO_CELL
	var distance := _distance(selected_unit.cell, cell)
	var angle := LineOfSight.get_attack_direction(selected_unit.cell, cell, target.facing)
	if commit:
		var facing := GridModel.facing_toward(selected_unit.cell, cell)
		selected_unit.facing = facing
		grid.set_unit(selected_unit.cell, facing, true, selected_unit.state)
		selected_unit.queue_redraw()
	if hud != null:
		var names := ["FRONT", "SIDE", "BACK"]
		hud.set_attack_info(distance, _los_ok, names[int(angle)], _los_blocker)
	_refresh_actions()
	queue_redraw()

func _clear_los_preview() -> void:
	_los_target = GridModel.NO_CELL
	_los_blocker = GridModel.NO_CELL
	_los_ok = false
	if hud != null:
		hud.set_attack_info(-1, false, "", GridModel.NO_CELL)
	queue_redraw()

func _move_selected(to_cell: Vector2i) -> void:
	var economy: TurnEconomy = economies.get(_current_id)
	if economy == null or not economy.can_move():
		_set_status("ОД на перемещение уже потрачены")
		return
	if selected_unit == null or selected_unit.state != KnockoutSystem.State.ACTIVE:
		return
	var path := GridPathfinder.find_path(grid, selected_unit.cell, to_cell)
	if path.is_empty():
		return
	economy.spend_move()
	_is_moving = true
	_move_origin = selected_unit.cell
	grid.remove_unit(_move_origin)
	reachable.clear()
	_clear_los_preview()
	selected_unit.set_moving(true)
	var tween := create_tween()
	for step in path:
		tween.tween_property(selected_unit, "position", grid.grid_to_world(step) + UNIT_OFFSET, 0.1)
	await tween.finished
	selected_unit.set_moving(false)
	_finish_move(to_cell)

func _finish_move(to_cell: Vector2i) -> void:
	var facing := GridModel.facing_toward(_move_origin, to_cell)
	selected_unit.cell = to_cell
	selected_unit.facing = facing
	selected_unit.position = grid.grid_to_world(to_cell) + UNIT_OFFSET
	grid.set_unit(to_cell, facing, selected_unit.is_ally, selected_unit.state)
	selected_unit.queue_redraw()
	_is_moving = false
	EventBus.unit_moved.emit(
		selected_unit.unit_id, _move_origin.x, _move_origin.y, to_cell.x, to_cell.y
	)
	_select_unit(selected_unit)
	_refresh_all()

# --- HUD ---------------------------------------------------------------------

func _refresh_all() -> void:
	for unit in units:
		_refresh_unit_visual(unit)
	_refresh_timeline()
	_refresh_actions()
	queue_redraw()

func _refresh_unit_visual(unit: GridUnit) -> void:
	var economy: TurnEconomy = economies.get(unit.unit_id)
	var status: StatusManager = statuses.get(unit.unit_id)
	if economy != null:
		unit.hp_ratio = float(economy.hp) / float(maxi(1, economy.max_hp))
		unit.energy_ratio = float(economy.energy) / float(maxi(1, economy.max_energy))
		if status != null:
			unit.shield_ratio = status.get_total_shield() / float(maxi(1, economy.max_hp))
	if status != null:
		var colors: Array[Color] = []
		for category in status.get_active_categories():
			colors.append(StatusEffectData.category_color(category))
		unit.status_colors = colors
	unit.set_state(unit.state, unit.ko_bar)
	unit.set_active(unit == current_unit and unit.state == KnockoutSystem.State.ACTIVE)
	unit.queue_redraw()

func _refresh_timeline() -> void:
	if hud == null:
		return
	var entries: Array = []
	for id in initiative.predict_timeline(config.timeline_preview_count):
		var unit: GridUnit = _unit_by_id.get(id)
		if unit == null:
			continue
		entries.append({
			"id": id,
			"name": unit.display_name,
			"is_ally": unit.is_ally,
			"is_active": id == _current_id,
		})
	hud.set_timeline(entries)
	if current_unit != null:
		hud.set_actor(current_unit.display_name, current_unit.is_ally, current_unit.unit_id)
	else:
		hud.set_actor("—", true)

func _refresh_party() -> void:
	if hud == null or not hud.has_method("set_party"):
		return
	var cards: Array = []
	for unit in units:
		if not unit.is_ally:
			continue
		var economy: TurnEconomy = economies.get(unit.unit_id)
		var status: StatusManager = statuses.get(unit.unit_id)
		var status_colors: Array = []
		if status != null:
			for value in status.get_active_categories():
				status_colors.append(StatusEffectData.category_color(int(value)))
		cards.append({
			"id": unit.unit_id,
			"name": unit.display_name,
			"hp": economy.hp if economy != null else 0,
			"max_hp": economy.max_hp if economy != null else 1,
			"energy": economy.energy if economy != null else 0,
			"max_energy": economy.max_energy if economy != null else 1,
			"ultimate": economy.ultimate.get_percent() if economy != null else 0,
			"ko_bar": unit.ko_bar,
			"state": int(unit.state),
			"is_active": unit == current_unit,
			"statuses": status.get_effect_ids() if status != null else [],
			"status_colors": status_colors,
			"passive_id": unit.character.passive_id if unit.character != null else "",
			"passive_name": unit.character.passive_name if unit.character != null else "",
			"passive_description": unit.character.passive_description if unit.character != null else "",
		})
	hud.set_party(cards)

func _refresh_quick_items() -> void:
	if hud == null or not hud.has_method("set_quick_items"):
		return
	var active_ally := _can_control_actor()
	var economy: TurnEconomy = economies.get(_current_id)
	var entries: Array = []
	for item in quick_items:
		var item_id := String(item.get("id", ""))
		entries.append({
			"id": item_id,
			"icon": _item_icon_id(item_id),
			"name": String(item.get("name", "Предмет")),
			"count": int(item.get("count", 0)),
			"description": String(item.get("description", "Расходник")),
			"available": (
				active_ally and int(item.get("count", 0)) > 0
				and economy != null and economy.can_use_item()
			),
		})
	hud.set_quick_items(entries)

const EFFECT_LABELS: Dictionary = {
	"BURN": "Горение", "POISON": "Яд", "TOXICITY": "Отравление", "BLEED": "Кровотечение",
	"HEAL": "Лечение", "GROUP_HEAL": "Лечение группы", "SHIELD": "Щит",
	"CLEANSE_DOT": "Снятие DoT", "CLEANSE_ALL": "Очищение", "DISPEL_BUFF": "Снятие бафов",
	"REVIVE": "Подъём из нокаута", "STUN": "Оглушение", "SLOW": "Замедление",
	"FREEZE": "Заморозка", "ROOT": "Обездвиживание", "SILENCE": "Безмолвие",
	"FEAR": "Страх", "SLEEP": "Сон", "SHIELD_BREAK": "Пробитие щита",
	"ENERGY_RESTORE": "Энергия", "ATTACK_UP": "Атака +", "ATTACK_DOWN": "Атака -",
	"ACCURACY_DOWN": "Точность -", "RESIST_UP": "Сопр. +", "RESIST_DOWN": "Сопр. -",
	"EVASION_UP": "Уклонение +", "CRIT_UP": "Крит +", "HASTE": "Инициатива +",
	"CONTROL_RESIST": "Уст. к контролю +", "PENETRATION": "Пробитие +",
	"VULNERABILITY": "Уязвимость +", "BUFF_SUPPRESSION": "Подавление бафов",
	"SELF_HP_COST": "Своё ХП -", "AP_BONUS": "Доп. ОД", "MAX_ROLL": "Макс. бросок",
}

func _effect_strength(value: float) -> String:
	if absf(value) <= 1.0001:
		return "%d%%" % roundi(absf(value) * 100.0)
	return str(roundi(absf(value)))

func _skill_icon_id(skill: SkillData) -> String:
	if skill == null:
		return "skill_melee"
	if skill.targets_allies:
		return "skill_support"
	for effect in skill.effects:
		if typeof(effect) == TYPE_DICTIONARY:
			var id := String(effect.get("id", "")).to_upper()
			if ["STUN", "SLOW", "FREEZE", "ROOT", "SILENCE", "FEAR", "SLEEP", "DISPEL_BUFF"].has(id):
				return "skill_control"
	return "skill_melee" if skill.is_melee else "skill_ranged"

func _item_icon_id(item_id: String) -> String:
	match item_id:
		"food_shaurma":
			return "item_food"
		"drink_energy":
			return "item_drink"
		"medkit":
			return "item_medkit"
	return "item_backpack"

func _describe_skill(skill: SkillData) -> String:
	if skill == null:
		return "Способность недоступна"
	var target := "враг"
	if skill.targets_all_enemies:
		target = "все враги"
	elif skill.targets_allies:
		target = "союзник"
	var parts: Array[String] = ["Цель: %s · дальность %d" % [target, skill.range]]
	if skill.damage > 0:
		var hits := maxi(1, skill.hits)
		parts.append("Урон %d%s" % [skill.damage * hits, " (%d удара)" % hits if hits > 1 else ""])
	var effects: Array[String] = []
	for effect in skill.effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		var id := String(effect.get("id", "")).to_upper()
		if not EFFECT_LABELS.has(id):
			continue
		var label := String(EFFECT_LABELS[id])
		var strength := float(effect.get("strength", 0.0))
		if strength != 0.0:
			label += " " + _effect_strength(strength)
		var duration := int(effect.get("duration", 0))
		if duration > 0:
			label += "/%d хода" % duration
		effects.append(label)
	if not effects.is_empty():
		parts.append(", ".join(effects))
	if skill.guaranteed_hit:
		parts.append("гарантированное попадание")
	if skill.targets_all_enemies:
		parts.append("массовое действие")
	parts.append("Энергия: %d" % skill.energy_cost)
	return " · ".join(parts)

func _refresh_actions() -> void:
	if hud == null:
		return
	var economy: TurnEconomy = economies.get(_current_id)
	var status: StatusManager = statuses.get(_current_id)
	var active_ally := (
		current_unit != null
		and current_unit.is_ally
		and current_unit.state == KnockoutSystem.State.ACTIVE
	)
	var can_attack := (
		active_ally and economy != null and status != null
		and economy.can_take_action() and not status.is_action_blocked()
	)
	var skills: Array = skills_by_unit.get(_current_id, [])
	var skill_slots: Array = []
	var skill_available: Array = []
	for index in range(4):
		var skill: SkillData = skills[index] if index < skills.size() else null
		var available := (
			active_ally and skill != null and economy != null and status != null
			and status.can_use_ability()
			and economy.can_take_action(status.get_ability_cost(skill.energy_cost))
		)
		skill_available.append(available)
		skill_slots.append({
			"name": skill.display_name if skill != null else "—",
			"short_name": skill.short_name if skill != null and skill.short_name != "" else (
				skill.display_name if skill != null else "—"
			),
			"cost": skill.energy_cost if skill != null else 0,
			"available": available,
			"active": targeting_mode == TARGETING_SKILL and targeting_slot == index,
			"target_allies": skill.targets_allies if skill != null else false,
			"target_type": (
				"союзник" if skill != null and skill.targets_allies
				else "все враги" if skill != null and skill.targets_all_enemies
				else "враг"
			),
			"range": skill.range if skill != null else 0,
			"description": _describe_skill(skill),
			"icon": _skill_icon_id(skill),
		})
	var can_item := (
		active_ally and economy != null and economy.can_use_item()
		and status != null and not status.is_action_blocked()
	)
	var can_rest := (
		active_ally and economy != null and economy.can_rest()
		and status != null and not status.is_action_blocked()
	)
	var can_revive := (
		active_ally and current_unit != null
		and _find_adjacent_ko_ally(current_unit) != null
	)
	hud.set_skill_slots(skill_slots)
	hud.set_action_state({
		"can_attack": can_attack,
		"can_skill": skill_available.has(true),
		"can_item": can_item,
		"can_rest": can_rest,
		"can_revive": can_revive,
		"can_end": active_ally and economy != null and economy.turn_active,
		"can_surrender": active_ally and economy != null and economy.turn_active,
		"can_ultimate": (
			active_ally and economy != null and status != null
			and economy.can_use_ultimate() and not status.is_action_blocked()
		),
		"skill_available": skill_available,
		"attack_active": targeting_mode == TARGETING_BASIC,
		"targeting_active": targeting_mode != TARGETING_NONE,
		"targeting_slot": targeting_slot,
	})
	var ultimate := _current_ultimate()
	hud.set_ultimate_state({
		"name": ultimate.display_name if ultimate != null else "Ульта",
		"short_name": ultimate.short_name if ultimate != null and ultimate.short_name != "" else (
			ultimate.display_name if ultimate != null else "Ульта"
		),
		"charge": economy.ultimate.get_percent() if economy != null else 0,
		"available": (
			active_ally and economy != null and status != null
			and economy.can_use_ultimate() and not status.is_action_blocked()
		),
		"active": targeting_mode == TARGETING_ULTIMATE,
	})
	hud.set_team_preset("Отряд %d" % (team_preset + 1))
	_refresh_party()
	_refresh_quick_items()
	if OS.has_feature("web"):
		_publish_web_debug()

func _distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

func _unit_at(cell: Vector2i) -> GridUnit:
	if cell == GridModel.NO_CELL:
		return null
	for unit in units:
		if unit.cell == cell:
			return unit
	return null

## Клик по верхней части спрайта должен попадать в юнита, а не в соседнюю клетку.
func _unit_at_screen(pos: Vector2) -> GridUnit:
	# Сначала логическая клетка: клик по центру ромба не должен перекрываться
	# высоким спрайтом соседа. Верхняя часть спрайта и имя проверяются ниже.
	var cell := grid.world_to_grid(pos)
	if grid.in_bounds(cell):
		var direct := _unit_at(cell)
		if direct != null:
			return direct
	var best: GridUnit = null
	var best_distance := INF
	for unit in units:
		if unit.state == KnockoutSystem.State.FINISHED:
			continue
		var unit_scale := unit.visual_scale
		var left := unit.position.x - 32.0 * unit_scale
		var right := unit.position.x + 32.0 * unit_scale
		var top := unit.position.y - 66.0 * unit_scale
		var bottom := unit.position.y + 18.0 * unit_scale
		if pos.x < left or pos.x > right or pos.y < top or pos.y > bottom:
			continue
		var center := unit.position + Vector2(0.0, -22.0 * unit_scale)
		var distance := pos.distance_squared_to(center)
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best

func _set_status(message: String, hold_msec: int = 0) -> void:
	if hold_msec > 0:
		_status_hold_until = Time.get_ticks_msec() + hold_msec
	elif Time.get_ticks_msec() < _status_hold_until:
		return
	if hud != null:
		hud.set_status(message)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__dymok_status = " + JSON.stringify(message))

func _publish_web_debug_deferred() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_publish_web_debug()

func _publish_web_debug() -> void:
	if not OS.has_feature("web") or hud == null:
		return
	var scale := _web_css_scale()
	var rects: Dictionary = hud.get_debug_rects()
	for key in rects:
		if rects[key] is Dictionary:
			var item: Dictionary = rects[key]
			for axis in ["x", "y", "w", "h"]:
				if item.has(axis):
					item[axis] = float(item[axis]) * (scale.x if axis in ["x", "w"] else scale.y)
	var viewport_size := get_viewport().get_visible_rect().size
	var window_size := DisplayServer.window_get_size()
	rects["viewport"] = {"w": viewport_size.x, "h": viewport_size.y}
	rects["window"] = {"w": window_size.x, "h": window_size.y}
	rects["css_scale"] = {"x": scale.x, "y": scale.y}
	rects["layout"] = hud.get_debug_layout()
	if hud.has_method("get_debug_party"):
		rects["party_debug"] = hud.get_debug_party()
	if hud.has_method("get_debug_timeline"):
		rects["timeline_debug"] = hud.get_debug_timeline()
	rects["current_id"] = _current_id
	rects["team_preset_index"] = team_preset
	var foreground_cells: Array = []
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			if grid.is_foreground_occluder(cell):
				foreground_cells.append({
					"x": x, "y": y,
					"blocks_movement": grid.blocks_movement(cell),
					"blocks_los": grid.blocks_los(cell),
				})
	rects["foreground_cells"] = foreground_cells
	rects["grid"] = {"w": grid.width, "h": grid.height,
		"tile_w": grid.tile_width, "tile_h": grid.tile_height}
	rects["quick_items"] = quick_items.duplicate(true)
	rects["auto_mode"] = auto_mode
	rects["inspect_mode"] = inspect_mode
	rects["speed_multiplier"] = speed_multiplier
	rects["targeting"] = {
		"mode": targeting_mode,
		"slot": targeting_slot,
		"selected_enemy": selected_enemy.unit_id if selected_enemy != null else "",
		"valid_targets": targeting_units.size(),
	}
	var canvas := get_viewport().get_canvas_transform()
	var debug_units: Array = []
	for unit in units:
		var economy: TurnEconomy = economies.get(unit.unit_id)
		var screen_pos := canvas * unit.position
		var screen_head := canvas * (unit.position + Vector2(0.0, -20.0 * unit.visual_scale))
		debug_units.append({
			"id": unit.unit_id,
			"name": unit.display_name,
			"is_ally": unit.is_ally,
			"x": unit.cell.x,
			"y": unit.cell.y,
			"hp": economy.hp if economy != null else 0,
			"max_hp": economy.max_hp if economy != null else 0,
			"energy": economy.energy if economy != null else 0,
			"ultimate": economy.ultimate.get_percent() if economy != null else 0,
			"state": unit.state,
			"ko_bar": unit.ko_bar,
			"selected": unit._selected,
			"screen_x": screen_pos.x * scale.x,
			"screen_y": screen_head.y * scale.y,
			"visual_scale": unit.visual_scale,
		})
	rects["units"] = debug_units
	if camera != null:
		rects["camera"] = {
			"zoom": camera.zoom.x,
			"world_x": camera.position.x,
			"world_y": camera.position.y,
			"min_zoom": ZOOM_MIN,
			"max_zoom": ZOOM_MAX,
		}
	rects["skills"] = []
	var current_skills: Array = skills_by_unit.get(_current_id, [])
	for skill in current_skills:
		rects["skills"].append({
			"id": skill.id,
			"name": skill.display_name,
			"cost": skill.energy_cost,
			"range": skill.range,
			"damage": skill.damage,
			"target_allies": skill.targets_allies,
			"description": _describe_skill(skill),
		})
	JavaScriptBridge.eval("window.__dymok_ui = " + JSON.stringify(rects))

func _web_css_scale() -> Vector2:
	var viewport_size := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / viewport_size.x, ch / viewport_size.y)

# --- Сохранение --------------------------------------------------------------

func _build_save_data() -> Dictionary:
	var cells: Array = []
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			var value := int(grid.get_cell(cell))
			if value != int(GridModel.CellType.EMPTY):
				cells.append({"x": x, "y": y, "type": value})
	var unit_data: Array = []
	for unit in units:
		var economy: TurnEconomy = economies.get(unit.unit_id)
		unit_data.append({
			"id": unit.unit_id,
			"x": unit.cell.x,
			"y": unit.cell.y,
			"facing": int(unit.facing),
			"hp": economy.hp if economy != null else 1,
			"energy": economy.energy if economy != null else 0,
			"state": unit.state,
			"ko_bar": unit.ko_bar,
			"ultimate": economy.ultimate.to_dict() if economy != null else {"charge": 0.0},
		})
	return {
		"cells": cells,
		"units": unit_data,
		"team_preset": team_preset,
		"quick_items": quick_items.duplicate(true),
	}

func _apply_save_data(data: Dictionary) -> void:
	team_preset = clampi(int(data.get("team_preset", 0)), 0, TEAM_PRESETS.size() - 1)
	var saved_items: Variant = data.get("quick_items", [])
	if typeof(saved_items) == TYPE_ARRAY and not saved_items.is_empty():
		quick_items = saved_items.duplicate(true)
	_setup_battlefield()
	for unit in units:
		grid.remove_unit(unit.cell)
	var cell_entries: Array = data.get("cells", [])
	for entry in cell_entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var cell := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		var value := int(entry.get("type", -1))
		if grid.in_bounds(cell) and value > 0 and value <= int(GridModel.CellType.UNIT):
			grid.set_cell(cell, value)
	var unit_entries: Array = data.get("units", [])
	for entry in unit_entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var unit_id := String(entry.get("id", ""))
		var cell := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		var found: GridUnit = _unit_by_id.get(unit_id)
		if found == null or not grid.in_bounds(cell):
			continue
		grid.set_cell(cell, GridModel.CellType.EMPTY)
		found.cell = cell
		found.facing = clampi(int(entry.get("facing", 1)), 0, 3)
		found.position = grid.grid_to_world(cell) + UNIT_OFFSET
		found.state = clampi(int(entry.get("state", 0)), 0, 2)
		found.ko_bar = clampi(int(entry.get("ko_bar", 0)), 0, config.knockout_bar_max)
		found.set_state(found.state, found.ko_bar)
		found.queue_redraw()
		grid.set_unit(cell, found.facing, found.is_ally, found.state)
		var economy: TurnEconomy = economies.get(unit_id)
		if economy != null:
			if entry.has("hp"):
				economy.hp = clampi(int(entry.get("hp", economy.hp)), 0, economy.max_hp)
			if entry.has("energy"):
				economy.energy = clampi(int(entry.get("energy", economy.energy)), 0, economy.max_energy)
			if entry.has("ultimate") and typeof(entry["ultimate"]) == TYPE_DICTIONARY:
				economy.ultimate.from_dict(entry["ultimate"])
	_start_combat()

func _on_save() -> void:
	var ok := SaveManager.save_data(_build_save_data())
	_set_status("Сохранено: слот 1" if ok else "Ошибка сохранения", 1500)
	EventBus.save_status_changed.emit(_status_text())

func _on_load() -> void:
	var data: Dictionary = SaveManager.load_data()
	if data.is_empty():
		_set_status("Нет сохранения или файл повреждён", 2000)
		return
	_apply_save_data(data)
	_set_status("Загружено: слот 1", 2000)

func _on_reset() -> void:
	if hud != null:
		hud.hide_result()
	_setup_battlefield()
	_start_combat()
	_set_status("Сцена сброшена", 1500)

func _status_text() -> String:
	return "Сохранено: слот 1"

# --- Отрисовка ---------------------------------------------------------------

func _diamond(cell: Vector2i) -> PackedVector2Array:
	var center := grid.grid_to_world(cell)
	return PackedVector2Array([
		center + Vector2(0, -grid.tile_height * 0.5),
		center + Vector2(grid.tile_width * 0.5, 0),
		center + Vector2(0, grid.tile_height * 0.5),
		center + Vector2(-grid.tile_width * 0.5, 0),
	])

func _cell_color(cell: Vector2i) -> Color:
	match grid.get_cell(cell):
		GridModel.CellType.WALL:
			return Color(0.13, 0.13, 0.14, 0.88)
		GridModel.CellType.LOW_OBSTACLE:
			return Color(0.31, 0.25, 0.16, 0.78)
		GridModel.CellType.HIGH_OBSTACLE:
			return Color(0.31, 0.17, 0.17, 0.84)
		GridModel.CellType.PIT:
			return Color(0.02, 0.03, 0.04, 0.90)
		_:
			var shade := (
				Color(0.055, 0.075, 0.085, 0.52)
				if (cell.x + cell.y) % 2 == 0
				else Color(0.085, 0.10, 0.11, 0.50)
			)
			if (cell.x * 3 + cell.y * 7) % 11 == 0:
				shade = shade.lightened(0.05)
			return shade

func _draw() -> void:
	if grid == null:
		return
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			var points := _diamond(cell)
			draw_colored_polygon(points, _cell_color(cell))
			var border := PackedVector2Array(points)
			border.append(points[0])
			draw_polyline(border, Color(0.015, 0.02, 0.025, 0.72), 1.0)
			if grid.get_cell(cell) == GridModel.CellType.PIT:
				var grate := Color(0.22, 0.25, 0.26, 0.50)
				draw_line(points[0], points[2], grate, 1.0)
				draw_line(points[1], points[3], grate, 1.0)
			if inspect_mode:
				var center := grid.grid_to_world(cell)
				draw_string(
					ThemeDB.fallback_font,
					center + Vector2(-12, 4),
					"%d,%d" % [x, y],
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					maxi(8, roundi(11.0 * (1.6 if _mobile else 1.0))),
					Color(0.82, 0.88, 1.0, 0.86)
				)

	for cell in reachable:
		var cell_diamond := _diamond(cell)
		draw_colored_polygon(cell_diamond, Color(0.22, 0.42, 0.44, 0.44))
		cell_diamond.append(cell_diamond[0])
		draw_polyline(cell_diamond, Color(0.62, 0.84, 0.78, 0.92), 1.5)
	if targeting_mode != TARGETING_NONE:
		var skill := _current_skill(targeting_slot) if targeting_mode == TARGETING_SKILL else null
		var support := skill != null and skill.targets_allies
		for cell in targeting_cells:
			draw_colored_polygon(
				_diamond(cell),
				Color(0.25, 0.95, 0.45, 0.34) if support else Color(1.0, 0.22, 0.20, 0.38)
			)
			var target_outline := PackedVector2Array(_diamond(cell))
			target_outline.append(target_outline[0])
			draw_polyline(
				target_outline,
				Color(0.45, 1.0, 0.65, 0.95) if support else Color(1.0, 0.38, 0.30, 0.95),
				2.5
			)
	if selected_unit != null:
		var outline := PackedVector2Array(_diamond(selected_unit.cell))
		outline.append(outline[0])
		draw_polyline(outline, Color(0.05, 0.10, 0.16, 0.85), 4.0)
		draw_polyline(outline, Color(0.45, 0.85, 1.0), 2.5)
	if selected_enemy != null:
		var enemy_outline := PackedVector2Array(_diamond(selected_enemy.cell))
		enemy_outline.append(enemy_outline[0])
		draw_polyline(enemy_outline, Color(0.06, 0.05, 0.08, 0.85), 4.5)
		draw_polyline(enemy_outline, Color(1.0, 0.22, 0.18), 3.0)

	var line_target := selected_enemy.cell if selected_enemy != null else _los_target
	if line_target != GridModel.NO_CELL and selected_unit != null:
		var line_color := Color(0.25, 0.95, 0.35) if _los_ok else Color(1.0, 0.25, 0.25)
		var from := grid.grid_to_world(selected_unit.cell)
		var to := grid.grid_to_world(line_target)
		draw_line(from, to, Color(0.02, 0.03, 0.05, 0.85), 6.0)
		draw_line(from, to, line_color, 3.0)
		if _los_blocker != GridModel.NO_CELL:
			draw_colored_polygon(_diamond(_los_blocker), Color(1.0, 0.20, 0.20, 0.65))
