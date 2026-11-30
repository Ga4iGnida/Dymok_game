class_name WorldHUD
extends CanvasLayer

## Hub and expedition HUD: compact dark status strip and reachable actions.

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
var _button_height: int = 46
var _font: int = 14
var _expedition_mode: bool = false
var _portraits: Array[PortraitView] = []

func _ready() -> void:
	layer = 12
	_mobile = is_mobile_layout()
	_button_height = 84 if _mobile else 46
	_font = 17 if _mobile else 14
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_top = PanelContainer.new()
	_top.anchor_left = 0.0
	_top.anchor_right = 1.0
	_top.offset_left = 10
	_top.offset_right = -10
	_top.offset_top = 8
	_top.offset_bottom = 8 + (132 if _mobile else 82)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.043, 0.039, 0.98)
	style.border_color = Color(0.25, 0.22, 0.17, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	_top.add_theme_stylebox_override("panel", style)
	_root.add_child(_top)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_top.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)
	_title = _make_label("ЛАУНДЖ-БАР «ДЫМОК»", _font + 1, BRASS)
	info.add_child(_title)
	_subtitle = _make_label("Новосибирск · Немировича 147", _font - 3, MUTED)
	info.add_child(_subtitle)
	_currency = _make_label("", _font - 1, INK)
	info.add_child(_currency)
	_materials = _make_label("", _font - 3, Color(0.66, 0.65, 0.57))
	info.add_child(_materials)
	_day = _make_label("", _font - 3, RUST)
	info.add_child(_day)
	var portrait_row := HBoxContainer.new()
	portrait_row.add_theme_constant_override("separation", 3)
	portrait_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_row.visible = not _mobile
	row.add_child(portrait_row)
	for i in range(4):
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(32, 32)
		portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait_row.add_child(portrait)
		_portraits.append(portrait)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	row.add_child(actions)
	_add_button(actions, "party", "Отряд\n(1+3)", party_requested, 90 if _mobile else 70)
	_add_button(actions, "passive", "Пассивки", passive_requested, 100 if _mobile else 82)
	_add_button(actions, "save", "Сохранить", save_requested, 96 if _mobile else 82)
	_add_button(actions, "menu", "Меню", menu_requested, 80 if _mobile else 64)
	_add_button(actions, "justice", "Дела", justice_requested, 72 if _mobile else 60)
	_add_button(actions, "expedition", "Выйти", expedition_requested, 116 if _mobile else 86)
	_add_button(actions, "return", "В лаундж", return_requested, 116 if _mobile else 86)
	_buttons["expedition"].visible = false
	_buttons["return"].visible = false
	_toast_panel = _make_banner(BRASS)
	_toast = _toast_panel.get_meta("label")
	_toast_panel.visible = false
	_root.add_child(_toast_panel)
	_hint_panel = _make_banner(Color(0.60, 0.57, 0.48))
	_hint = _hint_panel.get_meta("label")
	_hint_panel.visible = false
	_root.add_child(_hint_panel)
	_place_banners()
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

func _make_banner(color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.038, 0.036, 0.032, 0.95)
	style.border_color = Color(color.r, color.g, color.b, 0.62)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _make_label("", 16 if _mobile else _font, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(label)
	panel.set_meta("label", label)
	return panel

func _place_banners() -> void:
	var view_size := get_viewport().get_visible_rect().size
	if _mobile:
		var toast_width := maxi(320, mini(720, int(view_size.x) - 24))
		var side := (view_size.x - toast_width) * 0.5
		_toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE, false)
		_toast_panel.offset_left = side
		_toast_panel.offset_right = -side
		_toast_panel.offset_top = -58
		_toast_panel.offset_bottom = -18
		var hint_width := maxi(240, mini(480, int(view_size.x) - 340))
		_hint_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT, false)
		_hint_panel.offset_left = 12
		_hint_panel.offset_right = 12 + hint_width
		_hint_panel.offset_top = -58
		_hint_panel.offset_bottom = -18
	else:
		_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP, false)
		_toast_panel.offset_left = -420
		_toast_panel.offset_right = 420
		_toast_panel.offset_top = 124
		_toast_panel.offset_bottom = 162
		_hint_panel.set_anchors_preset(Control.PRESET_CENTER_TOP, false)
		_hint_panel.offset_left = -420
		_hint_panel.offset_right = 420
		_hint_panel.offset_top = 168
		_hint_panel.offset_bottom = 198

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
	style.set_corner_radius_all(3)
	return style

func _add_button(parent: Control, key: String, text: String, signal_ref: Signal, width: int) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, _button_height)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", maxi(12, _font - 2))
	button.clip_text = true
	button.add_theme_stylebox_override("normal", _button_style(
		Color(0.10, 0.095, 0.085, 0.97), Color(0.30, 0.26, 0.19, 0.95)
	))
	button.add_theme_stylebox_override("hover", _button_style(
		Color(0.16, 0.14, 0.11, 0.98), Color(0.62, 0.48, 0.26, 0.95)
	))
	button.add_theme_stylebox_override("pressed", _button_style(
		Color(0.20, 0.16, 0.10, 0.98), Color(0.76, 0.60, 0.32, 0.95)
	))
	button.pressed.connect(func() -> void: signal_ref.emit())
	parent.add_child(button)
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
	var button := Button.new()
	button.text = "Выйти на вылазку"
	button.custom_minimum_size = Vector2(150 if not _mobile else 230, _button_height)
	button.add_theme_font_size_override("font_size", maxi(12, _font - 2))
	button.add_theme_stylebox_override("normal", _button_style(
		Color(0.14, 0.10, 0.06, 0.98), Color(0.62, 0.47, 0.24, 0.95)
	))
	button.pressed.connect(func() -> void: expedition_requested.emit())
	parent.add_child(button)
	_buttons["expedition"] = button

func add_return_button(parent: Control) -> void:
	if _buttons.has("return"):
		return
	var button := Button.new()
	button.text = "В Лаундж-бар"
	button.custom_minimum_size = Vector2(150 if not _mobile else 220, _button_height)
	button.add_theme_font_size_override("font_size", maxi(12, _font - 2))
	button.add_theme_stylebox_override("normal", _button_style(
		Color(0.10, 0.11, 0.10, 0.98), Color(0.46, 0.44, 0.35, 0.95)
	))
	button.pressed.connect(func() -> void: return_requested.emit())
	parent.add_child(button)
	_buttons["return"] = button

func refresh_state() -> void:
	if not is_instance_valid(_currency):
		return
	_currency.text = "Тугрики %d   ·   Жижа %d   ·   Премии %d" % [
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
		flags += "   ·   РОЗЫСК: %d" % wanted
	if prison_cycles > 0:
		flags += "   ·   ТЮРЬМА: %d" % prison_cycles
	if prison_debuff > 0:
		flags += "   ·   СУДИМОСТЬ: %d" % prison_debuff
	_day.text = "Вылазка №%d%s" % [int(GameState.hub_state.get("expedition_day", 1)), flags]
	for i in range(_portraits.size()):
		var party: Array = GameState.active_party_ids
		if i < party.size():
			var id := String(party[i])
			_portraits[i].set_character(id, id, BRASS)
			_portraits[i].custom_minimum_size = Vector2(32, 32)
		else:
			_portraits[i].visible = false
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
