extends CanvasLayer

## Боевой HUD GDD v0.18 §11: шесть зон, строго горизонтальная ориентация.
## Публичный API старого HUD сохранён; новые сигналы и методы аддитивны.

signal save_requested()
signal load_requested()
signal reset_requested()
signal basic_attack_requested()
## Оставлен для совместимости с текущим TacticalSandbox (он.connect(_on_skill)).
signal skill_requested()
signal skill_slot_requested(slot_index: int)
signal item_requested()
signal rest_requested()
signal revive_requested()
signal end_turn_requested()
signal surrender_confirmed()
signal restart_requested()

signal inspect_toggled(enabled: bool)
signal auto_toggled(enabled: bool)
signal speed_cycled(multiplier: int)
signal team_preset_requested()
signal party_member_requested(id: String)
signal quick_item_requested(index: int)
signal backpack_item_requested(index: int)
signal zoom_delta_requested(direction: int)
signal zoom_reset_requested()
signal ultimate_requested()

const SKILL_SLOT_COUNT: int = 4
const PARTY_SIZE: int = 4
const KO_SEGMENTS: int = 3
const ACTION_KEYS: Array = [
	"ultimate", "attack", "rest", "revive", "item", "end_turn", "surrender"
]

const C_PANEL_BG := Color(0.042, 0.036, 0.028, 0.95)
const C_PANEL_BORDER := Color(0.28, 0.23, 0.15, 0.95)
const C_GOLD := Color(0.96, 0.77, 0.26)
const C_ALLY := Color(0.76, 0.60, 0.32)
const C_ENEMY := Color(0.84, 0.35, 0.28)
const C_TEXT := Color(0.88, 0.84, 0.73)
const C_MUTED := Color(0.60, 0.56, 0.46)
const C_HP := Color(0.45, 0.62, 0.35)
const C_ENERGY := Color(0.38, 0.55, 0.62)

var _root: Control
var _timeline_panel: PanelContainer
var _timeline_scroll: ScrollContainer
var _timeline_box: VBoxContainer
var _ally_row: HBoxContainer
var _enemy_row: HBoxContainer
var _active_card: PanelContainer
var _status_panel: PanelContainer
var _party_panel: PanelContainer
var _controls_panel: PanelContainer
var _zoom_panel: PanelContainer
var _skills_panel: PanelContainer
var _actions_panel: PanelContainer
var _info_label: Label
var _backpack_overlay: Control
var _backpack_panel: PanelContainer
var _backpack_list: VBoxContainer
var _passives: Array = []
var _backpack_open: bool = false
var _result_overlay: Control
var _result_label: Label
var _rotate_overlay: Control
var _rotate_panel: PanelContainer

var _actor_label: Label
var _active_portrait: PortraitView
var _status_label: Label
var _selection_label: Label
var _attack_label: Label
var _quick_empty_label: Label
var _buttons: Dictionary = {}
var _skill_buttons: Array[Button] = []
var _skill_slots: Array = []
var _party_buttons: Array[Button] = []
var _party_rows: Array[Dictionary] = []
var _party_ids: Array[String] = []
var _quick_buttons: Array[Button] = []
var _quick_box: HBoxContainer
var _surrender_dialog: ConfirmationDialog

var _timeline_entries: Array = []
var _party_cards: Array = []
var _quick_items: Array = []
var _ultimate_state: Dictionary = {
	"name": "Ульта", "charge": 0, "available": false, "active": false
}
var _action_state: Dictionary = {}
var _target_hint: String = ""
var _team_label: String = "Отряд 1"
var _inspect_enabled: bool = false
var _auto_enabled: bool = false
var _speed_multiplier: int = 1
var _actor_name: String = "—"
var _actor_ally: bool = true
var _status_text: String = ""
var _selection_text: String = ""
var _attack_text: String = ""
var _info_text: String = ""
var _info_extra: float = 0.0
var _info_close: Button
var _info_tween: Tween

var _icon_cache: Dictionary = {}

var _targeting_active: bool = false
var _targeting_slot: int = -1
var _attack_active: bool = false

var _mobile: bool = false
var _portrait: bool = false
var _hud_ready: bool = false
var _last_size: Vector2 = Vector2.ZERO
var _touch_scale: float = 1.0
var _margin: int = 12
var _gap: int = 6
var _pad: int = 6
var _min_touch: int = 0
var _button_height: int = 30
var _font_size: int = 12
var _title_font: int = 15
var _chip_height: int = 24
var _bar_height: int = 3
var _circle_diameter: int = 76
var _quick_height: int = 28
var _party_width: int = 300
var _controls_width: int = 280
var _action_width: int = 110
var _active_card_width: int = 150
var _party_height: int = 374
var _card_height: int = 88
var _timeline_height: int = 81
var _status_height: int = 42
var _controls_height: int = 42
var _skills_height: int = 122
var _action_top: float = 57.0
var _action_button_height: int = 64

func _ready() -> void:
	layer = 10
	var size := get_viewport().get_visible_rect().size
	_refresh_environment(size)
	_build_surrender_dialog()
	_build_hud()
	_backpack_open = false
	_last_size = size
	_hud_ready = true

# --- Метрики и компоновка ----------------------------------------------------

func _compute_touch_scale() -> float:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0:
		return 1.0
	# Web canvas CSS width is the only reliable CSS->Godot scale on mobile:
	# DisplayServer.window_get_size() returns the backing (DPR) size, not CSS pixels.
	if OS.has_feature("web"):
		var css_width := float(JavaScriptBridge.eval("window.innerWidth"))
		if css_width > 1.0:
			return clampf(viewport_size.x / css_width, 1.0, 4.0)
	var window_size := DisplayServer.window_get_size()
	if window_size.x <= 0:
		return 1.0
	var scale := float(window_size.x) / viewport_size.x
	if scale <= 0.01:
		return 1.0
	return clampf(1.0 / scale, 1.0, 4.0)

func _web_portrait(size: Vector2) -> bool:
	if OS.has_feature("web"):
		var css_width := float(JavaScriptBridge.eval("window.innerWidth", true))
		var css_height := float(JavaScriptBridge.eval("window.innerHeight", true))
		if css_width > 0.0 and css_height > 0.0:
			return css_height > css_width
	return size.y > size.x

func _refresh_environment(size: Vector2) -> bool:
	var was_mobile := _mobile
	_portrait = _web_portrait(size)
	_touch_scale = _compute_touch_scale()
	_mobile = _portrait or _touch_scale > 1.02 or size.x < 1000.0
	_apply_metrics(size)
	return _hud_ready and _mobile != was_mobile

func _apply_metrics(size: Vector2) -> void:
	var w := size.x
	var h := size.y
	var s := _touch_scale
	_gap = 4 if _mobile else 6
	_pad = 5 if _mobile else 6
	_margin = maxi(8, ceili(6.0 * s)) if _mobile else 12
	# 44 CSS px при 844 CSS / 1280 units — не менее 67 units.
	_min_touch = maxi(67, ceili(44.0 * s)) if _mobile else 0
	_font_size = maxi(11, ceili(12.0 * s)) if _mobile else 12
	_title_font = _font_size + 3
	_button_height = _min_touch if _mobile else 30
	_chip_height = maxi(30, ceili(22.0 * s)) if _mobile else 24
	_bar_height = 4 if _mobile else 3
	_circle_diameter = maxi(_min_touch + 32, ceili(64.0 * s)) if _mobile else 76
	_quick_height = _min_touch if _mobile else 32
	_party_width = clampi(roundi(w * 0.235), 250, 310)
	_controls_width = (_min_touch * 3 + 100 + 3 * _gap + 2 * _pad) if _mobile else 300
	_action_width = 124 if _mobile else 110
	_active_card_width = 170 if _mobile else 150
	_timeline_height = (
		2 * _chip_height + _bar_height + 3 * _gap + 2 * _pad
	)
	# The description is an on-demand card, not a permanently reserved block.
	# Mobile hides the desktop save/load/reset buttons, so the base strip can
	# stay a single status line instead of an empty 44-px-tall bar.
	_status_height = (_font_size + 2 * _pad + 4) if _mobile else (_button_height + 2 * _pad + 4)
	_controls_height = _button_height + 2 * _pad
	_party_height = clampi(roundi(h * 0.52), 300, 380)
	_card_height = maxi(
		_min_touch,
		(_party_height - 2 * _pad - (PARTY_SIZE - 1) * maxi(2, _gap / 2)) / PARTY_SIZE
	)
	_skills_height = _circle_diameter + _quick_height + _gap + 2 * _pad
	var action_gap := 4 if _mobile else 3
	_action_top = float(_margin + _controls_height + action_gap)
	var available := h - 2 * _margin - _action_top
	_action_button_height = maxi(
		_min_touch,
		mini(64, floori((available - 6 * action_gap) / ACTION_KEYS.size()))
	)

func _process(_delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	if size == _last_size and _web_portrait(size) == _portrait:
		return
	_last_size = size
	if _refresh_environment(size):
		_rebuild_hud()
	else:
		_apply_layout()
	_apply_orientation()

func _apply_orientation() -> void:
	if _rotate_overlay != null:
		_rotate_overlay.visible = _portrait
	if _rotate_panel != null:
		_rotate_panel.custom_minimum_size = Vector2(
			mini(1040, roundi(get_viewport().get_visible_rect().size.x * 0.82)), 0
		)

func _rebuild_hud() -> void:
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	_build_hud()

func _set_rect(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 0.0
	control.anchor_bottom = 0.0
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom

func _apply_layout() -> void:
	if _root == null or _timeline_panel == null:
		return
	var size := get_viewport().get_visible_rect().size
	var w := size.x
	var h := size.y
	var m := float(_margin)
	var gap := float(_gap)
	var party_right := m + _party_width
	var controls_left := w - m - _controls_width
	var actions_left := w - m - _action_width
	var center_left := party_right + gap
	var center_right := mini(controls_left, actions_left) - gap
	var timeline_bottom := m + _timeline_height
	_set_rect(_timeline_panel, center_left, m, center_right, timeline_bottom)
	_set_rect(
		_status_panel, center_left, timeline_bottom + gap,
		center_right, timeline_bottom + gap + _status_height + _info_extra
	)
	_set_rect(_party_panel, m, m, party_right, m + _party_height)
	_set_rect(
		_zoom_panel, m, m + _party_height + gap,
		party_right, m + _party_height + gap + _controls_height
	)
	_set_rect(_controls_panel, controls_left, m, w - m, m + _controls_height)
	_set_rect(_actions_panel, actions_left, _action_top, w - m, h - m)
	_set_rect(_skills_panel, center_left, h - m - _skills_height, center_right, h - m)
	_apply_backpack_size()

	for button in _party_buttons:
		button.custom_minimum_size.y = _card_height
	for row in _party_rows:
		var ult_row: Control = row.get("ult_row")
		if ult_row != null:
			ult_row.visible = not _mobile
	for button in _skill_buttons:
		button.custom_minimum_size = Vector2(_circle_diameter, _circle_diameter)
	for button in _quick_buttons:
		button.custom_minimum_size = Vector2(maxi(96, _min_touch), _quick_height)
	for button in _buttons.values():
		if button is Button and ACTION_KEYS.has(_key_of(button)):
			button.custom_minimum_size.y = _action_button_height
	for key in ["zoom_in", "zoom_out", "zoom_reset"]:
		if _buttons.has(key):
			_buttons[key].custom_minimum_size = Vector2(
				_min_touch if _mobile else 40, _button_height
			)
	_active_card.custom_minimum_size = Vector2(_active_card_width, 0)
	_refresh_skill_buttons()
	_apply_attack_highlight()

func _key_of(button: Button) -> String:
	for key in _buttons:
		if _buttons[key] == button:
			return String(key)
	return ""

# --- Строительство HUD -------------------------------------------------------

func _build_hud() -> void:
	_backpack_open = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_skill_buttons.clear()
	_party_buttons.clear()
	_party_rows.clear()
	_party_ids.clear()
	_quick_buttons.clear()
	_buttons.clear()
	_init_skill_slots()
	_build_party_panel()
	_build_timeline_panel()
	_build_status_panel()
	_build_controls_panel()
	_build_zoom_panel()
	_build_skills_panel()
	_build_actions_panel()
	_build_backpack()
	_build_result_overlay()
	_build_rotate_overlay()
	_apply_layout()
	_restore_state()

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = C_PANEL_BG
	style.border_color = C_PANEL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	return panel

func _margined(parent: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", _pad)
	margin.add_theme_constant_override("margin_right", _pad)
	margin.add_theme_constant_override("margin_top", _pad)
	margin.add_theme_constant_override("margin_bottom", _pad)
	parent.add_child(margin)
	return margin

func _button_style(background: Color, border: Color, radius: int, content: int = 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = content
	style.content_margin_right = content
	style.content_margin_top = maxi(2, content / 2)
	style.content_margin_bottom = maxi(2, content / 2)
	return style

func _apply_button_styles(button: Button, radius: int, highlight: bool = false) -> void:
	var border := C_GOLD if highlight else Color(0.36, 0.29, 0.18)
	var border_hover := Color(1.0, 0.86, 0.40) if highlight else Color(0.58, 0.46, 0.27)
	var normal_bg := Color(0.24, 0.18, 0.06) if highlight else Color(0.12, 0.10, 0.075)
	var hover_bg := Color(0.32, 0.24, 0.08) if highlight else Color(0.18, 0.14, 0.09)
	button.add_theme_stylebox_override(
		"normal", _button_style(normal_bg, border, radius)
	)
	button.add_theme_stylebox_override(
		"hover", _button_style(hover_bg, border_hover, radius)
	)
	button.add_theme_stylebox_override(
		"pressed", _button_style(Color(0.10, 0.13, 0.19), border_hover, radius)
	)
	button.add_theme_stylebox_override(
		"disabled", _button_style(Color(0.08, 0.09, 0.12), Color(0.20, 0.24, 0.31), radius)
	)
	button.add_theme_color_override("font_disabled_color", Color(0.48, 0.52, 0.60))

func _make_label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Не клипуем Label: при высоте меньше line-height Godot вырезает весь текст.
	label.clip_text = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", C_TEXT)
	label.add_theme_font_size_override("font_size", size)
	label.custom_minimum_size = Vector2(0, size + 8)
	return label

func _make_button(
	key: String,
	text: String,
	signal_ref: Variant,
	min_width: int = 84,
	expand: bool = false
) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(min_width, _button_height)
	button.add_theme_font_size_override("font_size", _font_size)
	if expand:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	_apply_button_styles(button, 4)
	if signal_ref is Signal:
		button.pressed.connect(func() -> void: signal_ref.emit())
	elif signal_ref is Callable and (signal_ref as Callable).is_valid():
		button.pressed.connect(signal_ref)
	_buttons[key] = button
	return button

func _make_bar(fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6 if _mobile else 7)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.13, 0.19, 0.96)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

# --- Иконки -------------------------------------------------------------------

## Generated pixel icons win when present; the fallback is a clean 32x32 glyph.
func _icon_texture(key: String, category: String = "") -> Texture2D:
	var cache_key := key + "|" + category
	if _icon_cache.has(cache_key):
		return _icon_cache[cache_key]
	var candidates: Array[String] = []
	for token in [key, category]:
		var id: String = String(token).strip_edges().to_lower()
		if id.is_empty() or candidates.has(id):
			continue
		candidates.append("res://assets/generated/icons/%s.png" % id)
		candidates.append("res://assets/generated/icons/icon_%s.png" % id)
		candidates.append("res://assets/generated/sprites/icon_%s.png" % id)
	for path in candidates:
		if ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture != null:
				_icon_cache[cache_key] = texture
				return texture
	var texture := _make_fallback_icon(category if not category.is_empty() else key)
	_icon_cache[cache_key] = texture
	return texture

func _make_fallback_icon(key: String) -> Texture2D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var kind := key.to_lower()
	var color := C_GOLD
	if kind.contains("heal") or kind.contains("medkit") or kind.contains("food"):
		color = Color(0.40, 0.85, 0.50)
		image.fill_rect(Rect2i(13, 6, 6, 20), color)
		image.fill_rect(Rect2i(6, 13, 20, 6), color)
	elif kind.contains("energy") or kind.contains("drink") or kind.contains("haste"):
		color = Color(0.35, 0.62, 1.0)
		image.fill_rect(Rect2i(14, 5, 7, 8), color)
		image.fill_rect(Rect2i(10, 12, 12, 6), color)
		image.fill_rect(Rect2i(8, 17, 10, 8), color)
	elif kind.contains("burn") or kind.contains("fire") or kind.contains("poison"):
		color = Color(0.95, 0.45, 0.18)
		image.fill_rect(Rect2i(13, 4, 6, 10), color)
		image.fill_rect(Rect2i(9, 12, 14, 12), color)
		image.fill_rect(Rect2i(12, 23, 8, 5), Color(1.0, 0.82, 0.30))
	elif kind.contains("shield") or kind.contains("guard") or kind.contains("defend"):
		color = Color(0.40, 0.88, 0.94)
		image.fill_rect(Rect2i(8, 7, 16, 12), color)
		image.fill_rect(Rect2i(11, 19, 10, 6), color)
		image.fill_rect(Rect2i(14, 25, 4, 3), color)
	elif kind.contains("stun") or kind.contains("fear") or kind.contains("control"):
		color = Color(0.78, 0.48, 1.0)
		image.fill_rect(Rect2i(14, 5, 4, 22), color)
		image.fill_rect(Rect2i(5, 14, 22, 4), color)
	else:
		color = C_GOLD
		image.fill_rect(Rect2i(14, 4, 4, 24), color)
		image.fill_rect(Rect2i(9, 9, 14, 4), color)
		image.fill_rect(Rect2i(6, 25, 20, 3), Color(0.60, 0.62, 0.68))
	var texture := ImageTexture.create_from_image(image)
	return texture

func _status_category(id: String) -> String:
	if ["BURN", "FIRE", "POISON", "TOXICITY", "BLEED"].has(id):
		return "burn"
	if ["STUN", "SLOW", "FREEZE", "ROOT", "SILENCE", "FEAR", "SLEEP"].has(id):
		return "control"
	if ["HEAL", "SHIELD", "CLEANSE_DOT", "CLEANSE_ALL", "ENERGY_RESTORE"].has(id):
		return "heal"
	if ["ATTACK_UP", "EVASION_UP", "CRIT_UP", "HASTE", "RESIST_UP"].has(id):
		return "support"
	return "debuff"

func _skill_icon_category(slot: Dictionary) -> String:
	if bool(slot.get("target_allies", false)):
		return "support"
	var text := String(slot.get("name", "")).to_lower()
	if text.contains("леч") or text.contains("дыхан") or text.contains("откач"):
		return "heal"
	return "attack"

# --- Зона 1: шкала инициативы ------------------------------------------------

func _build_timeline_panel() -> void:
	_timeline_panel = _panel()
	var margin := _margined(_timeline_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap)
	margin.add_child(row)

	_timeline_scroll = ScrollContainer.new()
	_timeline_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_timeline_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_timeline_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_scroll.custom_minimum_size = Vector2(0, _timeline_height - 2 * _pad)
	row.add_child(_timeline_scroll)
	_timeline_box = VBoxContainer.new()
	_timeline_box.add_theme_constant_override("separation", 2)
	_timeline_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_scroll.add_child(_timeline_box)
	_ally_row = HBoxContainer.new()
	_ally_row.add_theme_constant_override("separation", _gap)
	_ally_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ally_row.custom_minimum_size = Vector2(0, _chip_height)
	_timeline_box.add_child(_ally_row)
	var bar := ColorRect.new()
	bar.color = Color(0.72, 0.58, 0.20, 0.85)
	bar.custom_minimum_size = Vector2(0, _bar_height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timeline_box.add_child(bar)
	_enemy_row = HBoxContainer.new()
	_enemy_row.add_theme_constant_override("separation", _gap)
	_enemy_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_row.custom_minimum_size = Vector2(0, _chip_height)
	_timeline_box.add_child(_enemy_row)

	_active_card = PanelContainer.new()
	_active_card.custom_minimum_size = Vector2(_active_card_width, 0)
	var active_style := StyleBoxFlat.new()
	active_style.bg_color = Color(0.20, 0.16, 0.05, 0.96)
	active_style.border_color = C_GOLD
	active_style.set_border_width_all(2)
	active_style.set_corner_radius_all(5)
	active_style.content_margin_left = 6
	active_style.content_margin_right = 6
	_active_card.add_theme_stylebox_override("panel", active_style)
	row.add_child(_active_card)
	var card_row := HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 5)
	_active_card.add_child(card_row)
	_active_portrait = PortraitView.new()
	_active_portrait.custom_minimum_size = Vector2(40 if not _mobile else 48, 40 if not _mobile else 48)
	_active_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card_row.add_child(_active_portrait)
	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 1)
	card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_row.add_child(card_box)
	var turn := _make_label("ХОД", maxi(10, _font_size - 1))
	turn.add_theme_color_override("font_color", C_GOLD)
	card_box.add_child(turn)
	_actor_label = _make_label(_actor_name, _font_size + 1)
	_actor_label.add_theme_color_override("font_color", C_GOLD)
	_actor_label.custom_minimum_size.x = 64
	_actor_label.clip_text = true
	_actor_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card_box.add_child(_actor_label)

# --- Зона 2: карточки отряда -------------------------------------------------

func _build_party_panel() -> void:
	_party_panel = _panel()
	var margin := _margined(_party_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", maxi(2, _gap / 2))
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(stack)
	var font := maxi(9, _font_size - 1)
	for i in range(PARTY_SIZE):
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, _card_height)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", font)
		_apply_card_style(button, false)
		button.pressed.connect(_party_callable(i))
		stack.add_child(button)
		_party_buttons.append(button)
		_party_ids.append("")
		var inner := MarginContainer.new()
		inner.add_theme_constant_override("margin_left", 6)
		inner.add_theme_constant_override("margin_right", 6)
		inner.add_theme_constant_override("margin_top", 2)
		inner.add_theme_constant_override("margin_bottom", 2)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(inner)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(box)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 4)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(head)
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(36 if _mobile else 32, 36 if _mobile else 32)
		head.add_child(portrait)
		var name_label := _make_label("—", font)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = false
		name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		name_label.add_theme_color_override("font_color", C_ALLY)
		head.add_child(name_label)
		var status_label := _make_label("", font - 1)
		status_label.custom_minimum_size = Vector2(26 if _mobile else 34, 0)
		status_label.add_theme_color_override("font_color", C_MUTED)
		head.add_child(status_label)
		var status_icon := TextureRect.new()
		status_icon.custom_minimum_size = Vector2(14, 14)
		status_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		status_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		status_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		status_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_icon.visible = false
		head.add_child(status_icon)
		var hp_bar := _make_bar(C_HP)
		var en_bar := _make_bar(C_ENERGY)
		var ult_bar := _make_bar(C_GOLD)
		var hp_row := _bar_row("ХП", font, hp_bar)
		var en_row := _bar_row("Э", font, en_bar)
		var ult_row := _bar_row("У", font, ult_bar)
		box.add_child(hp_row)
		box.add_child(en_row)
		box.add_child(ult_row)
		var ko_row := HBoxContainer.new()
		ko_row.add_theme_constant_override("separation", 3)
		ko_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ko_label := _make_label("Добивание", font - 1)
		ko_label.add_theme_color_override("font_color", C_ENEMY)
		ko_row.add_child(ko_label)
		var segments: Array[ColorRect] = []
		for j in range(KO_SEGMENTS):
			var segment := ColorRect.new()
			segment.custom_minimum_size = Vector2(20, maxi(5, _bar_height + 1))
			segment.color = Color(0.16, 0.18, 0.24, 0.95)
			segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ko_row.add_child(segment)
			segments.append(segment)
		box.add_child(ko_row)
		_party_rows.append({
			"name": name_label,
			"portrait": portrait,
			"status": status_label,
			"status_icon": status_icon,
			"hp_bar": hp_bar,
			"en_bar": en_bar,
			"ult_bar": ult_bar,
			"ult_row": ult_row,
			"ko_row": ko_row,
			"segments": segments,
		})

func _bar_row(caption: String, font: int, bar: ProgressBar) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _make_label(caption, font - 1)
	label.custom_minimum_size = Vector2(20, maxi(10, font + 2))
	label.visible = not _mobile
	row.add_child(label)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	return row

func _apply_card_style(button: Button, active: bool) -> void:
	var border := C_GOLD if active else C_PANEL_BORDER
	var bg := Color(0.19, 0.15, 0.05, 0.97) if active else Color(0.055, 0.075, 0.115, 0.97)
	button.add_theme_stylebox_override(
		"normal", _button_style(bg, border, 5, 0)
	)
	button.add_theme_stylebox_override(
		"hover", _button_style(Color(0.18, 0.14, 0.09, 0.98), C_ALLY, 5, 0)
	)
	button.add_theme_stylebox_override(
		"pressed", _button_style(Color(0.10, 0.13, 0.19, 0.98), C_GOLD, 5, 0)
	)
	button.add_theme_stylebox_override(
		"disabled", _button_style(Color(0.07, 0.08, 0.11, 0.97), C_PANEL_BORDER, 5, 0)
	)

func _party_callable(index: int) -> Callable:
	return func() -> void: party_member_requested.emit(_party_ids[index])

# --- Зона 3: управление видом ------------------------------------------------

func _build_controls_panel() -> void:
	_controls_panel = _panel()
	var margin := _margined(_controls_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap)
	margin.add_child(row)
	var fixed_width := _min_touch if _mobile else 58
	row.add_child(_make_button(
		"inspect", "Инспект", Callable(),
		_min_touch + 18 if _mobile else fixed_width, false
	))
	row.add_child(_make_button("auto", "Авто", Callable(), fixed_width, false))
	row.add_child(_make_button("speed", "x1", Callable(), fixed_width + (0 if _mobile else 12), false))
	var team := _make_button(
		"team_preset", _team_label, team_preset_requested,
		100 if _mobile else 80, false
	)
	row.add_child(team)
	_buttons["inspect"].pressed.connect(_on_inspect_pressed)
	_buttons["auto"].pressed.connect(_on_auto_pressed)
	_buttons["speed"].pressed.connect(_on_speed_pressed)
	_refresh_control_buttons()

func _build_zoom_panel() -> void:
	_zoom_panel = _panel()
	var margin := _margined(_zoom_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap)
	margin.add_child(row)
	var caption := _make_label("Вид", _font_size)
	caption.add_theme_color_override("font_color", C_MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var zoom_in := _make_button(
		"zoom_in", "+", Callable(),
		_min_touch if _mobile else 40, false
	)
	zoom_in.pressed.connect(func() -> void: zoom_delta_requested.emit(1))
	var zoom_out := _make_button(
		"zoom_out", "−", Callable(),
		_min_touch if _mobile else 40, false
	)
	zoom_out.pressed.connect(func() -> void: zoom_delta_requested.emit(-1))
	var zoom_reset := _make_button(
		"zoom_reset", "⟲", zoom_reset_requested,
		_min_touch if _mobile else 40, false
	)
	row.add_child(zoom_in)
	row.add_child(zoom_out)
	row.add_child(zoom_reset)
	_buttons["zoom_in"].tooltip_text = "Приблизить поле (колесо мыши вверх)"
	_buttons["zoom_out"].tooltip_text = "Отдалить поле (колесо мыши вниз)"
	_buttons["zoom_reset"].tooltip_text = "Сбросить масштаб и центр поля"

func _refresh_control_buttons() -> void:
	if not _buttons.has("inspect"):
		return
	_buttons["inspect"].text = "Инспект"
	_buttons["auto"].text = "Авто"
	_buttons["inspect"].tooltip_text = "Инспект: " + ("включён" if _inspect_enabled else "выключен")
	_buttons["auto"].tooltip_text = "Автобой: " + ("включён" if _auto_enabled else "выключен")
	_buttons["speed"].text = "x%d" % _speed_multiplier
	_buttons["speed"].tooltip_text = "Скорость боя x%d" % _speed_multiplier
	_buttons["team_preset"].text = _team_label
	_buttons["team_preset"].tooltip_text = "Переключить боевой состав"
	_apply_button_styles(_buttons["inspect"], 4, _inspect_enabled)
	_apply_button_styles(_buttons["auto"], 4, _auto_enabled)
	_apply_button_styles(_buttons["speed"], 4, _speed_multiplier > 1)

func _on_inspect_pressed() -> void:
	_inspect_enabled = not _inspect_enabled
	_refresh_control_buttons()
	inspect_toggled.emit(_inspect_enabled)

func _on_auto_pressed() -> void:
	_auto_enabled = not _auto_enabled
	_refresh_control_buttons()
	auto_toggled.emit(_auto_enabled)

func _on_speed_pressed() -> void:
	_speed_multiplier = _speed_multiplier % 3 + 1
	_refresh_control_buttons()
	speed_cycled.emit(_speed_multiplier)

# --- Зона 4: быстрые расходники и 4 кружка ----------------------------------

func _build_skills_panel() -> void:
	_skills_panel = _panel()
	var margin := _margined(_skills_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", _gap)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(stack)
	var quick := ScrollContainer.new()
	quick.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	quick.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	quick.custom_minimum_size = Vector2(0, _quick_height)
	stack.add_child(quick)
	var quick_box := HBoxContainer.new()
	quick_box.add_theme_constant_override("separation", _gap)
	quick_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quick.add_child(quick_box)
	_quick_box = quick_box
	_quick_empty_label = _make_label("Расходники: пусто", maxi(10, _font_size - 1))
	_quick_empty_label.add_theme_color_override("font_color", C_MUTED)
	quick_box.add_child(_quick_empty_label)
	var circles := HBoxContainer.new()
	circles.add_theme_constant_override("separation", _gap)
	circles.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(circles)
	for i in range(SKILL_SLOT_COUNT):
		var button := _make_circle_button(i)
		circles.add_child(button)
		_skill_buttons.append(button)
	_refresh_skill_buttons()

func _init_skill_slots() -> void:
	_skill_slots.clear()
	for i in range(SKILL_SLOT_COUNT):
		_skill_slots.append({
			"name": "Способность %d" % (i + 1),
			"short_name": "S%d" % (i + 1),
			"cost": 1,
			"available": true,
			"active": false,
			"target_allies": false,
			"target_type": "враг",
			"range": 1,
			"description": "Способность игрока",
			"icon": "",
		})

func _make_circle_button(index: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(_circle_diameter, _circle_diameter)
	button.add_theme_font_size_override("font_size", maxi(10, _font_size - 2))
	button.clip_text = true
	button.icon_alignment = 1
	button.vertical_icon_alignment = 0
	button.expand_icon = true
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_button_styles(button, _circle_diameter / 2)
	button.pressed.connect(_circle_callable(index))
	button.mouse_entered.connect(func() -> void: show_skill_info(index))
	return button

func _circle_callable(index: int) -> Callable:
	return func() -> void: _on_skill_pressed(index)

func _on_skill_pressed(index: int) -> void:
	show_skill_info(index)
	# Old TacticalSandbox listens for skill_requested; the new one uses skill_slot_requested.
	if skill_slot_requested.get_connections().is_empty():
		skill_requested.emit()
	else:
		skill_slot_requested.emit(index)

func _circle_text(slot: Dictionary) -> String:
	var short_name := String(slot.get("short_name", "")).strip_edges()
	if short_name.is_empty():
		short_name = "Скилл"
	return "%s\n%d Э" % [short_name, int(slot.get("cost", 0))]

func _refresh_skill_buttons() -> void:
	for i in range(_skill_buttons.size()):
		var button := _skill_buttons[i]
		var slot: Dictionary = _skill_slots[i] if i < _skill_slots.size() else {}
		button.text = _circle_text(slot)
		button.icon = _icon_texture(
			String(slot.get("icon", "")), _skill_icon_category(slot)
		)
		var is_active := bool(slot.get("active", false)) or (
			_targeting_active and _targeting_slot == i
		)
		_apply_button_styles(button, _circle_diameter / 2, is_active)
		var full_name := String(slot.get("name", "")).strip_edges()
		if full_name.is_empty():
			full_name = String(slot.get("short_name", "Способность"))
		button.tooltip_text = "%s · Энергия: %d%s\n%s" % [
			full_name,
			int(slot.get("cost", 0)),
			" · по союзникам" if bool(slot.get("target_allies", false)) else "",
			String(slot.get("description", "")),
		]

func _apply_attack_highlight() -> void:
	if _buttons.has("attack"):
		_apply_button_styles(
			_buttons["attack"], 4,
			_attack_active or (_targeting_active and _targeting_slot == -1)
		)

# --- Зона 5: правый столбец действий ----------------------------------------

func _build_actions_panel() -> void:
	_actions_panel = _panel()
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 1 if _mobile else 3)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_actions_panel.add_child(stack)
	var labels := {
		"ultimate": "Ульта 0%",
		"attack": "Атака",
		"rest": "Отдых",
		"revive": "Поднять",
		"item": "Рюкзак",
		"end_turn": "Конец\nхода",
		"surrender": "Сдаться",
	}
	for key in ACTION_KEYS:
		var signal_ref: Variant = Callable()
		match key:
			"attack":
				signal_ref = basic_attack_requested
			"item":
				signal_ref = item_requested
			"rest":
				signal_ref = rest_requested
			"revive":
				signal_ref = revive_requested
			"end_turn":
				signal_ref = end_turn_requested
			"surrender":
				signal_ref = Callable(_on_surrender_pressed)
		var button := _make_button(key, labels[key], signal_ref, 0, true)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = _action_button_height
		stack.add_child(button)
	_buttons["ultimate"].pressed.connect(func() -> void: ultimate_requested.emit())
	_apply_ultimate_button()

func _on_surrender_pressed() -> void:
	_surrender_dialog.popup_centered()

func _build_surrender_dialog() -> void:
	_surrender_dialog = ConfirmationDialog.new()
	_surrender_dialog.title = "Подтверждение"
	_surrender_dialog.dialog_text = "Сдаться и завершить бой? Это действие требует подтверждения."
	_surrender_dialog.ok_button_text = "Сдаться"
	_surrender_dialog.cancel_button_text = "Отмена"
	_surrender_dialog.confirmed.connect(func() -> void: surrender_confirmed.emit())
	add_child(_surrender_dialog)

# --- Backpack ------------------------------------------------------------------

func _build_backpack() -> void:
	_backpack_overlay = Control.new()
	_backpack_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backpack_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_backpack_overlay.visible = false
	_root.add_child(_backpack_overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.010, 0.008, 0.006, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backpack_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backpack_overlay.add_child(center)
	_backpack_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.047, 0.038, 0.99)
	style.border_color = C_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_backpack_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_backpack_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", maxi(4, _gap))
	_backpack_panel.add_child(stack)
	var title := _make_label("Рюкзак", _title_font + 2)
	title.add_theme_color_override("font_color", C_GOLD)
	stack.add_child(title)
	var hint := _make_label("Расходники тратят скрытый ОД; эффект такой же, как у быстрых слотов", maxi(9, _font_size - 1))
	hint.add_theme_color_override("font_color", C_MUTED)
	stack.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	_backpack_list = VBoxContainer.new()
	_backpack_list.add_theme_constant_override("separation", 4)
	_backpack_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_backpack_list)
	var close := _make_button(
		"backpack_close", "Закрыть", Callable(_close_backpack), 120, false
	)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	stack.add_child(close)
	_apply_backpack_size()

func _apply_backpack_size() -> void:
	if _backpack_panel == null:
		return
	var size := get_viewport().get_visible_rect().size
	_backpack_panel.custom_minimum_size = Vector2(
		mini(560, roundi(size.x * 0.86)),
		mini(480, roundi(size.y * 0.86))
	)

func _close_backpack() -> void:
	close_backpack()

func open_backpack() -> void:
	if _backpack_overlay == null:
		return
	_rebuild_backpack_list()
	_backpack_overlay.visible = true
	_backpack_open = true

func close_backpack() -> void:
	_backpack_open = false
	if _backpack_overlay != null:
		_backpack_overlay.visible = false

func _backpack_header(text: String) -> void:
	var label := _make_label(text, _font_size)
	label.add_theme_color_override("font_color", C_GOLD)
	_backpack_list.add_child(label)

func _backpack_row(icon: Texture2D, title: String, description: String, count: String, action: String, index: int, enabled: bool = true) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var texture := TextureRect.new()
	texture.texture = icon
	texture.custom_minimum_size = Vector2(32, 32)
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texture)
	var info := Button.new()
	info.text = "%s\n%s" % [title, description]
	info.flat = true
	info.focus_mode = Control.FOCUS_NONE
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.clip_text = true
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size = Vector2(220, 78)
	info.add_theme_font_size_override("font_size", maxi(9, _font_size - 1))
	info.add_theme_color_override("font_color", C_TEXT)
	row.add_child(info)
	if not count.is_empty():
		var count_label := _make_label(count, _font_size)
		count_label.add_theme_color_override("font_color", C_GOLD)
		count_label.clip_text = true
		row.add_child(count_label)
	if not action.is_empty():
		var use := _make_button(
			"backpack_use_%d" % index, "Взять" if _mobile else action, Callable(),
			150 if _mobile else 92, false
		)
		use.disabled = not enabled
		use.pressed.connect(func() -> void: backpack_item_requested.emit(index))
		row.add_child(use)
	_backpack_list.add_child(row)

func _rebuild_backpack_list() -> void:
	if _backpack_list == null:
		return
	for child in _backpack_list.get_children():
		_backpack_list.remove_child(child)
		child.queue_free()
	_backpack_header("Расходники")
	for i in range(_quick_items.size()):
		var data: Dictionary = _quick_items[i] if _quick_items[i] is Dictionary else {}
		var description := String(data.get("description", "Расходник"))
		_backpack_row(
			_icon_texture(String(data.get("icon", data.get("id", ""))), description),
			String(data.get("name", "Предмет")),
			description,
			"×%d" % int(data.get("count", 0)),
			"Использовать",
			i,
			bool(data.get("available", true))
		)
	_backpack_header("Пассивные навыки")
	if _passives.is_empty():
		var empty := _make_label("Нет данных о пассивных навыках", maxi(9, _font_size - 1))
		empty.add_theme_color_override("font_color", C_MUTED)
		_backpack_list.add_child(empty)
	for i in range(_passives.size()):
		var passive: Dictionary = _passives[i] if _passives[i] is Dictionary else {}
		_backpack_row(
			_icon_texture(String(passive.get("id", "")), "passive"),
			String(passive.get("name", "Пассивный навык")),
			String(passive.get("description", "")),
			"",
			"",
			i
		)

func _apply_ultimate_button() -> void:
	if not _buttons.has("ultimate"):
		return
	var button: Button = _buttons["ultimate"]
	var short_name := String(_ultimate_state.get("short_name", "")).strip_edges()
	if short_name.is_empty():
		short_name = String(_ultimate_state.get("name", "Ульта")).strip_edges()
	if short_name.is_empty():
		short_name = "Ульта"
	var charge := clampi(int(_ultimate_state.get("charge", 0)), 0, 100)
	var available := bool(_ultimate_state.get("available", false))
	button.text = "Ульта\n%s %d%%" % [short_name, charge]
	button.disabled = not available
	button.tooltip_text = "%s · заряд %d%%" % [
		String(_ultimate_state.get("name", "Ульта")), charge
	]
	_apply_button_styles(button, 4, available or bool(_ultimate_state.get("active", false)))

# --- Compact status strip ----------------------------------------------------

func _build_status_panel() -> void:
	_status_panel = _panel()
	var margin := _margined(_status_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap)
	margin.add_child(row)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	_status_label = _make_label("", _font_size)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.custom_minimum_size.y = _font_size + 4
	texts.add_child(_status_label)
	_info_label = _make_label("", maxi(9, _font_size - 1))
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# One explicit line per description field. Word-wrap inside a hidden,
	# zero-width container made the status panel explode on mobile.
	_info_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_info_label.clip_text = true
	_info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_info_label.custom_minimum_size.y = 0
	_info_label.visible = false
	texts.add_child(_info_label)
	# Legacy data sources stay intact for the compact status line.
	_selection_label = _make_label("", _font_size)
	_attack_label = _make_label("", _font_size)
	_info_close = _make_button("info_close", "×", hide_info, 26, false)
	if _mobile:
		_info_close.custom_minimum_size.x = _button_height
	_info_close.visible = false
	row.add_child(_info_close)
	var save_width := 76 if _mobile else 44
	var save_button := _make_button("save", "Сохр", save_requested, save_width, false)
	var load_button := _make_button("load", "Загр", load_requested, save_width, false)
	var reset_button := _make_button("reset", "Сброс", reset_requested, save_width, false)
	save_button.visible = not _mobile
	load_button.visible = not _mobile
	reset_button.visible = not _mobile
	row.add_child(save_button)
	row.add_child(load_button)
	row.add_child(reset_button)

func _refresh_status_line() -> void:
	if _status_label == null:
		return
	var parts: Array[String] = []
	if not _status_text.is_empty():
		parts.append(_status_text)
	if not _selection_text.is_empty():
		parts.append(_selection_text)
	if not _attack_text.is_empty():
		parts.append(_attack_text)
	var line := " · ".join(parts)
	if line.is_empty():
		line = "ДЫМОК · тактическое поле"
	_status_label.text = line
	_status_label.tooltip_text = line

func _refresh_info_line() -> void:
	if _info_label == null:
		return
	var visible := not _info_text.is_empty()
	_info_label.text = _info_text
	_info_label.tooltip_text = _info_text
	_info_label.visible = visible
	if _info_close != null:
		_info_close.visible = visible
	if _status_panel != null:
		_status_panel.visible = (not _mobile) or visible
	if visible:
		var lines := mini(3, maxi(1, _info_text.count("\n") + 1 + _info_text.length() / 74))
		_info_label.custom_minimum_size.y = float(lines * (_font_size + 2) + 4)
		_info_extra = float(lines * (_font_size + 2) + 6)
	else:
		_info_label.custom_minimum_size.y = 0.0
		_info_extra = 0.0
	_apply_layout()

func show_info(text: String) -> void:
	_info_text = text.strip_edges()
	_refresh_info_line()
	if _info_tween != null and _info_tween.is_valid():
		_info_tween.kill()
	if not _info_text.is_empty():
		_info_tween = create_tween()
		_info_tween.tween_interval(9.0)
		_info_tween.tween_callback(hide_info)

func hide_info() -> void:
	_info_text = ""
	if _info_tween != null and _info_tween.is_valid():
		_info_tween.kill()
	_refresh_info_line()

func show_skill_info(index: int) -> void:
	if index < 0 or index >= _skill_slots.size():
		return
	var slot: Dictionary = _skill_slots[index]
	show_info("%s\n%s" % [
		String(slot.get("name", "Способность")),
		String(slot.get("description", "")),
	])

func show_item_info(index: int) -> void:
	if index < 0 or index >= _quick_items.size():
		return
	var item: Dictionary = _quick_items[index] if _quick_items[index] is Dictionary else {}
	show_info("%s ×%d\n%s" % [
		String(item.get("name", "Предмет")),
		int(item.get("count", 0)),
		String(item.get("description", "")),
	])

# --- Результат и поворот экрана ---------------------------------------------

func _build_result_overlay() -> void:
	_result_overlay = Control.new()
	_result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	_root.add_child(_result_overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.15, 0.98)
	style.border_color = Color(0.40, 0.50, 0.68, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var margin := MarginContainer.new()
	var value := maxi(16, _margin)
	margin.add_theme_constant_override("margin_left", value)
	margin.add_theme_constant_override("margin_right", value)
	margin.add_theme_constant_override("margin_top", value)
	margin.add_theme_constant_override("margin_bottom", value)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", maxi(8, _margin / 2))
	margin.add_child(vbox)
	_result_label = _make_label("", _title_font + 8)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_result_label)
	vbox.add_child(_make_button(
		"restart", "Перезапустить", restart_requested, 180, false
	))

func _build_rotate_overlay() -> void:
	_rotate_overlay = Control.new()
	_rotate_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_rotate_overlay.visible = _portrait
	_root.add_child(_rotate_overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.05, 1.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rotate_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_overlay.add_child(center)
	_rotate_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.10, 0.16, 1.0)
	style.border_color = C_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	_rotate_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_rotate_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_rotate_panel.add_child(box)
	var icon := _make_label("⟳", _title_font + 24)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.add_theme_color_override("font_color", C_GOLD)
	box.add_child(icon)
	var title := _make_label(
		"Поверните устройство горизонтально", maxi(18, _title_font + 3)
	)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", C_GOLD)
	box.add_child(title)
	var hint := _make_label(
		"Бой доступен только в альбомной ориентации. Разверните экран, чтобы продолжить.",
		_font_size + 1
	)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

# --- Обновление HUD ----------------------------------------------------------

func _restore_state() -> void:
	set_timeline(_timeline_entries)
	set_party(_party_cards)
	set_skill_slots(_skill_slots)
	if not _action_state.is_empty():
		set_action_state(_action_state)
	set_targeting(_targeting_active, _targeting_slot, _target_hint)
	set_ultimate_state(_ultimate_state)
	set_quick_items(_quick_items)
	set_team_preset(_team_label)
	set_actor(_actor_name, _actor_ally)
	_refresh_control_buttons()
	_refresh_status_line()
	_refresh_info_line()
	_apply_orientation()

func set_timeline(entries: Array) -> void:
	_timeline_entries = entries.duplicate(true)
	for row in [_ally_row, _enemy_row]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
	var active_name := ""
	var active_ally := true
	var active_id := ""
	for entry in entries:
		if not entry is Dictionary:
			continue
		var data: Dictionary = entry
		var active := bool(data.get("is_active", false))
		var ally := bool(data.get("is_ally", true))
		var entry_id := String(data.get("id", ""))
		if active:
			active_name = String(data.get("name", ""))
			active_ally = ally
			active_id = entry_id
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(_chip_width_value(), _chip_height)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if active:
			var active_style := StyleBoxFlat.new()
			active_style.bg_color = Color(0.22, 0.17, 0.05, 0.94)
			active_style.border_color = C_GOLD
			active_style.set_border_width_all(1)
			active_style.set_corner_radius_all(4)
			chip.add_theme_stylebox_override("panel", active_style)
		var chip_row := HBoxContainer.new()
		chip_row.add_theme_constant_override("separation", 2)
		chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(chip_row)
		var portrait := PortraitView.new()
		portrait.custom_minimum_size = Vector2(22, 22)
		portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip_row.add_child(portrait)
		portrait.set_character(
			entry_id,
			String(data.get("name", "?")),
			C_GOLD if active else (C_ALLY if ally else C_ENEMY)
		)
		var label := _make_label(String(data.get("name", "?")), _font_size)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(_chip_width_value() - 24, _font_size + 8)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override(
			"font_color",
			Color(0.10, 0.08, 0.03) if active else (C_ALLY if ally else C_ENEMY)
		)
		chip_row.add_child(label)
		(_ally_row if ally else _enemy_row).add_child(chip)
	if _timeline_scroll != null:
		_timeline_scroll.scroll_horizontal = 0
	if not active_name.is_empty():
		_set_active_card(active_name, active_ally, active_id)

func _chip_width_value() -> int:
	return 100 if _mobile else 84

func _set_active_card(actor_name: String, is_ally: bool, actor_id: String = "") -> void:
	if _active_card == null:
		return
	var style: StyleBoxFlat = _active_card.get_theme_stylebox("panel")
	if style != null:
		style.border_color = C_GOLD if is_ally else C_ENEMY
	if _actor_label != null and not actor_name.is_empty():
		_actor_label.text = actor_name
		_actor_label.add_theme_color_override(
			"font_color", C_GOLD if is_ally else C_ENEMY
		)
	if _active_portrait != null:
		_active_portrait.set_character(
			actor_id, actor_name, C_GOLD if is_ally else C_ENEMY
		)

func set_actor(actor_name: String, is_ally: bool, actor_id: String = "") -> void:
	_actor_name = actor_name
	_actor_ally = is_ally
	_set_active_card(actor_name, is_ally, actor_id)

func set_selection(text: String) -> void:
	_selection_text = text
	if _selection_label != null:
		_selection_label.text = text
	_refresh_status_line()

func set_attack_info(distance: int, has_los: bool, angle: String, blocker: Vector2i) -> void:
	if distance < 0:
		_attack_text = ""
	else:
		var los_text := "LOS: есть" if has_los else "LOS: блок %d,%d" % [blocker.x, blocker.y]
		_attack_text = "Дистанция: %d · %s · угол: %s" % [distance, los_text, angle]
	if _attack_label != null:
		_attack_label.text = _attack_text
	_refresh_status_line()

func set_status(message: String) -> void:
	_status_text = message
	_refresh_status_line()

func set_party(cards: Array) -> void:
	_party_cards = cards.duplicate(true)
	var passives: Array = []
	for card in _party_cards:
		if not card is Dictionary:
			continue
		var name := String(card.get("passive_name", ""))
		if name.is_empty():
			continue
		passives.append({
			"id": String(card.get("passive_id", "")),
			"name": name,
			"description": String(card.get("passive_description", "")),
		})
	set_passives(passives)
	for i in range(_party_buttons.size()):
		var data: Dictionary = {}
		if i < _party_cards.size() and _party_cards[i] is Dictionary:
			data = _party_cards[i]
		_render_party_card(i, data)

func set_passives(passives: Array) -> void:
	_passives = passives.duplicate(true)
	if _backpack_open:
		_rebuild_backpack_list()

func _render_party_card(index: int, data: Dictionary) -> void:
	if index >= _party_buttons.size():
		return
	var button := _party_buttons[index]
	var row: Dictionary = _party_rows[index]
	var id := String(data.get("id", ""))
	_party_ids[index] = id
	var state := int(data.get("state", 0))
	var name_text := String(data.get("name", "—"))
	if state == 1:
		name_text += " · KO"
	var font := maxi(9, _font_size - 1)
	var name_label: Label = row["name"]
	name_label.text = name_text
	name_label.add_theme_font_size_override("font_size", font)
	var portrait: PortraitView = row["portrait"]
	portrait.set_character(id, String(data.get("name", id)), C_ALLY)
	var statuses: Array = data.get("statuses", [])
	var status_text := ""
	if statuses.size() > 0:
		status_text = "×%d" % statuses.size()
	elif state == 1:
		status_text = "НОК"
	var status_label: Label = row["status"]
	status_label.text = status_text
	var status_icon: TextureRect = row["status_icon"]
	status_icon.visible = statuses.size() > 0
	if status_icon.visible:
		status_icon.texture = _icon_texture(String(statuses[0]), _status_category(String(statuses[0])))
	var status_colors: Array = data.get("status_colors", [])
	status_label.add_theme_color_override(
		"font_color", status_colors[0] if not status_colors.is_empty() else C_MUTED
	)
	var max_hp := maxf(1.0, float(data.get("max_hp", 1)))
	var hp_bar: ProgressBar = row["hp_bar"]
	hp_bar.max_value = max_hp
	hp_bar.value = clampf(float(data.get("hp", 0)), 0.0, max_hp)
	var max_energy := maxf(1.0, float(data.get("energy_max", data.get("max_energy", 1))))
	var en_bar: ProgressBar = row["en_bar"]
	en_bar.max_value = max_energy
	en_bar.value = clampf(float(data.get("energy", 0)), 0.0, max_energy)
	var ult_bar: ProgressBar = row["ult_bar"]
	ult_bar.max_value = 100.0
	ult_bar.value = clampf(float(data.get("ultimate", 0)), 0.0, 100.0)
	var ko_row: HBoxContainer = row["ko_row"]
	ko_row.visible = state == 1
	if state == 1:
		var ko_bar := clampi(int(data.get("ko_bar", 0)), 0, KO_SEGMENTS)
		var segments: Array = row["segments"]
		for j in range(segments.size()):
			(segments[j] as ColorRect).color = (
				C_ENEMY if j < ko_bar else Color(0.16, 0.14, 0.11, 0.95)
			)
	button.disabled = id.is_empty()
	button.tooltip_text = "%s · XP/HP %d/%d · Энергия %d/%d · Ульта %d%%" % [
		name_text,
		int(data.get("hp", 0)), int(max_hp),
		int(data.get("energy", 0)), int(max_energy),
		int(data.get("ultimate", 0)),
	]
	_apply_card_style(button, bool(data.get("is_active", false)))

func set_quick_items(items: Array) -> void:
	_quick_items = items.duplicate(true)
	_quick_buttons.clear()
	if _quick_box == null:
		return
	for child in _quick_box.get_children():
		if child != _quick_empty_label:
			_quick_box.remove_child(child)
			child.queue_free()
	for i in range(_quick_items.size()):
		var data: Dictionary = _quick_items[i] if _quick_items[i] is Dictionary else {}
		var name := String(data.get("name", "Предмет"))
		var count := int(data.get("count", 0))
		var button := Button.new()
		button.text = ("%s\n×%d" if _mobile else "%s ×%d") % [name, count]
		button.custom_minimum_size = Vector2(maxi(96, _min_touch), _quick_height)
		button.add_theme_font_size_override("font_size", maxi(10, _font_size - 1))
		button.clip_text = true
		button.disabled = not bool(data.get("available", true))
		button.icon = _icon_texture(
			String(data.get("icon", data.get("id", ""))), String(data.get("description", ""))
		)
		button.icon_alignment = 0
		button.vertical_icon_alignment = 1
		button.expand_icon = true
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.tooltip_text = "%s ×%d\n%s" % [
			name, count, String(data.get("description", ""))
		]
		_apply_button_styles(button, 4)
		button.mouse_entered.connect(func() -> void: show_item_info(i))
		button.pressed.connect(_quick_callable(i))
		_quick_box.add_child(button)
		_quick_buttons.append(button)
	_quick_empty_label.visible = _quick_items.is_empty()
	if _backpack_open:
		_rebuild_backpack_list()

func _quick_callable(index: int) -> Callable:
	return func() -> void:
		show_item_info(index)
		quick_item_requested.emit(index)

func set_ultimate_state(state: Dictionary) -> void:
	_ultimate_state = state.duplicate(true)
	_apply_ultimate_button()

func set_team_preset(label: String) -> void:
	_team_label = label
	if _buttons.has("team_preset"):
		_buttons["team_preset"].text = label

func set_sandbox_mode(enabled: bool) -> void:
	if _buttons.has("team_preset"):
		_buttons["team_preset"].visible = enabled
		_buttons["team_preset"].disabled = not enabled

func set_action_state(state: Dictionary) -> void:
	_action_state = state.duplicate(true)
	# Старый контракт присылает can_skill: bool; новый — skill_available: Array[bool].
	var has_skill_array := state.has("skill_available") and state["skill_available"] is Array
	var any_control := (
		bool(state.get("can_item", false)) or bool(state.get("can_rest", false))
		or bool(state.get("can_revive", false)) or bool(state.get("can_end", false))
		or bool(state.get("can_surrender", false))
	)
	# can_attack уже true без предвыбранной цели: кнопка открывает режим прицеливания.
	_buttons["attack"].disabled = not bool(state.get("can_attack", false))
	# Backpack stays browsable; individual Use buttons carry the AP/count gate.
	_buttons["item"].disabled = false
	_buttons["rest"].disabled = not bool(state.get("can_rest", false))
	_buttons["revive"].disabled = not bool(state.get("can_revive", false))
	_buttons["end_turn"].disabled = not bool(state.get("can_end", false))
	_buttons["surrender"].disabled = not bool(state.get("can_surrender", false))
	for i in range(_skill_buttons.size()):
		var available := true
		if has_skill_array:
			var list: Array = state["skill_available"]
			available = i < list.size() and bool(list[i])
		else:
			available = bool(state.get("can_skill", true)) or any_control
		if i < _skill_slots.size():
			available = available and bool(_skill_slots[i].get("available", true))
		_skill_buttons[i].disabled = not available

	_attack_active = bool(state.get("attack_active", _attack_active))
	_targeting_active = bool(state.get("targeting_active", _targeting_active))
	_targeting_slot = int(state.get("targeting_slot", _targeting_slot))
	_refresh_skill_buttons()
	_apply_attack_highlight()

	_buttons["attack"].tooltip_text = "1 действие за ход: атака или способность · без цели открывает прицеливание"
	_buttons["item"].tooltip_text = "Рюкзак: расходники, эффект как у быстрых слотов; тратит скрытый ОД"
	_buttons["rest"].tooltip_text = "Только до первого действия; восстанавливает ХП/Энергию"
	_buttons["revive"].tooltip_text = "Поднять соседнего союзника из нокаута (1 ХП)"
	_buttons["end_turn"].tooltip_text = "Ход завершается только вручную"

func set_skill_slots(slots: Array) -> void:
	_skill_slots.clear()
	for i in range(SKILL_SLOT_COUNT):
		var entry: Dictionary = slots[i] if (
			i < slots.size() and slots[i] is Dictionary
		) else {}
		_skill_slots.append({
			"name": String(entry.get("name", "Способность %d" % (i + 1))),
			"short_name": String(entry.get("short_name", "S%d" % (i + 1))),
			"cost": int(entry.get("cost", 0)),
			"available": bool(entry.get("available", true)),
			"active": bool(entry.get("active", false)),
			"target_allies": bool(entry.get("target_allies", false)),
			"target_type": String(entry.get("target_type", "")),
			"range": int(entry.get("range", 1)),
			"description": String(entry.get("description", "")),
			"icon": String(entry.get("icon", "")),
		})
	_refresh_skill_buttons()

func set_targeting(active: bool, slot_index: int = -1, hint: String = "") -> void:
	_targeting_active = active
	_targeting_slot = slot_index if active else -1
	_target_hint = hint if active else ""
	_attack_text = _target_hint if active else ""
	_refresh_status_line()
	_refresh_skill_buttons()
	_apply_attack_highlight()

func show_result(victory: bool) -> void:
	_result_label.text = "ПОБЕДА" if victory else "ПОРАЖЕНИЕ"
	_result_label.add_theme_color_override(
		"font_color", Color(0.45, 0.95, 0.55) if victory else Color(1.0, 0.40, 0.40)
	)
	_result_overlay.visible = true

func hide_result() -> void:
	_result_overlay.visible = false

func is_pointer_over_ui(pos: Vector2) -> bool:
	if _rotate_overlay != null and _rotate_overlay.visible:
		return true
	if _result_overlay != null and _result_overlay.visible:
		return true
	if _backpack_overlay != null and _backpack_overlay.visible:
		return true
	for panel in [
		_timeline_panel, _status_panel, _party_panel, _zoom_panel,
		_controls_panel, _skills_panel, _actions_panel
	]:
		if panel != null and panel.visible and panel.get_global_rect().has_point(pos):
			return true
	return false

func _rect_dict(control: Control) -> Dictionary:
	var rect := control.get_global_rect()
	return {
		"x": rect.get_center().x,
		"y": rect.get_center().y,
		"w": rect.size.x,
		"h": rect.size.y,
	}

func get_debug_party() -> Array:
	var result: Array = []
	for i in range(_party_rows.size()):
		var row: Dictionary = _party_rows[i]
		var label: Label = row["name"]
		result.append({
			"text": label.text,
			"visible": label.is_visible_in_tree(),
			"size": {"w": label.size.x, "h": label.size.y},
			"pos": {"x": label.global_position.x, "y": label.global_position.y},
			"color": label.get_theme_color("font_color").to_html(),
			"disabled": _party_buttons[i].disabled if i < _party_buttons.size() else true,
		})
	return result

func get_debug_timeline() -> Array:
	var result: Array = []
	for row in [_ally_row, _enemy_row]:
		if row == null:
			continue
		for chip in row.get_children():
			if chip.get_child_count() == 0:
				continue
			var label: Label = _find_label(chip)
			if label == null:
				continue
			result.append({
				"text": label.text,
				"visible": label.is_visible_in_tree(),
				"size": {"w": label.size.x, "h": label.size.y},
				"pos": {"x": label.global_position.x, "y": label.global_position.y},
			})
	return result

func _find_label(node: Node) -> Label:
	for child in node.get_children():
		if child is Label:
			return child as Label
		var nested := _find_label(child)
		if nested != null:
			return nested
	return null

func get_debug_rects() -> Dictionary:
	var result: Dictionary = {}
	for key in _buttons:
		if is_instance_valid(_buttons[key]):
			result[key] = _rect_dict(_buttons[key])
	for i in range(_skill_buttons.size()):
		result["skill_%d" % i] = _rect_dict(_skill_buttons[i])
	for i in range(_party_buttons.size()):
		result["party_%d" % i] = _rect_dict(_party_buttons[i])
	for i in range(_quick_buttons.size()):
		result["quick_%d" % i] = _rect_dict(_quick_buttons[i])
	return result

func get_debug_layout() -> Dictionary:
	var needs_scroll := false
	if _timeline_scroll != null and _timeline_box != null:
		needs_scroll = (
			_timeline_box.get_combined_minimum_size().x > _timeline_scroll.size.x + 1.0
		)
	return {
		"mobile": _mobile,
		"touch_scale": _touch_scale,
		"button_height": _button_height,
		"font_size": _font_size,
		"margin": _margin,
		"circle_diameter": _circle_diameter,
		"timeline_hint_visible": needs_scroll,
		"skill_count": _skill_buttons.size(),
		"orientation": "portrait" if _portrait else "landscape",
		"rotate_overlay_visible": _rotate_overlay != null and _rotate_overlay.visible,
		"party_count": _party_buttons.size(),
		"quick_count": _quick_buttons.size(),
		"backpack_open": _backpack_open,
		"backpack_rows": _backpack_list.get_child_count() if _backpack_list != null else 0,
		"info_text": _info_text,
		"info_visible": _info_label != null and _info_label.visible,
		"info_extra": _info_extra,
		"status_height": _status_height if _status_panel != null else 0.0,
		"ultimate_charge": clampi(int(_ultimate_state.get("charge", 0)), 0, 100),
		"zones": {
			"timeline": _rect_dict(_timeline_panel),
			"status": _rect_dict(_status_panel),
			"party": _rect_dict(_party_panel),
			"controls": _rect_dict(_controls_panel),
			"skills": _rect_dict(_skills_panel),
			"actions": _rect_dict(_actions_panel),
		},
	}
