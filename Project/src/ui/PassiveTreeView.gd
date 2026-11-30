extends Control
## Интерактивное дерево пассивок: процедурный граф на 72 узла в духе PoE1/PoE2.
## Вся UI-обвязка собрана в _ready; сцена — минимальный полноэкранный Control.

const IDS: Array[String] = ["newcomer", "tanya", "liza", "rita", "zhenya", "artem", "ruslan"]
const NAMES: Dictionary = {
	"newcomer": "Новичок", "tanya": "Таня", "liza": "Лиза", "rita": "Рита",
	"zhenya": "Женя", "artem": "Артём", "ruslan": "Руслан",
}
const ACCENTS: Dictionary = {
	"newcomer": Color(0.94, 0.75, 0.33),
	"tanya": Color(0.94, 0.38, 0.30),
	"liza": Color(0.32, 0.82, 0.70),
	"rita": Color(0.70, 0.52, 0.93),
	"zhenya": Color(0.95, 0.47, 0.68),
	"artem": Color(0.44, 0.66, 1.00),
	"ruslan": Color(0.62, 0.83, 0.36),
}
const TYPE_NAMES: Dictionary = {
	"small": "Малый узел", "notable": "Значимый узел", "keystone": "Ключевой камень",
}

const TREE_PATH := "res://src/characters/PassiveTreeData.gd"
const ZOOM_MIN: float = 0.45
const ZOOM_MAX: float = 1.80
const DEMO_POINTS: int = 15

const C_BG := Color(0.030, 0.040, 0.062, 1.0)
const C_TEXT := Color(0.90, 0.93, 0.97)
const C_MUTED := Color(0.62, 0.69, 0.79)
const C_GOLD := Color(0.97, 0.78, 0.31)
const C_ALLY := Color(0.42, 0.70, 1.00)
const C_LINK_LOCKED := Color(0.32, 0.36, 0.43, 0.42)
const C_LINK_AVAIL := Color(0.34, 0.63, 1.00, 0.80)
const C_LINK_ON := Color(1.00, 0.79, 0.32, 0.95)

var _gs: Node
var _sm: Node
var _trees: Dictionary = {}
var _id: String = "newcomer"
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _pans: Dictionary = {}
var _zooms: Dictionary = {}
var _selected: String = "root"

var _pos: Dictionary = {}
var _unlocked_ids: Dictionary = {}
var _avail_ids: Dictionary = {}
var _margin: int = 12
var _min_touch: int = 36
var _last_size: Vector2 = Vector2.ZERO
var _toast_left: float = 0.0

var _header: PanelContainer
var _tabs_box: HBoxContainer
var _back_btn: Button
var _test_btn: Button
var _reset_btn: Button
var _char_label: Label
var _points_label: Label
var _counts_label: Label
var _path_label: Label
var _tab_buttons: Dictionary = {}
var _zoom_box: HBoxContainer
var _zoom_label: Label
var _plus_btn: Button
var _minus_btn: Button
var _center_btn: Button
var _card: PanelContainer
var _type_label: Label
var _name_label: Label
var _effect_label: Label
var _status_label: Label
var _req_label: Label
var _action_btn: Button
var _toast_label: Label

var _mouse_down: bool = false
var _mouse_start: Vector2 = Vector2.ZERO
var _mouse_moved: bool = false
var _touches: Dictionary = {}
var _touch_start: Vector2 = Vector2.ZERO
var _touch_moved: bool = false
var _pinch_dist: float = 0.0
var _pinch_zoom: float = 1.0
var _pinch_mid: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_gs = _autoload("res://src/core/GameState.gd", "GameState")
	_sm = _autoload("res://src/core/SceneManager.gd", "SceneManager")
	if _gs != null and not bool(_gs.get("initialized")):
		_gs.call("initialize")
	for id in IDS:
		_trees[id] = PassiveTreeData.build(id)
		if _gs != null:
			var current: int = int(_gs.call("get_passive_points", id))
			if current < DEMO_POINTS:
				_gs.call("grant_passive_points", id, DEMO_POINTS - current)
	_build_ui()
	_apply_layout()
	_reset_camera()
	_last_size = size
	_refresh()


func _autoload(script_path: String, node_name: String) -> Node:
	var node: Node = get_node_or_null("/root/" + node_name)
	if node != null:
		return node
	var script: Script = load(script_path)
	if script == null:
		return null
	node = script.new()
	node.name = node_name
	get_tree().root.add_child(node)
	return node


# --- UI construction --------------------------------------------------------

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(text: String, font_size: int, color: Color, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", color)
	button.add_theme_stylebox_override("normal", _button_style(color, Color(0.075, 0.10, 0.15, 0.96)))
	button.add_theme_stylebox_override("hover", _button_style(color, Color(0.13, 0.17, 0.24, 0.98)))
	button.add_theme_stylebox_override("pressed", _button_style(color, Color(0.20, 0.25, 0.33, 1.0)))
	button.connect("pressed", callback)
	return button


func _button_style(border: Color, bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _panel_style(border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.032, 0.045, 0.070, 0.97)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _build_ui() -> void:
	_header = PanelContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_STOP
	_header.add_theme_stylebox_override("panel", _panel_style(Color(0.20, 0.26, 0.36, 0.94)))
	add_child(_header)
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 6)
	_header.add_child(header_box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	header_box.add_child(top)
	_back_btn = _make_button("← Назад", 14, C_GOLD, Callable(self, "_on_back"))
	top.add_child(_back_btn)
	_char_label = _make_label("", 17, C_TEXT)
	top.add_child(_char_label)
	var title := _make_label("ДЕРЕВО ПАССИВОК", 13, C_MUTED)
	top.add_child(title)
	_points_label = _make_label("", 15, C_ALLY)
	top.add_child(_points_label)
	_counts_label = _make_label("", 12, C_MUTED)
	top.add_child(_counts_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_test_btn = _make_button("+5 очков (тест)", 12, C_ALLY, Callable(self, "_on_test_points"))
	top.add_child(_test_btn)
	_reset_btn = _make_button("Сбросить (Жижа)", 12, C_GOLD, Callable(self, "_on_reset"))
	top.add_child(_reset_btn)
	_path_label = _make_label("", 11, C_MUTED)
	top.add_child(_path_label)

	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 5)
	_tabs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_box.add_child(_tabs_box)
	for id in IDS:
		var tab := _make_tab(id)
		_tabs_box.add_child(tab)
		_tab_buttons[id] = tab

	_zoom_box = HBoxContainer.new()
	_zoom_box.add_theme_constant_override("separation", 5)
	add_child(_zoom_box)
	_plus_btn = _make_button("+", 20, C_GOLD, Callable(self, "_on_zoom_in"))
	_minus_btn = _make_button("−", 20, C_GOLD, Callable(self, "_on_zoom_out"))
	_center_btn = _make_button("Центр", 13, C_ALLY, Callable(self, "_on_center"))
	_zoom_label = _make_label("", 11, C_MUTED)
	_zoom_box.add_child(_plus_btn)
	_zoom_box.add_child(_minus_btn)
	_zoom_box.add_child(_center_btn)
	_zoom_box.add_child(_zoom_label)

	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _panel_style(C_GOLD))
	add_child(_card)
	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 6)
	_card.add_child(card_box)
	_type_label = _make_label("", 11, C_GOLD)
	card_box.add_child(_type_label)
	_name_label = _make_label("", 17, C_TEXT)
	card_box.add_child(_name_label)
	_effect_label = _make_label("", 12, Color(0.83, 0.88, 0.94))
	_effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_box.add_child(_effect_label)
	_status_label = _make_label("", 12, C_ALLY)
	card_box.add_child(_status_label)
	_req_label = _make_label("", 11, C_MUTED)
	_req_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_box.add_child(_req_label)
	_action_btn = _make_button("", 13, C_GOLD, Callable(self, "_on_action"))
	card_box.add_child(_action_btn)

	_toast_label = _make_label("", 13, C_GOLD)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_label)


func _make_tab(id: String) -> Button:
	var accent: Color = ACCENTS[id]
	var tab := Button.new()
	tab.text = "%s\n%s" % [NAMES[id], _short_clusters(id)]
	tab.add_theme_font_size_override("font_size", 11)
	tab.add_theme_color_override("font_color", accent)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.045, 0.06, 0.09, 0.96)
	normal.border_color = accent
	normal.set_border_width(SIDE_BOTTOM, 3)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	normal.content_margin_top = 3
	normal.content_margin_bottom = 5
	tab.add_theme_stylebox_override("normal", normal)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.16, 0.23, 1.0)
	tab.add_theme_stylebox_override("hover", hover)
	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.18, 0.22, 0.30, 1.0)
	tab.add_theme_stylebox_override("pressed", pressed)
	tab.connect("pressed", Callable(self, "_on_tab").bind(id))
	return tab


func _short_clusters(id: String) -> String:
	var tree: Variant = _trees[id]
	var names: Array[String] = []
	for i in range(mini(3, tree.cluster_names.size())):
		names.append(tree.cluster_names[i])
	if tree.cluster_names.size() > 3:
		names.append("…")
	return " · ".join(PackedStringArray(names))


# --- Layout -----------------------------------------------------------------

func _touch_scale() -> float:
	var viewport_width := size.x
	if viewport_width <= 0.0:
		return 1.0
	if OS.has_feature("web"):
		var css_width := float(JavaScriptBridge.eval("window.innerWidth"))
		if css_width > 1.0:
			return clampf(viewport_width / css_width, 1.0, 4.0)
	var window_width := DisplayServer.window_get_size().x
	if window_width <= 0:
		return 1.0
	var ratio := float(window_width) / viewport_width
	if ratio <= 0.01:
		return 1.0
	return clampf(1.0 / ratio, 1.0, 4.0)


func _apply_layout() -> void:
	var scale := _touch_scale()
	var mobile := scale > 1.02 or size.x < 1000.0 or size.y > size.x
	_min_touch = maxi(67, ceili(44.0 * scale)) if mobile else 36
	_margin = maxi(8, ceili(8.0 * scale)) if mobile else 12
	var button_h := maxi(36, _min_touch)
	var tab_h := maxi(50, _min_touch + 16)

	_header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_header.offset_left = _margin
	_header.offset_right = -_margin
	_header.offset_top = _margin
	_header.offset_bottom = _margin + button_h + 6 + tab_h

	for button in [_back_btn, _test_btn, _reset_btn]:
		(button as Button).custom_minimum_size.y = button_h
	for id in IDS:
		(_tab_buttons[id] as Button).custom_minimum_size = Vector2(0, tab_h)

	_zoom_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_zoom_box.offset_left = _margin
	_zoom_box.offset_top = -button_h
	_zoom_box.offset_right = _margin + _min_touch * 2 + 190
	_zoom_box.offset_bottom = -_margin
	_plus_btn.custom_minimum_size = Vector2(_min_touch, button_h)
	_minus_btn.custom_minimum_size = Vector2(_min_touch, button_h)
	_center_btn.custom_minimum_size = Vector2(maxi(96, _min_touch + 20), button_h)

	var card_w := clampi(roundi(size.x * 0.26), 260, 350)
	var card_h := 250 if not mobile else 210
	if size.x >= 1050.0 and size.x > size.y:
		_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_card.offset_left = -card_w - _margin
		_card.offset_top = _header.offset_bottom + 14
		_card.offset_right = -_margin
		_card.offset_bottom = _card.offset_top + card_h
	else:
		_card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_card.offset_left = _margin
		_card.offset_right = -_margin
		_card.offset_top = -card_h - _margin
		_card.offset_bottom = -_margin
		# На узком экране кнопки зума живут над карточкой, а не под ней.
		_zoom_box.offset_top = -card_h - _margin * 2 - button_h
		_zoom_box.offset_bottom = -card_h - _margin * 2

	_toast_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_label.offset_left = _margin
	_toast_label.offset_right = -_margin
	_toast_label.offset_top = -button_h - 26
	_toast_label.offset_bottom = -button_h
	queue_redraw()


# --- Data helpers -----------------------------------------------------------

## Variant keeps the data API dynamic: the global class cache may not list it yet.
func _tree() -> Variant:
	return _trees.get(_id)


func _state() -> Dictionary:
	if _gs == null:
		return {}
	var result: Dictionary = _gs.call("get_state", _id)
	return result


func _unlocked() -> Array:
	var raw: Variant = _state().get("unlocked_passives", [])
	var result: Array = raw.duplicate() if raw is Array else ["root"]
	if not result.has("root"):
		result.append("root")
	return result


func _points() -> int:
	if _gs == null:
		return 0
	return int(_gs.call("get_passive_points", _id))


func _return_path() -> String:
	if _sm == null:
		return "res://src/ui/MainMenu.tscn"
	return String(_sm.get("passive_return_path"))


func _cluster_color(cluster: int) -> Color:
	if cluster < 0:
		return C_GOLD
	var base: Color = ACCENTS.get(_id, C_GOLD)
	return Color.from_hsv(fmod(base.h + float(cluster) * 0.045, 1.0), base.s * 0.72, base.v, 1.0)


func _type_color(type: String) -> Color:
	match type:
		"keystone": return Color(0.98, 0.70, 0.86)
		"notable": return C_GOLD
		_: return C_ALLY


func _radius(type: String) -> float:
	match type:
		"keystone": return 19.0
		"notable": return 13.0
		_: return 9.0


func _default_zoom() -> float:
	return clampf(minf(size.x / 1180.0, size.y / 900.0), ZOOM_MIN, 1.0)


func _reset_camera() -> void:
	_zoom = _default_zoom()
	_pan = Vector2(size.x * 0.5 - 160.0, size.y * 0.52)


func _world_to_screen(point: Vector2) -> Vector2:
	return point * _zoom + _pan


func _clamp_pan() -> void:
	var extent := 560.0 * _zoom
	_pan.x = clampf(_pan.x, 80.0 - extent, size.x - 80.0 + extent)
	_pan.y = clampf(_pan.y, 80.0 - extent, size.y - 80.0 + extent)


func _pan_by(delta: Vector2) -> void:
	_pan += delta
	_clamp_pan()
	_push_web()
	queue_redraw()


func _set_zoom(value: float, pivot: Vector2) -> void:
	var previous := _zoom
	_zoom = clampf(value, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(previous, _zoom):
		return
	var world := (pivot - _pan) / previous
	_pan = pivot - world * _zoom
	_clamp_pan()
	_push_web()
	queue_redraw()


# --- Actions ----------------------------------------------------------------

func _refresh() -> void:
	var tree: Variant = _tree()
	var unlocked := _unlocked()
	_pos.clear()
	_unlocked_ids.clear()
	_avail_ids.clear()
	for node in tree.nodes:
		var id := String(node.get("id", ""))
		_pos[id] = node.get("position", Vector2.ZERO)
		if unlocked.has(id):
			_unlocked_ids[id] = true
		elif tree.can_unlock(id, unlocked):
			_avail_ids[id] = true

	var character_name: String = NAMES.get(_id, _id)
	_char_label.text = character_name
	_char_label.add_theme_color_override("font_color", ACCENTS.get(_id, C_GOLD))
	_points_label.text = "Очки: %d" % _points()
	var counts: Dictionary = tree.unlocked_count_by_type(unlocked)
	_counts_label.text = "Малые %d · Значимые %d · Ключевые %d" % [
		counts.get("small", 0), counts.get("notable", 0), counts.get("keystone", 0)
	]
	var path := _return_path()
	_path_label.text = "В хаб" if path.ends_with("LoungeHub.tscn") else "В меню"
	for id in IDS:
		var tab: Button = _tab_buttons[id]
		var accent: Color = ACCENTS[id]
		var active := id == _id
		var normal: StyleBoxFlat = tab.get_theme_stylebox("normal") as StyleBoxFlat
		if normal != null:
			normal.bg_color = Color(
				accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.98
			) if active else Color(0.045, 0.06, 0.09, 0.96)
			normal.set_border_width(SIDE_BOTTOM, 4 if active else 2)
			tab.add_theme_stylebox_override("normal", normal)
	_zoom_label.text = "%d%%" % roundi(_zoom * 100.0)
	_update_card()
	_push_web()
	queue_redraw()


func _update_card() -> void:
	var node: Dictionary = _tree().get_node(_selected)
	if node.is_empty():
		_card.visible = false
		return
	_card.visible = true
	var type := String(node.get("type", "small"))
	_type_label.text = TYPE_NAMES.get(type, type)
	_type_label.add_theme_color_override("font_color", _type_color(type))
	_name_label.text = String(node.get("name", ""))
	_effect_label.text = String(node.get("effect", ""))
	var unlocked := _unlocked()
	if _selected == "root" or unlocked.has(_selected):
		_status_label.text = "Статус: изучено"
		_status_label.add_theme_color_override("font_color", C_GOLD)
	elif _tree().can_unlock(_selected, unlocked):
		_status_label.text = "Статус: доступно"
		_status_label.add_theme_color_override("font_color", C_ALLY)
	else:
		_status_label.text = "Статус: заблокировано"
		_status_label.add_theme_color_override("font_color", C_MUTED)
	var neighbor_names: Array[String] = []
	for neighbor in _tree().get_neighbors(_selected):
		var neighbor_id := String(neighbor)
		var neighbor_node: Dictionary = _tree().get_node(neighbor_id)
		if neighbor_node.is_empty():
			continue
		neighbor_names.append(
			String(neighbor_node.get("name", neighbor_id)) + (" ✓" if unlocked.has(neighbor_id) else "")
		)
	_req_label.text = "Соседи: " + (
		", ".join(PackedStringArray(neighbor_names)) if not neighbor_names.is_empty() else "—"
	)
	if _selected == "root":
		_action_btn.text = "Начало пути"
		_action_btn.disabled = true
	elif unlocked.has(_selected):
		var refundable: bool = _tree().can_refund(_selected, unlocked)
		_action_btn.text = "Вернуть (+1 очко)" if refundable else "Нельзя вернуть: обрыв ветки"
		_action_btn.disabled = not refundable
	else:
		var available: bool = _tree().can_unlock(_selected, unlocked)
		var enough := _points() > 0
		_action_btn.text = "Изучить (−1 очко)" if (available and enough) else (
			"Нет очков" if not enough else "Нет связи с корнем"
		)
		_action_btn.disabled = not (available and enough)


func _toast(text: String) -> void:
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_left = 2.8


func _on_back() -> void:
	if _sm != null and _sm.has_method("return_from_passive"):
		_sm.call("return_from_passive")
		return
	var path := _return_path()
	if ResourceLoader.exists(path):
		get_tree().change_scene_to_file(path)


func _on_tab(id: String) -> void:
	if id == _id:
		return
	_pans[_id] = _pan
	_zooms[_id] = _zoom
	_id = id
	_pan = _pans.get(id, Vector2.ZERO) if _pans.has(id) else Vector2.ZERO
	_zoom = float(_zooms.get(id, _default_zoom()))
	if not _pans.has(id):
		_reset_camera()
	_selected = "root"
	_refresh()


func _on_test_points() -> void:
	if _gs == null:
		return
	_gs.call("grant_passive_points", _id, 5)
	_toast("+5 очков (тест)")
	_refresh()


func _on_reset() -> void:
	if _gs == null:
		return
	var wallet: Variant = _gs.get("wallet")
	var cost := 0
	if wallet != null:
		cost = int(wallet.call("get_reset_cost", CurrencyWallet.ResetCategory.PASSIVES))
	var ok := bool(_gs.call("reset_passives", _id))
	if ok:
		_toast("Сброс выполнен · " + ("бесплатно" if cost == 0 else ("−%d Жижи" % cost)))
	else:
		_toast("Сброс недоступен: нужно %d Жижи" % cost)
	_selected = "root"
	_refresh()


func _on_action() -> void:
	var id := _selected
	if id.is_empty() or id == "root":
		return
	var tree: Variant = _tree()
	var unlocked := _unlocked()
	if unlocked.has(id):
		if not tree.can_refund(id, unlocked):
			_toast("Нельзя вернуть: ветка оторвётся от корня")
			return
		var remaining := unlocked.duplicate()
		tree.refund(id, remaining)
		var state := _state()
		state["unlocked_passives"] = remaining
		_gs.call("grant_passive_points", _id, 1)
		_toast("Возвращено: %s (+1 очко)" % String(tree.get_node(id).get("name", id)))
		_refresh()
		return
	if _points() <= 0:
		_toast("Нет свободных очков")
		return
	if not tree.can_unlock(id, unlocked):
		_toast("Нужен изученный соседний узел")
		return
	if _gs.call("unlock_passive", _id, id, tree):
		_toast("Изучено: %s" % String(tree.get_node(id).get("name", id)))
	else:
		_toast("Не удалось изучить узел")
	_refresh()


func _on_zoom_in() -> void:
	_set_zoom(_zoom * 1.18, size * 0.5)


func _on_zoom_out() -> void:
	_set_zoom(_zoom / 1.18, size * 0.5)


func _on_center() -> void:
	_reset_camera()
	_push_web()
	queue_redraw()


# --- Input ------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(_zoom * 1.12, mouse.position)
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(_zoom / 1.12, mouse.position)
		elif mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_mouse_down = true
				_mouse_start = mouse.position
				_mouse_moved = false
			elif _mouse_down:
				if not _mouse_moved:
					_select_at(mouse.position, false)
				_mouse_down = false
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _mouse_down:
			if motion.position.distance_to(_mouse_start) > 6.0:
				_mouse_moved = true
			_pan_by(motion.relative)
		else:
			_select_at(motion.position, true)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
			if _touches.size() == 1:
				_touch_start = touch.position
				_touch_moved = false
			elif _touches.size() == 2:
				_pinch_dist = _touch_distance()
				_pinch_zoom = _zoom
				_pinch_mid = _touch_midpoint()
				_touch_moved = true
		else:
			if _touches.size() == 1 and not _touch_moved and _touches.has(touch.index):
				_select_at(touch.position, false)
			_touches.erase(touch.index)
			if _touches.size() < 2:
				_pinch_dist = 0.0
			if _touches.size() == 1:
				var points: Array = _touches.values()
				_touch_start = points[0]
				_touch_moved = false
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if not _touches.has(drag.index):
			_touches[drag.index] = drag.position
		_touches[drag.index] = drag.position
		if _touches.size() >= 2:
			var distance := _touch_distance()
			if _pinch_dist > 1.0:
				var midpoint := _touch_midpoint()
				_set_zoom(_pinch_zoom * distance / _pinch_dist, midpoint)
				_pan_by(midpoint - _pinch_mid)
				_pinch_mid = midpoint
		else:
			if _touch_start.distance_to(drag.position) > 8.0:
				_touch_moved = true
			_pan_by(drag.relative)


func _touch_distance() -> float:
	var points: Array = _touches.values()
	if points.size() < 2:
		return 0.0
	return (points[0] as Vector2).distance_to(points[1] as Vector2)


func _touch_midpoint() -> Vector2:
	var points: Array = _touches.values()
	if points.size() < 2:
		return Vector2.ZERO
	return ((points[0] as Vector2) + (points[1] as Vector2)) * 0.5


func _select_at(screen_point: Vector2, hover: bool) -> void:
	var best := ""
	var best_distance := INF
	for node in _tree().nodes:
		var id := String(node.get("id", ""))
		var node_point := _world_to_screen(_pos.get(id, Vector2.ZERO))
		var hit_radius := _radius(String(node.get("type", "small"))) * _zoom + 10.0
		var distance := screen_point.distance_to(node_point)
		if distance <= hit_radius and distance < best_distance:
			best = id
			best_distance = distance
	if best == _selected:
		return
	if best.is_empty() and hover:
		return
	_selected = best
	_update_card()
	_push_web()
	queue_redraw()


# --- Rendering --------------------------------------------------------------

func _draw() -> void:
	var view_size := size
	draw_rect(Rect2(Vector2.ZERO, view_size), C_BG)
	var accent: Color = ACCENTS.get(_id, C_GOLD)
	draw_circle(
		Vector2(view_size.x * 0.5, view_size.y * 0.5),
		minf(view_size.x, view_size.y) * 0.62,
		Color(accent.r, accent.g, accent.b, 0.045)
	)
	var step := 64.0 * _zoom
	var grid := Color(0.72, 0.80, 0.95, 0.030)
	var x := fmod(_pan.x, step)
	while x < view_size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, view_size.y), grid, 1.0)
		x += step
	var y := fmod(_pan.y, step)
	while y < view_size.y:
		draw_line(Vector2(0.0, y), Vector2(view_size.x, y), grid, 1.0)
		y += step

	var tree: Variant = _tree()
	var edge_width := maxf(1.0, 2.2 * _zoom)
	for edge in tree.edges:
		var a := String(edge[0])
		var b := String(edge[1])
		if not _pos.has(a) or not _pos.has(b):
			continue
		var from := _world_to_screen(_pos[a])
		var to := _world_to_screen(_pos[b])
		if not _segment_visible(from, to, view_size):
			continue
		var color := C_LINK_LOCKED
		if _unlocked_ids.has(a) and _unlocked_ids.has(b):
			color = C_LINK_ON
		elif (_unlocked_ids.has(a) and _avail_ids.has(b)) or (
			_unlocked_ids.has(b) and _avail_ids.has(a)
		):
			color = C_LINK_AVAIL
		if color == C_LINK_ON:
			draw_line(from, to, Color(1.0, 0.78, 0.28, 0.14), edge_width + 5.0)
		draw_line(from, to, color, edge_width)

	for node in tree.nodes:
		var id := String(node.get("id", ""))
		var point := _world_to_screen(_pos.get(id, Vector2.ZERO))
		if point.x < -50.0 or point.y < -50.0 or point.x > view_size.x + 50.0 or point.y > view_size.y + 50.0:
			continue
		var type := String(node.get("type", "small"))
		var cluster := int(node.get("cluster", -1))
		var tint := _cluster_color(cluster)
		var radius := _radius(type) * _zoom
		var unlocked := _unlocked_ids.has(id)
		var available := _avail_ids.has(id)
		var fill := Color(0.075, 0.095, 0.13, 1.0)
		var rim := Color(tint.r * 0.55, tint.g * 0.55, tint.b * 0.55, 1.0)
		if unlocked:
			fill = tint.lerp(C_GOLD, 0.28)
			rim = C_GOLD
		elif available:
			fill = Color(0.10, 0.20, 0.34, 1.0)
			rim = C_ALLY
		if type == "keystone":
			draw_polygon(
				_polygon(point, radius * 1.45, 6, PI / 6.0),
				_fill_colors(6, Color(rim.r, rim.g, rim.b, 0.10))
			)
			draw_polygon(_polygon(point, radius, 6, PI / 6.0), _fill_colors(6, fill))
			draw_polyline(_closed_polygon(point, radius, 6, PI / 6.0), rim, maxf(1.5, 2.4 * _zoom))
			draw_polyline(
				_closed_polygon(point, radius * 0.55, 6, PI / 6.0),
				Color(rim.r, rim.g, rim.b, 0.75), maxf(1.0, 1.2 * _zoom)
			)
		elif type == "notable" or id == "root":
			draw_polygon(_polygon(point, radius, 4, 0.0), _fill_colors(4, fill))
			draw_polyline(_closed_polygon(point, radius, 4, 0.0), rim, maxf(1.5, 2.4 * _zoom))
			draw_circle(point, radius * 0.28, rim)
		else:
			draw_circle(point, radius, fill)
			draw_arc(point, radius, 0.0, TAU, 16, rim, maxf(1.0, 1.8 * _zoom))
		if unlocked:
			draw_circle(point, radius * 0.34, Color(1.0, 0.92, 0.66, 0.92))
		if id == _selected:
			draw_arc(
				point, radius + 7.0 * _zoom, 0.0, TAU, 24,
				Color(1.0, 1.0, 0.92, 0.95), maxf(1.5, 2.0 * _zoom)
			)
		if type != "small" or id == "root":
			_draw_node_label(point, radius, String(node.get("name", "")), unlocked)


func _segment_visible(from: Vector2, to: Vector2, view_size: Vector2) -> bool:
	var bounds := Rect2(
		Vector2(minf(from.x, to.x) - 40.0, minf(from.y, to.y) - 40.0),
		Vector2(absf(from.x - to.x) + 80.0, absf(from.y - to.y) + 80.0)
	)
	return bounds.has_point(Vector2.ZERO) or bounds.intersects(Rect2(Vector2.ZERO, view_size))


func _fill_colors(count: int, color: Color) -> PackedColorArray:
	var colors := PackedColorArray()
	for _i in range(count):
		colors.append(color)
	return colors


func _polygon(center: Vector2, radius: float, sides: int, offset: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(sides):
		var angle := offset + float(i) * TAU / float(sides)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


func _closed_polygon(center: Vector2, radius: float, sides: int, offset: float) -> PackedVector2Array:
	var points := _polygon(center, radius, sides, offset)
	points.append(points[0])
	return points


func _draw_node_label(point: Vector2, radius: float, text: String, unlocked: bool) -> void:
	var font := ThemeDB.fallback_font
	if font == null or text.is_empty():
		return
	var font_size := maxi(9, roundi((10 if radius > 11.0 * _zoom else 11) * minf(1.0, _zoom)))
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2(point.x - width * 0.5, point.y + radius + 14.0 * _zoom)
	draw_rect(
		Rect2(origin - Vector2(4.0, 2.0), Vector2(width + 8.0, font_size + 4.0)),
		Color(0.015, 0.025, 0.04, 0.76)
	)
	draw_string(
		font, origin + Vector2(0.0, font_size), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		C_GOLD if unlocked else Color(0.75, 0.81, 0.89)
	)


# --- Web bridge -------------------------------------------------------------

func _web_state() -> Dictionary:
	var tree: Variant = _tree()
	var unlocked := _unlocked()
	var items: Array = []
	for node in tree.nodes:
		var id := String(node.get("id", ""))
		var world: Vector2 = _pos.get(id, Vector2.ZERO)
		var screen := _world_to_screen(world)
		var type := String(node.get("type", "small"))
		items.append({
			"id": id,
			"type": type,
			"type_name": TYPE_NAMES.get(type, type),
			"name": String(node.get("name", "")),
			"effect": String(node.get("effect", "")),
			"x": world.x,
			"y": world.y,
			"screen_x": screen.x,
			"screen_y": screen.y,
			"unlocked": unlocked.has(id),
			"available": tree.can_unlock(id, unlocked),
		})
	return {
		"character": _id,
		"points": _points(),
		"unlocked": unlocked,
		"nodes": items,
		"zoom": _zoom,
		"selected": _selected,
		"back": _return_path(),
	}


func _push_web() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__dymok_tree = " + JSON.stringify(_web_state()))


func _process(delta: float) -> void:
	var current := size
	if current != _last_size:
		_last_size = current
		_apply_layout()
		_push_web()
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast_label.modulate.a = clampf(_toast_left / 0.5, 0.0, 1.0)
		if _toast_left <= 0.0:
			_toast_label.text = ""
