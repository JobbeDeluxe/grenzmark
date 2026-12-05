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
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	world.paused = false
	world._unhandled_input(escape)
	check(world._pause_panel.visible and world.paused, "Escape öffnet das Spielmenü und pausiert")
	var save_button: Button
	var quit_button: Button
	for button in world._pause_panel.find_children("*", "Button", true, false):
		if button.text == "Speichern": save_button = button
		if button.text == "Beenden": quit_button = button
	check(save_button != null and quit_button != null, "Spielmenü bietet Speichern und Beenden")
	if save_button != null:
		save_button.pressed.emit()
		check(world._saveload_panel.visible, "Speichern im Spielmenü öffnet den Dialog")
		world._unhandled_input(escape)
		check(not world._saveload_panel.visible and world._pause_panel.visible,
			"Escape schließt zuerst den Speicherdialog")
	if quit_button != null:
		quit_button.pressed.emit()
		check(world._leave_dialog.visible and world._leave_target == "quit", "Beenden fragt nach Speichern")
		world._leave_dialog.hide()
		world._cancel_leave()
		check(world._pause_panel.visible and world.paused, "Abbrechen kehrt ins Pausenmenü zurück")
	world._unhandled_input(escape)
	check(not world._pause_panel.visible and not world.paused, "Zweites Escape setzt die Partie fort")
	world.paused = true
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
	await check_garrison_windows(world, service)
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
	print("UI-Tests (Sprache, Verlassen, Garnison): %d Fehler" % failures)
	quit(0 if failures == 0 else 1)


func check_garrison_windows(world: World, service: Node) -> void:
	UISkin.set_ui_scale_name("mittel")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	await process_frame
	for fixture in [
		["guardhouse", 3, 2, [1, 0, 1, 0, 0]],
		["watchtower", 6, 5, [1, 1, 1, 1, 1]],
		["fortress", 9, 9, [2, 1, 2, 1, 3]],
	]:
		service.select_language("de", false)
		var b := WorldState.Building.new()
		b.def_id = fixture[0]
		b.capacity = fixture[1]
		b.garrison = fixture[2]
		b.ranks.assign(fixture[3])
		b.pos = Vector2i(80, 80) # Nahe am unteren rechten Fensterrand öffnen.
		b.flag_pos = world.map.neighbor(b.pos.x, b.pos.y, Grid.SE)
		b.influence = 5
		b.under_construction = false
		var idx := world.map.idx(b.pos.x, b.pos.y)
		world.state.buildings[idx] = b
		world._open_building_window(b)
		await process_frame
		var entry: Dictionary = world._building_windows[idx]
		var panel: PanelContainer = entry.panel
		var slots: Container = entry.mil_box
		panel.size = Vector2.ZERO # Kleinste einstellbare Größe.
		await process_frame
		check(slots.get_child_count() == b.capacity, b.def_id + ": Garnisonsplätze vollständig")
		check(root.get_visible_rect().encloses(panel.get_global_rect()), b.def_id + ": Fenster vollständig sichtbar")
		var ordered_ranks: Array[int] = []
		for rank in range(Economy.RANK_MAX, -1, -1):
			for _i in b.ranks[rank]:
				ordered_ranks.append(rank)
		for i in slots.get_child_count():
			var slot: Control = slots.get_child(i)
			check(panel.get_global_rect().encloses(slot.get_global_rect()), b.def_id + ": Platz liegt im Fenster")
			if i < ordered_ranks.size():
				var rank := ordered_ranks[i]
				check(slot is TextureRect and slot.texture == GameTheme.rank_badge_texture(rank),
					b.def_id + ": Abzeichen für " + Economy.RANK_NAMES[rank])
				check(slot.size.y >= 34.0, b.def_id + ": Abzeichen bei mittlerer UI-Skalierung lesbar")
			else:
				check(slot is ColorRect and slot.tooltip_text.begins_with("Freier Platz"), b.def_id + ": freier Platz")
		if slots.get_child_count() > 5:
			check(slots.get_child(5).position.y > slots.get_child(0).position.y, b.def_id + ": zweite Reihe")
		service.select_language("en", false)
		check(slots.get_child(0).tooltip_text.begins_with(tr(Economy.RANK_NAMES[ordered_ranks[0]])),
			b.def_id + ": Tooltip wechselt auf Englisch")
		world._close_building_window(idx)
		world.state.buildings.erase(idx)
		await process_frame
