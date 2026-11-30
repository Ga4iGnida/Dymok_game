class_name PartyModal
extends CanvasLayer

## Выбор отряда 1+3. Новенький всегда первый, союзников можно менять.

var _root: Control
var _panel: PanelContainer
var _buttons: Dictionary = {}
var _portraits: Dictionary = {}
var _selected: Array[String] = []
var _status: Label
var _mobile: bool = false

func _ready() -> void:
	layer = 31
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
	_panel.custom_minimum_size = Vector2(900 if _mobile else 650, 0)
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
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Боевой отряд · Новенький + 3 союзника"
	title.add_theme_font_size_override("font_size", 24 if _mobile else 20)
	title.add_theme_color_override("font_color", Color(0.96, 0.77, 0.26))
	box.add_child(title)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 16 if _mobile else 14)
	_status.add_theme_color_override("font_color", Color(0.70, 0.76, 0.54))
	box.add_child(_status)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for id in GameState.ALLY_IDS:
		var character: CharacterData = GameState.get_character(id)
		var button := Button.new()
		button.text = ""
		button.custom_minimum_size = Vector2(300 if _mobile else 220, 74 if _mobile else 48)
		button.toggle_mode = true
		button.pressed.connect(_make_toggle(id))
		grid.add_child(button)
		_buttons[id] = button
		var content := HBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_theme_constant_override("separation", 6)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(content)
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(42 if _mobile else 32, 42 if _mobile else 32)
		portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		content.add_child(portrait)
		var label := Label.new()
		label.text = character.display_name if character != null else id
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 18 if _mobile else 15)
		label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.71))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(label)
		portrait.set_character(id, label.text, Color(0.72, 0.56, 0.30))
		_portraits[id] = portrait
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	var save := Button.new()
	save.text = "Применить"
	save.custom_minimum_size = Vector2(170 if _mobile else 130, 68 if _mobile else 42)
	save.add_theme_font_size_override("font_size", 18 if _mobile else 15)
	save.pressed.connect(_on_save)
	actions.add_child(save)
	var close := Button.new()
	close.text = "Закрыть"
	close.custom_minimum_size = Vector2(130 if _mobile else 100, 68 if _mobile else 42)
	close.add_theme_font_size_override("font_size", 18 if _mobile else 15)
	close.pressed.connect(Callable(self, "close"))
	actions.add_child(close)
	_selected.assign(GameState.active_party_ids)
	_refresh_buttons()

func _make_toggle(id: String) -> Callable:
	return func() -> void: _toggle(id)

func _toggle(id: String) -> void:
	if _selected.has(id):
		_selected.erase(id)
	elif _selected.size() < 4:
		_selected.append(id)
	else:
		_status.text = "В отряде уже 3 союзника."
	_refresh_buttons()

func _refresh_buttons() -> void:
	for id in _buttons:
		var button: Button = _buttons[id]
		button.button_pressed = _selected.has(id)
		button.modulate = Color(1.0, 0.90, 0.45) if _selected.has(id) else Color.WHITE
	var allies := 0
	for id in _selected:
		if id != "newcomer":
			allies += 1
	_status.text = "Выбрано союзников: %d / 3. Новенький всегда в отряде." % allies

func open() -> void:
	_selected.assign(GameState.active_party_ids)
	_refresh_buttons()
	_root.visible = true
	_publish_debug()

func close() -> void:
	_root.visible = false
	_publish_debug()

func _on_save() -> void:
	GameState.set_active_party(_selected)
	_selected.assign(GameState.active_party_ids)
	_status.text = "Отряд сохранён."
	_refresh_buttons()
	_publish_debug()

func _publish_debug() -> void:
	if not OS.has_feature("web"):
		return
	var data := {"visible": _root.visible, "selected": _selected.duplicate(), "buttons": {}}
	for id in _buttons:
		var rect: Rect2 = _buttons[id].get_global_rect()
		data["buttons"][id] = {"x": rect.get_center().x, "y": rect.get_center().y, "w": rect.size.x, "h": rect.size.y}
	JavaScriptBridge.eval("window.__dymok_party = " + JSON.stringify(data))
