class_name ExpeditionEventModal
extends CanvasLayer

## Одно случайное событие вылазки с выбором и последствиями в буфере.

signal choice_selected(choice_id: String)

var _root: Control
var _panel: PanelContainer
var _title: Label
var _text: Label
var _choices: HBoxContainer
var _status: Label
var _event: Dictionary = {}
var _buttons: Dictionary = {}
var _mobile: bool = false

func _ready() -> void:
	layer = 30
	_mobile = OS.has_feature("web") and float(JavaScriptBridge.eval("window.innerWidth", true)) < 1000.0
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.010, 0.008, 0.006, 0.84)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(980 if _mobile else 700, 0)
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
	_title = _label("", 28 if _mobile else 24, Color(0.96, 0.77, 0.26))
	box.add_child(_title)
	_text = _label("", 18 if _mobile else 15, Color(0.86, 0.82, 0.71))
	box.add_child(_text)
	_choices = HBoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	box.add_child(_choices)
	_status = _label("", 16 if _mobile else 13, Color(0.68, 0.78, 0.55))
	box.add_child(_status)

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func open(event: Dictionary) -> void:
	_event = event.duplicate(true)
	_root.visible = true
	_title.text = String(_event.get("title", "Случайное событие"))
	_text.text = String(_event.get("text", ""))
	for child in _choices.get_children():
		child.queue_free()
	_buttons.clear()
	for choice in _event.get("choices", []):
		var button := Button.new()
		button.text = String(choice.get("label", choice.get("id", "?")))
		button.custom_minimum_size = Vector2(240 if _mobile else 190, 72 if _mobile else 44)
		button.add_theme_font_size_override("font_size", 17 if _mobile else 14)
		button.clip_text = true
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.105, 0.088, 0.068, 0.98)
		style.border_color = Color(0.42, 0.34, 0.20, 0.98)
		style.set_border_width_all(1)
		style.set_corner_radius_all(2)
		button.add_theme_stylebox_override("normal", style)
		var choice_id := String(choice.get("id", ""))
		button.pressed.connect(_on_choice.bind(choice_id))
		_choices.add_child(button)
		_buttons[choice_id] = button
	if bool(_event.get("resolved", false)):
		_status.text = "Событие уже решено: " + String(_event.get("choice", ""))
	else:
		_status.text = "Выбор изменит буфер вылазки. Решение сохраняется до возврата в хаб."
	_publish_deferred()

func _publish_deferred() -> void:
	await get_tree().process_frame
	_publish_debug()

func close() -> void:
	_root.visible = false
	_publish_debug()

func _on_choice(choice_id: String) -> void:
	if bool(_event.get("resolved", false)):
		return
	close()
	choice_selected.emit(choice_id)

func _css_scale() -> Vector2:
	if not OS.has_feature("web"):
		return Vector2.ONE
	var vp := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if vp.x <= 0.0 or vp.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / vp.x, ch / vp.y)

func get_debug_rects() -> Dictionary:
	var scale := _css_scale()
	var data := {
		"visible": _root.visible,
		"event": String(_event.get("id", "")),
		"resolved": bool(_event.get("resolved", false)),
		"buttons": {},
		"status": _status.text,
	}
	for key in _buttons:
		var rect: Rect2 = (_buttons[key] as Button).get_global_rect()
		data["buttons"][key] = {
			"text": (_buttons[key] as Button).text,
			"x": rect.position.x * scale.x, "y": rect.position.y * scale.y,
			"w": rect.size.x * scale.x, "h": rect.size.y * scale.y,
		}
	return data

func _publish_debug() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__dymok_event_modal = " + JSON.stringify(get_debug_rects()))
