extends Node

## В Web-экспорте user:// маппится в IndexedDB, поэтому путь один для всех платформ.
const SAVE_PATH: String = "user://save_slot_1.json"
const GAME_SAVE_PATH: String = "user://game_save_slot_1.json"

var schema_version: int = 1

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save_data(data: Dictionary) -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	var payload := {
		"schema_version": schema_version,
		"data": data,
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	return true

## Отсутствующий, битый или несовместимый файл даёт пустой словарь — без исключений.
func load_data() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	# JSON.parse() возвращает Error молча; parse_string() пишет ошибку в лог даже при битом файле.
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var parsed: Variant = parser.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var payload: Dictionary = parsed
	if int(payload.get("schema_version", -1)) != schema_version:
		return {}
	var data: Variant = payload.get("data")
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data

func has_game_save() -> bool:
	return FileAccess.file_exists(GAME_SAVE_PATH)

func save_game_data(data: Dictionary) -> bool:
	return _write_payload(GAME_SAVE_PATH, data)

func load_game_data() -> Dictionary:
	return _read_payload(GAME_SAVE_PATH)

func delete_game_save() -> void:
	_remove_file(GAME_SAVE_PATH)

func _write_payload(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"schema_version": schema_version, "data": data}))
	file.close()
	return true

func _read_payload(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var parsed: Variant = parser.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var payload: Dictionary = parsed
	if int(payload.get("schema_version", -1)) != schema_version:
		return {}
	var data: Variant = payload.get("data")
	return data if typeof(data) == TYPE_DICTIONARY else {}

func _remove_file(path: String) -> void:
	var dir := DirAccess.open("user://")
	if dir != null and dir.file_exists(path.get_file()):
		dir.remove(path.get_file())

func delete_save() -> void:
	var dir := DirAccess.open("user://")
	if dir != null and dir.file_exists("save_slot_1.json"):
		dir.remove("save_slot_1.json")
