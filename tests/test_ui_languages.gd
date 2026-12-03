extends SceneTree

class TestWorld extends "res://game/world.gd":
	var left := false
	var fail_save := false
	func _finish_leave() -> void:
		left = true
	func _save_to(slug: String, name: String) -> bool:
		return false if fail_save else super._save_to(slug, name)

var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var ui_path := UISkin.USER_CONFIG_PATH
	var had_ui_settings := FileAccess.file_exists(ui_path)
	var old_ui_settings := FileAccess.get_file_as_bytes(ui_path) if had_ui_settings else PackedByteArray()
	var service := root.get_node("Localization")
	var previous_locale := TranslationServer.get_locale()
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/translations/en.json"))
	var pattern := RegEx.new()
	pattern.compile("%[0-9.]*[sdif%]")
	for key in catalog:
		var source: Array = []
		var target: Array = []
		for m in pattern.search_all(key): source.append(m.get_string())
		for m in pattern.search_all(catalog[key]): target.append(m.get_string())
		check(source == target, "Formatplatzhalter: " + key)
	TranslationServer.set_locale("en")
	for key in catalog:
		check(TranslationServer.translate(key) == catalog[key], "Katalogeintrag: " + key)
	for good in range(Goods.COUNT):
		check(catalog.has(Goods.name_of(good)), "Warenname fehlt")
	for rank in Economy.RANK_NAMES:
		check(catalog.has(rank), "Rangname fehlt: " + rank)
	for id in BuildingCatalog.menu_order():
		check(catalog.has(BuildingCatalog.get_def(id).name), "Gebäudename fehlt: " + id)
	var world := TestWorld.new()
	UISkin.set_option_value("map_seed_text", "DEVMAP")
	UISkin.set_option_value("map_enemy_count", 0)
	root.add_child(world)
	world.paused = true
	await process_frame
	var signature := world._save_signature()
	service.select_language("de", false)
	service.open_manual(world)
	var manuals := get_nodes_in_group("manual_windows")
	check(manuals.size() == 1, "Handbuch öffnet")
	service.select_language("en", false)
	check("First settlement" in manuals[0].get_node("Body").text, "Offenes Handbuch wechselt Sprache")
	manuals[0].queue_free()
	await process_frame
	TranslationServer.set_locale("de")
	world.refresh_language()
	check(world._save_signature() == signature, "Sprache verändert Spielstand")
	world._request_leave("menu")
	check(world._leave_dialog.visible and not world.left, "Neue Partie muss Rückfrage zeigen")
	world._leave_dialog.hide()
	world._cancel_leave()
	check(world.paused and not world.left, "Abbrechen erhält vorherige Pause")
	world._request_leave("menu")
	world._leave_dialog.custom_action.emit(&"discard")
	check(world.left, "Nicht speichern verlässt ohne Schreibvorgang")
	world._leave_dialog.hide()
	world.left = false
	world._saved_signature = signature
	world._request_leave("menu")
	check(world.left, "Unveränderter Stand braucht keine Rückfrage")
	world.left = false
	world._saved_signature = ""
	world._request_leave("quit")
	world.fail_save = true
	world._save_and_leave()
	check(not world.left and world._leave_dialog.visible, "Speicherfehler darf nicht verlassen")
	world.fail_save = false
	var save_name := "codex_ui_test_%s" % Time.get_ticks_usec()
	world._last_save_name = save_name
	world._save_and_leave()
	check(world.left, "Erfolgreiches Speichern darf verlassen")
	check(not SaveManager.read(save_name).is_empty(), "Spielstand muss lesbar sein")
	SaveManager.delete(save_name)
	world._leave_dialog.hide()
	world.queue_free()
	await process_frame
	TranslationServer.set_locale(previous_locale)
	service.language = previous_locale
	if had_ui_settings:
		var config_file := FileAccess.open(ui_path, FileAccess.WRITE)
		config_file.store_buffer(old_ui_settings)
		config_file.close()
	else:
		DirAccess.remove_absolute(ui_path)
	print("UI-Sprach-/Verlassen-Tests: %d Fehler" % failures)
	quit(0 if failures == 0 else 1)
