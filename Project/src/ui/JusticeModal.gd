class_name JusticeModal
extends CanvasLayer

## Розыск и Тюрьма: три выхода из тюрьмы, откуп/переждать розыск,
## наглядный штраф и дебаф «Судимость».

var _root: Control
var _panel: PanelContainer
var _wanted: Label
var _prison: Label
var _status: Label
var _buttons: Dictionary = {}
var _mobile: bool = false

func _ready() -> void:
	layer = 32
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
	_panel.custom_minimum_size = Vector2(1000 if _mobile else 760, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.047, 0.038, 0.99)
	style.border_color = Color(0.62, 0.30, 0.22, 0.98)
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
	var title := _label("РОЗЫСК И ТЮРЬМА", 28 if _mobile else 24, Color(0.96, 0.77, 0.26))
	box.add_child(title)
	_wanted = _label("", 18 if _mobile else 15, Color(0.90, 0.70, 0.48))
	box.add_child(_wanted)
	var wanted_row := HBoxContainer.new()
	wanted_row.add_theme_constant_override("separation", 8)
	box.add_child(wanted_row)
	_add_button(wanted_row, "bribe", "Откупиться", 180)
	_add_button(wanted_row, "clear", "Замять дело (квест)", 230)
	_add_button(wanted_row, "dev_wanted", "Начать розыск (dev)", 230)
	_prison = _label("", 18 if _mobile else 15, Color(0.86, 0.48, 0.42))
	box.add_child(_prison)
	var prison_row := HBoxContainer.new()
	prison_row.add_theme_constant_override("separation", 8)
	box.add_child(prison_row)
	_add_button(prison_row, "bail", "Заплатить залог", 190)
	_add_button(prison_row, "serve", "Отсидеть срок", 180)
	_add_button(prison_row, "dev_prison", "Посадить (dev)", 180)
	_status = _label("", 17 if _mobile else 14, Color(0.68, 0.78, 0.55))
	box.add_child(_status)
	var close_row := HBoxContainer.new()
	box.add_child(close_row)
	_add_button(close_row, "close", "Закрыть", 130)
	_publish_debug()

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _add_button(parent: Control, key: String, text: String, width: int) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width if not _mobile else 250, 72 if _mobile else 44)
	button.add_theme_font_size_override("font_size", 17 if _mobile else 14)
	button.clip_text = true
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.105, 0.088, 0.068, 0.98)
	style.border_color = Color(0.42, 0.34, 0.20, 0.98)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	button.add_theme_stylebox_override("normal", style)
	button.pressed.connect(_on_action.bind(key))
	parent.add_child(button)
	_buttons[key] = button

func open() -> void:
	_root.visible = true
	_refresh()
	_publish_deferred()

func close() -> void:
	_root.visible = false
	_publish_debug()

func _publish_deferred() -> void:
	await get_tree().process_frame
	_publish_debug()

func _refresh() -> void:
	var wanted: Dictionary = GameState.get_wanted_status()
	if bool(wanted["active"]):
		_wanted.text = "РОЗЫСК: %d вылазок · %s · откуп %d Тугриков" % [
			int(wanted["runs_left"]), String(wanted["reason"]), int(wanted["bribe_cost"])
		]
	else:
		_wanted.text = "РОЗЫСК: не активен. Новых правонарушений нет."
	_buttons["bribe"].disabled = not bool(wanted["active"])
	_buttons["clear"].disabled = not bool(wanted["active"])
	_buttons["dev_wanted"].disabled = bool(wanted["active"])
	var prison: Dictionary = GameState.get_prison_status()
	_prison.text = "ТЮРЬМА: циклов %d · штраф %d Тугриков · «Судимость» %d вылазок · залог %d" % [
		int(prison["cycles_left"]), int(prison["fine"]), int(prison["debuff_runs"]), int(prison["bail_cost"])
	]
	_buttons["bail"].disabled = not bool(prison["active"])
	_buttons["serve"].disabled = false
	_buttons["dev_prison"].disabled = false
	_status.text = "Залог выводит сразу. Отсидка замораживает очереди построек и даёт «Судимость»."

func _on_action(action: String) -> void:
	match action:
		"bribe":
			if GameState.pay_wanted_bribe():
				_status.text = "Розыск снят через теневые связи."
			else:
				_status.text = "Не хватает Тугриков на откуп."
		"clear":
			GameState.clear_wanted()
			_status.text = "Дело замять: ориентировка снята по квесту."
		"dev_wanted":
			GameState.start_wanted(3, "Полицейский супербосс")
			_status.text = "Розыск запущен: 3 успешные вылазки до спада."
		"bail":
			if GameState.pay_prison_bail():
				_status.text = "Залог внесён. Тюрьма закрыта, «Судимость» снята."
			else:
				_status.text = "Не хватает Тугриков на залог."
		"serve":
			GameState.apply_prison()
			_status.text = "Срок отсижен: циклы построек пропущены, штраф списан, «Судимость» активна."
		"dev_prison":
			GameState.apply_prison()
			_status.text = "Dev: применены пропуск циклов, штраф и «Судимость»."
		"close":
			close()
			return
	_refresh()
	_publish_deferred()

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
	var data := {"visible": _root.visible, "buttons": {}, "wanted": _wanted.text, "prison": _prison.text, "status": _status.text}
	for key in _buttons:
		var rect: Rect2 = (_buttons[key] as Button).get_global_rect()
		data["buttons"][key] = {
			"x": rect.position.x * scale.x, "y": rect.position.y * scale.y,
			"w": rect.size.x * scale.x, "h": rect.size.y * scale.y,
		}
	return data

func _publish_debug() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__dymok_justice = " + JSON.stringify(get_debug_rects()))
