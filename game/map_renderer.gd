class_name MapRenderer
extends Node2D

## STATISCHE Ebene: Terrain, Gebiet, Objekte, Straßen, Gebäude, Flaggen.
## Wird NUR bei echten Änderungen neu gezeichnet (nicht bei Mausbewegung).
## Scharfe Darstellung: flache Dreiecksfarben + nearest-Filter für Texturen.

const C_WALL := Color(0.86, 0.79, 0.62)
const C_DOOR := Color(0.28, 0.18, 0.10)
const C_STONE := Color(0.62, 0.62, 0.66)
const C_OUTLINE := Color(0.12, 0.10, 0.08)
const ROAD_W := 8.0        # Straßenbreite (Pixel)
const ENTRANCE_ROAD_W := 7.0
const ROAD_TILE := 48.0    # Kachellänge der Straßentextur entlang des Wegs

var state: WorldState
var economy                      # Economy — gesetzt von World (für Schiffe im y-Pass, #46)
var _font: Font = ThemeDB.fallback_font
var _anim_time := 0.0           # Animationszeit für Schiffs-Sprite-Frames
var show_ore_debug := false     # Dev/Test: unterirdische Erzvorkommen anzeigen
# Terrain-Chunks (#30): Statt EINES CanvasItems über die ganze Karte (auf 256x128 =
# ~65k Polygone, die jedes Frame an die GPU gehen) wird das statische Terrain in ein
# Raster aus Chunk-Node2Ds zerlegt. Godot cullt off-screen Chunks über ihre Item-Box
# automatisch → pro Frame nur sichtbare Chunks. Terrain bleibt statisch (einmal je Chunk).
const TERRAIN_CHUNK := 24       # Knoten je Chunk-Kante
var _terrain_chunks: Array[Node2D] = []
var _terrain_cols := 0          # Chunk-Spalten (für gezieltes Teil-Redraw)
var _terrain_rows := 0
# Viewport-Culling (#30): nur den sichtbaren Weltausschnitt zeichnen; neu zeichnen, wenn
# sich der Ausschnitt (Schwenk/Zoom) ändert. Spart auf großen Karten die GPU-Last für
# off-screen Objekte/Territorium/Fog.
var _cull_rect := Rect2()
var _last_cull_rect := Rect2(-1e9, -1e9, 0, 0)

var fog_enabled := false        # Nebel des Krieges an/aus (zum Testen)
var show_build_spots := false   # Bauplätze einblenden (Leertaste)

# Nahe am Fokus beginnen und mehrere Blöcke berechnen, solange Zeit im Frame ist.
const SPOT_CHUNK := 4
const SPOT_CACHE_MARGIN := 4
const SPOT_FRAME_BUDGET_USEC := 6000
const SPOT_PREPARE_BUDGET_USEC := 2500
# Fester Weltbereich für lesbare Markierungen, auch wenn die Kamera mehr zeigt.
const SPOT_VIEW_MAX_SIZE := Vector2(1920, 1152)
const SPOT_TREE_BUCKET_SIZE := 128.0
var _spot_chunks: Dictionary = {}
var _spot_pending: Array[Vector2i] = []
var _spot_chunk_range := Rect2i()
var _spot_focus := Vector2.INF
var _spot_target_sig := -1
var _spot_terrain_revision := 0
var _max_height := 0
var _border_revision := -1
var _player_border := PackedInt32Array()
var _enemy_border := PackedInt32Array()
var _fog_layer: Node2D
var _fog_chunks: Dictionary = {}
var _fog_chunk_range := Rect2i()
var _fog_signature := Vector2i(-1, -1)


func setup(world_state: WorldState) -> void:
	state = world_state
	_spot_chunks.clear()
	_spot_pending.clear()
	_spot_chunk_range = Rect2i()
	_spot_focus = Vector2.INF
	_spot_target_sig = -1
	_border_revision = -1
	_max_height = 0
	for height in state.map.heights:
		_max_height = maxi(_max_height, height)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # eigene Texturen scharf
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_build_terrain_chunks()
	if _fog_layer != null:
		_fog_layer.queue_free()
	_fog_layer = Node2D.new()
	_fog_layer.hide()
	add_child(_fog_layer)
	_fog_chunks.clear()
	_fog_chunk_range = Rect2i()
	_fog_signature = Vector2i(-1, -1)
	queue_redraw()


## Legt das Terrain-Chunk-Raster an (#30). Jeder Chunk zeichnet nur seinen Knotenbereich;
## off-screen Chunks werden von Godot automatisch gecullt.
func _build_terrain_chunks() -> void:
	for c in _terrain_chunks:
		c.queue_free()
	_terrain_chunks.clear()
	if state == null:
		return
	var map := state.map
	var cols := int(ceil(float(map.width) / float(TERRAIN_CHUNK)))
	var rows := int(ceil(float(map.height) / float(TERRAIN_CHUNK)))
	_terrain_cols = cols
	_terrain_rows = rows
	for cy in rows:
		for cx in cols:
			var chunk := Node2D.new()
			chunk.show_behind_parent = true
			chunk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			chunk.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			chunk.draw.connect(_draw_terrain_chunk.bind(chunk, cx * TERRAIN_CHUNK, cy * TERRAIN_CHUNK))
			add_child(chunk)
			_terrain_chunks.append(chunk)
			chunk.queue_redraw()


## Zeichnet das Terrain neu (z. B. nach Geländeänderungen). Ohne [param node_rect] (Größe
## 0) werden ALLE Chunks neu gezeichnet (Kartenwechsel/Teich). Mit Knotenbereich nur die
## überlappenden Chunks — so ruckelt das Einebnen durch den Planierer nicht (#49/#30).
func refresh_terrain(node_rect := Rect2i()) -> void:
	_spot_terrain_revision += 1
	if node_rect.size == Vector2i.ZERO or _terrain_cols <= 0:
		_max_height = 0
		for height in state.map.heights:
			_max_height = maxi(_max_height, height)
		for c in _terrain_chunks:
			c.queue_redraw()
		return
	# Ein Chunk-Rand kann Knoten des Nachbar-Chunks anschneiden → Bereich um 1 Knoten
	# weiten, damit am Übergang nichts stehen bleibt.
	var x0: int = maxi((node_rect.position.x - 1) / TERRAIN_CHUNK, 0)
	var y0: int = maxi((node_rect.position.y - 1) / TERRAIN_CHUNK, 0)
	var x1: int = mini((node_rect.position.x + node_rect.size.x) / TERRAIN_CHUNK, _terrain_cols - 1)
	var y1: int = mini((node_rect.position.y + node_rect.size.y) / TERRAIN_CHUNK, _terrain_rows - 1)
	var map := state.map
	var changed := node_rect.intersection(Rect2i(0, 0, map.width, map.height))
	for y in range(changed.position.y, changed.end.y):
		for x in range(changed.position.x, changed.end.x):
			_max_height = maxi(_max_height, map.get_height(x, y))
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var k := cy * _terrain_cols + cx
			if k >= 0 and k < _terrain_chunks.size():
				_terrain_chunks[k].queue_redraw()


func _process(delta: float) -> void:
	_anim_time += delta
	# Viewport-Culling (#30): Bei Kamerabewegung/Zoom neu zeichnen, damit der gezeichnete
	# (und damit pro Frame an die GPU gehende) Inhalt nur den sichtbaren Ausschnitt umfasst.
	# Im Stillstand wird NICHT neu gezeichnet → die GPU rastert nur die sichtbaren Primitive.
	var r := _visible_world_rect()
	_update_fog_chunks(r)
	if not _rect_close(r, _last_cull_rect):
		queue_redraw()
	# Läuft ein budgetierter Bauplatz-Aufbau, Redraws erzwingen, damit er zügig fertig
	# wird (statt an den unregelmäßigen dirty-Redraws zu hängen). Nur wenn das Overlay
	# sichtbar ist — sonst pausiert der Aufbau, bis es wieder eingeblendet wird.
	if show_build_spots:
		if not _spot_pending.is_empty() or _spot_target_sig != _structure_sig():
			queue_redraw()
	elif state != null and _rect_close(r, _last_cull_rect):
		# Bei ruhender Kamera den sichtbaren Bereich vorbereiten. Leertaste kann
		# fertige Markierungen danach direkt zeichnen, auch bei weitem Zoom.
		var focus := _spot_screen_center()
		var area := _spot_view_rect(r, focus)
		_update_build_spots(_node_range_for_rect(area, _max_height * Grid.HEIGHT_PER_LEVEL),
			focus, SPOT_PREPARE_BUDGET_USEC)


## Sichtbarer Weltausschnitt (+großzügiger Rand für hohe Sprites/Bäume). Berücksichtigt
## Kamera-Schwenk und -Zoom über die Canvas-Transform des Viewports.
func _visible_world_rect() -> Rect2:
	var vp := get_viewport()
	if vp == null:
		return Rect2()
	var inv := vp.get_canvas_transform().affine_inverse()
	var vis := vp.get_visible_rect()
	var c0 := inv * vis.position
	var c1 := inv * Vector2(vis.end.x, vis.position.y)
	var c2 := inv * Vector2(vis.position.x, vis.end.y)
	var c3 := inv * vis.end
	var r := Rect2(c0, Vector2.ZERO).expand(c1).expand(c2).expand(c3)
	# Rand: seitlich/oben extra, weil Bäume/Gebäude deutlich über ihrem Fußknoten ragen.
	return r.grow_individual(96.0, 200.0, 96.0, 96.0)


func _rect_close(a: Rect2, b: Rect2) -> bool:
	return a.position.distance_to(b.position) < 1.0 and a.size.distance_to(b.size) < 1.0


## Sichtbarer Knotenbereich (für die ganzkartigen Schleifen Territorium/Fog).
func _visible_node_range(extra_bottom := 0.0) -> Rect2i:
	return _node_range_for_rect(_cull_rect, extra_bottom)


func _node_range_for_rect(bounds: Rect2, extra_bottom: float) -> Rect2i:
	var map := state.map
	if bounds.size == Vector2.ZERO:  # Viewport nicht bereit → ganze Karte
		return Rect2i(0, 0, map.width, map.height)
	var minx := map.width
	var miny := map.height
	var maxx := 0
	var maxy := 0
	var end := bounds.end + Vector2(0, extra_bottom)
	for c in [bounds.position, Vector2(end.x, bounds.position.y),
			Vector2(bounds.position.x, end.y), end]:
		var n := Grid.world_to_node_approx(c)
		minx = mini(minx, n.x); maxx = maxi(maxx, n.x)
		miny = mini(miny, n.y); maxy = maxi(maxy, n.y)
	minx = clampi(minx - 2, 0, map.width)
	miny = clampi(miny - 2, 0, map.height)
	maxx = clampi(maxx + 2, 0, map.width)
	maxy = clampi(maxy + 2, 0, map.height)
	return Rect2i(minx, miny, maxi(maxx - minx, 0), maxi(maxy - miny, 0))


func _in_view(p: Vector2) -> bool:
	# Leeres Rechteck (Viewport noch nicht bereit) → nicht cullen (alles zeichnen).
	return _cull_rect.size == Vector2.ZERO or _cull_rect.has_point(p)


func _draw() -> void:
	if state == null:
		return
	_cull_rect = _visible_world_rect()
	_last_cull_rect = _cull_rect
	# Terrain liegt in den Terrain-Chunks (show_behind_parent=true) — pro Chunk gezeichnet.
	# Reihenfolge: Straßen zuerst (flach auf Boden), dann Objekte (Bäume davor), dann Gebäude.
	_draw_roads()
	_draw_entrance_paths()
	# See-Schiffe (#46) liegen auf dem Wasser und gehören HINTER die Ufer-Gebäude (anders
	# als Träger/Soldaten, die im unit_renderer über allem laufen). Darum hier — nach dem
	# Terrain, aber VOR den aufrechten Sprites, sodass Küstengebäude sie verdecken. Der
	# Hafen steht im Wasser; ein Schiff an ihm wirkt dadurch korrekt „dahinter/daneben".
	_draw_ships()
	# Alle aufrechten Sprites (Bäume, Steine, Erz, Gebäude, Flaggen) in EINEM nach
	# Fußpunkt (y) sortierten Durchgang zeichnen — so verdeckt korrekt immer das
	# weiter vorne (größeres y) stehende Objekt das dahinterliegende. Vorher lagen
	# Gebäude/Flaggen pauschal über allen Bäumen, weil sie danach gezeichnet wurden.
	_draw_billboards()
	_draw_border()
	if show_build_spots:
		# Höher gelegene Knoten können von unterhalb des Ausschnitts hereinragen.
		var focus := _spot_screen_center()
		var area := _spot_view_rect(_cull_rect, focus)
		var extra_height := _max_height * Grid.HEIGHT_PER_LEVEL
		_build_tree_occ(_node_range_for_rect(area.grow(SPOT_TREE_BUCKET_SIZE), extra_height))
		_draw_build_spots(_node_range_for_rect(area, extra_height), area, focus)
	if show_ore_debug:
		_draw_ore_debug()


## Sammelt alle aufrechten Sprites mit ihrem Fußpunkt-y und einer Zeichen-Callable,
## sortiert hinten->vorne und zeichnet sie in dieser Reihenfolge.
func _draw_billboards() -> void:
	var items: Array = []
	var map := state.map
	for i in map.objects:
		var x := int(i) % map.width
		var y := int(i) / map.width
		var p := map.node_world(x, y)
		if not _in_view(p):
			continue
		var oi := int(map.objects[i])
		items.append({ y = p.y, fn = func(): _paint_object(p, oi, x, y) })
	# Feld-Deko (Issue #26): abgeerntete/verdorrte Felder, nicht-blockierende
	# Boden-Deko getrennt von map.objects → eigens in den y-sortierten Pass.
	for i in map.field_decay:
		var x := int(i) % map.width
		var y := int(i) / map.width
		var p := map.node_world(x, y)
		if not _in_view(p):
			continue
		var kind := int(map.field_decay[i])
		items.append({ y = p.y, fn = func(): _draw_field_decay(p, kind) })
	# Erz-Hinweis (#54): seltener, NICHT blockierender Marker über großen Adern. Im
	# y-Pass, damit eine darauf gebaute Mine ihn korrekt verdeckt (überbaubar).
	for i in map.ore_hint_kind:
		var x := int(i) % map.width
		var y := int(i) / map.width
		var p := map.node_world(x, y)
		if not _in_view(p):
			continue
		var okind := int(map.ore_hint_kind[i])
		items.append({ y = p.y, fn = func(): _draw_ore_hint(p, okind) })
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		var foot_p := map.node_world(b.pos.x, b.pos.y)
		if not _in_view(foot_p):
			continue
		var bp := foot_p + GameTheme.building_offset(b.def_id)
		items.append({ y = foot_p.y, fn = func(): _paint_building(bp, b) })
		if b.owner != 0 and state.flag_at(b.flag_pos) == null:
			var fp := map.node_world(b.flag_pos.x, b.flag_pos.y)
			items.append({ y = fp.y, fn = func(): _paint_enemy_flag(fp) })
	for i in state.flags:
		var f: WorldState.Flag = state.flags[i]
		var p := map.node_world(f.pos.x, f.pos.y)
		if not _in_view(p):
			continue
		items.append({ y = p.y, fn = func(): _paint_own_flag(p, f) })
	items.sort_custom(func(a, b): return a.y < b.y)
	for it in items:
		it.fn.call()


var _tree_buckets: Dictionary = {}


## Baum-Sprites im Ausschnitt (Fußpunkt + Textur + Maße), hinten nach vorne sortiert.
func _build_tree_occ(nodes: Rect2i) -> void:
	_tree_buckets.clear()
	var trees: Array = []
	var map := state.map
	for y in range(nodes.position.y, nodes.end.y):
		for x in range(nodes.position.x, nodes.end.x):
			if map.objects.get(map.idx(x, y), -1) != MapData.MO_TREE:
				continue
			var base := map.node_world(x, y)
			if not _in_view(base):
				continue
			var spr := GameTheme.tree_sprite(map.tree_type_name(map.tree_type_at(x, y)),
				map.tree_stage_at(x, y))
			if spr.tex == null:
				continue
			var sz: Vector2 = spr.size
			trees.append({ base = base, tex = spr.tex, w = sz.x, h = sz.y })
	trees.sort_custom(func(a, b): return a.base.y < b.base.y)
	for tree in trees:
		# Nur Zellen belegen, in denen der Baum einen Bauplatzmarker verdecken kann.
		var first := _spot_tree_bucket(tree.base - Vector2(tree.w * 0.5 + 14.0, tree.h + 8.0))
		var last := _spot_tree_bucket(tree.base + Vector2(tree.w * 0.5 + 14.0, 0.0))
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell := Vector2i(x, y)
				if not _tree_buckets.has(cell):
					_tree_buckets[cell] = []
				_tree_buckets[cell].append(tree)


func _spot_tree_bucket(p: Vector2) -> Vector2i:
	return Vector2i((p / SPOT_TREE_BUCKET_SIZE).floor())


## Bäume, die VOR dem Knoten [param p] stehen (größeres y = näher), beschnitten auf
## die Box um das Symbol neu zeichnen — so verdeckt ein davorstehender Baum die
## Flagge/den Marker, ohne (durch das Beschneiden) auf Nachbarbäume zu „überspillen".
func _occlude_node(p: Vector2, halfw: float, top: float, bottom: float) -> void:
	for o in _tree_buckets.get(_spot_tree_bucket(p), []):
		if o.base.y <= p.y:
			continue  # Baum steht hinter/neben dem Knoten → Symbol bleibt davor
		var ox: float = o.base.x - o.w * 0.5
		var oy: float = o.base.y - o.h
		var ow: float = o.w
		var oh: float = o.h
		var ix0 := maxf(ox, p.x - halfw)
		var iy0 := maxf(oy, top)
		var ix1 := minf(ox + ow, p.x + halfw)
		var iy1 := minf(oy + oh, bottom)
		if ix1 <= ix0 or iy1 <= iy0:
			continue
		var tw := float(o.tex.get_width())
		var th := float(o.tex.get_height())
		var rx := (ix0 - ox) / ow * tw
		var ry := (iy0 - oy) / oh * th
		var rw := (ix1 - ix0) / ow * tw
		var rh := (iy1 - iy0) / oh * th
		draw_texture_rect_region(o.tex, Rect2(ix0, iy0, ix1 - ix0, iy1 - iy0),
			Rect2(rx, ry, rw, rh))


## Bauplatz-Anzeige (Leertaste): Symbole je effektiver Bauqualität.
func _draw_build_spots(nodes: Rect2i, area: Rect2, focus: Vector2) -> void:
	_update_build_spots(nodes, focus)
	for block in _spot_chunks:
		if not _spot_chunk_range.has_point(block):
			continue
		for it in _spot_chunks[block].spots:
			var p: Vector2 = it.p
			if not area.has_point(p):
				continue
			if it.get("harbor", false):
				_draw_build_spot_harbor(p)
			elif it.road:
				_draw_build_spot_road_flag(p)
			else:
				_draw_build_spot_symbol(p, it.bq)
			_occlude_node(p, 14.0, p.y - 16.0, p.y + 8.0)


func _spot_screen_center() -> Vector2:
	var vp := get_viewport()
	return vp.get_canvas_transform().affine_inverse() * vp.get_visible_rect().get_center()


func _spot_view_rect(view: Rect2, focus: Vector2) -> Rect2:
	return view.intersection(Rect2(focus - SPOT_VIEW_MAX_SIZE * 0.5, SPOT_VIEW_MAX_SIZE))


## Signatur für geänderte Mengen und explizite Gelände-Neuberechnungen.
func _structure_sig() -> int:
	return hash([state.buildings.size(), state.flags.size(), state.roads.size(),
		state.territory_revision, state.map.objects.size(), _spot_terrain_revision])


func _update_build_spots(nodes: Rect2i, focus: Vector2, budget_usec := SPOT_FRAME_BUDGET_USEC) -> void:
	var blocks := Rect2i()
	if nodes.has_area():
		var first := nodes.position / SPOT_CHUNK
		var last := (nodes.end - Vector2i.ONE) / SPOT_CHUNK
		blocks = Rect2i(first, last - first + Vector2i.ONE)
	# Ein laufender Durchgang wird bei häufigen Strukturänderungen erst beendet.
	# Beim Schwenken haben Blöcke im aktuellen Ausschnitt sofort Vorrang.
	var rebuild := blocks != _spot_chunk_range
	if _spot_pending.is_empty():
		var signature := _structure_sig()
		if signature != _spot_target_sig:
			_spot_target_sig = signature
			rebuild = true
	if rebuild:
		_spot_chunk_range = blocks
		var cache_range := blocks.grow(SPOT_CACHE_MARGIN) if blocks.has_area() else blocks
		for block in _spot_chunks.keys():
			if not cache_range.has_point(block):
				_spot_chunks.erase(block)
		_spot_pending.clear()
		for y in range(blocks.position.y, blocks.end.y):
			for x in range(blocks.position.x, blocks.end.x):
				var block := Vector2i(x, y)
				if not _spot_chunks.has(block) or _spot_chunks[block].signature != _spot_target_sig:
					_spot_pending.append(block)
	if rebuild or _spot_focus.distance_squared_to(focus) > float(Grid.TILE_W * Grid.TILE_W):
		_spot_focus = focus
		_spot_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _spot_block_distance(a, focus) > _spot_block_distance(b, focus))
	var deadline := Time.get_ticks_usec() + budget_usec
	while not _spot_pending.is_empty():
		_build_spot_block(_spot_pending.pop_back())
		if Time.get_ticks_usec() >= deadline:
			break


func _spot_block_distance(block: Vector2i, focus: Vector2) -> float:
	var map := state.map
	var middle := block * SPOT_CHUNK + Vector2i.ONE * (SPOT_CHUNK / 2)
	middle = middle.clamp(Vector2i.ZERO, Vector2i(map.width - 1, map.height - 1))
	return map.node_world(middle.x, middle.y).distance_squared_to(focus)


func _build_spot_block(block: Vector2i) -> void:
	var map := state.map
	var area := Rect2i(block * SPOT_CHUNK, Vector2i.ONE * SPOT_CHUNK)
	area = area.intersection(Rect2i(0, 0, map.width, map.height))
	var spots: Array = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if _node_in_player_area(x, y):
				_collect_build_spot(x, y, spots)
	_spot_chunks[block] = { signature = _spot_target_sig, spots = spots }


func _collect_build_spot(x: int, y: int, spots: Array) -> void:
	var p := state.map.node_world(x, y)
	# Hafenpunkt (#46): Sondersymbol (Burg mit Anker). Hat Vorrang vor Flagge/normalem
	# Bauplatz — auf einem Hafenpunkt ist NUR der Hafen baubar. Erscheint nur in der
	# Bauvorschau (Leertaste) und nur, wenn der Punkt im eigenen Gebiet wirklich baubar
	# ist (gleiche Bedingung wie der Klick-Handler), also kein dauerhafter Marker mehr.
	if state.map.is_harbor_point(x, y) and state._occ(x, y) == WorldState.OBJ_NONE \
			and state.has_building_territory_margin(x, y):
		spots.append({ p = p, bq = WorldState.BQ_CASTLE, road = false, harbor = true })
		return
	if state.can_place_road_flag(x, y):
		spots.append({ p = p, bq = WorldState.BQ_FLAG, road = true })
		return
	var bq := state.actual_build_spot_bq(x, y)
	if bq < WorldState.BQ_FLAG:
		return
	spots.append({ p = p, bq = bq, road = false })


func _node_in_player_area(x: int, y: int) -> bool:
	return state.territory.is_empty() or state.in_territory(x, y)


func _draw_build_spot_symbol(p: Vector2, bq: int) -> void:
	var col := _spot_color(bq)
	var key := _build_spot_key(bq)
	if _draw_build_spot_texture(p, key):
		return
	match bq:
		WorldState.BQ_CASTLE:
			_draw_build_spot_box(p, Vector2(24, 18), col, 2.0)
			_draw_build_spot_box(p, Vector2(14, 10), col.lightened(0.15), 1.2)
		WorldState.BQ_HOUSE:
			_draw_build_spot_box(p, Vector2(18, 14), col, 1.8)
			draw_line(p + Vector2(-7, -7), p + Vector2(0, -13), col, 1.4, true)
			draw_line(p + Vector2(7, -7), p + Vector2(0, -13), col, 1.4, true)
		WorldState.BQ_HUT:
			_draw_build_spot_box(p, Vector2(13, 10), col, 1.7)
		WorldState.BQ_MINE:
			var pts := PackedVector2Array([
				p + Vector2(-10, 4), p + Vector2(10, 4), p + Vector2(0, -12), p + Vector2(-10, 4)
			])
			draw_polyline(pts, col, 2.0, true)
			draw_line(p + Vector2(-4, -2), p + Vector2(4, -7), col.lightened(0.2), 1.3, true)
		WorldState.BQ_FLAG:
			_draw_spot_flag(p, col)


func _build_spot_key(bq: int) -> String:
	match bq:
		WorldState.BQ_CASTLE: return "castle"
		WorldState.BQ_HOUSE: return "house"
		WorldState.BQ_HUT: return "hut"
		WorldState.BQ_MINE: return "mine"
		WorldState.BQ_FLAG: return "flag"
	return ""


func _draw_build_spot_texture(p: Vector2, key: String) -> bool:
	var tex := GameTheme.build_spot_texture(key)
	if tex == null:
		return false
	var sz := GameTheme.build_spot_size(key)
	var off := GameTheme.build_spot_offset(key)
	draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5 + off.x, p.y - sz.y * 0.5 + off.y, sz.x, sz.y), false)
	return true


func _draw_build_spot_box(p: Vector2, size: Vector2, col: Color, width: float) -> void:
	var r := Rect2(p - size * 0.5, size)
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
		Vector2(r.position.x, r.end.y), r.position])
	draw_polyline(pts, col, width, true)
	draw_line(r.position, r.end, col.darkened(0.12), 1.0, true)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y),
		col.darkened(0.12), 1.0, true)


func _draw_spot_flag(p: Vector2, col: Color) -> void:
	draw_line(p + Vector2(0, -10), p + Vector2(0, 3), Color(0.18, 0.12, 0.08, 0.85), 1.4, true)
	draw_rect(Rect2(p.x, p.y - 10, 8, 5), col)
	draw_circle(p, 2.0, col.lightened(0.15))


func _draw_build_spot_road_flag(p: Vector2) -> void:
	if _draw_build_spot_texture(p, "road_flag"):
		return
	var col := Color(0.95, 0.15, 0.18, 0.95)
	draw_circle(p, 5.0, Color(1.0, 1.0, 1.0, 0.55))
	_draw_spot_flag(p + Vector2(0, -2), col)


func _spot_color(bq: int) -> Color:
	match bq:
		WorldState.BQ_CASTLE: return Color(0.2, 0.9, 0.2)
		WorldState.BQ_HOUSE:  return Color(0.7, 0.9, 0.2)
		WorldState.BQ_HUT:    return Color(0.95, 0.85, 0.2)
		WorldState.BQ_MINE:   return Color(0.6, 0.4, 0.9)
		WorldState.BQ_FLAG:   return Color(0.95, 0.55, 0.2)
	return Color(0.6, 0.6, 0.6, 0.6)


## #54: sichtbarer Erz-Marker (das alte Erz-PNG) über einer großen Ader. Rein optisch,
## blockiert nichts; eine darübergebaute Mine baut das echte unterirdische Erz ab.
func _draw_ore_hint(p: Vector2, kind: int) -> void:
	var tex := GameTheme.object_texture("ore")
	if tex != null:
		var sz := GameTheme.object_draw_size("ore")
		draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y, sz.x, sz.y), false)
	else:
		_paint_ore(p, kind)


## Hafen-Bauplatzsymbol (#46): Burg-Rahmen mit Anker. Erscheint NUR in der Bauvorschau
## (Leertaste) auf einem baubaren Hafenpunkt im eigenen Gebiet — kein Dauer-Marker mehr.
## Klick darauf öffnet das Hafen-Baufenster (siehe _handle_build_spot_click).
func _draw_build_spot_harbor(p: Vector2) -> void:
	var col := Color(0.35, 0.78, 1.0)   # Wasserblau, hebt sich von den Wiesen-Symbolen ab
	if _draw_build_spot_texture(p, "harbor"):
		return
	# Burg-Rahmen
	_draw_build_spot_box(p, Vector2(24, 18), col, 2.0)
	# Anker mittig
	var a := p + Vector2(0, 1)
	draw_arc(a + Vector2(0, -5), 2.2, 0.0, TAU, 12, col, 1.5)        # Öse oben
	draw_line(a + Vector2(0, -3), a + Vector2(0, 6), col, 1.6)        # Schaft
	draw_arc(a + Vector2(0, 2), 5.0, deg_to_rad(20), deg_to_rad(160), 16, col, 1.6)  # Flunken-Bogen
	draw_line(a + Vector2(-4, -1), a + Vector2(4, -1), col, 1.5)      # Stockholm-Querbalken


func _draw_ore_debug() -> void:
	var map := state.map
	for i in map.ore_deposit_kind:
		var amount := int(map.ore_deposit_amount.get(i, 0))
		if amount <= 0:
			continue
		var x := int(i) % map.width
		var y := int(i) / map.width
		var p := map.node_world(x, y) + Vector2(0, -10)
		var kind := int(map.ore_deposit_kind[i])
		var col := _ore_color(kind)
		draw_circle(p, 5.5, Color(0.02, 0.02, 0.02, 0.72))
		draw_circle(p, 4.2, col)
		draw_string(_font, p + Vector2(6, 4), _ore_debug_label(kind, amount),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.9))


func _ore_debug_label(kind: int, amount: int) -> String:
	var prefix := "?"
	match kind:
		MapData.ORE_COAL: prefix = "K"
		MapData.ORE_IRON: prefix = "E"
		MapData.ORE_GOLD: prefix = "G"
		MapData.ORE_GRANITE: prefix = "S"
	return "%s%d" % [prefix, amount]


## Nebel des Krieges: unerkundete Dreiecke abdunkeln.
# Nebel-Doppelzustand (#62): unerkundet = schwarz (man sieht gar nichts); erkundet, aber
# aktuell nicht einsehbar = gedimmt (letzter Stand des Geländes scheint dunkel durch);
# aktuell einsehbar (eigenes Territorium + Marge) = klar (kein Nebel).
const FOG_BLACK := Color(0.0, 0.0, 0.0, 1.0)
const FOG_DIM := Color(0.02, 0.02, 0.04, 0.55)


func _update_fog_chunks(view: Rect2) -> void:
	if _fog_layer == null:
		return
	_fog_layer.visible = fog_enabled and state.visible.size() < state.map.width * state.map.height
	if not _fog_layer.visible:
		return
	var nodes := _node_range_for_rect(view, _max_height * Grid.HEIGHT_PER_LEVEL)
	var blocks := Rect2i()
	if nodes.has_area():
		var first := nodes.position / TERRAIN_CHUNK
		var last := (nodes.end - Vector2i.ONE) / TERRAIN_CHUNK
		blocks = Rect2i(first, last - first + Vector2i.ONE)
	var signature := Vector2i(state.visibility_revision, _spot_terrain_revision)
	if blocks == _fog_chunk_range and signature == _fog_signature:
		return
	_fog_chunk_range = blocks
	_fog_signature = signature
	for y in range(blocks.position.y, blocks.end.y):
		for x in range(blocks.position.x, blocks.end.x):
			var block := Vector2i(x, y)
			if not _fog_chunks.has(block):
				var chunk := Node2D.new()
				chunk.draw.connect(_draw_fog_chunk.bind(chunk, block))
				_fog_layer.add_child(chunk)
				_fog_chunks[block] = {node = chunk, signature = signature}
			elif _fog_chunks[block].signature != signature:
				_fog_chunks[block].signature = signature
				_fog_chunks[block].node.queue_redraw()


func _draw_fog_chunk(chunk: Node2D, block: Vector2i) -> void:
	var area := Rect2i(block * TERRAIN_CHUNK, Vector2i.ONE * TERRAIN_CHUNK)
	area = area.intersection(Rect2i(0, 0, state.map.width, state.map.height))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			_fog_tri(chunk, x, y, Grid.TRI_R)
			_fog_tri(chunk, x, y, Grid.TRI_D)


func _fog_tri(chunk: Node2D, x: int, y: int, kind: int) -> void:
	var corners := Grid.triangle_corners(x, y, kind)
	var any_explored := false
	var all_visible := true
	for c in corners:
		if not state.map.in_bounds(c.x, c.y):
			return
		var ci := state.map.idx(c.x, c.y)
		if state.explored.has(ci):
			any_explored = true
		if not state.visible.has(ci):
			all_visible = false
	if all_visible:
		return  # voll einsehbar → kein Nebel
	var pts := PackedVector2Array()
	for c in corners:
		pts.append(state.map.node_world(c.x, c.y))
	chunk.draw_colored_polygon(pts, FOG_DIM if any_explored else FOG_BLACK)


# --- Terrain (scharf, flach pro Dreieck) ---------------------------------
# Terrain je Chunk gezeichnet (#30); statisch, nur bei Geländeänderung neu.

func _draw_terrain_chunk(chunk: Node2D, x0: int, y0: int) -> void:
	if state == null:
		return
	var map := state.map
	var x1 := mini(x0 + TERRAIN_CHUNK, map.width)
	var y1 := mini(y0 + TERRAIN_CHUNK, map.height)
	for y in range(y0, y1):
		for x in range(x0, x1):
			_draw_tri_on(chunk, x, y, Grid.TRI_R)
			_draw_tri_on(chunk, x, y, Grid.TRI_D)


func _draw_tri_on(target: CanvasItem, x: int, y: int, kind: int) -> void:
	var map := state.map
	var corners := Grid.triangle_corners(x, y, kind)
	var pts := PackedVector2Array()
	var hsum := 0
	for c in corners:
		if not map.in_bounds(c.x, c.y):
			return
		pts.append(map.node_world(c.x, c.y))
		hsum += map.get_height(c.x, c.y)
	var t := map.get_tri(Vector2i(x, y), kind)
	var shade: float = clampf(0.80 + (hsum / 3.0) * 0.012, 0.62, 1.18)
	var col := GameTheme.terrain_color(t) * shade
	col.a = 1.0
	var tex := GameTheme.terrain_texture(t)
	if tex != null:
		var tint := Color(shade, shade, shade, 1.0)
		var uvs := PackedVector2Array()
		for c in corners:
			var flat := Grid.node_to_world(c.x, c.y, 0)
			uvs.append(flat / GameTheme.terrain_uv_world_size())
		target.draw_polygon(pts, PackedColorArray([tint, tint, tint]), uvs, tex)
		return
	target.draw_colored_polygon(pts, col)


## Territorium: ein Dreieck wird eingefärbt, wenn ALLE DREI Eck-Nodes zum
## Gebiet gehören. So läuft die Farbgrenze durch die Nodes (Node zu Node) und
## die Fläche ist einfarbig — passend zum Hexagon-Besitz von Die Siedler.
func _draw_territory() -> void:
	var nr := _visible_node_range()
	for y in range(nr.position.y, nr.position.y + nr.size.y + 1):
		for x in range(nr.position.x, nr.position.x + nr.size.x + 1):
			_fill_owned_tri(x, y, Grid.TRI_R, state.territory, GameTheme.territory_color())
			_fill_owned_tri(x, y, Grid.TRI_D, state.territory, GameTheme.territory_color())
			_fill_owned_tri(x, y, Grid.TRI_R, state.enemy_territory, GameTheme.enemy_territory_color())
			_fill_owned_tri(x, y, Grid.TRI_D, state.enemy_territory, GameTheme.enemy_territory_color())


func _fill_owned_tri(x: int, y: int, kind: int, owned: Dictionary, col: Color) -> void:
	var corners := Grid.triangle_corners(x, y, kind)
	var pts := PackedVector2Array()
	for c in corners:
		if not state.map.in_bounds(c.x, c.y):
			return
		if not owned.has(state.map.idx(c.x, c.y)):
			return
		pts.append(state.map.node_world(c.x, c.y))
	draw_colored_polygon(pts, col)


func _draw_border() -> void:
	if _border_revision != state.territory_revision:
		_border_revision = state.territory_revision
		_player_border = _collect_border_nodes(state.territory)
		_enemy_border = _collect_border_nodes(state.enemy_territory)
	_border_stones(_player_border, GameTheme.border_color(), 0)
	_border_stones(_enemy_border, GameTheme.enemy_border_color(), 1)


func _collect_border_nodes(owned: Dictionary) -> PackedInt32Array:
	var border := PackedInt32Array()
	for i in owned:
		var x := int(i) % state.map.width
		var y := int(i) / state.map.width
		for dir in Grid.DIRS:
			var nb := Grid.neighbor(x, y, dir)
			if not state.map.in_bounds(nb.x, nb.y) or not owned.has(state.map.idx(nb.x, nb.y)):
				border.append(i)
				break
	return border


func _border_stones(border: PackedInt32Array, col: Color, owner: int) -> void:
	var tex := GameTheme.border_texture(owner)
	for i in border:
		var p := state.map.node_world(i % state.map.width, i / state.map.width)
		if not _in_view(p):
			continue
		if tex != null:
			draw_texture_rect(tex, Rect2(p.x - 6, p.y - 12, 12, 12), false)
		else:
			draw_circle(p + Vector2(0, -3), 2.5, col)


# --- Karten-Objekte ------------------------------------------------------

func _paint_object(p: Vector2, oi: int, x: int, y: int) -> void:
	var map := state.map
	if oi == MapData.MO_TREE:
		_draw_tree_object(p, map.tree_stage_at(x, y), map.tree_type_at(x, y))
		return
	if oi == MapData.MO_STONE:
		_draw_stone_object(p, map.stone_stage_at(x, y))
		return
	if oi == MapData.MO_FIELD:
		_draw_field_object(p, map.field_stage_at(x, y))
		return
	var oname: String = ["tree", "stone", "ore"][oi]
	var tex := GameTheme.object_texture(oname)
	if tex != null:
		var sz := GameTheme.object_draw_size(oname)
		draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y, sz.x, sz.y), false)
		return
	match oi:
		MapData.MO_TREE: _paint_tree(p, MapData.TREE_BIG)
		MapData.MO_STONE: _paint_stone(p)
		MapData.MO_ORE: _paint_ore(p, map.ore_kind_at(x, y))


func _draw_tree_object(p: Vector2, stage: int, typ := MapData.TREE_OAK) -> void:
	var spr := GameTheme.tree_sprite(state.map.tree_type_name(typ), stage)
	if spr.tex != null:
		var sz: Vector2 = spr.size
		draw_texture_rect(spr.tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y, sz.x, sz.y), false)
	else:
		_paint_tree(p, stage)


func _draw_stone_object(p: Vector2, stage: int) -> void:
	var name := "stone"
	if stage == MapData.STONE_MEDIUM:
		name = "stone_stage2"
	elif stage == MapData.STONE_BIG:
		name = "stone_stage3"
	var tex := GameTheme.object_texture(name)
	if tex == null and name != "stone":
		tex = GameTheme.object_texture("stone")
	if tex != null:
		var sz := GameTheme.object_draw_size(name)
		draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y, sz.x, sz.y), false)
	else:
		_paint_stone(p, stage)


## Acker-Feld (Bauernhof, Issue #26). Flacher Bodenfleck, mittig auf dem Knoten —
## kein stehendes Billboard. Eigene PNGs aus assets/objects/ (field_seed/young/
## growing/ripe), sonst gemalter Fallback je Wachstumsstufe.
const _FIELD_STAGE_NAMES := ["field_seed", "field_young", "field_growing", "field_ripe"]


func _draw_field_object(p: Vector2, stage: int) -> void:
	var name: String = _FIELD_STAGE_NAMES[clampi(stage, 0, 3)]
	var tex := GameTheme.object_texture(name)
	if tex != null:
		var sz := GameTheme.object_draw_size(name)
		draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y * 0.5, sz.x, sz.y), false)
		return
	_paint_field(p, stage)


func _paint_field(p: Vector2, stage: int) -> void:
	# Rautenförmiger Ackerfleck (Bodenfarbe) plus Halme je nach Reife.
	var hw := 14.0
	var hh := 8.0
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-hw, 0), p + Vector2(0, -hh),
		p + Vector2(hw, 0), p + Vector2(0, hh)]), Color(0.34, 0.22, 0.12))
	var crop := Color(0.30, 0.50, 0.18)
	match stage:
		MapData.FIELD_SEED: crop = Color(0.40, 0.30, 0.16)   # kaum Grün
		MapData.FIELD_YOUNG: crop = Color(0.36, 0.55, 0.22)
		MapData.FIELD_GROWING: crop = Color(0.30, 0.58, 0.20)
		MapData.FIELD_RIPE: crop = Color(0.85, 0.72, 0.22)   # goldgelb
	var rows := 0
	match stage:
		MapData.FIELD_YOUNG: rows = 2
		MapData.FIELD_GROWING, MapData.FIELD_RIPE: rows = 3
	var hgt := 4.0 if stage <= MapData.FIELD_YOUNG else 7.0
	for r in rows:
		var ry := -hh * 0.4 + r * (hh * 0.5)
		for c in range(-2, 3):
			var bx := p.x + c * 5.0
			draw_line(Vector2(bx, p.y + ry), Vector2(bx, p.y + ry - hgt), crop, 1.5)


## Feld-Deko: CUT = abgeerntetes Stoppelfeld (field_cut.png), WITHERED = verdorrtes
## Feld (field_withered.png). Eigene PNGs, sonst gemalter Fallback je Art.
func _draw_field_decay(p: Vector2, kind: int) -> void:
	var name := "field_withered" if kind == MapData.FIELD_DECAY_WITHERED else "field_cut"
	var tex := GameTheme.object_texture(name)
	if tex != null:
		var sz := GameTheme.object_draw_size(name)
		draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y * 0.5, sz.x, sz.y), false)
		return
	# Fallback-Acker; verdorrt graubraun-fahl, abgeerntet warmes Stroh.
	var hw := 14.0
	var hh := 8.0
	var soil := Color(0.34, 0.28, 0.17) if kind == MapData.FIELD_DECAY_WITHERED else Color(0.40, 0.31, 0.18)
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-hw, 0), p + Vector2(0, -hh),
		p + Vector2(hw, 0), p + Vector2(0, hh)]), soil)
	var stub := Color(0.50, 0.46, 0.34) if kind == MapData.FIELD_DECAY_WITHERED else Color(0.62, 0.54, 0.30)
	for c in range(-2, 3):
		var bx := p.x + c * 5.0
		draw_line(Vector2(bx, p.y + 1), Vector2(bx, p.y - 2.5), stub, 1.5)


func _paint_tree(p: Vector2, stage := MapData.TREE_BIG) -> void:
	var s := 1.0
	match stage:
		MapData.TREE_SEED: s = 0.35
		MapData.TREE_SMALL: s = 0.62
	draw_rect(Rect2(p.x - 1.5 * s, p.y - 6 * s, 3 * s, 6 * s), Color(0.40, 0.27, 0.15))
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-7, -5) * s, p + Vector2(7, -5) * s, p + Vector2(0, -16) * s]),
		Color(0.16, 0.40, 0.16))
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-5, -11) * s, p + Vector2(5, -11) * s, p + Vector2(0, -20) * s]),
		Color(0.20, 0.48, 0.20))


func _paint_stone(p: Vector2, stage := MapData.STONE_SMALL) -> void:
	var s := 1.0
	match stage:
		MapData.STONE_MEDIUM: s = 1.35
		MapData.STONE_BIG: s = 1.7
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-7, 0) * s, p + Vector2(-3, -8) * s, p + Vector2(4, -6) * s,
		p + Vector2(7, 0) * s]), C_STONE)
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(2, 0) * s, p + Vector2(6, -5) * s, p + Vector2(9, 0) * s]),
		C_STONE.darkened(0.15))


func _paint_ore(p: Vector2, kind: int) -> void:
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-6, 0), p + Vector2(-2, -7), p + Vector2(5, -5),
		p + Vector2(7, 0)]), Color(0.42, 0.40, 0.44))
	var c := _ore_color(kind)
	draw_circle(p + Vector2(-1, -3), 1.8, c)
	draw_circle(p + Vector2(3, -2), 1.5, c)


func _ore_color(kind: int) -> Color:
	match kind:
		MapData.ORE_COAL: return Color(0.12, 0.12, 0.14)
		MapData.ORE_IRON: return Color(0.70, 0.45, 0.30)
		MapData.ORE_GOLD: return Color(0.95, 0.80, 0.25)
		MapData.ORE_GRANITE: return Color(0.75, 0.75, 0.78)
	return Color(0.80, 0.55, 0.30)


# --- Straßen -------------------------------------------------------------

func _draw_roads() -> void:
	for r in state.roads:
		var nodes := r.nodes
		if nodes.size() < 2:
			continue
		# Wasserstraße/Fähre (#46): eigene helle Wasserlinie statt Wegtextur.
		if r.waterway:
			for k in range(nodes.size() - 1):
				var wa := state.map.node_world(nodes[k].x, nodes[k].y)
				var wb := state.map.node_world(nodes[k + 1].x, nodes[k + 1].y)
				draw_line(wa, wb, Color(0.55, 0.78, 0.95, 0.85), ROAD_W * 0.8, true)
			continue
		# Segmentweise: jedes Teilstück nach dem Untergrund seines Knotens texturieren.
		for k in range(nodes.size() - 1):
			var a := state.map.node_world(nodes[k].x, nodes[k].y)
			var b := state.map.node_world(nodes[k + 1].x, nodes[k + 1].y)
			var terr := state.map.get_tri(nodes[k], Grid.TRI_R)
			var tex := GameTheme.road_texture(terr, r.level)
			if tex != null:
				_road_quad(a, b, tex, ROAD_W)
			else:
				draw_line(a, b, Color(0.78, 0.64, 0.40), ROAD_W, true)


## Ein Straßen-Segment als getiltes Textur-Quad (entlang der Wegrichtung).
func _road_quad(a: Vector2, b: Vector2, tex: Texture2D, width := ROAD_W) -> void:
	var dir := b - a
	var ln := dir.length()
	if ln < 0.01:
		return
	var n := dir / ln
	var perp := Vector2(-n.y, n.x) * (width * 0.5)
	var pts := PackedVector2Array([a - perp, b - perp, b + perp, a + perp])
	var uw := ln / ROAD_TILE
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(uw, 0), Vector2(uw, 1), Vector2(0, 1)])
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	draw_polygon(pts, white, uvs, tex)


## Kurzer Weg von der Eingangsflagge zur Tür des Gebäudes (wie in S2).
func _draw_entrance_paths() -> void:
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		var flag := state.map.node_world(b.flag_pos.x, b.flag_pos.y)
		var door := state.map.node_world(b.pos.x, b.pos.y) + GameTheme.entrance_offset(b.def_id)
		var terr := state.map.get_tri(b.flag_pos, Grid.TRI_R)
		var tex := GameTheme.road_texture(terr, WorldState.ROAD_DIRT)
		if tex != null:
			_road_quad(flag, door, tex, ENTRANCE_ROAD_W)
		else:
			draw_line(flag, door, Color(0.74, 0.60, 0.36), ENTRANCE_ROAD_W, true)


# --- Gebäude (scharfe Platzhalter-Grafik oder Textur) --------------------

func _paint_building(p: Vector2, b: WorldState.Building) -> void:
	# Baustelle: nur das Gerüst (das wachsende Gebäude zeichnet der UnitRenderer).
	if b.under_construction:
		if b.planing:
			return
		_paint_site(p, b)
		return
	var tex := GameTheme.building_texture(b.def_id, b.owner)
	if tex != null:
		var sz := _dims(b.size, b.def_id).x * GameTheme.texture_scale()
		if b.is_hq:
			sz *= GameTheme.hq_scale()  # Hauptquartier sticht heraus
		draw_texture_rect(tex, Rect2(p.x - sz * 0.5, p.y - sz, sz, sz), false)
		return
	if b.is_hq:
		_paint_hq(p)
	elif b.size == WorldState.BQ_MINE:
		_paint_mine(p)
	elif String(BuildingCatalog.get_def(b.def_id).get("category", "")) == "militaer":
		_paint_tower(p, b)
	else:
		_paint_house(p, b)


## Flagge eines Gegner-Gebäudes an der korrekten Flaggenposition (SE-Nachbar).
func _paint_enemy_flag(fp: Vector2) -> void:
	var tex := GameTheme.flag_texture(1)
	if tex != null:
		var sz := GameTheme.flag_draw_size()
		draw_texture_rect(tex, Rect2(fp.x - sz.x * 0.5, fp.y - sz.y, sz.x, sz.y), false)
	else:
		_paint_flag(fp + Vector2(0, -16), GameTheme.flag_color(1))


func _dims(size: int, def_id := "") -> Vector2:
	return GameTheme.building_dims(size, def_id)


func _paint_house(p: Vector2, b: WorldState.Building) -> void:
	var d := _dims(b.size, b.def_id)
	var w := d.x
	var h := d.y
	var wall_h := h * 0.6
	var wall_top := p.y - wall_h
	var roof := GameTheme.building_color(b.def_id)
	draw_rect(Rect2(p.x - w * 0.5, wall_top, w, wall_h), C_WALL)
	draw_rect(Rect2(p.x - w * 0.5, wall_top, w, wall_h), C_OUTLINE, false, 1.0)
	var rpts := PackedVector2Array([
		Vector2(p.x - w * 0.5 - 2, wall_top), Vector2(p.x + w * 0.5 + 2, wall_top),
		Vector2(p.x, p.y - h)])
	draw_colored_polygon(rpts, roof)
	draw_polyline(rpts + PackedVector2Array([rpts[0]]), C_OUTLINE, 1.0)
	draw_rect(Rect2(p.x - 3, p.y - 9, 6, 9), C_DOOR)


func _paint_tower(p: Vector2, b: WorldState.Building) -> void:
	var d := _dims(b.size, b.def_id)
	var w := d.x * 0.8
	var h := d.y * 1.15
	var body := Rect2(p.x - w * 0.5, p.y - h, w, h)
	draw_rect(body, C_STONE)
	draw_rect(body, C_OUTLINE, false, 1.0)
	# Zinnen
	var n := 3
	var bw := w / float(n)
	for k in n:
		draw_rect(Rect2(p.x - w * 0.5 + k * bw, p.y - h - 4, bw - 1.5, 4), C_STONE.darkened(0.1))
	draw_rect(Rect2(p.x - 3, p.y - 10, 6, 10), C_DOOR)
	_paint_flag(p + Vector2(w * 0.5 - 2, -h - 4), Color(0.75, 0.20, 0.20))
	# Garnison: gefüllte Punkte = Soldaten (heller = höherer Rang), leere = freie Plätze
	var rn := b.ranks_normalized()
	var slot_ranks: Array[int] = []
	for r in range(4, -1, -1):
		for _k in rn[r]:
			slot_ranks.append(r)
	for k in b.capacity:
		var dot := p + Vector2(-w * 0.5 + 3 + k * 5.0, 4)
		if k < slot_ranks.size():
			var rr: int = slot_ranks[k]
			draw_circle(dot, 2.0, Color(0.30, 0.45, 0.85).lightened(rr * 0.16))
			# kleine goldene Rang-Ticks über dem Punkt (Rang 0 = keiner)
			for t in rr:
				draw_circle(dot + Vector2(t * 1.6 - rr * 0.8, -3.2), 0.8, Color(0.95, 0.82, 0.3))
		else:
			draw_circle(dot, 2.0, Color(0.3, 0.3, 0.3))


func _paint_hq(p: Vector2) -> void:
	var w := 56.0
	var h := 48.0
	var body := Rect2(p.x - w * 0.5, p.y - h, w, h)
	draw_rect(body, Color(0.82, 0.74, 0.55))
	draw_rect(body, C_OUTLINE, false, 1.5)
	var n := 4
	var bw := w / float(n)
	for k in n:
		draw_rect(Rect2(p.x - w * 0.5 + k * bw, p.y - h - 5, bw - 2, 5), Color(0.70, 0.62, 0.45))
	draw_rect(Rect2(p.x - 5, p.y - 12, 10, 12), C_DOOR)
	_paint_flag(p + Vector2(0, -h - 5), Color(0.90, 0.78, 0.25))


func _paint_mine(p: Vector2) -> void:
	var w := 24.0
	var h := 16.0
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-w * 0.5, 0), p + Vector2(0, -h), p + Vector2(w * 0.5, 0)]),
		Color(0.46, 0.42, 0.48))
	draw_rect(Rect2(p.x - 4, p.y - 10, 8, 10), Color(0.10, 0.09, 0.10))
	# Holzstützen am Eingang
	draw_rect(Rect2(p.x - 6, p.y - 11, 2, 11), Color(0.40, 0.27, 0.15))
	draw_rect(Rect2(p.x + 4, p.y - 11, 2, 11), Color(0.40, 0.27, 0.15))


func _paint_site(p: Vector2, b: WorldState.Building) -> void:
	# Eigene Bauplatz-Grafik bevorzugen (assets/construction/site.png o. <def>_site.png).
	var tex := GameTheme.construction_site_texture(b.def_id)
	if tex != null:
		var sz := _dims(b.size, b.def_id).x * GameTheme.texture_scale()
		draw_texture_rect(tex, Rect2(p.x - sz * 0.5, p.y - sz, sz, sz), false)
		return
	var d := _dims(b.size, b.def_id)
	var rect := Rect2(p.x - d.x * 0.5, p.y - d.y, d.x, d.y)
	draw_rect(rect, Color(0.6, 0.55, 0.4, 0.35))
	var y := Color(0.95, 0.88, 0.35)
	draw_rect(rect, y, false, 1.5)
	draw_line(rect.position, rect.end, y, 1.0)
	draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), y, 1.0)


func _paint_flag(top: Vector2, col: Color) -> void:
	draw_line(top, top + Vector2(0, 12), Color(0.2, 0.2, 0.2), 1.5)
	draw_rect(Rect2(top.x, top.y, 8, 5), col)


## Flaggen IMMER exakt auf ihrem Knoten zeichnen — sonst passen Bild und
## Mausklick/Picking nicht mehr zusammen (Straßen ließen sich nicht verbinden).
func _paint_own_flag(p: Vector2, f: WorldState.Flag) -> void:
	var tex := GameTheme.flag_texture(f.owner)
	if tex != null:
		var sz := GameTheme.flag_draw_size()
		# Pfahl-Basis liegt auf dem Knoten; Textur geht nach oben.
		draw_texture_rect(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y, sz.x, sz.y), false)
	else:
		_paint_flag(p + Vector2(0, -16), GameTheme.flag_color(f.owner))


# --- See-Schiffe (#46) -----------------------------------------------------
# Hierher aus dem unit_renderer verlagert, damit Schiffe HINTER Ufer-Gebäuden liegen
# (gleicher CanvasItem wie das Terrain/die Gebäude, gezeichnet vor den Gebäuden).

func _draw_ships() -> void:
	if economy == null:
		return
	for s in economy.ships:
		var p: Vector2 = s.pos
		if not _in_view(p):
			continue
		var f: Vector2 = s.facing if s.facing.length() > 0.01 else Vector2.RIGHT
		var owner: int = s.owner
		var sz := GameTheme.ship_draw_size()
		var sheet := GameTheme.ship_sheet_texture(owner)
		if sheet != null:
			var frame := int(_anim_time * 5.0) % GameTheme.ANIM_FRAMES
			var region := _ship_sheet_region(sheet, f, frame)
			draw_texture_rect_region(sheet,
				Rect2(p.x - sz.x * 0.5, p.y - sz.y * 0.5, sz.x, sz.y), region)
		else:
			var tex := GameTheme.ship_texture(owner)
			if tex != null:
				draw_set_transform(p, f.angle(), Vector2.ONE)
				draw_texture_rect(tex, Rect2(-sz.x * 0.5, -sz.y * 0.5, sz.x, sz.y), false)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				_draw_ship_fallback(p, f, owner)
		draw_circle(p + Vector2(0.0, -sz.y * 0.34), 2.0, GameTheme.player_color(owner))
		if not s.cargo.is_empty():
			draw_rect(Rect2(p.x - 2.0, p.y - 2.0, 4.0, 4.0),
				GameTheme.good_color(int(s.cargo[0].type)))


func _ship_sheet_region(tex: Texture2D, facing: Vector2, frame: int) -> Rect2:
	var cols := GameTheme.ANIM_FRAMES
	var rows := GameTheme.ANIM_DIRS
	var cw := float(tex.get_width()) / cols
	var ch := float(tex.get_height()) / rows
	var diri := _ship_dir6(facing)
	var fr := clampi(frame, 0, cols - 1)
	return Rect2(fr * cw, diri * ch, cw, ch)


func _ship_dir6(v: Vector2) -> int:
	if v.length() <= 0.01:
		return 2
	var dirs := [
		Vector2(1.0, -1.0).normalized(), # NE
		Vector2(1.0, 0.0),               # E
		Vector2(1.0, 1.0).normalized(),  # SE
		Vector2(-1.0, 1.0).normalized(), # SW
		Vector2(-1.0, 0.0),              # W
		Vector2(-1.0, -1.0).normalized() # NW
	]
	var n := v.normalized()
	var best := 0
	var best_dot := -999999.0
	for i in range(dirs.size()):
		var dot := n.dot(dirs[i])
		if dot > best_dot:
			best_dot = dot
			best = i
	return best


func _draw_ship_fallback(p: Vector2, f: Vector2, owner: int) -> void:
	var side := Vector2(-f.y, f.x)
	var col := GameTheme.player_color(owner)
	var hull := PackedVector2Array([
		p + f * 9.0,
		p - f * 7.0 + side * 5.0,
		p - f * 7.0 - side * 5.0,
	])
	draw_colored_polygon(hull, Color(0.30, 0.20, 0.12))
	draw_polyline(hull + PackedVector2Array([hull[0]]), col, 1.5, true)
	draw_circle(p, 2.0, Color(0.95, 0.95, 0.98))
