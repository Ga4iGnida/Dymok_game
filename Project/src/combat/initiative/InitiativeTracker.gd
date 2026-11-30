class_name InitiativeTracker
extends RefCounted

## Общая динамическая шкала инициативы по GDD 6.3.
## Прогресс продвигается только в advance_to_next_turn(), то есть после полного хода.

class Entry:
	var id: String = ""
	var base_initiative: float = 10.0
	var multiplier: float = 1.0
	var progress: float = 0.0

var config: CombatBalanceConfig
var _entries: Dictionary = {}
var _current_id: String = ""

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

func add_combatant(id: String, initiative: int) -> void:
	var entry := Entry.new()
	entry.id = id
	entry.base_initiative = maxf(0.0, float(initiative))
	_entries[id] = entry

func remove_combatant(id: String) -> void:
	_entries.erase(id)
	if _current_id == id:
		_current_id = ""

func has_combatant(id: String) -> bool:
	return _entries.has(id)

func get_current_actor() -> String:
	return _current_id

func get_progress(id: String) -> float:
	if not _entries.has(id):
		return 0.0
	var entry: Entry = _entries[id]
	return entry.progress

func get_speed(id: String) -> float:
	if not _entries.has(id):
		return config.min_initiative_speed
	var entry: Entry = _entries[id]
	return maxf(config.min_initiative_speed, entry.base_initiative * entry.multiplier)

func set_speed_multiplier(id: String, multiplier: float) -> void:
	if not _entries.has(id):
		return
	var entry: Entry = _entries[id]
	entry.multiplier = clampf(multiplier, config.min_initiative_multiplier, 1000.0)

func get_speed_multiplier(id: String) -> float:
	if not _entries.has(id):
		return 1.0
	var entry: Entry = _entries[id]
	return entry.multiplier

## Завершает текущий ход и возвращает id следующего участника. Прогресс не мутируется вне этого метода.
func advance_to_next_turn() -> String:
	if _entries.is_empty():
		_current_id = ""
		return ""
	if _current_id != "" and _entries.has(_current_id):
		var current: Entry = _entries[_current_id]
		current.progress = maxf(0.0, current.progress - config.initiative_threshold)
	else:
		_current_id = ""

	var time_to_next: float = INF
	for id in _entries:
		var entry: Entry = _entries[id]
		var remaining: float = config.initiative_threshold - entry.progress
		if remaining <= 0.0001:
			time_to_next = 0.0
			break
		time_to_next = minf(time_to_next, remaining / get_speed(id))
	if time_to_next == INF:
		_current_id = ""
		return ""

	for id in _entries:
		var entry: Entry = _entries[id]
		entry.progress += get_speed(id) * time_to_next

	var best_id: String = ""
	var best_progress: float = -INF
	for id in _entries:
		var entry: Entry = _entries[id]
		if entry.progress >= config.initiative_threshold - 0.0001:
			if entry.progress > best_progress or (
				is_equal_approx(entry.progress, best_progress) and (best_id == "" or id < best_id)
			):
				best_progress = entry.progress
				best_id = id
	_current_id = best_id
	return _current_id

## Не мутирует состояние: возвращает текущего и ближайших участников для HUD.
func predict_timeline(count: int = 8) -> Array:
	var result: Array = []
	if _entries.is_empty() or count <= 0:
		return result

	var progress: Dictionary = {}
	for id in _entries:
		var entry: Entry = _entries[id]
		progress[id] = entry.progress

	var current: String = _current_id
	while result.size() < count:
		if current != "" and progress.has(current):
			result.append(current)
			progress[current] = maxf(0.0, float(progress[current]) - config.initiative_threshold)
			current = ""
			continue

		var time_to_next: float = INF
		for id in progress:
			var remaining: float = config.initiative_threshold - float(progress[id])
			if remaining <= 0.0001:
				time_to_next = 0.0
				break
			time_to_next = minf(time_to_next, remaining / get_speed(id))
		if time_to_next == INF:
			break
		for id in progress:
			progress[id] = float(progress[id]) + get_speed(id) * time_to_next

		var best_id: String = ""
		var best_progress: float = -INF
		for id in progress:
			var value: float = progress[id]
			if value >= config.initiative_threshold - 0.0001:
				if value > best_progress or (
					is_equal_approx(value, best_progress) and (best_id == "" or id < best_id)
				):
					best_progress = value
					best_id = id
		if best_id == "":
			break
		result.append(best_id)
		progress[best_id] = maxf(0.0, float(progress[best_id]) - config.initiative_threshold)
	return result
