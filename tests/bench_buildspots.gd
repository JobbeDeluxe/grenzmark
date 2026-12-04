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
	var fixture := Vector2i(6, 2)
	map.harbor_points[map.idx(fixture.x, fixture.y)] = true

	var renderer := CountingRenderer.new()
	renderer.setup(state)
	var initial := Rect2i(0, 0, 8, 4)
	var focus := map.node_world(2, 2)
	var started := Time.get_ticks_usec()
	renderer._update_build_spots(initial, focus, 0)
	check(renderer.visits.size() == 16, "Auch bei aufgebrauchtem Budget ist der erste Block verfügbar")
	check(not renderer._spot_chunks[Vector2i.ZERO].spots.is_empty(), "Erster Block sofort verfügbar")
	renderer._update_build_spots(initial, focus, 0)
	check(renderer.visits.size() == 32, "Zwei sichtbare Blöcke geprüft")
	check(has_spot(renderer, Vector2i(1, 0), map, fixture), "Hafenmarker bleibt erhalten")
	print("Bauhilfe: %d von %d Knoten in %.2f ms geprüft" % [
		renderer.visits.size(), state.territory.size(), (Time.get_ticks_usec() - started) / 1000.0])

	var panned := Rect2i(4, 0, 8, 4)
	focus = map.node_world(8, 2)
	renderer.visits.clear()
	renderer._update_build_spots(panned, focus, 0)
	check(renderer.visits.size() == 16 and renderer.visits.front() == Vector2i(8, 0),
		"Schwenken prüft ausschließlich den neu sichtbaren Block")
	check(renderer._spot_chunks.has(Vector2i.ZERO), "Block am Rand bleibt für den Rückweg verfügbar")
	renderer._update_build_spots(panned, focus, 0)
	check(renderer.visits.size() == 16, "Stillstand führt zu keinem weiteren Scan")

	state.ensure_flag(fixture.x, fixture.y)
	renderer._update_build_spots(panned, focus, 1_000_000)
	check(not has_spot(renderer, Vector2i(1, 0), map, fixture), "Bebauter Hafenmarker verschwindet")
	renderer._update_build_spots(panned, focus, 0)

	renderer.visits.clear()
	renderer._update_build_spots(Rect2i(256, 128, 1, 1), map.node_world(256, 128), 0)
	check(renderer.visits == [Vector2i(256, 128)], "Randblock wird auf Kartengröße begrenzt")
	check(renderer._spot_chunks.size() == 1, "Zoom oder Sprung räumt frühere Blöcke auf")

	var raised := Vector2i(33, 40)
	map.set_height(raised.x, raised.y, 100)
	renderer.refresh_terrain(Rect2i(raised, Vector2i.ONE))
	var projected := map.node_world(raised.x, raised.y)
	renderer._cull_rect = Rect2(projected - Vector2.ONE * 32, Vector2.ONE * 64)
	check(renderer._visible_node_range(renderer._max_height * Grid.HEIGHT_PER_LEVEL).has_point(raised),
		"Der Suchbereich deckt sichtbare Knoten in erhöhter Lage ab")

	# 80×96 Knoten simulieren 1280×720 nahe der größten Zoomdistanz.
	var wide_view := Rect2(-2560, -1440, 5120, 2880)
	var capped := renderer._spot_view_rect(wide_view, Vector2.ZERO)
	check(capped.size == MapRenderer.SPOT_VIEW_MAX_SIZE and capped.get_center() == Vector2.ZERO,
		"Bei weiter Zoomdistanz ist die Bauhilfe auf die Bildschirmmitte begrenzt")
	var near_view := Rect2(-700, -400, 1400, 800)
	check(renderer._spot_view_rect(near_view, Vector2.ZERO) == near_view,
		"Naher Zoom zeigt weiterhin die Bauhilfe im gesamten Ausschnitt")
	var wide := Rect2i(40, 16, 80, 96)
	focus = map.node_world(86, 70)
	renderer._update_build_spots(wide, focus, 0)
	check(renderer._spot_chunks.has(Vector2i(21, 17)) and renderer._spot_chunks.size() == 1,
		"Bei weitem Zoom wird zuerst der Block in der Mitte geprüft")
	var new_center := map.node_world(62, 70)
	renderer._update_build_spots(wide, new_center, 0)
	check(renderer._spot_chunks.has(Vector2i(15, 17)),
		"Beim Schwenken innerhalb derselben sichtbaren Blöcke ändert sich die Priorität")
	var total_blocks := (wide.size.x / MapRenderer.SPOT_CHUNK) * (wide.size.y / MapRenderer.SPOT_CHUNK)
	var frames := 2
	var longest := 0
	started = Time.get_ticks_usec()
	while not renderer._spot_pending.is_empty() and frames <= total_blocks:
		var frame_started := Time.get_ticks_usec()
		renderer._update_build_spots(wide, new_center)
		longest = maxi(longest, Time.get_ticks_usec() - frame_started)
		frames += 1
	check(renderer._spot_chunks.size() == total_blocks, "Alle weit sichtbaren Blöcke sind vollständig")
	print("Weiter Zoom: %d Blöcke in %d Aufrufen (vorher %d). Berechnung %.1f ms, längster Aufruf %.1f ms." % [
		total_blocks, frames, (wide.size.x / 8) * (wide.size.y / 8), (Time.get_ticks_usec() - started) / 1000.0, longest / 1000.0])
	renderer.visits.clear()
	renderer._update_build_spots(wide, new_center)
	check(renderer.visits.is_empty(), "Ein vorbereiteter Ausschnitt benötigt keinen neuen Scan")
	renderer.fog_enabled = true
	var fog_view := Rect2(map.node_world(80, 60), Vector2(260, 200))
	renderer._update_fog_chunks(fog_view)
	var fog_block := renderer._fog_chunk_range.position
	var fog_chunk = renderer._fog_chunks[fog_block].node
	var fog_signature: Vector2i = renderer._fog_chunks[fog_block].signature
	state.reveal_around(80, 60, 2)
	renderer._update_fog_chunks(fog_view)
	check(renderer._fog_chunks[fog_block].node == fog_chunk and renderer._fog_chunks[fog_block].signature != fog_signature,
		"Sichtänderung erneuert die vorhandene Nebelfläche")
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
