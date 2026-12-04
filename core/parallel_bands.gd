class_name ParallelBands
extends RefCounted

## Führt unabhängige Indexbereiche aus und liefert ihre Ergebnisse in Indexreihenfolge.
## Der Callback liest gemeinsame Eingabedaten und erzeugt ein eigenes Ergebnis je Bereich.
## Szenenbaum, Ressourcen und gleichzeitig veränderte Eingabedaten gehören nicht hierher.
static func run(count: int, estimated_cells: int, build: Callable, parallel := true) -> Array:
	if count <= 0:
		return []
	if not parallel or count == 1 or estimated_cells < 4096 or OS.get_processor_count() <= 1:
		return [build.call(0, count)]
	var bands := mini(count, OS.get_processor_count() * 2)
	var results := []
	results.resize(bands)
	var task := WorkerThreadPool.add_group_task(func(index: int):
		var first := index * count / bands
		var end := (index + 1) * count / bands
		results[index] = build.call(first, end), bands, -1, true, "Grenzmark: Datenbereiche")
	WorkerThreadPool.wait_for_group_task_completion(task)
	return results
