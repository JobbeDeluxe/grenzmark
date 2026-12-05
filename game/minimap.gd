class_name MiniMap
extends Control

## Übersichtskarte unten rechts. Zeigt Terrain, Gebiet, Gebäude und den
## sichtbaren Ausschnitt. Klick verschiebt die Kamera.

var state: WorldState
var cam: Camera2D
var fog_enabled := false

var _accum := 0.0
var _terrain_texture: ImageTexture
var _terrain_stamp := Vector2i(-1, -1)


func setup(s: WorldState, c: Camera2D) -> void:
	state = s
	cam = c
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	invalidate_terrain()


func invalidate_terrain() -> void:
	_terrain_stamp = Vector2i(-1, -1)
	queue_redraw()


func set_fog_enabled(on: bool) -> void:
	if fog_enabled == on:
		return
	fog_enabled = on
	queue_redraw()


func shows_node(x: int, y: int) -> bool:
	if state == null or state.map == null or not state.map.in_bounds(x, y):
		return false
	return _should_draw_idx(state.map.idx(x, y))


func _process(delta: float) -> void:
	_accum += delta
	if _accum >= 0.4:
		_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if state == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var w := state.map.width
	var h := state.map.height
	var sx := size.x / (w + 0.5)
	var sy := size.y / h
	var bounds := Rect2(Vector2.ZERO, size)
	draw_rect(bounds, Color(0, 0, 0, 0.7))
	_refresh_terrain_texture()
	draw_texture_rect(_terrain_texture, bounds, false)

	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if not _should_draw_idx(state.map.idx(b.pos.x, b.pos.y)):
			continue
		var bx := b.pos.x * sx + (sx * 0.5 if (b.pos.y & 1) == 1 else 0.0)
		var dot := Color(1, 1, 0.3) if b.is_hq else Color(1, 1, 1)
		draw_rect(Rect2(bx - 1, b.pos.y * sy - 1, 3, 3), dot)

	# Sichtbarer Ausschnitt
	var g := Grid.world_to_node_approx(cam.position)
	var vis := get_viewport_rect().size / cam.zoom
	var gw := vis.x / Grid.TILE_W
	var gh := vis.y / Grid.TILE_H
	var rx := (g.x - gw * 0.5) * sx
	var ry := (g.y - gh * 0.5) * sy
	draw_rect(Rect2(rx, ry, gw * sx, gh * sy), Color(1, 1, 1, 0.9), false, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var sx := size.x / (state.map.width + 0.5)
		var sy := size.y / state.map.height
		var y := int(event.position.y / sy)
		var off := sx * 0.5 if (y & 1) == 1 else 0.0
		var x := int((event.position.x - off) / sx)
		if state.map.in_bounds(x, y):
			cam.position = state.map.node_world(x, y)
			accept_event()


func _should_draw_idx(idx: int) -> bool:
	return not fog_enabled or state.explored.has(idx)


func _refresh_terrain_texture() -> void:
	# Das Raster höchstens so groß wie die Minikarte zeichnen. Auf kleinen Karten
	# reichen zwei Pixel je Knoten für den Halbversatz ungerader Zeilen.
	var raster := Vector2i(size.ceil()).min(Vector2i(state.map.width * 2 + 1, state.map.height))
	var stamp := Vector2i(state.territory_revision, state.visibility_revision if fog_enabled else -1)
	var same_size := _terrain_texture != null and Vector2i(_terrain_texture.get_size()) == raster
	if same_size and _terrain_stamp == stamp:
		return
	var image := _rasterize_terrain(raster)
	if same_size:
		_terrain_texture.update(image)
	else:
		_terrain_texture = ImageTexture.create_from_image(image)
	_terrain_stamp = stamp


func _rasterize_terrain(raster: Vector2i) -> Image:
	var image := Image.create_empty(raster.x, raster.y, false, Image.FORMAT_RGBA8)
	var w := state.map.width
	var terrain := state.map.terr_r
	var territory := state.territory
	var explored := state.explored
	var visible := state.visible
	var node_width := (w + 0.5) / raster.x
	var node_height := float(state.map.height) / raster.y
	var even_columns := PackedInt32Array()
	var odd_columns := PackedInt32Array()
	for px in raster.x:
		var center := (px + 0.5) * node_width
		even_columns.append(floori(center))
		odd_columns.append(floori(center - 0.5))
	for py in raster.y:
		var y := floori((py + 0.5) * node_height)
		var columns := odd_columns if (y & 1) == 1 else even_columns
		for px in raster.x:
			var x := columns[px]
			if x < 0 or x >= w:
				continue
			var idx := y * w + x
			if fog_enabled and not explored.has(idx):
				continue
			var col := GameTheme.terrain_color(terrain[idx])
			if territory.has(idx):
				col = col.lerp(Color(0.3, 0.7, 1.0), 0.35)
			# Erkundetes, aktuell nicht einsehbares Gebiet bleibt gedimmt (#62).
			if fog_enabled and not visible.has(idx):
				col = col.darkened(0.55)
			image.set_pixel(px, py, col)
	return image
