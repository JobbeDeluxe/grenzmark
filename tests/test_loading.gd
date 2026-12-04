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
