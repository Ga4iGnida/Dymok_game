class_name GridUnit
extends Node2D

## Board unit: generated pixel sprite with procedural fallback and compact status overlays.

const SPRITE_DIR := "res://assets/generated/sprites/"
const SPRITE_SCALE := 0.78
const ENEMY_SPRITE_IDS := {
	"client_": "enemy_client",
	"dealer": "enemy_reseller",
	"reseller": "enemy_reseller",
	"foe_": "enemy_dumydym",
	"dumydym": "enemy_dumydym",
}

var unit_id: String = ""
var display_name: String = ""
var is_ally: bool = true
var cell: Vector2i = Vector2i.ZERO
var facing: GridModel.Facing = GridModel.Facing.SE
var body_color: Color = Color.WHITE
var move_range: int = 3
var character: CharacterData
var state: int = KnockoutSystem.State.ACTIVE
var ko_bar: int = 0
var visual_scale: float = 1.0

var hp_ratio: float = 1.0
var energy_ratio: float = 1.0
var shield_ratio: float = 0.0
var status_colors: Array[Color] = []

var _selected: bool = false
var _active: bool = false
var _compact_name: String = ""
var _label: Label
var _floater_lane: int = 0
var _sprite: Sprite2D
var _has_texture: bool = false
var _sprite_origin: Vector2 = Vector2.ZERO
var _anim_time: float = 0.0
var _moving: bool = false
var _pose: String = ""
var _pose_offset: Vector2 = Vector2.ZERO
var _pose_tween: Tween = null

func setup(
	p_id: String,
	p_name: String,
	p_ally: bool,
	p_cell: Vector2i,
	p_facing: GridModel.Facing,
	p_color: Color,
	p_move_range: int,
	p_character: CharacterData = null
) -> void:
	unit_id = p_id
	display_name = p_name
	is_ally = p_ally
	cell = p_cell
	facing = p_facing
	body_color = p_color
	move_range = p_move_range
	character = p_character
	_compact_name = p_name
	match p_name:
		"Новенький":
			_compact_name = "Нв"
		"Таня":
			_compact_name = "Тн"
		"Лиза":
			_compact_name = "Лз"
		"Марго (Рита)", "Рита":
			_compact_name = "Мр"
		"Женя":
			_compact_name = "Жн"
		"Артём":
			_compact_name = "Ар"
		"Руслан":
			_compact_name = "Рс"
		_:
			if p_name.begins_with("Враг "):
				_compact_name = "В" + p_name.substr(5)
			elif not p_ally:
				_compact_name = p_name.substr(0, 2)
	_label = Label.new()
	_label.text = _compact_name
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)
	_setup_sprite()
	z_as_relative = false
	set_visual_scale(1.0)
	_apply_z()

func _setup_sprite() -> void:
	var texture := _resolve_texture()
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = true
	# Negative relative z puts the sprite just behind this node's overlay drawing.
	_sprite.z_index = -2
	if texture != null:
		_sprite.texture = texture
		_has_texture = true
	add_child(_sprite)

func _resolve_texture() -> Texture2D:
	var id := unit_id.to_lower()
	var filename := ""
	if is_ally:
		filename = id + ".png"
	else:
		for prefix in ENEMY_SPRITE_IDS:
			if id.begins_with(prefix) or id.contains(prefix):
				filename = String(ENEMY_SPRITE_IDS[prefix]) + ".png"
				break
	if filename.is_empty():
		return null
	var path := SPRITE_DIR + filename
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func set_visual_scale(scale: float) -> void:
	visual_scale = maxf(0.5, scale)
	if _label != null:
		_label.position = Vector2(-20.0 * visual_scale, -73.0 * visual_scale)
		_label.size = Vector2(40.0 * visual_scale, 15.0 * visual_scale)
		_label.add_theme_font_size_override("font_size", maxi(8, roundi(9.0 * visual_scale)))
	if _sprite != null:
		_sprite_origin = Vector2(0.0, -27.0 * visual_scale)
		_sprite.scale = Vector2(SPRITE_SCALE * visual_scale, SPRITE_SCALE * visual_scale)
		if state != KnockoutSystem.State.KNOCKED_OUT:
			_sprite.position = _sprite_origin
	queue_redraw()

func _process(delta: float) -> void:
	if _sprite == null or not _has_texture:
		return
	_anim_time += delta
	if state == KnockoutSystem.State.KNOCKED_OUT or state == KnockoutSystem.State.FINISHED:
		return
	var bob := 0.0
	if _moving:
		bob = -absf(sin(_anim_time * 17.0)) * 3.0 * visual_scale
	elif _pose.is_empty():
		bob = sin(_anim_time * 5.0) * 1.2 * visual_scale
	_sprite.position = _sprite_origin + _pose_offset + Vector2(0.0, bob)

## Movement pose is driven by TacticalSandbox around its move tween.
func set_moving(value: bool) -> void:
	_moving = value
	if not value:
		_pose_offset = Vector2.ZERO

func play_attack() -> void:
	_play_pose("attack", 0.24)

func play_cast() -> void:
	_play_pose("cast", 0.32)

func play_hit() -> void:
	_play_pose("hit", 0.26)

func _play_pose(kind: String, duration: float) -> void:
	if _sprite == null or not _has_texture:
		return
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()
	_pose = kind
	_pose_tween = create_tween()
	_pose_tween.tween_method(_pose_step, 0.0, 1.0, duration)
	_pose_tween.tween_callback(_clear_pose)

func _pose_step(t: float) -> void:
	var wave := sin(t * PI)
	match _pose:
		"attack":
			_pose_offset = _screen_dir() * (12.0 * visual_scale * wave)
		"cast":
			_pose_offset = Vector2(0.0, -7.0 * visual_scale * wave)
			_sprite.scale = Vector2(
				SPRITE_SCALE * visual_scale * (1.0 + 0.08 * wave),
				SPRITE_SCALE * visual_scale * (1.0 + 0.08 * wave)
			)
		"hit":
			_pose_offset = Vector2(
				sin(t * TAU * 5.0) * 3.0 * visual_scale * (1.0 - t),
				0.0
			)
			_sprite.modulate = Color(1.0, 0.55 + 0.45 * (1.0 - wave), 0.55 + 0.45 * (1.0 - wave))

func _clear_pose() -> void:
	_pose = ""
	_pose_offset = Vector2.ZERO
	if _sprite != null:
		_sprite.scale = Vector2(SPRITE_SCALE * visual_scale, SPRITE_SCALE * visual_scale)
		if state != KnockoutSystem.State.KNOCKED_OUT:
			_sprite.modulate = Color.WHITE

## Floating damage / miss / status text above the unit.
func show_floating_text(text: String, color: Color) -> void:
	var lane := _floater_lane % 3
	_floater_lane += 1
	var start_y := (-92.0 - float(lane) * 16.0) * visual_scale
	var floater := Label.new()
	floater.text = text
	floater.position = Vector2(-70.0 * visual_scale, start_y)
	floater.size = Vector2(140.0 * visual_scale, 22.0 * visual_scale)
	floater.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	floater.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	floater.clip_text = true
	floater.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floater.add_theme_font_size_override("font_size", maxi(10, roundi(18.0 * visual_scale)))
	floater.add_theme_color_override("font_color", color)
	floater.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 0.98))
	floater.add_theme_constant_override("outline_size", 4)
	floater.z_index = 100
	add_child(floater)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(floater, "position:y", start_y - 40.0 * visual_scale, 0.9)
	tween.tween_property(floater, "modulate:a", 0.0, 0.9)
	tween.set_parallel(false)
	tween.tween_callback(floater.queue_free)

func set_state(value: int, bar: int = 0) -> void:
	state = value
	ko_bar = bar
	if _label != null:
		_label.text = _compact_name + (" KO" if value == KnockoutSystem.State.KNOCKED_OUT else "")
		_label.add_theme_color_override(
			"font_color", Color(1.0, 0.35, 0.35) if value == KnockoutSystem.State.KNOCKED_OUT else Color.WHITE
		)
	if _sprite != null:
		if value == KnockoutSystem.State.KNOCKED_OUT:
			_sprite.rotation = deg_to_rad(-72.0)
			_sprite.position = _sprite_origin + Vector2(-5.0 * visual_scale, 14.0 * visual_scale)
			_sprite.modulate = Color(0.72, 0.72, 0.78, 1.0)
		else:
			_sprite.rotation = 0.0
			_sprite.position = _sprite_origin
			_sprite.modulate = Color.WHITE
	_apply_z()
	queue_redraw()

func set_selected(value: bool) -> void:
	_selected = value
	_apply_z()
	queue_redraw()

func set_active(value: bool) -> void:
	_active = value
	_apply_z()
	queue_redraw()

func _apply_z() -> void:
	if _selected:
		z_index = 30
	elif _active:
		z_index = 20
	elif state == KnockoutSystem.State.KNOCKED_OUT:
		z_index = 5
	else:
		z_index = 10

func _screen_dir() -> Vector2:
	match facing:
		GridModel.Facing.NE:
			return Vector2(1, -0.5).normalized()
		GridModel.Facing.SE:
			return Vector2(1, 0.5).normalized()
		GridModel.Facing.SW:
			return Vector2(-1, 0.5).normalized()
		GridModel.Facing.NW:
			return Vector2(-1, -0.5).normalized()
		_:
			return Vector2(1, 0.5).normalized()

func _draw() -> void:
	if state == KnockoutSystem.State.FINISHED:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(visual_scale, visual_scale))

	# High-contrast footing keeps the unit readable over baked props.
	var team_color := Color(0.30, 0.64, 1.0) if is_ally else Color(1.0, 0.28, 0.24)
	draw_circle(Vector2(0, 4), 18.0, Color(0.02, 0.03, 0.05, 0.42))
	draw_arc(Vector2(0, 4), 18.0, 0.0, TAU, 28, team_color, 2.5, true)
	# Name plate stays above the sprite.
	draw_rect(Rect2(-31, -73, 62, 17), Color(0.03, 0.04, 0.07, 0.82))

	if state == KnockoutSystem.State.KNOCKED_OUT:
		# Knocked-out unit: 3 finisher segments over the fallen sprite.
		for index in range(3):
			var filled := index < ko_bar
			var color := Color(0.95, 0.30, 0.30) if filled else Color(0.22, 0.12, 0.12)
			draw_rect(Rect2(-20 + index * 14, -36, 12, 6), color)
			draw_rect(Rect2(-20 + index * 14, -36, 12, 6), Color(0.05, 0.05, 0.07), false, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	if _selected:
		var selected_ring := PackedVector2Array([
			Vector2(0, -32), Vector2(28, -16), Vector2(28, 10),
			Vector2(0, 26), Vector2(-28, 10), Vector2(-28, -16), Vector2(0, -32),
		])
		var selected_color := Color(0.35, 0.75, 1.0) if is_ally else Color(1.0, 0.35, 0.25)
		draw_polyline(selected_ring, selected_color, 2.5)
	if _active:
		var active_ring := PackedVector2Array([
			Vector2(0, -36), Vector2(32, -18), Vector2(32, 12),
			Vector2(0, 30), Vector2(-32, 12), Vector2(-32, -18), Vector2(0, -36),
		])
		draw_polyline(active_ring, Color(1.0, 0.85, 0.25), 2.0)

	if not _has_texture:
		# Procedural fallback when the generated texture is unavailable.
		draw_rect(Rect2(-11, -20, 22, 20), body_color)
		draw_rect(Rect2(-9, -29, 18, 9), body_color.lightened(0.18))
		draw_rect(Rect2(-6, -26, 3, 3), Color(0.06, 0.06, 0.09))
		draw_rect(Rect2(3, -26, 3, 3), Color(0.06, 0.06, 0.09))
		draw_rect(Rect2(-13, 0, 26, 3), Color(0.25, 0.60, 1.0) if is_ally else Color(1.0, 0.30, 0.30))

	# Facing arrow, drawn over the sprite so direction stays readable.
	var direction := _screen_dir()
	var tip := direction * 30.0
	var perpendicular := Vector2(-direction.y, direction.x)
	draw_line(direction * 12.0, tip, Color(1.0, 0.92, 0.35), 3.0)
	draw_line(tip, tip - direction * 9.0 + perpendicular * 6.0, Color(1.0, 0.92, 0.35), 3.0)
	draw_line(tip, tip - direction * 9.0 - perpendicular * 6.0, Color(1.0, 0.92, 0.35), 3.0)

	# Thin HP / energy / shield bars.
	draw_rect(Rect2(-15, 5, 30, 3), Color(0.05, 0.06, 0.09, 0.92))
	draw_rect(Rect2(-15, 5, 30.0 * clampf(hp_ratio, 0.0, 1.0), 3), Color(0.85, 0.28, 0.28))
	draw_rect(Rect2(-15, 9, 30, 2), Color(0.05, 0.06, 0.09, 0.92))
	draw_rect(Rect2(-15, 9, 30.0 * clampf(energy_ratio, 0.0, 1.0), 2), Color(0.28, 0.62, 1.0))
	if shield_ratio > 0.0:
		draw_rect(Rect2(-15, 12, 30, 2), Color(0.05, 0.06, 0.09, 0.92))
		draw_rect(Rect2(-15, 12, 30.0 * clampf(shield_ratio, 0.0, 1.0), 2), Color(0.32, 0.92, 0.96))

	# Five GDD 6.6 status category markers on a dark backing strip.
	if not status_colors.is_empty():
		draw_rect(Rect2(-16, 15, 5.0 * status_colors.size() + 2.0, 7.0), Color(0.02, 0.02, 0.03, 0.88))
	for index in range(status_colors.size()):
		draw_rect(Rect2(-14 + index * 7, 16, 5, 5), status_colors[index])
		draw_rect(Rect2(-14 + index * 7, 16, 5, 5), Color(0.05, 0.06, 0.09), false, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
