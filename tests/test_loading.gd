extends SceneTree

func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var ui_path := UISkin.USER_CONFIG_PATH
	var had_settings := FileAccess.file_exists(ui_path)
	var settings := FileAccess.get_file_as_bytes(ui_path) if had_settings else PackedByteArray()
	UISkin.set_option_value("map_seed_text", "96x96-0-insel-LOAD12")
	World.boot_load = false
	World.boot_show_loading = true
	var world := World.new()
	root.add_child(world)
	var ok := world._loading_layer != null and world.economy == null
	var frames_with_progress := 0
	var deadline := Time.get_ticks_msec() + 45000
	while world._loading_layer != null and Time.get_ticks_msec() < deadline:
		if world._loading_bar.value > 0 and world._loading_bar.value < 90:
			frames_with_progress += 1
		await process_frame
	ok = ok and world._loading_layer == null and world.map != null and frames_with_progress > 0
	if ok:
		world.paused = true
		var slug := "codex_loading_%s" % Time.get_ticks_usec()
		ok = SaveManager.write(slug, slug, world._build_save_data())
		if ok:
			var expected := world.map.heights.duplicate()
			world._load_with_progress(SaveManager.dat_path(slug))
			ok = world._loading_layer != null
			deadline = Time.get_ticks_msec() + 45000
			while world._loading_layer != null and Time.get_ticks_msec() < deadline:
				await process_frame
			ok = ok and world._loading_layer == null and world.map.heights == expected
		SaveManager.delete(slug)
	if ok:
		ok = _test_legacy_save(world)
	if ok:
		ok = await _test_invalid_save(world)
	world.queue_free()
	await process_frame
	if had_settings:
		var file := FileAccess.open(ui_path, FileAccess.WRITE)
		file.store_buffer(settings)
		file.close()
	else:
		DirAccess.remove_absolute(ui_path)
	print("Ladeanzeige: Kartenerstellung und Spielstand ", "OK" if ok else "FEHLER")
	quit(0 if ok else 1)


func _test_legacy_save(world: World) -> bool:
	var slug := "codex_altformat_%s" % Time.get_ticks_usec()
	var data := world._build_save_data()
	data.flags = data.flags.map(func(flag): return flag.pos)
	data.erase("soldier_ranks")
	data.erase("camera_zoom")
	if not SaveManager.write(slug, slug, data):
		return false
	world._load_from(SaveManager.dat_path(slug))
	SaveManager.delete(slug)
	return world._last_save_name == slug and world.state.flags.size() == data.flags.size()


func _test_invalid_save(world: World) -> bool:
	var slug := "codex_unvollstaendig_%s" % Time.get_ticks_usec()
	var data := world._build_save_data()
	data.heights = PackedByteArray([0, 0, 0])
	if not SaveManager.write(slug, slug, data):
		return false
	var original_state := world.state
	var original_economy := world.economy
	var original_signature := world._save_signature()
	world.paused = true
	world._load_with_progress(SaveManager.dat_path(slug))
	var deadline := Time.get_ticks_msec() + 5000
	while world._loading_layer != null and Time.get_ticks_msec() < deadline:
		await process_frame
	var ok := world._loading_layer == null and world.state == original_state \
		and world.economy == original_economy and world.paused
	if ok:
		ok = world._save_signature() == original_signature \
			and world._toast_label.text == tr("Spielstand nicht lesbar.")
	else:
		print("Unvollständiger Spielstand hat die laufende Partie verändert.")
	if ok:
		ok = await _test_return_to_menu(SaveManager.dat_path(slug))
	SaveManager.delete(slug)
	return ok


func _test_return_to_menu(path: String) -> bool:
	const MENU := "res://game/menu.tscn"
	if change_scene_to_file(MENU) != OK:
		return false
	await scene_changed
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	current_scene._start_load(path)
	await scene_changed
	var failed_world := current_scene as World
	var deadline := Time.get_ticks_msec() + 5000
	while failed_world._loading_layer != null and Time.get_ticks_msec() < deadline:
		await process_frame
	var ok := false
	for child in failed_world.get_children():
		if child is AcceptDialog and child.dialog_text == "Cannot read saved game.":
			child.confirmed.emit()
			await scene_changed
			ok = current_scene.scene_file_path == MENU
			break
	TranslationServer.set_locale(previous_locale)
	return ok
