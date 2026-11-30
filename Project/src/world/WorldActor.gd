class_name WorldActor
extends Node2D

## Pixel actor for the hub and expedition map: generated sprite, nearest filter, idle bob.
## A generated ID without a texture keeps the old hand-drawn fallback silhouette.

const SPRITE_DIR := "res://assets/generated/sprites/"
const SOURCE_HEIGHT := 96.0
const SOURCE_WIDTH := 64.0

var character_id: String = ""
var height: float = 68.0
var bob_amplitude: float = 1.3
var sprite: Sprite2D
var _has_texture: bool = false
var _time: float = 0.0
var _phase: float = 0.0
var _fallback_color: Color = Color(0.42, 0.58, 0.74)

func _init(id: String = "", sprite_height: float = 68.0) -> void:
	height = sprite_height
	sprite = Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	add_child(sprite)
	set_character(id)

func set_character(id: String) -> void:
	character_id = id
	_has_texture = false
	sprite.texture = null
	if not id.is_empty():
		var path := SPRITE_DIR + id + ".png"
		if ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture != null:
				sprite.texture = texture
				_has_texture = true
	var scale_factor := height / SOURCE_HEIGHT
	sprite.scale = Vector2(scale_factor, scale_factor)
	sprite.position = Vector2(-SOURCE_WIDTH * scale_factor * 0.5, -height)
	_phase = float(hash(id) % 628) / 100.0
	_fallback_color = Color.from_hsv(float(hash(id) % 100) / 100.0, 0.32, 0.62)
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	sprite.position.y = -height + sin(_time * 2.1 + _phase) * bob_amplitude
	z_index = int(global_position.y)

func _draw() -> void:
	var points := PackedVector2Array()
	for i in range(12):
		var angle := TAU * float(i) / 12.0
		points.append(Vector2(cos(angle) * height * 0.21, 2.0 + sin(angle) * height * 0.055))
	draw_colored_polygon(points, Color(0.01, 0.02, 0.04, 0.38))
	if _has_texture:
		return
	var body_h := height * 0.52
	var outline := _fallback_color.darkened(0.45)
	draw_rect(Rect2(-height * 0.15, -body_h, height * 0.30, body_h), outline)
	draw_rect(Rect2(-height * 0.13, -body_h + 2, height * 0.26, body_h - 4), _fallback_color)
	draw_rect(Rect2(-height * 0.025, -body_h + 4, height * 0.05, body_h * 0.55), outline.lightened(0.25))
	draw_circle(Vector2(0, -body_h - height * 0.11), height * 0.12, outline)
	draw_circle(Vector2(0, -body_h - height * 0.10), height * 0.10, _fallback_color.lightened(0.22))
	draw_rect(Rect2(-height * 0.14, -body_h * 0.34, height * 0.10, body_h * 0.34), outline)
	draw_rect(Rect2(height * 0.04, -body_h * 0.34, height * 0.10, body_h * 0.34), outline)
