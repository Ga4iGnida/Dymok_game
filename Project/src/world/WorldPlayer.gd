class_name WorldPlayer
extends CharacterBody2D

## Newcomer in the 2D hub and expedition: WASD/arrows or click/tap floor, with collisions.

var speed: float = 235.0
var target_position: Vector2
var has_target: bool = false
var keyboard_enabled: bool = true
var camera: Camera2D
var actor: WorldActor
var _tag: Label

func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = 11.0
	capsule.height = 34.0
	shape.shape = capsule
	shape.position = Vector2(0, -15)
	add_child(shape)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	camera.limit_smoothed = true
	add_child(camera)
	camera.make_current()
	actor = WorldActor.new("newcomer", 66.0)
	add_child(actor)
	_tag = Label.new()
	_tag.text = "ВЫ"
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.add_theme_font_size_override("font_size", 11)
	_tag.add_theme_color_override("font_color", Color(0.94, 0.84, 0.50))
	_tag.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02))
	_tag.add_theme_constant_override("outline_size", 3)
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.position = Vector2(-12, -96)
	_tag.size = Vector2(24, 14)
	add_child(_tag)

func move_to(point: Vector2) -> void:
	target_position = point
	has_target = true

func stop() -> void:
	has_target = false
	velocity = Vector2.ZERO

func _draw() -> void:
	# Controlled-character footing ring; the expedition uses this to separate
	# the hero from a nearby enemy group or a foreground prop.
	draw_circle(Vector2(0, 2), 22.0, Color(0.02, 0.04, 0.02, 0.45))
	draw_arc(Vector2(0, 2), 22.0, 0.0, TAU, 28, Color(0.74, 0.86, 0.38), 2.0, true)

func _physics_process(_delta: float) -> void:
	var direction := Vector2.ZERO
	if keyboard_enabled:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			direction.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			direction.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			direction.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			direction.y += 1.0
	if direction != Vector2.ZERO:
		has_target = false
		velocity = direction.normalized() * speed
	elif has_target:
		var delta_to_target := target_position - global_position
		if delta_to_target.length() <= 8.0:
			has_target = false
			velocity = Vector2.ZERO
		else:
			velocity = delta_to_target.normalized() * speed
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	# Keep the controlled hero readable above nearby group/icon layers while
	# still sorting behind the large foreground cut-outs.
	z_index = int(global_position.y) + 20
	if _tag != null:
		_tag.position = Vector2(-12, -actor.height - 16.0)
