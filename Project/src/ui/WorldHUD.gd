class_name WorldHUD
extends CanvasLayer

## Compact hub/expedition HUD: a thin status strip, location title and a small
## action grid. The world stays readable; no full-width web-card header.

signal party_requested()
signal passive_requested()
signal save_requested()
signal menu_requested()
signal expedition_requested()
signal return_requested()
signal justice_requested()

const INK := Color(0.84, 0.82, 0.76)
const MUTED := Color(0.58, 0.57, 0.52)
const BRASS := Color(0.76, 0.60, 0.32)
const RUST := Color(0.70, 0.39, 0.26)

var _root: Control
var _top: PanelContainer
var _currency: Label
var _materials: Label
var _day: Label
var _title: Label
var _subtitle: Label
var _toast: Label
var _toast_panel: PanelContainer
var _hint: Label
var _hint_panel: PanelContainer
var _buttons: Dictionary = {}
var _mobile: bool = false
var _button_height: int = 36
var _font: int = 13
var _expedition_mode: bool = false
var _nav: GridContainer

func _ready() -> void:
	layer = 12
	_mobile = is_mobile_layout()
	_button_height = 84 if _mobile else 36
	_font = 15 if _mobile else 12
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_status()
	_build_location()
	_build_nav()
	_build_messages()
	refresh_state()

static func is_mobile_layout() -> bool:
	if OS.has_feature("web"):
		var css_width := float(JavaScriptBridge.eval("window.innerWidth"))
		if css_width > 0.0 and css_width < 1000.0:
			return true
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var size: Vector2 = (tree.root as Viewport).get_visible_rect().size
		if size.y < 660.0 or size.x < 1000.0:
			return true
	var window_size := DisplayServer.window_get_size()
	return window_size.x > 0.0 and (window_size.y < 660.0 or window_size.x < 1000.0)

func _panel_style(bg: Color, border: Color, border_left: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.border_width_left = border_left
	style.set_corner_radius_all(2)
	return style

func _build_status() -> void:
	_top = PanelContainer.new()
	_top.anchor_left = 0.0
	_top.anchor_right = 0.0
	_top.anchor_top = 0.0
	_top.anchor_bottom = 0.0
	_top.offset_left = 10
	_top.offset_right = 10 + (470 if _mobile else 356)
	_top.offset_top = 8
	_top.offset_bottom = 8 + (74 if _mobile else 48)
	_top.add_theme_stylebox_override("panel", _panel_style(
		Color(0.035, 0.033, 0.030, 0.88), Color(0.30, 0.25, 0.17, 0.82), 2
	))
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	_top.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	margin.add_child(box)
	var row_one := HBoxContainer.new()
	row_one.add_theme_constant_override("separation", 8)
	box.add_child(row_one)
	_currency = _make_label("", _font, INK)
	_currency.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_one.add_child(_currency)
	_day = _make_label("", _font - 2, RUST)
	_day.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row_one.add_child(_day)
	var row_two := HBoxContainer.new()
	row_two.add_theme_constant_override("separation", 8)
	box.add_child(row_two)
	_materials = _make_label("", _font - 3, Color(0.66, 0.65, 0.57))
	_materials.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_two.add_child(_materials)

func _build_location() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 7
	center.offset_bottom = 54 if _mobile else 44
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)
	_title = _make_label("ЛАУНДЖ-БАР «ДЫМОК»", _font + 4, BRASS)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.02, 0.92))
	_title.add_theme_constant_override("shadow_offset_x", 2)
	_title.add_theme_constant_override("shadow_offset_y", 2)
	box.add_child(_title)
	_subtitle = _make_label("Новосибирск · Немировича 147", _font - 4, MUTED)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)

func _build_nav() -> void:
	_nav = GridContainer.new()
	_nav.columns = 3
	_nav.add_theme_constant_override("h_separation", 3)
	_nav.add_theme_constant_override("v_separation", 3)
	_nav.anchor_left = 1.0
	_nav.anchor_right = 1.0
	_nav.anchor_top = 0.0
	_nav.anchor_bottom = 0.0
	_nav.offset_left = -(310 if _mobile else 270)
	_nav.offset_right = -10
	_nav.offset_top = 8
	_nav.offset_bottom = 8 + (174 if _mobile else 78)
	_root.add_child(_nav)
	_add_button("party", "Отряд", party_requested, 86)
	_add_button("passive", "Древо", passive_requested, 86)
	_add_button("save", "Сохр.", save_requested, 86)
	_add_button("menu", "Меню", menu_requested, 86)
	_add_button("justice", "Дела", justice_requested, 86)
	_add_button("expedition", "Выйти", expedition_requested, 86)
	_buttons["expedition"].visible = false
	_add_button("return", "Лаундж", return_requested, 86)
	_buttons["return"].visible = false

func _build_messages() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.offset_left = -(220 if not _mobile else 300)
	_toast_panel.offset_right = (220 if not _mobile else 300)
	_toast_panel.offset_top = -62
	_toast_panel.offset_bottom = -16
	_toast_panel.add_theme_stylebox_override("panel", _panel_style(
		Color(0.035, 0.033, 0.030, 0.92), Color(BRASS.r, BRASS.g, BRASS.b, 0.58)
	))
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast_panel)
	_toast = _make_label("", _font, INK)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_panel.add_child(_toast)
	_toast_panel.visible = false

	_hint_panel = PanelContainer.new()
	_hint_panel.anchor_left = 0.0
	_hint_panel.anchor_right = 0.0
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = 10
	_hint_panel.offset_right = 10 + (420 if _mobile else 300)
	_hint_panel.offset_top = -54 if _mobile else -42
	_hint_panel.offset_bottom = -10
	_hint_panel.add_theme_stylebox_override("panel", _panel_style(
		Color(0.035, 0.033, 0.030, 0.84), Color(0.40, 0.35, 0.24, 0.62)
	))
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_panel)
	_hint = _make_label("", _font - 2, Color(0.80, 0.76, 0.65))
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.clip_text = true
	_hint_panel.add_child(_hint)
	_hint_panel.visible = false

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	return style

func _add_button(key: String, text: String, signal_ref: Signal, width: int) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width + (24 if _mobile else 0), _button_height)
	button.add_theme_font_size_override("font_size", maxi(11, _font - 1))
	button.clip_text = true
	button.add_theme_stylebox_override("normal", _button_style(
		Color(0.075, 0.070, 0.060, 0.90), Color(0.28, 0.24, 0.18, 0.92)
	))
	button.add_theme_stylebox_override("hover", _button_style(
		Color(0.14, 0.12, 0.09, 0.96), Color(0.62, 0.48, 0.26, 0.95)
	))
	button.add_theme_stylebox_override("pressed", _button_style(
		Color(0.20, 0.16, 0.10, 0.98), Color(0.76, 0.60, 0.32, 0.95)
	))
	button.pressed.connect(func() -> void: signal_ref.emit())
	_nav.add_child(button)
	_buttons[key] = button

func set_context(title: String, subtitle: String, expedition_mode: bool = false) -> void:
	_expedition_mode = expedition_mode
	_title.text = title
	_subtitle.text = subtitle
	if _buttons.has("expedition"):
		_buttons["expedition"].visible = not expedition_mode
	if _buttons.has("return"):
		_buttons["return"].visible = expedition_mode
	if _buttons.has("justice"):
		_buttons["justice"].visible = not expedition_mode

func add_expedition_button(parent: Control) -> void:
	if _buttons.has("expedition"):
		return
	_add_button("expedition", "Выйти", expedition_requested, 86)
	_buttons["expedition"].visible = not _expedition_mode

func add_return_button(parent: Control) -> void:
	if _buttons.has("return"):
		return
	_add_button("return", "Лаундж", return_requested, 86)
	_buttons["return"].visible = _expedition_mode

func refresh_state() -> void:
	if not is_instance_valid(_currency):
		return
	_currency.text = "Тугрики %d   Жижа %d   Премии %d" % [
		GameState.wallet.tugriki, GameState.wallet.zhizha, GameState.wallet.premii
	]
	_materials.text = "Дерево %d · Строймат %d · Камень %d" % [
		int(GameState.materials.get("wood", 0)),
		int(GameState.materials.get("building_materials", 0)),
		int(GameState.materials.get("stone", 0)),
	]
	var wanted := int(GameState.hub_state.get("wanted_runs_left", 0))
	var prison_cycles := int(GameState.hub_state.get("prison_cycles_skipped", 0))
	var prison_debuff := int(GameState.hub_state.get("prison_debuff", 0))
	var flags := ""
	if wanted > 0:
		flags += " · РОЗЫСК %d" % wanted
	if prison_cycles > 0:
		flags += " · ТЮРЬМА %d" % prison_cycles
	if prison_debuff > 0:
		flags += " · СУДИМОСТЬ %d" % prison_debuff
	_day.text = "Вылазка №%d%s" % [int(GameState.hub_state.get("expedition_day", 1)), flags]
	if OS.has_feature("web"):
		var data := {
			"title": _title.text,
			"subtitle": _subtitle.text,
			"currency": _currency.text,
			"materials": _materials.text,
			"day": _day.text,
			"buttons": {},
		}
		var scale := _css_scale()
		for key in _buttons:
			var button: Button = _buttons[key]
			var rect := button.get_global_rect()
			data["buttons"][key] = {
				"x": rect.get_center().x * scale.x, "y": rect.get_center().y * scale.y,
				"w": rect.size.x * scale.x, "h": rect.size.y * scale.y, "visible": button.visible,
			}
		data["status"] = {
			"x": _top.get_global_rect().position.x * scale.x,
			"y": _top.get_global_rect().position.y * scale.y,
			"w": _top.get_global_rect().size.x * scale.x,
			"h": _top.get_global_rect().size.y * scale.y,
		}
		JavaScriptBridge.eval("window.__dymok_world_hud = " + JSON.stringify(data))

func _css_scale() -> Vector2:
	if not OS.has_feature("web"):
		return Vector2.ONE
	var vp := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if vp.x <= 0.0 or vp.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / vp.x, ch / vp.y)

func set_hint(text: String) -> void:
	if not is_instance_valid(_hint):
		return
	_hint.text = text
	_hint_panel.visible = not text.is_empty()

func show_toast(text: String, duration: float = 3.0) -> void:
	_toast.text = text
	_toast_panel.visible = true
	_toast.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func() -> void: _toast_panel.visible = false)
