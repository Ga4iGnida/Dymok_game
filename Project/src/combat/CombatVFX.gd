class_name CombatVFX
extends Node2D

## Transient, texture-free battle effects drawn above the grid.
## Every effect owns its lifetime and frees itself; delta follows Engine.time_scale.

const C_HIT := Color(1.0, 0.42, 0.30)
const C_CRIT := Color(1.0, 0.84, 0.28)
const C_MISS := Color(0.70, 0.76, 0.86)
const C_ALLY := Color(0.36, 0.74, 1.0)
const C_SUPPORT := Color(0.36, 0.95, 0.58)
const C_ULT := Color(1.0, 0.70, 0.24)

var shake_target: Node2D = null
var _shake_tween: Tween = null

func _ready() -> void:
	z_as_relative = false
	z_index = 1000

func bind_target(node: Node2D) -> void:
	shake_target = node

# --- Public API ---------------------------------------------------------------

func play_hit(pos: Vector2, color: Color = C_HIT, heavy: bool = false) -> void:
	var radius := 18.0 if heavy else 12.0
	_spawn(Effect.Kind.FLASH, pos, color, 0.20 if heavy else 0.16, radius)
	_spawn(Effect.Kind.BURST, pos, color, 0.30 if heavy else 0.22, radius * 0.85)

func play_miss(pos: Vector2) -> void:
	_spawn(Effect.Kind.BURST, pos, C_MISS, 0.24, 10.0)

func play_projectile(from: Vector2, to: Vector2, color: Color = C_ALLY) -> void:
	var duration := clampf(from.distance_to(to) / 620.0, 0.10, 0.32)
	_spawn(Effect.Kind.STREAK, from, color, duration, 7.0, to)

func play_beam(from: Vector2, to: Vector2, color: Color = C_ALLY) -> void:
	_spawn(Effect.Kind.BEAM, from, color, 0.26, 4.0, to)

func play_cast(pos: Vector2, color: Color = C_ALLY) -> void:
	_spawn(Effect.Kind.RING, pos, color, 0.38, 18.0)
	_spawn(Effect.Kind.BURST, pos, color, 0.32, 12.0)

func play_status(pos: Vector2, color: Color) -> void:
	_spawn(Effect.Kind.BURST, pos, color, 0.52, 16.0)
	_spawn(Effect.Kind.RING, pos, color, 0.42, 14.0)

func play_aoe(pos: Vector2, radius: float = 90.0, color: Color = C_CRIT) -> void:
	_spawn(Effect.Kind.RING, pos, color, 0.50, radius)
	_spawn(Effect.Kind.SMOKE, pos, color, 0.60, radius * 0.75)

func play_ultimate(pos: Vector2, radius: float = 140.0, color: Color = C_ULT) -> void:
	_spawn(Effect.Kind.RING, pos, color, 0.70, radius)
	_spawn(Effect.Kind.SMOKE, pos, color, 0.85, radius * 0.85)
	_spawn(Effect.Kind.BURST, pos, color, 0.60, radius * 0.55)

func shake(strength: float = 4.0, duration: float = 0.24) -> void:
	if shake_target == null or not is_instance_valid(shake_target):
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	var base := shake_target.position
	var steps := 6
	var step_time := duration / float(steps)
	_shake_tween = shake_target.create_tween()
	for _i in range(steps):
		var offset := Vector2(
			randf_range(-strength, strength),
			randf_range(-strength * 0.45, strength * 0.45)
		)
		_shake_tween.tween_property(shake_target, "position", base + offset, step_time)
	_shake_tween.tween_property(shake_target, "position", base, step_time)

# --- Implementation -----------------------------------------------------------

func _spawn(
	kind: int,
	pos: Vector2,
	color: Color,
	duration: float,
	radius: float,
	to: Vector2 = Vector2.ZERO
) -> Effect:
	var effect := Effect.new()
	effect.kind = kind
	effect.center = pos
	effect.end = to
	effect.tint = color
	effect.duration = maxf(0.05, duration)
	effect.radius = radius
	effect.seed = randf() * TAU
	effect.z_as_relative = false
	effect.z_index = 1001
	add_child(effect)
	return effect


class Effect extends Node2D:
	enum Kind { FLASH, RING, BURST, STREAK, BEAM, SMOKE }

	var kind: int = Kind.FLASH
	var center: Vector2 = Vector2.ZERO
	var end: Vector2 = Vector2.ZERO
	var tint: Color = Color.WHITE
	var duration: float = 0.2
	var radius: float = 16.0
	var seed: float = 0.0
	var elapsed: float = 0.0

	func _process(delta: float) -> void:
		elapsed += delta
		queue_redraw()
		if elapsed >= duration:
			queue_free()

	func _faded(alpha: float) -> Color:
		var result := tint
		result.a = clampf(alpha, 0.0, 1.0)
		return result

	func _diamond(at: Vector2, size: float) -> PackedVector2Array:
		return PackedVector2Array([
			at + Vector2(0.0, -size * 0.55),
			at + Vector2(size, 0.0),
			at + Vector2(0.0, size * 0.55),
			at + Vector2(-size, 0.0),
		])

	func _iso_ring(at: Vector2, size: float, count: int = 24) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in range(count + 1):
			var angle := TAU * float(i) / float(count)
			points.append(at + Vector2(cos(angle) * size, sin(angle) * size * 0.52))
		return points

	func _draw() -> void:
		var t := clampf(elapsed / duration, 0.0, 1.0)
		var fade := 1.0 - t
		match kind:
			Kind.FLASH:
				var size := radius * (0.45 + 0.85 * t)
				var shape := _diamond(center, size)
				draw_colored_polygon(shape, _faded(0.70 * fade))
				shape.append(shape[0])
				draw_polyline(shape, Color(1.0, 1.0, 1.0, 0.85 * fade), 2.0)
			Kind.RING:
				var size := radius * (0.28 + 1.25 * t)
				draw_polyline(
					_iso_ring(center, size),
					_faded(0.90 * fade),
					maxf(1.0, 3.5 * fade)
				)
			Kind.BURST:
				for i in range(8):
					var angle := TAU * float(i) / 8.0 + seed
					var direction := Vector2(cos(angle), sin(angle) * 0.65)
					var inner := center + direction * (radius * 0.22 + radius * 0.55 * t)
					var outer := inner + direction * (radius * 0.35 * fade)
					draw_line(inner, outer, _faded(0.95 * fade), maxf(1.0, 3.0 * fade))
			Kind.STREAK:
				var head := center.lerp(end, t)
				draw_line(center, head, _faded(0.45 * fade), 2.0)
				draw_colored_polygon(_diamond(head, radius), _faded(0.95))
			Kind.BEAM:
				var pulse := 0.65 + 0.35 * sin(t * PI)
				draw_line(center, end, _faded(0.55 * fade * pulse), radius * 2.2)
				draw_line(center, end, Color(1.0, 1.0, 1.0, 0.85 * fade * pulse), radius)
			Kind.SMOKE:
				for i in range(4):
					var angle := seed + TAU * float(i) / 4.0
					var offset := Vector2(cos(angle), sin(angle) * 0.6) * (radius * 0.42 * t)
					var size := radius * (0.18 + 0.30 * t)
					draw_circle(center + offset, size, _faded(0.16 * fade))
