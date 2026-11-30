extends Node2D

## Canonical lounge floorplan: room-sized click targets, readable function
## labels and a compact inspector. Portraits support navigation; they do not
## float over the furniture.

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
const ZONE_SHORT := {
	"shop": "МАГАЗИН",
	"kitchen": "КУХНЯ",
	"bar": "БАР",
	"lounge": "ЛАУНДЖ",
	"vip": "ВИП",
	"computers": "КОМПЫ",
	"housekeeping": "ХОЗБЛОК",
	"contracts": "КОНТРАКТЫ",
}

var hud: WorldHUD
var building_modal: BuildingModal
var party_modal: PartyModal
var justice_modal: JusticeModal
var zones: Array[Dictionary] = []
var _zone_panels: Dictionary = {}
var _zone_labels: Dictionary = {}
var _zone_portraits: Dictionary = {}
var _zone_portrait_ids: Dictionary = {}
var _vanjilov_panel: PanelContainer
var _vanjilov_portrait: PortraitView
var _vanjilov_rect: Rect2 = Rect2()
var _dev_layer: CanvasLayer
var _dev_button: Button
var _info_layer: CanvasLayer
var _info_card: PanelContainer
var _info_portrait: PortraitView
var _info_name: Label
var _info_detail: Label
var _info_action: Label
var _active_zone: Dictionary = {}
var _active_zone_id: String = ""
var _selected_zone_id: String = ""
var _zoom: float = 1.0
var _last_refresh_ms: int = 0
var _last_summary_snapshot: Dictionary = {}

func _ready() -> void:
	GameState.initialize()
	_zoom = _fit_zoom()
	_build_backdrop()
	_build_camera()
	_build_zones()
	_build_zone_labels()
	_build_vanjilov()
	_build_hud()
	_build_modals()
	_build_info_card()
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
	_refresh_info()
	queue_redraw()

func art_point(x: float, y: float) -> Vector2:
	return Vector2(x, y) * ART_SCALE

func art_rect(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(art_point(x, y), Vector2(w, h) * ART_SCALE)

func _fit_zoom() -> float:
	var view := get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return 1.0
	# Cover on wide mobile screens; keep the full desktop frame.
	return maxf(0.05, maxf(view.x / WORLD_SIZE.x, view.y / WORLD_SIZE.y))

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
	# The canonical floorplan is top-down. Every area is a real room seen in
	# the art; the primary rect is also the label anchor and inspector bounds.
	zones = [
		{
			"id": "shop", "rect": art_rect(0, 0, 440, 290),
			"areas": [art_rect(0, 0, 440, 290)],
			"color": Color(0.40, 0.31, 0.17), "label": art_point(220, 235),
		},
		{
			"id": "lounge", "rect": art_rect(450, 0, 600, 200),
			"areas": [art_rect(450, 0, 600, 200), art_rect(0, 620, 440, 148),
				art_rect(450, 620, 600, 148)],
			"color": Color(0.24, 0.30, 0.36), "label": art_point(750, 118),
		},
		{
			"id": "bar", "rect": art_rect(450, 200, 600, 95),
			"areas": [art_rect(450, 200, 600, 95)],
			"color": Color(0.34, 0.24, 0.17), "label": art_point(750, 245),
		},
		{
			"id": "kitchen", "rect": art_rect(0, 290, 440, 140),
			"areas": [art_rect(0, 290, 440, 140), art_rect(450, 295, 600, 95)],
			"color": Color(0.30, 0.38, 0.23), "label": art_point(220, 360),
		},
		{
			"id": "computers", "rect": art_rect(450, 390, 600, 110),
			"areas": [art_rect(450, 390, 600, 110)],
			"color": Color(0.21, 0.31, 0.36), "label": art_point(750, 455),
		},
		{
			"id": "vip", "rect": art_rect(1060, 300, 305, 320),
			"areas": [art_rect(1060, 300, 305, 320), art_rect(1060, 0, 305, 300)],
			"color": Color(0.38, 0.23, 0.35), "label": art_point(1210, 330),
		},
		{
			"id": "housekeeping", "rect": art_rect(0, 430, 440, 190),
			"areas": [art_rect(0, 430, 440, 190)],
			"color": Color(0.33, 0.28, 0.19), "label": art_point(220, 470),
		},
		{
			"id": "contracts", "rect": art_rect(450, 500, 600, 120),
			"areas": [art_rect(450, 500, 600, 120)],
			"color": Color(0.35, 0.20, 0.18), "label": art_point(750, 550),
		},
	]

func _label_style(active: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.032, 0.028, 0.84 if not active else 0.94)
	style.border_color = Color(0.76, 0.60, 0.32, 0.82) if active else Color(0.38, 0.32, 0.21, 0.76)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(2)
	style.set_content_margin_all(4)
	return style

func _build_zone_labels() -> void:
	for zone in zones:
		var id := String(zone["id"])
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", _label_style())
		panel.custom_minimum_size = Vector2(148, 28)
		var position: Vector2 = zone["label"]
		panel.position = position - Vector2(74, 14)
		add_child(panel)
		var label := Label.new()
		label.text = "%s  ·  %d" % [ZONE_SHORT.get(id, id), GameState.get_building_level(id)]
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color(0.86, 0.80, 0.64))
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 1)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(label)
		_zone_panels[id] = panel
		_zone_labels[id] = label
		# Kept for the public debug contract; the inspector shows the portrait.
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(24, 24)
		portrait.visible = false
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(portrait)
		_zone_portraits[id] = portrait

func _build_vanjilov() -> void:
	_vanjilov_panel = PanelContainer.new()
	_vanjilov_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vanjilov_panel.add_theme_stylebox_override("panel", _label_style())
	var size := 44.0
	_vanjilov_panel.custom_minimum_size = Vector2(size, size)
	_vanjilov_panel.position = art_point(1040, 250)
	_vanjilov_panel.size = Vector2(size, size)
	add_child(_vanjilov_panel)
	_vanjilov_portrait = PortraitView.new()
	_vanjilov_portrait.custom_minimum_size = Vector2(size - 8.0, size - 8.0)
	_vanjilov_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vanjilov_panel.add_child(_vanjilov_portrait)
	_vanjilov_rect = Rect2(_vanjilov_panel.position, Vector2(size, size))

func _refresh_portraits() -> void:
	for zone in zones:
		var id := String(zone["id"])
		var npc_id := _portrait_for(id)
		if String(_zone_portrait_ids.get(id, "")) != npc_id:
			_zone_portrait_ids[id] = npc_id
			var portrait: PortraitView = _zone_portraits[id]
			portrait.set_character(npc_id, _npc_name(id, npc_id), Color(0.76, 0.60, 0.33))
		var label: Label = _zone_labels[id]
		label.text = "%s  ·  %d" % [ZONE_SHORT.get(id, id), GameState.get_building_level(id)]
	var available := _vanjilov_available()
	_vanjilov_panel.visible = available
	if available and String(_zone_portrait_ids.get("vanjilov", "")) != "vanjilov":
		_zone_portrait_ids["vanjilov"] = "vanjilov"
		_vanjilov_portrait.set_character("vanjilov", "Александр Ванжилов", Color(0.76, 0.60, 0.33))
	_refresh_info()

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

func _build_info_card() -> void:
	_info_layer = CanvasLayer.new()
	_info_layer.layer = 11
	add_child(_info_layer)
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_layer.add_child(holder)
	_info_card = PanelContainer.new()
	_info_card.anchor_left = 0.0
	_info_card.anchor_right = 0.0
	_info_card.anchor_top = 1.0
	_info_card.anchor_bottom = 1.0
	_info_card.offset_left = 10
	_info_card.offset_right = 10 + (520 if WorldHUD.is_mobile_layout() else 350)
	_info_card.offset_top = -148 if WorldHUD.is_mobile_layout() else -104
	_info_card.offset_bottom = -10
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.032, 0.028, 0.92)
	style.border_color = Color(0.48, 0.38, 0.22, 0.84)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(2)
	style.set_content_margin_all(7)
	_info_card.add_theme_stylebox_override("panel", style)
	_info_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_info_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	_info_card.add_child(row)
	_info_portrait = PortraitView.new()
	_info_portrait.custom_minimum_size = Vector2(66, 66)
	_info_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_info_portrait)
	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 1)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_box)
	_info_name = Label.new()
	_info_name.add_theme_font_size_override("font_size", 17 if WorldHUD.is_mobile_layout() else 15)
	_info_name.add_theme_color_override("font_color", Color(0.86, 0.72, 0.42))
	_info_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(_info_name)
	_info_detail = Label.new()
	_info_detail.add_theme_font_size_override("font_size", 12 if WorldHUD.is_mobile_layout() else 11)
	_info_detail.add_theme_color_override("font_color", Color(0.72, 0.69, 0.60))
	_info_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(_info_detail)
	_info_action = Label.new()
	_info_action.text = "Нажмите, чтобы открыть"
	_info_action.add_theme_font_size_override("font_size", 10 if not WorldHUD.is_mobile_layout() else 12)
	_info_action.add_theme_color_override("font_color", Color(0.54, 0.50, 0.42))
	_info_action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(_info_action)
	_info_card.visible = false

func _build_dev_button() -> void:
	_dev_layer = CanvasLayer.new()
	_dev_layer.layer = 20
	add_child(_dev_layer)
	_dev_button = Button.new()
	_dev_button.text = "Призвать барыгу (dev)"
	_dev_button.custom_minimum_size = Vector2(260, 44)
	_dev_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_dev_button.position = Vector2(-282, -62)
	_dev_button.add_theme_font_size_override("font_size", 12)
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
		focus = _zone_by_id(_selected_zone_id)
	var next_id := String(focus.get("id", ""))
	if next_id != _active_zone_id:
		_active_zone = focus
		_active_zone_id = next_id
		_refresh_info()
		_refresh_label_styles()
		queue_redraw()
	if _vanjilov_available() and _vanjilov_rect.grow(10.0).has_point(get_global_mouse_position()):
		hud.set_hint("Ванжилов · редкий барыга · день %d" % int(GameState.hub_state.get("expedition_day", 1)))
	else:
		hud.set_hint("")

func _refresh_label_styles() -> void:
	for zone in zones:
		var id := String(zone["id"])
		var panel: PanelContainer = _zone_panels[id]
		var active := id == _active_zone_id
		panel.add_theme_stylebox_override("panel", _label_style(active))
		panel.modulate = Color(1.0, 1.0, 1.0) if not active else Color(1.0, 1.0, 1.0)

func _refresh_info() -> void:
	if not is_instance_valid(_info_card):
		return
	var focus := _active_zone
	if focus.is_empty() and not _selected_zone_id.is_empty():
		focus = _zone_by_id(_selected_zone_id)
	if focus.is_empty():
		_info_card.visible = false
		return
	var id := String(focus["id"])
	var npc_id := _portrait_for(id)
	var npc := _npc_name(id, npc_id)
	_info_portrait.set_character(npc_id, npc, Color(0.76, 0.60, 0.33))
	_info_name.text = String(ZONE_SHORT.get(id, id))
	_info_detail.text = "%s · %s · Ур. %d" % [
		String(GameState.BUILDING_NAMES.get(id, id)), npc, GameState.get_building_level(id)
	]
	_info_card.visible = true

func _hint_for_zone(zone: Dictionary) -> String:
	if zone.is_empty():
		return ""
	var id := String(zone["id"])
	var building := String(GameState.BUILDING_NAMES.get(id, id))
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
		_active_zone = zone
		_active_zone_id = _selected_zone_id
		_refresh_info()
		_refresh_label_styles()
		_open_building(_selected_zone_id)
		queue_redraw()
		return
	if _vanjilov_available() and _vanjilov_rect.grow(10.0).has_point(click_position):
		hud.show_toast("Ванжилов: «Книга — не товар, но сегодня можно».", 4.0)
		return

func _zone_at(point: Vector2) -> Dictionary:
	for zone in zones:
		var areas: Array = zone.get("areas", [zone["rect"]])
		for area in areas:
			var area_rect: Rect2 = area
			if area_rect.has_point(point):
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
	GameState.set_expedition_position(Vector2(989, 527))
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
	var css := _css_scale()
	var data := {
		"zones": {},
		"player": {"x": get_viewport().get_visible_rect().size.x * 0.5,
			"y": get_viewport().get_visible_rect().size.y * 0.5},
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
		var label_position: Vector2 = zone["label"]
		var label_screen := get_global_transform_with_canvas() * label_position
		data["zones"][id] = {
			"x": screen.x * css.x, "y": screen.y * css.y,
			"w": rect.size.x * _zoom * css.x, "h": rect.size.y * _zoom * css.y,
			"portrait": _portrait_for(id),
			"label": ZONE_SHORT.get(id, id),
			"level": GameState.get_building_level(id),
			"label_x": label_screen.x * css.x, "label_y": label_screen.y * css.y,
		}
	if _vanjilov_available():
		var vanjilov_screen := get_global_transform_with_canvas() * _vanjilov_rect.get_center()
		data["vanjilov_rect"] = {
			"x": vanjilov_screen.x * css.x, "y": vanjilov_screen.y * css.y,
			"w": _vanjilov_rect.size.x * _zoom * css.x,
			"h": _vanjilov_rect.size.y * _zoom * css.y,
		}
	if is_instance_valid(_dev_button):
		var dev_rect := _dev_button.get_global_rect()
		data["dev_button"] = {
			"x": dev_rect.get_center().x, "y": dev_rect.get_center().y,
			"w": dev_rect.size.x, "h": dev_rect.size.y,
		}
	if is_instance_valid(_info_card):
		var info_rect := _info_card.get_global_rect()
		data["info"] = {
			"visible": _info_card.visible,
			"x": info_rect.position.x * css.x, "y": info_rect.position.y * css.y,
			"w": info_rect.size.x * css.x, "h": info_rect.size.y * css.y,
		}
	JavaScriptBridge.eval("window.__dymok_lounge = " + JSON.stringify(data))

func _draw() -> void:
	if _active_zone.is_empty():
		return
	var rect: Rect2 = (_active_zone["rect"] as Rect2).grow(4)
	var tint: Color = _active_zone["color"]
	var edge := Color(0.72, 0.58, 0.33, 0.58)
	draw_rect(rect, Color(tint.r, tint.g, tint.b, 0.06))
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
