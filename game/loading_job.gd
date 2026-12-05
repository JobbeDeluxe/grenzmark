extends RefCounted

## Überträgt nur Kartendaten und Fortschritt zwischen Worker und Hauptthread.
var _mutex := Mutex.new()
var _percent := 0
var _message := ""


func report(percent: int, message: String) -> void:
	_mutex.lock()
	_percent = percent
	_message = message
	_mutex.unlock()


func snapshot() -> Array:
	_mutex.lock()
	var result := [_percent, _message]
	_mutex.unlock()
	return result


func generate(size: Vector2i, seed: int, options: Dictionary) -> MapData:
	return MapGenerator.generate(size.x, size.y, seed, options, true, report)


func read_save(path: String) -> Dictionary:
	report(20, "Spielstand wird gelesen")
	return SaveManager.read_world(path)
