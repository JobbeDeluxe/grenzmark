extends SceneTree

## Headless-Regressionstest und Messung für den Bauplatz-Cache (#72).

class CountingRenderer extends MapRenderer:
	var visits: Array[Vector2i] = []

	func _collect_build_spot(x: int, y: int, spots: Array) -> void:
		visits.append(Vector2i(x, y))
		super._collect_build_spot(x, y, spots)


var failures := 0


func _initialize() -> void:
	var map := MapData.new(257, 129)
	map.heights.fill(10)
	map.terr_r.fill(Terrain.MEADOW)
	map.terr_d.fill(Terrain.MEADOW)
	var state := WorldState.new(map)
	for idx in map.width * map.height:
		state.territory[idx] = true
	var fixture := Vector2i(12, 4)
	map.harbor_points[map.idx(fixture.x, fixture.y)] = true

	var renderer := CountingRenderer.new()
	renderer.setup(state)
	var initial := Rect2i(0, 0, 16, 8)
	var started := Time.get_ticks_usec()
	renderer._update_build_spots(initial)
	check(renderer.visits.size() == 64, "Erster Frame prüft höchstens einen Block")
	check(not renderer._spot_chunks[Vector2i.ZERO].spots.is_empty(), "Erster Block sofort verfügbar")
	renderer._update_build_spots(initial)
	check(renderer.visits.size() == 128, "Zwei sichtbare Blöcke geprüft")
	check(has_spot(renderer, Vector2i(1, 0), map, fixture), "Hafenmarker bleibt erhalten")
	print("Bauhilfe: %d von %d Knoten in %.2f ms geprüft" % [
		renderer.visits.size(), state.territory.size(), (Time.get_ticks_usec() - started) / 1000.0])

	var panned := Rect2i(8, 0, 16, 8)
	renderer.visits.clear()
	renderer._update_build_spots(panned)
	check(renderer.visits.size() == 64 and renderer.visits.front() == Vector2i(16, 0),
		"Schwenken prüft ausschließlich den neu sichtbaren Block")
	check(not renderer._spot_chunks.has(Vector2i.ZERO), "Alter Block wird aus Cache entfernt")
	renderer._update_build_spots(panned)
	check(renderer.visits.size() == 64, "Stillstand führt zu keinem weiteren Scan")

	state.ensure_flag(fixture.x, fixture.y)
	renderer._update_build_spots(panned)
	check(not has_spot(renderer, Vector2i(1, 0), map, fixture), "Bebauter Hafenmarker verschwindet")
	renderer._update_build_spots(panned)

	renderer.visits.clear()
	renderer._update_build_spots(Rect2i(256, 128, 1, 1))
	check(renderer.visits == [Vector2i(256, 128)], "Randblock wird auf Kartengröße begrenzt")
	check(renderer._spot_chunks.size() == 1, "Zoom oder Sprung räumt frühere Blöcke auf")

	var raised := Vector2i(33, 40)
	map.set_height(raised.x, raised.y, 100)
	renderer.refresh_terrain(Rect2i(raised, Vector2i.ONE))
	var projected := map.node_world(raised.x, raised.y)
	renderer._cull_rect = Rect2(projected - Vector2.ONE * 32, Vector2.ONE * 64)
	check(renderer._visible_node_range(renderer._max_height * Grid.HEIGHT_PER_LEVEL).has_point(raised),
		"Der Suchbereich deckt sichtbare Knoten in erhöhter Lage ab")
	renderer.free()
	print("Bauhilfe-Tests: %d Fehler" % failures)
	quit(0 if failures == 0 else 1)


func has_spot(renderer: MapRenderer, block: Vector2i, map: MapData, node: Vector2i) -> bool:
	var point := map.node_world(node.x, node.y)
	for spot in renderer._spot_chunks[block].spots:
		if spot.p == point:
			return spot.get("harbor", false)
	return false


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
