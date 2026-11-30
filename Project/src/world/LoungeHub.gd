extends Node2D

## Clickable lounge overview: eight building zones, clear portraits, no free walking.

const ART_SCALE := 1800.0 / 1365.0
const WORLD_SIZE := Vector2(1800.0, 768.0 * ART_SCALE)
const ZONE_PORTRAITS := {
	"shop": "tanya",
	"kitchen": "vlad",
	"bar": "artem",
	"lounge": "liza",
	"vip": "ruslan",
	"computers": "ilya",
	"housekeeping": "furniture",
	"contracts": "kirill",
}

var hud: WorldHUD
var building_modal: BuildingModal
var party_modal: PartyModal
var justice_modal: JusticeModal
var zones: Array[Dictionary] = []
var _zone_panels: Dictionary = {}
var _zone_portraits: Dictionary = {}
var _zone_portrait_ids: Dictionary = {}
var _vanjilov_panel: PanelContainer
var _vanjilov_rect: Rect2 = Rect2()
var _dev_layer: CanvasLayer
var _dev_button: Button
var _active_zone: Dictionary = {}
var _active_zone_id: String = ""
var _selected_zone_id: String = ""
var _zoom: float = 1.0
var _portrait_size: float = 80.0
var _last_refresh_ms: int = 0
var _last_summary_snapshot: Dictionary = {}

func _ready() -> void:
	GameState.initialize()
	_zoom = _fit_zoom()
	_build_backdrop()
	_build_camera()
	_build_zones()
	_build_panels()
	_build_hud()
	_build_modals()
	_build_dev_button()
	if not GameState.last_summary.is_empty():
		var summary: Dictionary = GameState.last_summary
		_last_summary_snapshot = summary.duplicate(true)
		var text := "Вылазка завершена: +%d Тугриков, +%d XP" % [
			int(summary.get("tugriki", 0)), int(summary.get("xp", 0))
		]
		if not bool(summary.get("success", true)):
			text = "Провал вылазки: 30%% XP, лут сгорел. +%d XP" % int(summary.get("xp", 0))
		hud.show_toast(text, 5.0)
		GameState.last_summary = {}
	_refresh_portraits()
	queue_redraw()

func art_point(x: float, y: float) -> Vector2:
	return Vector2(x, y) * ART_SCALE

func art_rect(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(art_point(x, y), Vector2(w, h) * ART_SCALE)

func _fit_zoom() -> float:
	var view := get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return 1.0
	return maxf(0.05, minf(view.x / WORLD_SIZE.x, view.y / WORLD_SIZE.y))

func _build_backdrop() -> void:
	var rect := TextureRect.new()
	var path := "res://assets/generated/lounge_clean.png"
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

func _build_camera() -> void:
	var camera := Camera2D.new()
	camera.position = WORLD_SIZE * 0.5
	camera.zoom = Vector2(_zoom, _zoom)
	add_child(camera)
	camera.make_current()

func _build_zones() -> void:
	# Rectangles follow the actual rooms of the clean floorplan, in art pixels.
	zones = [
		{"id": "shop", "rect": art_rect(1110, 350, 230, 170), "color": Color(0.40, 0.31, 0.17)},
		{"id": "kitchen", "rect": art_rect(980, 130, 270, 110), "color": Color(0.30, 0.38, 0.23)},
		{"id": "bar", "rect": art_rect(930, 250, 170, 120), "color": Color(0.34, 0.24, 0.17)},
		{"id": "lounge", "rect": art_rect(350, 255, 320, 200), "color": Color(0.24, 0.30, 0.36)},
		{"id": "vip", "rect": art_rect(1180, 245, 160, 100), "color": Color(0.38, 0.23, 0.35)},
		{"id": "computers", "rect": art_rect(680, 300, 240, 160), "color": Color(0.21, 0.31, 0.36)},
		{"id": "housekeeping", "rect": art_rect(70, 80, 260, 180), "color": Color(0.33, 0.28, 0.19)},
		{"id": "contracts", "rect": art_rect(590, 470, 330, 180), "color": Color(0.35, 0.20, 0.18)},
	]

func _make_portrait_panel(rect: Rect2, world_size: float) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.042, 0.038, 0.94)
	style.border_color = Color(0.42, 0.33, 0.19, 0.90)
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(world_size, world_size)
	panel.position = rect.get_center() - Vector2(world_size, world_size) * 0.5
	add_child(panel)
	return panel

func _build_panels() -> void:
	var world_size := clampf(64.0 / _zoom, 72.0, 112.0)
	_portrait_size = world_size - 8.0
	for zone in zones:
		var id := String(zone["id"])
		var rect: Rect2 = zone["rect"]
		var panel := _make_portrait_panel(rect, world_size)
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(world_size - 8, world_size - 8)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(portrait)
		_zone_panels[id] = panel
		_zone_portraits[id] = portrait
	var vanjilov_rect := art_rect(1250, 312, 64, 64)
	_vanjilov_panel = _make_portrait_panel(vanjilov_rect, world_size)
	_vanjilov_rect = Rect2(_vanjilov_panel.position, Vector2(world_size, world_size))
	var portrait := PortraitView.new()
	portrait.custom_minimum_size = Vector2(world_size - 8, world_size - 8)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vanjilov_panel.add_child(portrait)
	_zone_portraits["vanjilov"] = portrait

func _refresh_portraits() -> void:
	for zone in zones:
		var id := String(zone["id"])
		var npc_id := _portrait_for(id)
		if String(_zone_portrait_ids.get(id, "")) == npc_id:
			continue
		_zone_portrait_ids[id] = npc_id
		var portrait: PortraitView = _zone_portraits[id]
		portrait.set_character(npc_id, _npc_name(id, npc_id), Color(0.76, 0.60, 0.33))
		portrait.custom_minimum_size = Vector2(_portrait_size, _portrait_size)
	var vanjilov_available := _vanjilov_available()
	_vanjilov_panel.visible = vanjilov_available
	if vanjilov_available and String(_zone_portrait_ids.get("vanjilov", "")) != "vanjilov":
		_zone_portrait_ids["vanjilov"] = "vanjilov"
		var portrait: PortraitView = _zone_portraits["vanjilov"]
		portrait.set_character("vanjilov", "Александр Ванжилов", Color(0.76, 0.60, 0.33))
		portrait.custom_minimum_size = Vector2(_portrait_size, _portrait_size)

func _portrait_for(zone_id: String) -> String:
	var assigned := GameState.get_assigned_npc(zone_id)
	if GameState.roster_by_id.has(assigned):
		return assigned
	return String(ZONE_PORTRAITS.get(zone_id, "newcomer"))

func _npc_name(zone_id: String, npc_id: String) -> String:
	if GameState.roster_by_id.has(npc_id):
		return String(GameState.roster_by_id[npc_id].display_name)
	return String(GameState.STAFF_NAMES.get(zone_id, "Свободно"))

func _build_hud() -> void:
	hud = WorldHUD.new()
	add_child(hud)
	hud.set_context("ЛАУНДЖ-БАР «ДЫМОК»", "Новосибирск · Немировича 147", false)
	hud.party_requested.connect(_on_party)
	hud.passive_requested.connect(_on_passives)
	hud.save_requested.connect(_on_save)
	hud.menu_requested.connect(func() -> void: SceneManager.goto_main_menu())
	hud.expedition_requested.connect(_on_expedition)
	if hud.has_signal("justice_requested"):
		hud.justice_requested.connect(_on_justice)

func _build_modals() -> void:
	building_modal = BuildingModal.new()
	add_child(building_modal)
	party_modal = PartyModal.new()
	add_child(party_modal)
	justice_modal = JusticeModal.new()
	add_child(justice_modal)

func _build_dev_button() -> void:
	_dev_layer = CanvasLayer.new()
	_dev_layer.layer = 20
	add_child(_dev_layer)
	_dev_button = Button.new()
	_dev_button.text = "Призвать барыгу (dev)"
	_dev_button.custom_minimum_size = Vector2(260, 44)
	_dev_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_dev_button.position = Vector2(-282, -62)
	_dev_button.pressed.connect(_on_summon_vanjilov)
	_dev_layer.add_child(_dev_button)

func _process(_delta: float) -> void:
	_update_focus()
	var now := Time.get_ticks_msec()
	if now - _last_refresh_ms > 500:
		_last_refresh_ms = now
		if hud != null:
			hud.refresh_state()
			_publish_web()
		_refresh_portraits()
	if hud != null and hud._buttons.has("expedition"):
		hud._buttons["expedition"].disabled = SceneManager.transitioning

func _update_focus() -> void:
	if hud == null:
		return
	var hovered := _zone_at(get_global_mouse_position())
	var focus := hovered
	if focus.is_empty() and not _selected_zone_id.is_empty():
		for zone in zones:
			if String(zone["id"]) == _selected_zone_id:
				focus = zone
				break
	var next_id := String(focus.get("id", ""))
	if next_id != _active_zone_id:
		_active_zone = focus
		_active_zone_id = next_id
		queue_redraw()
	var hint := _hint_for_zone(focus)
	if _vanjilov_available() and _vanjilov_rect.grow(12.0).has_point(get_global_mouse_position()):
		hint = "Ванжилов · редкий барыга · день %d" % int(GameState.hub_state.get("expedition_day", 1))
	hud.set_hint(hint)

func _hint_for_zone(zone: Dictionary) -> String:
	if zone.is_empty():
		return ""
	var id := String(zone["id"])
	var building := "Стойка Кирилла" if id == "contracts" else String(GameState.BUILDING_NAMES.get(id, id))
	var npc := String(GameState.STAFF_NAMES.get(id, "Свободно"))
	var assigned := GameState.get_assigned_npc(id)
	if GameState.roster_by_id.has(assigned):
		npc = String(GameState.roster_by_id[assigned].display_name)
	return "%s · %s · Ур. %d" % [building, npc, GameState.get_building_level(id)]

func _unhandled_input(event: InputEvent) -> void:
	var click_position := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		click_position = get_global_mouse_position()
	elif event is InputEventScreenTouch and event.pressed:
		click_position = get_canvas_transform().affine_inverse() * event.position
	else:
		if event is InputEventKey and event.pressed and event.keycode == KEY_E:
			var focus := _zone_at(get_global_mouse_position())
			if focus.is_empty() and not _selected_zone_id.is_empty():
				focus = _zone_by_id(_selected_zone_id)
			if not focus.is_empty():
				_open_building(String(focus["id"]))
		return
	if building_modal._root.visible or party_modal._root.visible or justice_modal._root.visible:
		return
	var zone := _zone_at(click_position)
	if not zone.is_empty():
		_selected_zone_id = String(zone["id"])
		_open_building(_selected_zone_id)
		queue_redraw()
		return
	if _vanjilov_available() and _vanjilov_rect.grow(12.0).has_point(click_position):
		hud.show_toast("Ванжилов: «Книга — не товар, но сегодня можно».", 4.0)
		return

func _zone_at(point: Vector2) -> Dictionary:
	for zone in zones:
		if (zone["rect"] as Rect2).has_point(point):
			return zone
	return {}

func _zone_by_id(id: String) -> Dictionary:
	for zone in zones:
		if String(zone["id"]) == id:
			return zone
	return {}

func _open_building(id: String) -> void:
	building_modal.open(id)

func _on_party() -> void:
	party_modal.open()

func _on_justice() -> void:
	justice_modal.open()

func _on_passives() -> void:
	GameState.save_game()
	SceneManager.goto_passive_tree(SceneManager.LOUNGE)

func _on_save() -> void:
	if GameState.save_game():
		hud.show_toast("Сохранено: Лаундж-бар, вылазка №%d" % int(GameState.hub_state.get("expedition_day", 1)))
	else:
		hud.show_toast("Ошибка сохранения")

func _on_expedition() -> void:
	GameState.start_expedition()
	GameState.set_expedition_position(Vector2(520, 560))
	SceneManager.goto_expedition()

func _on_summon_vanjilov() -> void:
	GameState.hub_state["expedition_day"] = 7
	hud.show_toast("Барыга Александр Ванжилов на месте. День %d." % 7)
	_refresh_portraits()
	queue_redraw()

func _vanjilov_available() -> bool:
	return GameState.is_vanjilov_available()

func _css_scale() -> Vector2:
	if not OS.has_feature("web"):
		return Vector2.ONE
	var vp := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if vp.x <= 0.0 or vp.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / vp.x, ch / vp.y)

func _publish_web() -> void:
	if not OS.has_feature("web"):
		return
	var scale := _css_scale()
	var view_center := get_viewport().get_visible_rect().size * 0.5
	var data := {
		"zones": {},
		"player": {"x": view_center.x, "y": view_center.y},
		"vanjilov": _vanjilov_available(),
		"day": int(GameState.hub_state.get("expedition_day", 1)),
		"state": GameState.to_dict(),
		"last_summary": _last_summary_snapshot,
		"overview": true,
	}
	for zone in zones:
		var id := String(zone["id"])
		var rect: Rect2 = zone["rect"]
		var screen := get_global_transform_with_canvas() * rect.get_center()
		data["zones"][id] = {
			"x": screen.x * scale.x, "y": screen.y * scale.y,
			"w": rect.size.x * _zoom * scale.x, "h": rect.size.y * _zoom * scale.y,
			"portrait": _portrait_for(id),
		}
	if _vanjilov_available():
		var vanjilov_screen := get_global_transform_with_canvas() * _vanjilov_rect.get_center()
		data["vanjilov_rect"] = {
			"x": vanjilov_screen.x * scale.x, "y": vanjilov_screen.y * scale.y,
			"w": _vanjilov_rect.size.x * _zoom * scale.x,
			"h": _vanjilov_rect.size.y * _zoom * scale.y,
		}
	if is_instance_valid(_dev_button):
		var dev_rect := _dev_button.get_global_rect()
		data["dev_button"] = {
			"x": dev_rect.get_center().x, "y": dev_rect.get_center().y,
			"w": dev_rect.size.x, "h": dev_rect.size.y,
		}
	JavaScriptBridge.eval("window.__dymok_lounge = " + JSON.stringify(data))

func _draw() -> void:
	# Calm selection frame only; names stay in the compact HUD hint.
	if _active_zone.is_empty():
		return
	var rect: Rect2 = (_active_zone["rect"] as Rect2).grow(4)
	var tint: Color = _active_zone["color"]
	var edge := Color(0.72, 0.58, 0.33, 0.62)
	draw_rect(rect, Color(tint.r, tint.g, tint.b, 0.07))
	var tick := 22.0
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
