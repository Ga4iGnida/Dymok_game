class_name BuildingModal
extends CanvasLayer

## Единое окно постройки: уровень 1–10, улучшение, NPC, запуск цикла.

var building_id: String = ""
var _root: Control
var _panel: PanelContainer
var _title: Label
var _level: Label
var _status: Label
var _cost: Label
var _assign: OptionButton
var _upgrade: Button
var _action: Button
var _close: Button
var _portrait: PortraitView
var _mobile: bool = false

func _ready() -> void:
	layer = 30
	_mobile = OS.has_feature("web") and float(JavaScriptBridge.eval("window.innerWidth")) < 1000.0
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.010, 0.008, 0.006, 0.82)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(1000 if _mobile else 720, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.047, 0.038, 0.99)
	style.border_color = Color(0.48, 0.39, 0.23, 0.98)
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	_panel.add_child(box)
	_title = _label("", 28 if _mobile else 23, Color(0.96, 0.77, 0.26))
	box.add_child(_title)
	var portrait_row := HBoxContainer.new()
	portrait_row.add_theme_constant_override("separation", 10)
	box.add_child(portrait_row)
	_portrait = PortraitView.new()
	_portrait.custom_minimum_size = Vector2(64 if _mobile else 52, 64 if _mobile else 52)
	portrait_row.add_child(_portrait)
	_level = _label("", 20 if _mobile else 16, Color(0.86, 0.82, 0.71))
	_level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait_row.add_child(_level)
	_cost = _label("", 17 if _mobile else 14, Color(0.70, 0.76, 0.54))
	box.add_child(_cost)
	var assign_row := HBoxContainer.new()
	assign_row.add_theme_constant_override("separation", 8)
	box.add_child(assign_row)
	assign_row.add_child(_label("Назначить:", 16 if _mobile else 14, Color(0.66, 0.62, 0.52)))
	_assign = OptionButton.new()
	_assign.custom_minimum_size = Vector2(0, 68 if _mobile else 38)
	_assign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_assign.add_theme_font_size_override("font_size", 17 if _mobile else 14)
	_assign.item_selected.connect(_on_assign_selected)
	assign_row.add_child(_assign)
	_status = _label("", 16 if _mobile else 14, Color(0.68, 0.78, 0.55))
	box.add_child(_status)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	_upgrade = _button("Улучшить", 170 if _mobile else 130)
	_upgrade.pressed.connect(_on_upgrade)
	actions.add_child(_upgrade)
	_action = _button("Запустить цикл", 230 if _mobile else 180)
	_action.pressed.connect(_on_action)
	actions.add_child(_action)
	_close = _button("Закрыть", 130 if _mobile else 100)
	_close.pressed.connect(close)
	actions.add_child(_close)

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.y = size + 7
	return label

func _button(text: String, width: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 68 if _mobile else 40)
	button.add_theme_font_size_override("font_size", 17 if _mobile else 14)
	button.clip_text = true
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.105, 0.088, 0.068, 0.98)
	style.border_color = Color(0.42, 0.34, 0.20, 0.98)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	button.add_theme_stylebox_override("normal", style)
	return button

func open(id: String) -> void:
	building_id = id
	_root.visible = true
	_refresh()
	_publish_debug()

func close() -> void:
	_root.visible = false
	_publish_debug()

func _refresh() -> void:
	if building_id == "":
		return
	var name := String(GameState.BUILDING_NAMES.get(building_id, building_id))
	var level := GameState.get_building_level(building_id)
	_title.text = name
	var npc_id := GameState.get_assigned_npc(building_id)
	var npc_name := String(GameState.STAFF_NAMES.get(building_id, "без NPC"))
	if GameState.roster_by_id.has(npc_id):
		npc_name = GameState.roster_by_id[npc_id].display_name
	if npc_id == "":
		npc_id = GameState._default_staff_for(building_id)
	if _portrait != null:
		_portrait.set_character(npc_id, npc_name, Color(0.96, 0.77, 0.26))
	_level.text = "Ур. %d / %d · %s" % [
		level, GameState.config.hub_max_building_level, npc_name,
	]
	var cost := GameState.get_upgrade_cost(building_id)
	if cost.is_empty():
		_cost.text = "Максимальный уровень достигнут."
		_upgrade.disabled = true
	else:
		_cost.text = "Улучшение: %d Тугриков · дерево %d · строймат %d · камень %d" % [
			int(cost["tugriki"]), int(cost["wood"]),
			int(cost["building_materials"]), int(cost["stone"]),
		]
		_upgrade.disabled = not GameState.can_upgrade_building(building_id)
	_assign.clear()
	var options: Array[String] = [""]
	var labels: Array[String] = ["Свободно"]
	for id in GameState.ALLY_IDS:
		options.append(id)
		var character: CharacterData = GameState.get_character(id)
		labels.append(character.display_name if character != null else id)
	for staff_id in GameState.STAFF_SPECIAL:
		options.append(staff_id)
		labels.append("%s (штат)" % String(GameState.STAFF_NAMES.get(building_id, staff_id)))
	var current := GameState.get_assigned_npc(building_id)
	var selected := 0
	for index in range(options.size()):
		_assign.add_item(labels[index])
		if options[index] == current:
			selected = index
	_assign.select(selected)
	_status.text = _job_status()

func _job_status() -> String:
	var queue: Array = GameState.hub_state["queues"].get(building_id, [])
	if queue.is_empty():
		return "Цикл не запущен. Результат сработает при следующем тике вылазки."
	var job: Dictionary = queue[0]
	return "В очереди: %s · осталось тиков: %d · качество %.0f%% · количество %.1f" % [
		String(job.get("kind", "цикл")), int(job.get("remaining", 0)),
		float(job.get("quality", 1.0)) * 100.0, float(job.get("quantity", 1.0)),
	]

func _on_upgrade() -> void:
	if GameState.upgrade_building(building_id):
		_status.text = "Постройка улучшена."
	else:
		_status.text = "Не хватает Тугриков или материалов."
	_refresh()

func _on_assign_selected(index: int) -> void:
	var options: Array[String] = [""]
	for id in GameState.ALLY_IDS:
		options.append(id)
	for staff_id in GameState.STAFF_SPECIAL:
		options.append(staff_id)
	if index >= 0 and index < options.size():
		var selected := options[index]
		if selected != "" and GameState.roster_by_id.get(selected) == null and not GameState.STAFF_SPECIAL.has(selected):
			return
		GameState.assign_npc(building_id, selected)
		_refresh()

func _on_action() -> void:
	var job := GameState.start_building_job(building_id)
	if job.is_empty():
		_status.text = "Для этой зоны действие недоступно."
	else:
		_status.text = "Цикл запущен: %s." % String(job.get("kind", "работа"))
	_refresh()

func get_debug_rects() -> Dictionary:
	var data := {
		"visible": _root.visible if _root != null else false,
		"building": building_id,
		"upgrade": {},
		"action": {},
		"close": {},
	}
	for key in ["upgrade", "action", "close"]:
		var button: Button = _upgrade if key == "upgrade" else (_action if key == "action" else _close)
		if button != null:
			var rect := button.get_global_rect()
			data[key] = {"x": rect.get_center().x, "y": rect.get_center().y, "w": rect.size.x, "h": rect.size.y}
	return data

func _publish_debug() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__dymok_modal = " + JSON.stringify(get_debug_rects()))
