extends SceneTree

## Lizenzhinweise der tatsächlich verwendeten Engine für das Release bündeln.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Ausgabepfad für Engine-Lizenzen fehlt")
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string("GODOT ENGINE\n\n" + Engine.get_license_text() + "\n\n")
	for component in Engine.get_copyright_info():
		file.store_line(str(component.get("name", "")))
		for part in component.get("parts", []):
			for notice in part.get("copyright", []):
				file.store_line(str(notice))
			file.store_line("Lizenz: " + str(part.get("license", "")))
		file.store_line("")
	var licenses := Engine.get_license_info()
	for name in licenses:
		file.store_string("\n" + str(name) + "\n" + str(licenses[name]) + "\n")
	file.close()
	quit()
