class_name PortraitView
extends Control

## Small pixel portrait with a deterministic procedural fallback for NPCs
## that do not have a reference sheet cell.

const PORTRAIT_DIR := "res://assets/generated/portraits/"

var character_id: String = ""
var display_name: String = ""
var accent: Color = Color(0.96, 0.77, 0.26)

var _bg: ColorRect
var _texture: TextureRect
var _fallback: Label
var _built: bool = false
var _atlas_cache: Dictionary = {}

func _ready() -> void:
	_ensure_ui()

func _ensure_ui() -> void:
	if _built:
		return
	_built = true
	custom_minimum_size = Vector2(42, 42)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.05, 0.07, 0.10, 0.98)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_texture = TextureRect.new()
	_texture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_texture)
	_fallback = Label.new()
	_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fallback.add_theme_font_size_override("font_size", 15)
	_fallback.add_theme_color_override("font_color", accent)
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fallback)
	queue_redraw()

func set_character(id: String, name: String = "", color: Color = Color(0.96, 0.77, 0.26)) -> void:
	_ensure_ui()
	character_id = id
	display_name = name if name != "" else id
	accent = color
	var path := PORTRAIT_DIR + id + ".png"
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		# Generated portraits are 256x256 with dark side padding; crop to the face.
		if texture != null and texture.get_width() == texture.get_height() and texture.get_width() >= 128:
			if not _atlas_cache.has(path):
				var side := texture.get_width() * 0.16
				var atlas := AtlasTexture.new()
				atlas.atlas = texture
				atlas.region = Rect2(
					side, texture.get_height() * 0.08,
					texture.get_width() - side * 2.0,
					texture.get_height() - side * 2.0
				)
				_atlas_cache[path] = atlas
			_texture.texture = _atlas_cache[path]
		else:
			_texture.texture = texture
		_texture.visible = true
		_fallback.visible = false
	else:
		_texture.texture = null
		_texture.visible = false
		_fallback.visible = true
		_fallback.text = _initials(display_name)
		_fallback.add_theme_color_override("font_color", accent)
	queue_redraw()

func _initials(value: String) -> String:
	var parts := value.split(" ", false)
	if parts.is_empty():
		return "?"
	if parts.size() == 1:
		return parts[0].substr(0, 1).to_upper()
	return (parts[0].substr(0, 1) + parts[1].substr(0, 1)).to_upper()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.16, 0.21, 1.0), false, 1.0)
	draw_line(Vector2(0, size.y - 2), Vector2(size.x, size.y - 2), accent, 2.0)
