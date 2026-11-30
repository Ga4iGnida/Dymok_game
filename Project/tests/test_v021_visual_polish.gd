extends SceneTree

## GDD v0.20 Task 8: visual assets, clean hub, map/battle scenes and sprite loading.
## The test is deliberately asset/API focused; gameplay rules stay in the older suites.

var checks: int = 0
var failures: int = 0

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_visual_assets()
	await _test_scene_starts()
	_finish()

func _finish() -> void:
	print("---")
	print("v0.21 checks: %d / Failures: %d" % [checks, failures])
	if failures == 0:
		print("ALL V021 TESTS PASSED")
		quit(0)
	else:
		printerr("V021 TESTS FAILED")
		quit(1)

func _test_visual_assets() -> void:
	var backgrounds := [
		"res://assets/generated/lounge_clean.png",
		"res://assets/generated/expedition_bg.png",
		"res://assets/generated/battle_bg.png",
	]
	for path in backgrounds:
		_check(ResourceLoader.exists(path), "background exists: " + path)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(not image.is_empty(), "background readable: " + path)
		if not image.is_empty():
			_check(image.get_width() >= 1280 and image.get_height() >= 720, "background has screen-scale pixels: " + path)

	var sprites := [
		"newcomer", "tanya", "liza", "rita", "zhenya", "artem", "ruslan", "vanjilov", "ilya",
		"vlad", "furniture", "kirill", "enemy_client", "enemy_reseller", "enemy_dumydym",
	]
	for id in sprites:
		var path := "res://assets/generated/sprites/%s.png" % id
		_check(ResourceLoader.exists(path), "sprite exists: " + id)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(not image.is_empty(), "sprite readable: " + id)
		if not image.is_empty():
			_check(image.get_width() == 64 and image.get_height() == 96, "sprite normalized to 64x96: " + id)
			var used := image.get_used_rect()
			_check(used.size.x > 0 and used.size.y > 0, "sprite has visible alpha pixels: " + id)
		_check(load(path) is Texture2D, "sprite imported as Texture2D: " + id)

	var icons := ["icon_crate", "icon_phone", "icon_sink", "icon_group"]
	for id in icons:
		var path := "res://assets/generated/sprites/%s.png" % id
		_check(ResourceLoader.exists(path), "icon exists: " + id)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(not image.is_empty() and image.get_width() == 96 and image.get_height() == 96, "icon normalized to 96x96: " + id)

	var import_path := "res://assets/generated/sprites/newcomer.png.import"
	if FileAccess.file_exists(import_path):
		var import_text := FileAccess.get_file_as_string(import_path)
		_check(import_text.contains("mipmaps/generate=false"), "sprite mipmaps disabled")
		_check(import_text.contains("compress/mode=0"), "sprite imported lossless")
	else:
		_check(false, "sprite import metadata exists")

	_check(ResourceLoader.exists("res://src/world/WorldActor.gd") or ResourceLoader.exists("res://src/world/WorldActor.tscn"), "world actor visual helper exists")
	_check(ResourceLoader.exists("res://src/combat/CombatVFX.gd"), "combat VFX helper exists")

func _test_scene_starts() -> void:
	var scenes := [
		"res://src/world/LoungeHub.tscn",
		"res://src/world/ExpeditionMap.tscn",
		"res://src/main.tscn",
	]
	for path in scenes:
		_check(ResourceLoader.exists(path), "scene exists: " + path)
		var packed := load(path) as PackedScene
		_check(packed != null, "scene loads: " + path)
		if packed == null:
			continue
		var instance := packed.instantiate()
		_check(instance != null, "scene instantiates: " + path)
		if instance == null:
			continue
		root.add_child(instance)
		await process_frame
		await process_frame
		_check(is_instance_valid(instance), "scene runs without immediate crash: " + path)
		instance.queue_free()
		await process_frame
		await process_frame
