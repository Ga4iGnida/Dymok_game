extends Node

## Единый переход между сценами, fade и rotate-overlay для всего вертикального среза.

const MAIN_MENU := "res://src/ui/MainMenu.tscn"
const PASSIVE_TREE := "res://src/ui/PassiveTreeView.tscn"
const LOUNGE := "res://src/world/LoungeHub.tscn"
const EXPEDITION := "res://src/world/ExpeditionMap.tscn"
const BATTLE := "res://src/main.tscn"

var battle_mode: String = "SANDBOX"
var passive_return_path: String = MAIN_MENU
var transitioning: bool = false
var last_battle_victory: bool = false

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _rotate_layer: CanvasLayer
var _rotate_root: Control
var _rotate_panel: PanelContainer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_fade()
	_build_rotate_overlay()
	Engine.time_scale = 1.0

func _process(_delta: float) -> void:
	_update_rotate()

func _build_fade() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 200
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.012, 0.010, 0.007, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)

func _build_rotate_overlay() -> void:
	_rotate_layer = CanvasLayer.new()
	_rotate_layer.layer = 210
	add_child(_rotate_layer)
	_rotate_root = Control.new()
	_rotate_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_rotate_layer.add_child(_rotate_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.010, 0.007, 1.0)
	_rotate_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_root.add_child(center)
	_rotate_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.047, 0.038, 1.0)
	style.border_color = Color(0.76, 0.60, 0.32, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	_rotate_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_rotate_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_rotate_panel.add_child(box)
	var icon := Label.new()
	icon.text = "⟳"
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", 86)
	icon.add_theme_color_override("font_color", Color(0.96, 0.77, 0.26))
	box.add_child(icon)
	var title := Label.new()
	title.text = "Поверните устройство горизонтально"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(0.96, 0.77, 0.26))
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Дымок доступен только в альбомной ориентации. Разверните экран, чтобы продолжить."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 34)
	hint.add_theme_color_override("font_color", Color(0.86, 0.82, 0.71))
	box.add_child(hint)
	_rotate_root.visible = false

func _update_rotate() -> void:
	var size := get_viewport().get_visible_rect().size
	var portrait := size.y > size.x
	if OS.has_feature("web"):
		var css_width := float(JavaScriptBridge.eval("window.innerWidth", true))
		var css_height := float(JavaScriptBridge.eval("window.innerHeight", true))
		if css_width > 0.0 and css_height > 0.0:
			portrait = css_height > css_width
	if _rotate_root != null:
		_rotate_root.visible = portrait
	if _rotate_panel != null:
		_rotate_panel.custom_minimum_size = Vector2(mini(1000, roundi(size.x * 0.82)), 0)
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"window.__dymok_rotate = " + JSON.stringify({"visible": portrait}), true
		)

func _set_fade(alpha: float) -> void:
	if _fade_rect != null:
		_fade_rect.color.a = clampf(alpha, 0.0, 1.0)
		_fade_rect.mouse_filter = (
			Control.MOUSE_FILTER_STOP if alpha > 0.01 else Control.MOUSE_FILTER_IGNORE
		)

func transition_to(path: String, args: Dictionary = {}) -> void:
	if transitioning:
		return
	transitioning = true
	Engine.time_scale = 1.0
	if _rotate_root != null:
		_rotate_root.visible = false
	_set_fade(1.0)
	await get_tree().create_timer(0.14).timeout
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	_set_fade(0.0)
	transitioning = false
	_update_rotate()

func goto_main_menu() -> void:
	transition_to(MAIN_MENU)

func goto_passive_tree(return_path: String = MAIN_MENU) -> void:
	passive_return_path = return_path
	transition_to(PASSIVE_TREE)

func return_from_passive() -> void:
	transition_to(passive_return_path)

func goto_lounge() -> void:
	transition_to(LOUNGE)

func goto_expedition() -> void:
	transition_to(EXPEDITION)

func goto_battle(mode: String = "EXPEDITION") -> void:
	battle_mode = mode
	transition_to(BATTLE)

func finish_battle(victory: bool) -> void:
	last_battle_victory = victory
	if victory:
		transition_to(EXPEDITION)
	else:
		GameState.complete_expedition(false)
		transition_to(LOUNGE)
