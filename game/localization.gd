extends Node

## Persönliche Sprachwahl; unabhängig von Simulation und Spielständen.
const SETTINGS_PATH := "user://language.cfg"
const SUPPORTED := ["de", "en"]
var language := "de"

func _ready() -> void:
	var catalog := Translation.new()
	catalog.locale = "en"
	var german := Translation.new()
	german.locale = "de"
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/translations/en.json"))
	for key in entries:
		catalog.add_message(key, entries[key])
		german.add_message(key, key)
	# Bereits erzeugte Controls können übersetzte Texte enthalten.
	# Rückübersetzung hält diese beim Sprachwechsel synchron.
	for key in entries:
		if not entries.has(entries[key]):
			german.add_message(entries[key], key)
	TranslationServer.add_translation(catalog)
	TranslationServer.add_translation(german)
	var settings := ConfigFile.new()
	if settings.load(SETTINGS_PATH) == OK:
		language = str(settings.get_value("interface", "language", "de"))
	if language not in SUPPORTED:
		language = "de"
	TranslationServer.set_locale(language)

func select_language(value: String, persist := true) -> void:
	if value not in SUPPORTED:
		return
	language = value
	TranslationServer.set_locale(value)
	for selector in get_tree().get_nodes_in_group("language_selectors"):
		selector.select(SUPPORTED.find(value))
	get_tree().call_group("localized_views", "refresh_language")
	for dialog in get_tree().get_nodes_in_group("manual_windows"):
		_fill_manual(dialog)
	if not persist:
		return
	var settings := ConfigFile.new()
	settings.set_value("interface", "language", value)
	var result := settings.save(SETTINGS_PATH)
	if result != OK:
		push_warning("Sprachwahl konnte nicht gespeichert werden: %s" % result)

func add_selector(parent: Node) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Sprache / Language"
	row.add_child(label)
	var choice := OptionButton.new()
	choice.add_to_group("language_selectors")
	choice.add_item("Deutsch")
	choice.add_item("English")
	choice.select(SUPPORTED.find(language))
	choice.item_selected.connect(func(index: int): select_language(SUPPORTED[index]))
	row.add_child(choice)
	parent.add_child(row)


func open_manual(parent: Node) -> void:
	var dialog := AcceptDialog.new()
	dialog.add_to_group("manual_windows")
	var body := RichTextLabel.new()
	body.name = "Body"
	body.custom_minimum_size = Vector2(700, 460)
	body.selection_enabled = true
	dialog.add_child(body)
	parent.add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	_fill_manual(dialog)
	dialog.popup_centered(Vector2i(760, 540))


func _fill_manual(dialog: AcceptDialog) -> void:
	dialog.title = tr("Handbuch")
	var path := "res://docs/manual/README.de.md" if language == "de" else "res://docs/manual/README.md"
	var content := FileAccess.get_file_as_string(path)
	var lines := PackedStringArray()
	for line in content.split("\n"):
		if line.begins_with("![") or line.begins_with("[English]") or line.begins_with("**English**"):
			continue
		lines.append(line.trim_prefix("### ").trim_prefix("## ").trim_prefix("# ").replace("**", "").replace("`", ""))
	(dialog.get_node("Body") as RichTextLabel).text = "\n".join(lines)
