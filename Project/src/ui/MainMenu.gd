extends Control

## Главное меню. Весь UI собирается в _ready: сцена содержит только корневой Control.
## Фон и атмосфера рисуются без шейдеров; web-E2E получает координаты через window.__dymok_menu.

const BG_PATH := "res://assets/generated/main_menu_bg.png"
const TITLE_TEXT := "ДЫМОК"
const SUBTITLE_TEXT := "Tactical Turn-Based Roguelite RPG · Новосибирск"
const VERSION_TEXT := "v0.22 Gritty 90s"
const MENU_PATH := "res://src/ui/MainMenu.tscn"

const C_NAVY := Color(0.030, 0.026, 0.022, 1.0)
const C_PANEL := Color(0.050, 0.043, 0.035, 0.970)
const C_AMBER := Color(0.980, 0.790, 0.340, 1.0)
const C_AMBER_DIM := Color(0.500, 0.370, 0.170, 1.0)
const C_TEXT := Color(0.880, 0.850, 0.760, 1.0)
const C_MUTED := Color(0.550, 0.520, 0.450, 1.0)

var _bg_texture: Texture2D = null
var _main_buttons: Dictionary = {}
var _weapon_buttons: Array[Button] = []
var _speed_buttons: Array[Button] = []
var _weapon_keys: Array[String] = []
var _weapon_names: Array[String] = []
var _title_label: Label = null
var _subtitle_label: Label = null
var _menu_vbox: VBoxContainer = null
var _left_root: MarginContainer = null
var _speed_hint: Label = null
var _modal_dim: ColorRect = null
var _modal_panel: PanelContainer = null
var _new_game_box: VBoxContainer = null
var _settings_box: VBoxContainer = null
var _confirm_box: VBoxContainer = null
var _weapon_close: Button = null
var _settings_close: Button = null
var _reset_button: Button = null
var _confirm_yes: Button = null
var _confirm_no: Button = null

var _selected_weapon: String = ""
var _modal_state: String = "none"
var _status: String = "ready"
var _has_save: bool = false
var _speed_index: int = 0
var _next_publish_ms: int = 0


## Виньетка, подсветка ламп и медленные искры — без шейдеров и без внешних ресурсов.
class AtmosphereLayer:
	extends Control

	var time: float = 0.0

	func _process(delta: float) -> void:
		time += delta
		queue_redraw()

	func _draw() -> void:
		var s := size
		if s.x <= 0.0 or s.y <= 0.0:
			return
		var scrim_w := minf(620.0, s.x * 0.55)
		var strips := 18
		var strip_w := scrim_w / float(strips)
		for i in strips:
			var a := 0.90 * pow(1.0 - float(i) / float(strips), 1.7)
			draw_rect(Rect2(float(i) * strip_w, 0.0, strip_w + 1.0, s.y), Color(0.015, 0.012, 0.009, a))
		for i in 8:
			var band := 9.0
			var fade := 1.0 - float(i) / 8.0
			draw_rect(Rect2(0.0, float(i) * band, s.x, band + 1.0), Color(0.012, 0.010, 0.007, 0.30 * fade))
			draw_rect(Rect2(0.0, s.y - float(i) * band - band, s.x, band + 1.0), Color(0.012, 0.010, 0.007, 0.38 * fade))
			draw_rect(Rect2(float(i) * band, 0.0, band + 1.0, s.y), Color(0.012, 0.010, 0.007, 0.22 * fade))
			draw_rect(Rect2(s.x - float(i) * band - band, 0.0, band + 1.0, s.y), Color(0.012, 0.010, 0.007, 0.22 * fade))
		_glow(Vector2(s.x * 0.58, s.y * 0.28))
		_glow(Vector2(s.x * 0.34, s.y * 0.46))
		for i in 26:
			var seed := float(i) * 1.618
			var speed := 12.0 + float(i % 7) * 3.0
			var drift := sin(time * (0.4 + float(i % 5) * 0.07) + seed) * 24.0
			var x := fmod(seed * 137.0 + drift + s.x, s.x)
			var y := fmod(s.y * 0.95 - time * speed + seed * 41.0, s.y)
			var a := 0.08 + 0.16 * (0.5 + 0.5 * sin(time * 1.7 + seed))
			draw_rect(Rect2(x, y, 3.0, 3.0), Color(1.0, 0.64, 0.25, a))

	func _glow(p: Vector2) -> void:
		for i in 5:
			var r := 18.0 + float(i) * 17.0
			var a := maxf(0.006, 0.040 - float(i) * 0.006)
			draw_rect(Rect2(p.x - r, p.y - r, r * 2.0, r * 2.0), Color(1.0, 0.69, 0.30, a))


func _ready() -> void:
	for i in WeaponProficiency.CATEGORY_KEYS.size():
		_weapon_keys.append(String(WeaponProficiency.CATEGORY_KEYS[i]))
		_weapon_names.append(WeaponProficiency.CATEGORY_NAMES[i])
	if ResourceLoader.exists(BG_PATH):
		_bg_texture = ResourceLoader.load(BG_PATH) as Texture2D
	if _bg_texture != null:
		var bg := TextureRect.new()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.texture = _bg_texture
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bg.modulate = Color(0.94, 0.92, 0.86, 1.0)
		add_child(bg)
	var atmosphere := AtmosphereLayer.new()
	atmosphere.set_anchors_preset(Control.PRESET_FULL_RECT)
	atmosphere.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(atmosphere)
	_build_menu()
	_build_modal()
	_apply_responsive()
	_refresh_save_state()
	_publish_debug()


func _draw() -> void:
	if _bg_texture != null:
		return
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, s), C_NAVY)
	for i in 20:
		var h := s.y * 0.72 / 20.0
		var t := float(i) / 20.0
		draw_rect(Rect2(0.0, float(i) * h, s.x, h + 1.0), Color(0.04 + t * 0.03, 0.035 + t * 0.02, 0.03 + t * 0.015, 1.0))
	for i in 46:
		var x := fmod(float(i) * 271.0, s.x)
		var y := fmod(float(i) * 137.0, s.y * 0.55) + 12.0
		draw_rect(Rect2(x, y, 2.0, 2.0), Color(0.75, 0.86, 1.0, 0.25 + float(i % 4) * 0.12))
	for i in 22:
		var bw := s.x / 22.0 + 2.0
		var bh := 40.0 + float((i * 37) % 11) * 12.0
		var bx := float(i) * bw
		var by := s.y * 0.72 - bh
		draw_rect(Rect2(bx, by, bw, bh), Color(0.020, 0.035, 0.070, 1.0))
		for w in 3:
			for row in 3:
				if (i + w + row) % 3 == 0:
					draw_rect(Rect2(bx + 4.0 + float(w) * 10.0, by + 6.0 + float(row) * 12.0, 4.0, 4.0), Color(1.0, 0.72, 0.30, 0.55))
	draw_rect(Rect2(0.0, s.y * 0.72, s.x, s.y * 0.28), Color(0.055, 0.075, 0.115, 1.0))
	for i in 12:
		var y := s.y * 0.72 + float(i) * s.y * 0.28 / 12.0
		draw_rect(Rect2(0.0, y, s.x, 2.0), Color(0.15, 0.20, 0.27, 0.35))
	for i in 3:
		var p := Vector2(s.x * (0.34 + float(i) * 0.22), s.y * (0.42 - float(i % 2) * 0.07))
		for j in 4:
			var r := 16.0 + float(j) * 15.0
			draw_rect(Rect2(p.x - r, p.y - r, r * 2.0, r * 2.0), Color(1.0, 0.68, 0.28, maxf(0.006, 0.035 - float(j) * 0.006)))


func _build_menu() -> void:
	_left_root = MarginContainer.new()
	_left_root.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_root.offset_left = 56.0
	_left_root.offset_top = 52.0
	_left_root.offset_right = 560.0
	_left_root.offset_bottom = -44.0
	_left_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_root)
	_menu_vbox = VBoxContainer.new()
	_menu_vbox.add_theme_constant_override("separation", 10)
	_left_root.add_child(_menu_vbox)

	_title_label = _make_label(TITLE_TEXT, 68, C_AMBER)
	_title_label.add_theme_constant_override("outline_size", 4)
	_title_label.add_theme_color_override("font_outline_color", Color(0.01, 0.008, 0.006, 1.0))
	_menu_vbox.add_child(_title_label)
	_subtitle_label = _make_label(SUBTITLE_TEXT, 18, C_MUTED)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.custom_minimum_size = Vector2(0.0, 26.0)
	_menu_vbox.add_child(_subtitle_label)
	var divider := ColorRect.new()
	divider.color = Color(0.98, 0.79, 0.34, 0.55)
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_vbox.add_child(divider)

	_main_buttons["continue"] = _make_main_button("Продолжить", _on_continue)
	_main_buttons["new_game"] = _make_main_button("Новая игра", _on_new_game)
	_main_buttons["passive"] = _make_main_button("Дерево пассивок (Демо)", _on_passive)
	_main_buttons["sandbox"] = _make_main_button("Тест боя (Песочница)", _on_sandbox)
	_main_buttons["settings"] = _make_main_button("Настройки", _on_settings)

	var version := _make_label(VERSION_TEXT, 16, Color(0.58, 0.53, 0.43, 1.0))
	version.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -230.0
	version.offset_top = -42.0
	version.offset_right = -28.0
	version.offset_bottom = -14.0
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(version)


func _make_main_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 84.0)
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_button(b, 24)
	b.pressed.connect(action)
	_menu_vbox.add_child(b)
	return b


func _build_modal() -> void:
	_modal_dim = ColorRect.new()
	_modal_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_dim.color = Color(0.010, 0.008, 0.006, 0.84)
	_modal_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_dim.add_child(center)
	_modal_panel = PanelContainer.new()
	_modal_panel.custom_minimum_size = Vector2(720.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = C_PANEL
	panel_style.border_color = C_AMBER_DIM
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 24.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_top = 20.0
	panel_style.content_margin_bottom = 20.0
	_modal_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(_modal_panel)
	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	_modal_panel.add_child(root_box)

	_new_game_box = VBoxContainer.new()
	_new_game_box.add_theme_constant_override("separation", 10)
	root_box.add_child(_new_game_box)
	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 10)
	root_box.add_child(_settings_box)
	_confirm_box = VBoxContainer.new()
	_confirm_box.add_theme_constant_override("separation", 10)
	root_box.add_child(_confirm_box)

	_build_new_game_box()
	_build_settings_box()
	_build_confirm_box()
	_modal_dim.visible = false


func _build_new_game_box() -> void:
	var header := _make_label("Выберите стартовое оружие", 28, C_AMBER)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_new_game_box.add_child(header)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_new_game_box.add_child(grid)
	for i in _weapon_keys.size():
		var b := Button.new()
		b.text = _weapon_names[i]
		b.custom_minimum_size = Vector2(180.0, 84.0)
		_style_button(b, 18, true)
		b.pressed.connect(_on_weapon_selected.bind(_weapon_keys[i]))
		grid.add_child(b)
		_weapon_buttons.append(b)
	var hint := _make_label("Новобранец: 60 владения выбранным типом, 50 — остальным.", 16, C_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_new_game_box.add_child(hint)
	_weapon_close = _modal_button("Отмена", _on_modal_close)
	_new_game_box.add_child(_weapon_close)


func _build_settings_box() -> void:
	var header := _make_label("Настройки", 28, C_AMBER)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_box.add_child(header)
	_settings_box.add_child(_make_label("Скорость боя", 18, C_TEXT))
	var speeds := HBoxContainer.new()
	speeds.add_theme_constant_override("separation", 10)
	_settings_box.add_child(speeds)
	var group := ButtonGroup.new()
	for i in 3:
		var b := Button.new()
		b.text = "×%d" % (i + 1)
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0.0, 84.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(b, 22, true)
		b.pressed.connect(_on_speed.bind(i))
		speeds.add_child(b)
		_speed_buttons.append(b)
	_speed_hint = _make_label("Текущая скорость: ×1", 16, C_MUTED)
	_settings_box.add_child(_speed_hint)
	_reset_button = _modal_button("Сбросить сохранение", _on_reset_request)
	_settings_box.add_child(_reset_button)
	_settings_close = _modal_button("Назад", _on_modal_close)
	_settings_box.add_child(_settings_close)


func _build_confirm_box() -> void:
	var header := _make_label("Удалить сохранение?", 28, C_AMBER)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_box.add_child(header)
	_confirm_box.add_child(_make_label("Весь прогресс будет стёрт. Отменить это нельзя.", 18, C_TEXT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_confirm_box.add_child(row)
	_confirm_yes = _modal_button("Да, удалить", _on_reset_confirm)
	_confirm_yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_confirm_yes)
	_confirm_no = _modal_button("Отмена", _on_reset_cancel)
	_confirm_no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_confirm_no)


func _modal_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 84.0)
	_style_button(b, 22)
	b.pressed.connect(action)
	return b


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style_button(b: Button, font_size: int, accent: bool = false) -> void:
	var border := C_AMBER_DIM if accent else Color(0.26, 0.22, 0.15, 1.0)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.047, 0.038, 0.95)
	normal.border_color = border
	normal.set_border_width_all(2)
	normal.set_border_width(SIDE_LEFT, 6)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 18.0
	normal.content_margin_right = 18.0
	normal.content_margin_top = 10.0
	normal.content_margin_bottom = 10.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.115, 0.095, 0.070, 0.98)
	hover.border_color = C_AMBER
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.180, 0.125, 0.060, 1.0)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.035, 0.031, 0.026, 0.72)
	disabled.border_color = Color(0.15, 0.13, 0.10, 1.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_AMBER)
	b.add_theme_color_override("font_pressed_color", C_AMBER)
	b.add_theme_color_override("font_focus_color", C_TEXT)
	b.add_theme_color_override("font_disabled_color", Color(0.58, 0.64, 0.72, 1.0))


func _apply_responsive() -> void:
	if _left_root == null or _title_label == null:
		return
	var h := get_viewport().get_visible_rect().size.y
	var compact := h < 660.0
	var tiny := h < 560.0
	_left_root.offset_top = 14.0 if tiny else (24.0 if compact else 52.0)
	_left_root.offset_bottom = -12.0 if tiny else (-18.0 if compact else -44.0)
	_left_root.offset_left = 40.0 if tiny else (48.0 if compact else 56.0)
	_left_root.offset_right = 520.0 if tiny else (540.0 if compact else 560.0)
	_menu_vbox.add_theme_constant_override("separation", 2 if tiny else (4 if compact else 10))
	_title_label.add_theme_font_size_override("font_size", 38 if tiny else (46 if compact else 68))
	_subtitle_label.add_theme_font_size_override("font_size", 13 if tiny else (15 if compact else 18))
	_subtitle_label.custom_minimum_size.y = 18.0 if tiny else (22.0 if compact else 26.0)
	for b in _main_buttons.values():
		b.custom_minimum_size.y = 82.0
	if _modal_panel != null:
		_modal_panel.custom_minimum_size.x = 640.0 if h < 660.0 else 720.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_responsive()
		_schedule_publish()


func _process(_delta: float) -> void:
	if OS.has_feature("web") and Time.get_ticks_msec() >= _next_publish_ms:
		_publish_debug()
		_next_publish_ms = Time.get_ticks_msec() + 250


func _game_state() -> Node:
	return get_node_or_null("/root/GameState")


func _save_manager() -> Node:
	return get_node_or_null("/root/SaveManager")


func _scene_call(method: String, arg: Variant = null) -> void:
	var sm := get_node_or_null("/root/SceneManager")
	if sm == null or not sm.has_method(method):
		_status = "scene_manager_unavailable:" + method
		_publish_debug()
		return
	if arg == null:
		sm.call(method)
	else:
		sm.call(method, arg)
	_status = "scene:" + method
	_publish_debug()


func _refresh_save_state() -> void:
	_has_save = false
	var gs := _game_state()
	if gs != null and gs.has_method("has_save"):
		_has_save = bool(gs.call("has_save"))
	else:
		var sm := _save_manager()
		if sm != null and sm.has_method("has_game_save"):
			_has_save = bool(sm.call("has_game_save"))
	var cont: Variant = _main_buttons.get("continue")
	if cont is Button:
		(cont as Button).disabled = not _has_save
	_schedule_publish()


func _on_continue() -> void:
	if not _has_save:
		return
	var gs := _game_state()
	if gs != null and gs.has_method("load_game"):
		gs.call("load_game")
	_scene_call("goto_lounge")


func _on_new_game() -> void:
	_selected_weapon = ""
	_open_modal("new_game")
	_status = "new_game_modal"


func _on_passive() -> void:
	_scene_call("goto_passive_tree", MENU_PATH)


func _on_sandbox() -> void:
	_scene_call("goto_battle", "SANDBOX")


func _on_settings() -> void:
	_open_modal("settings")
	_status = "settings"
	_sync_speed()


func _on_weapon_selected(key: String) -> void:
	var gs := _game_state()
	if gs == null or not gs.has_method("new_game"):
		_status = "game_state_unavailable"
		_publish_debug()
		return
	_selected_weapon = key
	gs.call("new_game", key)
	if gs.has_method("save_game"):
		gs.call("save_game")
	_status = "game_started:" + key
	_scene_call("goto_lounge")


func _on_speed(index: int) -> void:
	_speed_index = clampi(index, 0, 2)
	Engine.time_scale = float(_speed_index + 1)
	_sync_speed()
	_status = "speed:x%d" % (_speed_index + 1)
	_publish_debug()


func _sync_speed() -> void:
	for i in _speed_buttons.size():
		_speed_buttons[i].button_pressed = (i == _speed_index)
	if _speed_hint != null:
		_speed_hint.text = "Текущая скорость: ×%d" % (_speed_index + 1)


func _on_reset_request() -> void:
	_modal_state = "settings_confirm"
	_settings_box.visible = false
	_confirm_box.visible = true
	_status = "confirm_reset"
	_schedule_publish()


func _on_reset_cancel() -> void:
	_modal_state = "settings"
	_confirm_box.visible = false
	_settings_box.visible = true
	_status = "settings"
	_schedule_publish()


func _on_reset_confirm() -> void:
	var sm := _save_manager()
	if sm != null:
		if sm.has_method("delete_game_save"):
			sm.call("delete_game_save")
		if sm.has_method("delete_save"):
			sm.call("delete_save")
	_refresh_save_state()
	_modal_state = "settings"
	_confirm_box.visible = false
	_settings_box.visible = true
	_status = "save_reset"
	_schedule_publish()


func _open_modal(state: String) -> void:
	_modal_state = state
	_modal_dim.visible = true
	_new_game_box.visible = (state == "new_game")
	_settings_box.visible = (state == "settings")
	_confirm_box.visible = false
	_schedule_publish()


func _on_modal_close() -> void:
	_modal_dim.visible = false
	_modal_state = "none"
	_status = "ready"
	_schedule_publish()


func _schedule_publish() -> void:
	call_deferred("_publish_debug")


func _css_scale() -> Vector2:
	if not OS.has_feature("web"):
		return Vector2.ONE
	var vp := get_viewport().get_visible_rect().size
	var cw := float(JavaScriptBridge.eval("window.innerWidth", true))
	var ch := float(JavaScriptBridge.eval("window.innerHeight", true))
	if vp.x <= 0.0 or vp.y <= 0.0 or cw <= 0.0 or ch <= 0.0:
		return Vector2.ONE
	return Vector2(cw / vp.x, ch / vp.y)


func _rect_dict(c: Control, scale: Vector2) -> Dictionary:
	if c == null:
		return {"x": 0, "y": 0, "w": 0, "h": 0}
	var r := c.get_global_rect()
	return {
		"x": int(round(r.position.x * scale.x)),
		"y": int(round(r.position.y * scale.y)),
		"w": int(round(r.size.x * scale.x)),
		"h": int(round(r.size.y * scale.y)),
	}


## Координаты в CSS-пикселях (на Web), чтобы E2E мог кликать по canvas без DOM-кнопок.
func get_debug_ui() -> Dictionary:
	var scale := _css_scale()
	var data := {
		"title": TITLE_TEXT,
		"subtitle": SUBTITLE_TEXT,
		"version": VERSION_TEXT,
		"has_save": _has_save,
		"selected_weapon": _selected_weapon,
		"modal": _modal_state,
		"modal_state": _modal_state,
		"status": _status,
		"time_scale": Engine.time_scale,
		"weapon_buttons": [],
		"speed_buttons": [],
		"buttons": [],
	}
	for key in ["continue", "new_game", "passive", "sandbox", "settings"]:
		var b: Variant = _main_buttons.get(key)
		if b is Button:
			var d := _rect_dict(b as Button, scale)
			d["text"] = (b as Button).text
			d["enabled"] = not (b as Button).disabled
			data[key] = d
			(data["buttons"] as Array).append(d)
	var weapons: Array = data["weapon_buttons"]
	for i in _weapon_buttons.size():
		var wd := _rect_dict(_weapon_buttons[i], scale)
		wd["key"] = _weapon_keys[i]
		wd["name"] = _weapon_names[i]
		weapons.append(wd)
	var speeds: Array = data["speed_buttons"]
	for b in _speed_buttons:
		speeds.append(_rect_dict(b, scale))
	data["weapon_panel"] = _rect_dict(_new_game_box, scale)
	data["settings_panel"] = _rect_dict(_settings_box, scale)
	data["confirm_panel"] = _rect_dict(_confirm_box, scale)
	data["modal_panel"] = _rect_dict(_modal_panel, scale)
	data["weapon_close"] = _rect_dict(_weapon_close, scale)
	data["settings_close"] = _rect_dict(_settings_close, scale)
	data["reset"] = _rect_dict(_reset_button, scale)
	data["confirm_yes"] = _rect_dict(_confirm_yes, scale)
	data["confirm_no"] = _rect_dict(_confirm_no, scale)
	return data


func _publish_debug() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.__dymok_menu = " + JSON.stringify(get_debug_ui()) + ";", true)
