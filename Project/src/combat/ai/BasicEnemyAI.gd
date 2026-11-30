class_name BasicEnemyAI
extends RefCounted

## Базовый тактический AI врага: цель, позиция, фланг, LOS, контроль (GDD v0.14).

var config: CombatBalanceConfig
var rng: RandomNumberGenerator

func _init(p_config: CombatBalanceConfig = null, seed_value: int = 0) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()
	rng = RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value

## actor: {id, cell, facing, move_range, attack_range, is_melee, energy, skill_energy_cost, state}
## units: массив словарей {id, cell, facing, is_ally, state, hp, max_hp}
func plan(
	actor: Dictionary,
	units: Array,
	grid: GridModel,
	statuses: Dictionary
) -> Dictionary:
	var actor_id := String(actor.get("id", ""))
	var actor_state := int(actor.get("state", KnockoutSystem.State.ACTIVE))
	if actor_state != int(KnockoutSystem.State.ACTIVE):
		return {"action": "skip", "reason": "not_active"}
	var status: StatusManager = statuses.get(actor_id)
	if status != null:
		if (
			status.has_effect(StatusManager.STUN)
			or status.has_effect(StatusManager.FREEZE)
			or status.has_effect(StatusManager.SLEEP)
		):
			return {"action": "skip", "reason": "control"}
		if status.has_effect(StatusManager.FEAR):
			return _plan_flee(actor, grid, status)

	var move_range := int(actor.get("move_range", 3))
	if status != null:
		move_range = status.get_move_range(move_range)
	var actor_cell: Vector2i = actor.get("cell", Vector2i.ZERO)
	var cells := GridPathfinder.get_reachable_cells(grid, actor_cell, move_range)
	cells.append(actor_cell)

	var best: Dictionary = {}
	var best_score := -INF
	for cell in cells:
		for target in units:
			if typeof(target) != TYPE_DICTIONARY:
				continue
			if bool(target.get("is_ally", false)) == bool(actor.get("is_ally", false)):
				continue
			if int(target.get("state", KnockoutSystem.State.ACTIVE)) == int(
				KnockoutSystem.State.FINISHED
			):
				continue
			var target_cell: Vector2i = target.get("cell", Vector2i.ZERO)
			if not _can_attack_from(actor, cell, target, grid):
				continue
			var angle := LineOfSight.get_attack_direction(
				cell, target_cell, int(target.get("facing", GridModel.Facing.SE))
			)
			var score := _angle_score(angle) * config.ai_angle_score_multiplier
			if int(target.get("state", 0)) == int(KnockoutSystem.State.KNOCKED_OUT):
				score += config.ai_ko_target_bonus
			if int(target.get("hp", 1)) <= int(actor.get("attack_damage", config.basic_attack_damage)):
				score += config.ai_finish_target_bonus
			score -= float(_distance(actor_cell, cell)) * config.ai_distance_penalty_per_cell
			if score > best_score:
				best_score = score
				best = {
					"target_id": String(target.get("id", "")),
					"target_cell": target_cell,
					"move_to": cell,
					"angle": angle,
					"target_state": int(target.get("state", 0)),
				}

	if not best.is_empty():
		var use_skill := false
		if status == null or not status.has_effect(StatusManager.SILENCE):
			if int(actor.get("energy", 0)) >= int(actor.get("skill_energy_cost", 999)):
				use_skill = int(best.get("target_state", 0)) == int(
					KnockoutSystem.State.KNOCKED_OUT
				)
		return {
			"action": "attack" if best.get("move_to") == actor_cell else "move_attack",
			"move_to": best.get("move_to", actor_cell),
			"target_id": best.get("target_id", ""),
			"target_cell": best.get("target_cell", GridModel.NO_CELL),
			"angle": best.get("angle", GridModel.AttackDirection.FRONT),
			"use_skill": use_skill,
		}

	# Никого не достаём: двигаемся к ближайшей цели.
	var target := _closest_target(actor, units)
	if target.is_empty():
		return {"action": "skip", "reason": "no_targets"}
	var target_cell: Vector2i = target.get("cell", Vector2i.ZERO)
	var best_cell := actor_cell
	var best_distance := _distance(actor_cell, target_cell)
	for cell in cells:
		var value := _distance(cell, target_cell)
		if value < best_distance:
			best_distance = value
			best_cell = cell
	return {
		"action": "move" if best_cell != actor_cell else "skip",
		"move_to": best_cell,
		"target_id": String(target.get("id", "")),
	}

func _plan_flee(actor: Dictionary, grid: GridModel, status: StatusManager) -> Dictionary:
	var move_range := status.get_move_range(int(actor.get("move_range", 3)))
	var cells := GridPathfinder.get_reachable_cells(
		grid, actor.get("cell", Vector2i.ZERO), move_range
	)
	if cells.is_empty():
		return {"action": "skip", "reason": "fear_no_cell"}
	var index := rng.randi_range(0, cells.size() - 1)
	return {"action": "flee", "move_to": cells[index], "reason": "fear"}

func _can_attack_from(
	actor: Dictionary,
	cell: Vector2i,
	target: Dictionary,
	grid: GridModel
) -> bool:
	var target_cell: Vector2i = target.get("cell", Vector2i.ZERO)
	var distance := _distance(cell, target_cell)
	if distance > int(actor.get("attack_range", config.attack_range)):
		return false
	if bool(actor.get("is_melee", false)):
		return distance == 1
	return LineOfSight.has_line_of_sight(grid, cell, target_cell)

func _closest_target(actor: Dictionary, units: Array) -> Dictionary:
	var actor_cell: Vector2i = actor.get("cell", Vector2i.ZERO)
	var best: Dictionary = {}
	var best_distance := 1 << 30
	for target in units:
		if typeof(target) != TYPE_DICTIONARY:
			continue
		if bool(target.get("is_ally", false)) == bool(actor.get("is_ally", false)):
			continue
		if int(target.get("state", 0)) == int(KnockoutSystem.State.FINISHED):
			continue
		var distance := _distance(actor_cell, target.get("cell", Vector2i.ZERO))
		if distance < best_distance:
			best_distance = distance
			best = target
	return best

func _angle_score(angle: int) -> float:
	match angle:
		GridModel.AttackDirection.BACK:
			return config.ai_angle_back_score
		GridModel.AttackDirection.SIDE:
			return config.ai_angle_side_score
		_:
			return config.ai_angle_front_score

func _distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
