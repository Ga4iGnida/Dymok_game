class_name WorldPlayer
extends CharacterBody2D

## Newcomer in the 2D hub and expedition: WASD/arrows or click/tap floor, with collisions.

var speed: float = 235.0
var target_position: Vector2
var has_target: bool = false
var keyboard_enabled: bool = true
var camera: Camera2D
var actor: WorldActor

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

func move_to(point: Vector2) -> void:
	target_position = point
	has_target = true

func stop() -> void:
	has_target = false
	velocity = Vector2.ZERO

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
	z_index = int(global_position.y)
