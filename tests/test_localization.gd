extends SceneTree

## Prüft Umschaltung ohne persönliche Einstellungen des Testers zu verändern.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var service := root.get_node("Localization")
	var path: String = service.SETTINGS_PATH
	var existed := FileAccess.file_exists(path)
	var previous := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	var original: String = service.language
	service.select_language("en")
	var valid := TranslationServer.translate("Neues Spiel") == "New game"
	var config := ConfigFile.new()
	valid = valid and config.load(path) == OK
	valid = valid and config.get_value("interface", "language", "") == "en"
	service.select_language("invalid")
	valid = valid and service.language == "en"
	service.select_language("de")
	valid = valid and TranslationServer.translate("Neues Spiel") == "Neues Spiel"
	service.language = original
	TranslationServer.set_locale(original)
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(previous)
		file.close()
	else:
		DirAccess.remove_absolute(path)
	print("Sprachwahl, Persistenz und Rückfall: ", "OK" if valid else "FEHLER")
	quit(0 if valid else 1)
