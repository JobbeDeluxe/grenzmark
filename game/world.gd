class_name World
extends Node2D

## Aufbau der Welt, Bau-Modi, Eingabe, HUD/Menü/Minikarte und Speichern/Laden.
## Verbindet die reine Logik (WorldState/Economy) mit Darstellung und Kamera.

const UISkin := preload("res://game/ui_skin.gd")
const MAP_W := 96
const MAP_H := 96
const MAP_SEED := 1337
const DEFAULT_ENEMY_COUNT := 1
const MAX_ENEMY_COUNT := 5
# Startplatzierung (#60/#61/#63).
const START_CLEAR_RADIUS := 4        # Bäume/Steine im HQ-Nahbereich roden (Startlichtung)
const HQ_SPAWN_SALT := 0x48511       # Seed-Salz für reproduzierbare Spieler-Startvariation
const PLAYER_ANCHOR_JITTER := 0.18   # Spieler-Start max. ~18% vom Zentrum versetzt
const ENEMY_DIST_FRAC := 0.7         # Gegner zufällig aus den 70%+ entferntesten Plätzen
const SPAWN_BUILD_MIN := 300         # Spawn nur in zusammenhängender Baufläche >= so vielen
                                     # Wiesen-Knoten (#63) — Platz für HQ + Wachhaus + Ausbau
const DEV_STOCK_STEP := 10           # Schrittweite der Dev-Lager-Buttons (−/+ je Klick)
const TICK_HZ := 30.0
const BUILD_TILE_SIZE := Vector2(92, 108)

enum { MODE_SELECT, MODE_FLAG, MODE_ROAD, MODE_BUILD, MODE_DELETE }

var map: MapData
var state: WorldState
var economy: Economy
var renderer: MapRenderer
var unit_renderer: UnitRenderer
var camera: CameraController
var minimap: MiniMap

var mode := MODE_SELECT
var build_def_id := ""
var ai_list: Array = []
var ai_choice := 0
var hover := Vector2i(-1, -1)
var road_start := Vector2i(-1, -1)

var _tick_accum := 0.0
var sim_speed := 1.0
var paused := false
var _top_bar: PanelContainer        # optionale Warenleiste oben (Default aus)
var _toast_label: Label             # kurze Aktions-Rückmeldung (blendet aus)
var _toast_t := 0.0                 # Restzeit der Toast-Anzeige in Sekunden
var _stock_counts: Dictionary = {}  # good -> Label (Warenleiste oben)
var _inv_goods: Dictionary = {}     # good -> Label (Inventur-Fenster)
var _inv_people: Dictionary = {}    # job -> Label (Inventur-Fenster)
var _inventory_storage_flag := -1   # aktuell angezeigtes Lager (Flaggen-Index)
var _selection_panel: PanelContainer
var _sel_label: Label
var _sel_title_label: Label
var _sel_icon: TextureRect
var _sel_btn_stop: Button
var _sel_btn_goto: Button
var _sel_btn_demolish: Button
var _sel_btn_attack: Button
var _status_label: Label
var _build_panel: PanelContainer
var _build_action_row: HBoxContainer
var _build_group_row: HBoxContainer
var _build_scroll: ScrollContainer
var _build_row: GridContainer
var _build_caption: Label
var _build_group_buttons := {}
var _economy_panel: PanelContainer
var _mainsel_panel: PanelContainer
var _buildings_panel: PanelContainer
var _buildings_label: Label
var _stats_panel: PanelContainer
var _stats_label: Label
var _settings_panel: PanelContainer
var _settings_body: Label
# Werkzeug-/Militär-Einstellungen (#41): zwei getrennte Reglerfenster wie im Original.
var _tools_panel: PanelContainer           # Werkzeug-Prioritäten/-Bestellungen
var _military_panel: PanelContainer        # Militär (Rekrutierungsrate)
var _tools_prio_sliders: Dictionary = {}   # Werkzeug-Gut -> HSlider (Priorität)
var _tools_prio_labels: Dictionary = {}    # Werkzeug-Gut -> Label (Gewichtsanzeige)
var _tools_order_labels: Dictionary = {}   # Werkzeug-Gut -> Label (Bestellmenge)
var _recruit_slider: HSlider
var _recruit_value_label: Label
var _mil_sliders: Dictionary = {}   # Militär-Regler (#52): key -> HSlider
var _mil_labels: Dictionary = {}    # key -> Wert-Label
var _distribution_panel: PanelContainer    # Warenverteilung (#43)
var _dist_sliders: Dictionary = {}         # "good:def_id" -> HSlider
var _dist_labels: Dictionary = {}          # "good:def_id" -> Label (Gewichtsanzeige)
var _transport_panel: PanelContainer       # Transport-Prioritäten (#43)
var _transport_list: VBoxContainer         # Inhalt der Prioritätsliste (wird umsortiert)
var _tools_loading := false                # Regler werden gerade aus dem Modell gesetzt
var _minimap_panel: PanelContainer
var _flag_menu: PanelContainer
var _flag_menu_pos := Vector2i(-1, -1)
var _road_menu: PanelContainer
var _road_menu_pos := Vector2i(-1, -1)
var _building_windows := {}
var _ui_root: Control
var ui_category := "hut"
var build_filter_bq := -1
var build_window_spot := Vector2i(-1, -1)
var build_harbor := false   # #46: Bauplatz ist ein Hafenpunkt → nur der Hafen wird angeboten
var selected: WorldState.Building
var map_source := "random"
var map_seed_text := "1337"
var map_seed_value := MAP_SEED
var map_generator_version := MapGenerator.MAP_GENERATOR_VERSION
var map_enemy_count := DEFAULT_ENEMY_COUNT
var _land_comp := PackedInt32Array()   # Größe der begehbaren Land-Komponente je Knoten (#63)
var map_type := MapGenerator.DEFAULT_MAP_TYPE        # gewählt: flach/fluss/insel/zufall
var map_resolved_type := MapGenerator.DEFAULT_MAP_TYPE  # konkret (zufall aufgelöst)

## Wird vom Hauptmenü gesetzt: true = beim Start Spielstand laden.
static var boot_load := false
## Pfad des beim Start zu ladenden Spielstands (leer = jüngster).
static var boot_load_path := ""
static var boot_show_loading := false

const LoadingJob := preload("res://game/loading_job.gd")
var _loading_layer: CanvasLayer
var _loading_bar: ProgressBar
var _loading_label: Label
var _loading_thread: Thread
var _quit_after_loading := false

var _last_save_name := ""
var _saved_signature := ""
var _leave_dialog: ConfirmationDialog
var _leave_target := ""
var _paused_before_leave := false
var _saveload_panel: PanelContainer
var _pause_panel: PanelContainer
var _pause_backdrop: ColorRect
var _paused_before_menu := false
var _settings_pause_button: Button
var _saveload_body: VBoxContainer
var _saveload_name_edit: LineEdit


func _ready() -> void:
	add_to_group("localized_views")
	get_tree().auto_accept_quit = false
	if boot_show_loading:
		boot_show_loading = false
		var load_save := boot_load
		var path := boot_load_path
		if load_save and path.is_empty():
			path = SaveManager.latest_path()
		boot_load = false
		boot_load_path = ""
		if load_save:
			_load_with_progress(path, true)
		else:
			_generate_with_progress()
		return
	if boot_load:
		boot_load = false
		_new_game()   # Grundgerüst, dann laden
		var path := boot_load_path if boot_load_path != "" else SaveManager.latest_path()
		boot_load_path = ""
		if path != "":
			_load_from(path)
	else:
		_new_game()


func _generate_with_progress() -> void:
	var size := _resolve_new_game_options()
	var job := LoadingJob.new()
	_show_loading("Karte wird erstellt")
	var generated: MapData = await _wait_loading_job(job, job.generate.bind(size, map_seed_value, _generation_options()))
	if _quit_after_loading:
		get_tree().quit()
		return
	await _show_loading_setup()
	if _quit_after_loading:
		get_tree().quit()
		return
	_start_new_world(generated)
	_finish_loading()


func _load_with_progress(path: String, from_menu := false) -> void:
	if _loading_layer != null:
		return
	var job := LoadingJob.new()
	_show_loading("Spielstand wird geladen")
	var data: Dictionary = await _wait_loading_job(job, job.read_save.bind(path))
	if _quit_after_loading:
		get_tree().quit()
		return
	if data.is_empty():
		_finish_loading()
		if from_menu:
			_show_boot_load_error()
		else:
			_flash(tr("Spielstand nicht lesbar."))
		return
	await _show_loading_setup()
	if _quit_after_loading:
		get_tree().quit()
		return
	_last_save_name = String(data.get("save_name", _last_save_name))
	_apply_save_data(data)
	_saved_signature = _save_signature()
	_finish_loading()


func _show_boot_load_error() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = tr("Spiel laden")
	dialog.dialog_text = tr("Spielstand nicht lesbar.")
	var back := func(): get_tree().change_scene_to_file("res://game/menu.tscn")
	dialog.confirmed.connect(back)
	dialog.canceled.connect(back)
	add_child(dialog)
	dialog.popup_centered()


func _show_loading(title: String) -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 20
	add_child(_loading_layer)
	var backdrop := ColorRect.new()
	backdrop.color = Color("1b1610")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_force_pass_scroll_events = false
	_loading_layer.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 360.0 * UISkin.ui_scale()
	panel.add_theme_stylebox_override("panel", UISkin.panel_style("panel"))
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)
	var heading := Label.new()
	heading.text = title
	UISkin.apply_label(heading, false, 22)
	content.add_child(heading)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size.y = 25.0
	var track := StyleBoxFlat.new()
	track.bg_color = Color("443523")
	_loading_bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("af742a")
	_loading_bar.add_theme_stylebox_override("fill", fill)
	content.add_child(_loading_bar)
	_loading_label = Label.new()
	_loading_label.text = "Bitte warten …"
	UISkin.apply_label(_loading_label, true, 14)
	content.add_child(_loading_label)


func _wait_loading_job(job: RefCounted, action: Callable) -> Variant:
	# Mindestens ein Bild mit Ladeanzeige zeichnen, auch bei sehr kurzen Jobs.
	await get_tree().process_frame
	await get_tree().process_frame
	_loading_thread = Thread.new()
	if _loading_thread.start(action) != OK:
		return action.call()
	var last_animation := -1
	while _loading_thread.is_alive():
		var progress: Array = job.snapshot()
		var animation := Time.get_ticks_msec() / 400 % 4
		if not _quit_after_loading and (progress[0] > _loading_bar.value or animation != last_animation):
			_loading_bar.value = progress[0]
			if not String(progress[1]).is_empty():
				_loading_label.text = tr(progress[1]) + ".".repeat(animation)
			last_animation = animation
		await get_tree().process_frame
	var result: Variant = _loading_thread.wait_to_finish()
	_loading_thread = null
	return result


func _show_loading_setup() -> void:
	_loading_bar.value = 90
	_loading_label.text = "Partie wird eingerichtet"
	await get_tree().process_frame
	await get_tree().process_frame


func _finish_loading() -> void:
	_loading_layer.queue_free()
	_loading_layer = null


func refresh_language() -> void:
	_show_category(ui_category)
	_update_settings_text()
	_update_buildings_panel()
	_update_stats_panel()
	_update_economy_panel()
	_update_selection_panel()
	_update_building_windows()
	if unit_renderer != null:
		unit_renderer.queue_redraw()


## Liest den Welt-Code (Issue #27) aus den Optionen und leitet Groesse, Gegnerzahl,
## Kartenquelle und den Terrain-Seed ab. Quelle der Wahrheit ist EIN String
## `map_seed_text` (z. B. "96x96-2-K7P3QZ" oder "DEVMAP").
func _resolve_new_game_options() -> Vector2i:
	map_generator_version = MapGenerator.MAP_GENERATOR_VERSION
	var raw := String(UISkin.option_value("map_seed_text", "")).strip_edges()
	var parsed := MapGenerator.parse_world_code(raw)
	var map_size: Vector2i
	var token: String

	if parsed.devmap:
		map_source = "devmap"
		token = MapGenerator.DEVMAP_CODE
		# Dev-/Testkarte: feste Groesse + flaches Terrain fuer reproduzierbare Tests.
		map_size = Vector2i(MAP_W, MAP_H)
		map_enemy_count = clampi(int(UISkin.option_value("map_enemy_count", DEFAULT_ENEMY_COUNT)),
			0, MAX_ENEMY_COUNT)
		map_type = MapGenerator.DEFAULT_MAP_TYPE
		map_seed_text = MapGenerator.DEVMAP_CODE
	else:
		map_source = "random"
		if bool(parsed.has_size):
			map_size = Vector2i(int(parsed.width), int(parsed.height))
			map_enemy_count = clampi(int(parsed.enemies), 0, MAX_ENEMY_COUNT)
			map_type = String(parsed.map_type)
			token = String(parsed.token)
		else:
			# Nur ein Token (oder leer) eingegeben -> Groesse/Gegner/Typ aus den UI-Optionen.
			map_size = MapGenerator.parse_size_text(
				String(UISkin.option_value("map_size_text", "%dx%d" % [MAP_W, MAP_H])),
				Vector2i(MAP_W, MAP_H))
			map_enemy_count = clampi(int(UISkin.option_value("map_enemy_count", DEFAULT_ENEMY_COUNT)),
				0, MAX_ENEMY_COUNT)
			map_type = String(UISkin.option_value("map_type", MapGenerator.DEFAULT_MAP_TYPE))
			token = String(parsed.token)
		if token == "":
			token = MapGenerator.random_world_token()
		# Kanonischen Code zurueckschreiben, damit Anzeige/Savegame den teilbaren String fuehrt.
		map_seed_text = MapGenerator.format_world_code(
			map_size.x, map_size.y, map_enemy_count, token, map_type)

	UISkin.set_option_value("map_seed_text", map_seed_text)
	UISkin.set_option_value("map_size_text", "%dx%d" % [map_size.x, map_size.y])
	UISkin.set_option_value("map_enemy_count", map_enemy_count)
	UISkin.set_option_value("map_type", map_type)
	UISkin.set_option_value("map_last_seed_text", map_seed_text)
	# Terrain haengt am Token (+ Kartengroesse ueber generate()); Gegnerzahl nicht.
	# "zufall" wird deterministisch aus dem Token auf einen konkreten Typ aufgelöst.
	map_resolved_type = MapGenerator.resolve_map_type(map_type, token)
	map_seed_value = MapGenerator.stable_seed_from_string(token)
	return map_size


func _new_game() -> void:
	var map_size := _resolve_new_game_options()
	_start_new_world(MapGenerator.generate(map_size.x, map_size.y, map_seed_value, _generation_options()))


func _generation_options() -> Dictionary:
	# Gold-durch-Kohle ist eine persönliche Schwierigkeits-Option (kein Teil des
	# Welt-Hashes): gleicher Seed = gleiches Terrain, nur Gold-Cluster werden zu Kohle.
	return {
		"replace_gold": UISkin.option_bool("map_replace_gold", false),
		"map_type": map_resolved_type,
	}


func _start_new_world(generated: MapData) -> void:
	selected = null
	paused = false
	map = generated
	state = WorldState.new(map)
	economy = Economy.new(state)
	_wire_world()
	_apply_ai()
	_apply_start_options()
	_apply_start_rules()   # #67: Regel-Vorwahl aus dem Hauptmenue (nur fuer neue Spiele)
	var hq := _place_headquarters()
	if map_source == "devmap":
		_ensure_test_pond_near(hq)
	MapGenerator.seed_coastal_fish(map)  # Fischbestand am neuen Teichufer (Issue #6)
	state.recompute_territory()
	_ensure_stone_cluster_in_territory(0)
	_place_enemies(hq)
	state.recompute_territory()
	for owner in range(1, map_enemy_count + 1):
		_ensure_stone_cluster_in_territory(owner)
	economy.resync()
	_apply_dev_world_overrides()
	camera.position = map.node_world(hq.x, hq.y) if hq.x >= 0 \
		else map.node_world(map.width / 2, map.height / 2)
	renderer.refresh_terrain()  # Terrain-Chunks nach Gelände-/Teichänderungen neu zeichnen (#30)
	renderer.queue_redraw()
	_update_labels()


## Renderer/Kamera/UI erzeugen (einmal, bzw. bei Laden neu verbinden).
func _wire_world() -> void:
	for c in get_children():
		if c != _loading_layer:
			c.queue_free()
	renderer = MapRenderer.new()
	renderer.setup(state)
	renderer.economy = economy   # #46: Schiffe im y-Pass des map_renderer (hinter Ufergebäuden)
	add_child(renderer)

	unit_renderer = UnitRenderer.new()
	unit_renderer.setup(economy)
	add_child(unit_renderer)

	camera = CameraController.new()
	camera.zoom = Vector2(1.5, 1.5)
	camera.right_click_tap.connect(_on_right_click_cancel)
	add_child(camera)

	_build_ui()


func _place_headquarters() -> Vector2i:
	var hq_def := BuildingCatalog.get_def("hq")
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed_value ^ HQ_SPAWN_SALT
	# Spieler-Startanker zufällig im Inneren versetzen (#60): seed-deterministisch, nicht
	# exakt Mitte, aber klar im Inneren (max ~PLAYER_ANCHOR_JITTER vom Zentrum weg).
	var anchor := Vector2i(
		int(round(map.width * (0.5 + rng.randf_range(-PLAYER_ANCHOR_JITTER, PLAYER_ANCHOR_JITTER)))),
		int(round(map.height * (0.5 + rng.randf_range(-PLAYER_ANCHOR_JITTER, PLAYER_ANCHOR_JITTER)))))
	# Spawn nur in großer zusammenhängender BAUFLÄCHE (#63): die bloße Begehbarkeit reicht
	# nicht — über Berge/Ufer ist fast alles verbunden, der lokale Wiesenfleck kann winzig
	# sein (kein Wachhaus baubar). Daher Flood-Fill über Wiesen-Knoten.
	_land_comp = _buildable_region_sizes()
	var min_land := mini(SPAWN_BUILD_MIN, _max_int(_land_comp))
	var spot := _find_castle_spot_near(anchor, rng, min_land)
	if spot.x < 0:  # Fallback: ab Mitte
		spot = _find_castle_spot_near(Vector2i(map.width / 2, map.height / 2), rng, min_land)
	if spot.x < 0:  # Notnagel: ohne Landmassen-Bedingung (sehr kleine/zerklüftete Karten)
		spot = _find_castle_spot_near(Vector2i(map.width / 2, map.height / 2), rng, 0)
	if spot.x < 0:
		return Vector2i(-1, -1)
	_clear_start_area(spot, START_CLEAR_RADIUS)  # #61: Startlichtung für Flagge/Straßen
	var b := state.place_building(spot.x, spot.y, WorldState.BQ_CASTLE, true,
		"hq", int(hq_def.get("influence", 9)), false)
	if b == null:
		return Vector2i(-1, -1)
	b.garrison = 6
	b.capacity = 6
	return spot


## Sucht ab einem Anker spiralförmig nach außen einen burgfähigen Platz. Im ersten Ring
## mit Treffern wird der OFFENSTE (wenigste Objekte ringsum) gewählt — leicht zufällig bei
## Gleichstand. So variiert der Start (#60) und liegt möglichst auf freier Wiese.
func _find_castle_spot_near(anchor: Vector2i, rng: RandomNumberGenerator, min_land: int) -> Vector2i:
	for r in range(0, maxi(map.width, map.height)):
		var ring: Array[Vector2i] = []
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var x := anchor.x + dx
				var y := anchor.y + dy
				if not map.in_bounds(x, y):
					continue
				if min_land > 0 and _land_comp[map.idx(x, y)] < min_land:
					continue   # zu kleine Landmasse (#63)
				if state.can_place_building(x, y, WorldState.BQ_CASTLE):
					ring.append(Vector2i(x, y))
		if ring.is_empty():
			continue
		var best := Vector2i(-1, -1)
		var best_score := -1
		for p in ring:
			var score := _start_openness(p) * 2 + rng.randi_range(0, 3)
			if score > best_score:
				best_score = score
				best = p
		return best
	return Vector2i(-1, -1)


## Maß für freie Startfläche: Anzahl objektfreier, begehbarer Knoten in Hex-Reichweite 3.
func _start_openness(pos: Vector2i) -> int:
	var free := 0
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var p := pos + Vector2i(dx, dy)
			if not map.in_bounds(p.x, p.y) or WorldState.hex_distance(pos, p) > 3:
				continue
			if not state.has_object(p.x, p.y) and state.node_walkable(p.x, p.y):
				free += 1
	return free


## Startlichtung (#61/#63): rodet Bäume/Steine im Nahbereich des HQ UND ebnet das Gelände
## sanft ein, damit Eingangsflagge, erste Straßen und genug ebene Bauplätze immer möglich
## sind (S2-nah, glatterer/größerer Start). Erz (unterirdisch, auf Bergen) bleibt; Wasser
## wird nicht angehoben.
func _clear_start_area(hq: Vector2i, radius: int) -> void:
	var base_h := map.get_height(hq.x, hq.y)
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var p := hq + Vector2i(dx, dy)
			var d := WorldState.hex_distance(hq, p)
			if not map.in_bounds(p.x, p.y) or d > radius:
				continue
			var o := map.map_object(p.x, p.y)
			if o == MapData.MO_TREE or o == MapData.MO_STONE:
				map.clear_map_object(p.x, p.y)
			# Sanftes Einebnen (nur auf Land): Höhe Richtung HQ-Niveau ziehen, in der Mitte
			# stärker, am Rand kaum — so entsteht eine glatte Bauland-Mulde ohne harte Kante.
			if state.node_walkable(p.x, p.y):
				var f := 0.7 * (1.0 - float(d) / float(radius + 1))
				var nh := int(round(lerpf(float(map.get_height(p.x, p.y)), float(base_h), f)))
				map.set_height(p.x, p.y, nh)


## Größe der zusammenhängenden BAUFLÄCHE je Knoten (#63): Flood-Fill über Wiesen-Knoten
## (alle umgebenden Dreiecke Wiese = solide bebaubar, Objekte werden ja gerodet). So zählt
## nur echte Baufläche — ein über Berge/Ufer verbundener Mini-Wiesenfleck fällt durch.
func _buildable_region_sizes() -> PackedInt32Array:
	var sizes := PackedInt32Array()
	sizes.resize(map.width * map.height)
	var visited := PackedByteArray()
	visited.resize(map.width * map.height)
	for y in map.height:
		for x in map.width:
			var s := map.idx(x, y)
			if visited[s] != 0 or not _node_all_terrain(Vector2i(x, y), Terrain.MEADOW):
				continue
			var stack: Array[int] = [s]
			var comp: Array[int] = []
			visited[s] = 1
			while not stack.is_empty():
				var cur: int = stack.pop_back()
				comp.append(cur)
				var cx := cur % map.width
				@warning_ignore("integer_division")
				var cy := cur / map.width
				for dir in Grid.DIRS:
					var n := map.neighbor(cx, cy, dir)
					if n.x < 0:
						continue
					var ni := map.idx(n.x, n.y)
					if visited[ni] == 0 and _node_all_terrain(n, Terrain.MEADOW):
						visited[ni] = 1
						stack.append(ni)
			for ci in comp:
				sizes[ci] = comp.size()
	return sizes


func _max_int(arr: PackedInt32Array) -> int:
	var m := 0
	for v in arr:
		m = maxi(m, v)
	return m


## Testteich im Startgebiet: klein genug, um Bauland nicht zu ruinieren, nah genug
## fuer Fischerhuetten-Tests ohne an den Kartenrand laufen zu muessen.
func _ensure_test_pond_near(hq: Vector2i) -> void:
	if hq.x < 0:
		return
	var candidates := [
		hq + Vector2i(7, 1),
		hq + Vector2i(-7, 1),
		hq + Vector2i(6, -5),
		hq + Vector2i(-6, -5),
	]
	var center := Vector2i(-1, -1)
	for p in candidates:
		if map.in_bounds(p.x - 4, p.y - 4) and map.in_bounds(p.x + 4, p.y + 4) \
				and WorldState.hex_distance(hq, p) >= 6:
			center = p
			break
	if center.x < 0:
		return
	# Sanfte Mulde statt Steilstrand (#50-Regress): die Höhe rampt vom umgebenden
	# Landniveau (Rand, d=5) zum Wasserboden (Mitte) ab, sodass das Ufer begehbar
	# bleibt. Terrain: Wasser innen (d<=2), Sandstrand (d==3), außen Wiese.
	var rim := maxi(map.get_height(center.x, center.y), 10)
	var water_floor := 2
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var p := center + Vector2i(dx, dy)
			if not map.in_bounds(p.x, p.y):
				continue
			if state._occ(p.x, p.y) != WorldState.OBJ_NONE:
				continue
			var d := WorldState.hex_distance(center, p)
			if d <= 2:
				# Flache Wasserfläche.
				MapGenerator.paint_hex_terrain(map, p, Terrain.WATER, water_floor, true)
			elif d <= 6:
				# Uferböschung: Höhe rampt über 4 Knoten vom Wasserboden zum Landniveau.
				var f: float = clampf(float(d - 2) / 4.0, 0.0, 1.0)
				var hh := int(round(lerpf(float(water_floor), float(rim), f)))
				if d == 3:
					MapGenerator.paint_hex_terrain(map, p, Terrain.SAND, hh, true)
				else:
					map.set_height(p.x, p.y, hh)  # nur Höhe glätten, Wiese bleibt


func _ensure_stone_cluster_in_territory(owner: int) -> void:
	var area := state.owner_territory(owner)
	if area.is_empty():
		return
	for k in area:
		if map.objects.get(k, -1) == MapData.MO_STONE:
			return
	var hq := _owner_hq_pos(owner)
	var best := Vector2i(-1, -1)
	var best_score := 1 << 30
	for k in area:
		var p := Vector2i(int(k) % map.width, int(int(k) / map.width))
		var slots := _stone_cluster_slots(p, owner)
		if slots.size() < 3:
			continue
		var d := WorldState.hex_distance(hq, p) if hq.x >= 0 else 0
		if d < 3:
			continue
		var score := absi(d - 5) * 100 - slots.size()
		if score < best_score:
			best_score = score
			best = p
	if best.x < 0:
		return
	var slots := _stone_cluster_slots(best, owner)
	var placed := 0
	for p in slots:
		map.set_map_object(p.x, p.y, MapData.MO_STONE)
		map.set_stone_stage(p.x, p.y, MapData.STONE_BIG if placed < 2 else MapData.STONE_MEDIUM)
		placed += 1
		if placed >= 5:
			break


func _stone_cluster_slots(center: Vector2i, owner: int) -> Array[Vector2i]:
	var slots: Array[Vector2i] = []
	for r in range(0, 3):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := center + Vector2i(dx, dy)
				if not map.in_bounds(p.x, p.y):
					continue
				if WorldState.hex_distance(center, p) != r:
					continue
				if not state.in_owner_territory(owner, p.x, p.y):
					continue
				if state._occ(p.x, p.y) != WorldState.OBJ_NONE:
					continue
				if map.map_object(p.x, p.y) != -1:
					continue
				if not _node_all_terrain(p, Terrain.MEADOW):
					continue
				slots.append(p)
	return slots


func _node_all_terrain(pos: Vector2i, terrain: int) -> bool:
	for t in map.terrains_around(pos.x, pos.y):
		if t != terrain:
			return false
	return true


func _owner_hq_pos(owner: int) -> Vector2i:
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.is_hq and b.owner == owner:
			return b.pos
	return Vector2i(-1, -1)


## Gewählte Gegner-KI auf die Economy anwenden.
func _apply_ai() -> void:
	if ai_list.is_empty():
		ai_list = AIRegistry.list()
	ai_choice = clampi(ai_choice, 0, ai_list.size() - 1)
	economy.ai = AIRegistry.create(ai_list[ai_choice])
	economy.ai_by_owner.clear()
	for owner in range(1, map_enemy_count + 1):
		economy.ai_by_owner[owner] = AIRegistry.create(ai_list[ai_choice])


func _apply_start_options() -> void:
	var fog := UISkin.option_bool("start_fog", true)  # Nebel default AN (#62)
	if renderer != null:
		renderer.show_build_spots = UISkin.option_bool("start_build_spots", false)
		renderer.fog_enabled = fog
		renderer.show_ore_debug = UISkin.option_bool("dev_show_ore", false)
		renderer.queue_redraw()
	if minimap != null:
		minimap.set_fog_enabled(fog)
	if economy != null:
		economy.ai_enabled = UISkin.option_bool("start_ai", true)
	_sync_hover_context()


## #67: Wendet die im Hauptmenue vorgewaehlten Spielregeln auf ein NEUES Spiel an. Beim
## Laden gewinnen die gespeicherten Werte des Spielstands — daher NICHT in
## _apply_start_options(), das auch nach dem Laden laeuft.
func _apply_start_rules() -> void:
	if economy == null:
		return
	economy.set_output_via_carrier(UISkin.option_bool("rule_output_via_carrier", false))
	economy.set_mines_accept_beer(UISkin.option_bool("rule_mines_accept_beer", false))


func _apply_dev_world_overrides() -> void:
	if state == null or map == null:
		return
	if renderer != null:
		renderer.show_ore_debug = UISkin.option_bool("dev_show_ore", false)
	if UISkin.option_bool("dev_full_territory", false) and state.territory.size() < map.width * map.height:
		state.territory.clear()
		state.enemy_territory.clear()
		state.territory_owner = {}
		for y in map.height:
			for x in map.width:
				var k := map.idx(x, y)
				state.territory[k] = true
				state.territory_owner[k] = 0
		state.territory_revision += 1
	if UISkin.option_bool("dev_reveal_all", false) and state.explored.size() < map.width * map.height:
		for y in map.height:
			for x in map.width:
				state.explored[map.idx(x, y)] = true
		state.visibility_revision += 1
		if minimap != null:
			minimap.queue_redraw()


func _cycle_ai() -> void:
	if ai_list.is_empty():
		ai_list = AIRegistry.list()
	ai_choice = (ai_choice + 1) % ai_list.size()
	economy.ai = AIRegistry.create(ai_list[ai_choice])
	economy.ai_by_owner.clear()
	for owner in range(1, map_enemy_count + 1):
		economy.ai_by_owner[owner] = AIRegistry.create(ai_list[ai_choice])
	_flash(tr("Gegner-KI: ") + String(ai_list[ai_choice].name))
	_update_labels()


func _place_enemies(player_hq: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed_value ^ 0x51517   # eigenes Salz → von der Spielerwahl entkoppelt
	var anchors: Array[Vector2i] = []
	if player_hq.x >= 0:
		anchors.append(player_hq)
	for owner in range(1, map_enemy_count + 1):
		var spot := _enemy_castle_spot(anchors, rng)
		if spot.x < 0:
			break
		_clear_start_area(spot, START_CLEAR_RADIUS)  # #61: Startlichtung auch für Gegner
		_place_enemy_at(spot, owner)
		anchors.append(spot)


func _place_enemy_at(spot: Vector2i, owner: int) -> void:
	_add_building_raw(spot, WorldState.BQ_CASTLE, "hq", 9, owner, 6, 6, true)
	for off in [Vector2i(3, 2), Vector2i(-3, 3), Vector2i(3, -2), Vector2i(-3, -2)]:
		var p: Vector2i = spot + off
		if map.in_bounds(p.x, p.y) and state.compute_bq(p.x, p.y) >= WorldState.BQ_HUT \
				and state._occ(p.x, p.y) == WorldState.OBJ_NONE:
			_add_building_raw(p, WorldState.BQ_HUT, "guardhouse", 5, owner, 2, 2, false)
			break


## Gegner-Burgplatz (#60): nicht mehr strikt der weiteste, sondern zufällig unter den
## hinreichend weit entfernten Plätzen (>= ENEMY_DIST_FRAC der Maximaldistanz zu allen
## bereits vergebenen Ankern). So variieren die Gegner-Spawns, bleiben aber fern.
func _enemy_castle_spot(anchors: Array[Vector2i], rng: RandomNumberGenerator) -> Vector2i:
	var min_land := mini(SPAWN_BUILD_MIN, _max_int(_land_comp))  # #63: keine Mini-Bauflächen
	var cands: Array = []   # je Eintrag [pos, nearest_distance]
	var max_nearest := 0
	for y in range(2, map.height - 2):
		for x in range(2, map.width - 2):
			if state._occ(x, y) != WorldState.OBJ_NONE:
				continue
			if _land_comp.size() == map.width * map.height \
					and _land_comp[map.idx(x, y)] < min_land:
				continue
			if state.compute_bq(x, y) < WorldState.BQ_CASTLE:
				continue
			var p := Vector2i(x, y)
			var nearest := 0
			if not anchors.is_empty():
				nearest = 1 << 30
				for a in anchors:
					nearest = mini(nearest, WorldState.hex_distance(p, a))
			cands.append([p, nearest])
			max_nearest = maxi(max_nearest, nearest)
	if cands.is_empty():
		return Vector2i(-1, -1)
	var threshold := int(max_nearest * ENEMY_DIST_FRAC)
	var far: Array[Vector2i] = []
	for c in cands:
		if int(c[1]) >= threshold:
			far.append(c[0])
	if far.is_empty():
		return cands[0][0]
	return far[rng.randi_range(0, far.size() - 1)]


## Gegner-HQ auf dem weitest entfernten Burg-Platz vom Spieler (immer auf Land).
func _place_enemy(player_hq: Vector2i) -> void:
	var spot := _farthest_castle_spot(player_hq)
	if spot.x < 0:
		return
	_add_building_raw(spot, WorldState.BQ_CASTLE, "hq", 9, 1, 6, 6, true)
	# Nur EIN Start-Wachhaus — den Rest baut die KI selbst auf (sichtbarer Aufbau).
	for off in [Vector2i(3, 2), Vector2i(-3, 3)]:
		var p: Vector2i = spot + off
		if map.in_bounds(p.x, p.y) and state.compute_bq(p.x, p.y) >= WorldState.BQ_HUT \
				and state._occ(p.x, p.y) == WorldState.OBJ_NONE:
			_add_building_raw(p, WorldState.BQ_HUT, "guardhouse", 5, 1, 2, 2, false)
			break


func _farthest_castle_spot(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := -1
	for y in range(2, MAP_H - 2):
		for x in range(2, MAP_W - 2):
			if state._occ(x, y) != WorldState.OBJ_NONE:
				continue
			if state.compute_bq(x, y) < WorldState.BQ_CASTLE:
				continue
			var d := WorldState.hex_distance(Vector2i(x, y), from) if from.x >= 0 else 0
			if d > best_d:
				best_d = d
				best = Vector2i(x, y)
	return best


func _add_building_raw(pos: Vector2i, size: int, def_id: String, infl: int,
		owner: int, gar: int, cap: int, is_hq: bool) -> void:
	var b := state.place_building(pos.x, pos.y, size, is_hq, def_id, infl, false, owner)
	if b == null:
		return
	b.garrison = gar
	b.capacity = cap
	state.recompute_territory()
	if not is_hq:
		_connect_new_building_to_owner_network(b)


func _connect_new_building_to_owner_network(b: WorldState.Building) -> void:
	var hq := _owner_hq_flag_pos(b.owner)
	if hq.x < 0:
		return
	var best_from := Vector2i(-1, -1)
	var best_len := 1 << 30
	for fi in state.flags:
		var f: WorldState.Flag = state.flags[fi]
		if f.owner != b.owner or f.pos == b.flag_pos:
			continue
		if f.pos != hq and state.find_route(hq, f.pos).size() < 2:
			continue
		var path := state.plan_road(f.pos, b.flag_pos, b.owner)
		if path.is_empty():
			continue
		if path.size() < best_len:
			best_len = path.size()
			best_from = f.pos
	if best_from.x >= 0:
		state.build_road(best_from, b.flag_pos, b.owner)


func _owner_hq_flag_pos(owner: int) -> Vector2i:
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.is_hq and b.owner == owner:
			return b.flag_pos
	return Vector2i(-1, -1)


func _process(delta: float) -> void:
	if _loading_layer != null or economy == null:
		return
	if not paused:
		_tick_accum += delta
		var step := (1.0 / TICK_HZ) / sim_speed
		var guard := 0
		while _tick_accum >= step and guard < 16:
			economy.tick()
			_tick_accum -= step
			guard += 1
	if economy.terrain_dirty:
		# Planierer (#49) hat Gelände-Höhen geändert → nur die betroffenen Terrain-Chunks
		# neu zeichnen (gezielt statt ganze Karte → kein Ruckler).
		economy.terrain_dirty = false
		renderer.refresh_terrain(economy.terrain_dirty_rect)
		economy.terrain_dirty_rect = Rect2i()
		if minimap != null:
			minimap.invalidate_terrain()
	if economy.dirty:
		_apply_dev_world_overrides()
		economy.dirty = false
		renderer.queue_redraw()
		if unit_renderer != null:
			unit_renderer.invalidate_occluders()  # Bau/Abriss/Baum → Occluder neu
	if not _stock_counts.is_empty():
		_update_stock()
	_update_building_windows()
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	_check_game_over()


func _check_game_over() -> void:
	if _status_label == null or _status_label.text != "":
		return
	var player_hq := false
	var enemy_hq := false
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.is_hq:
			if b.owner == 0: player_hq = true
			else: enemy_hq = true
	if not player_hq:
		_status_label.text = tr("NIEDERLAGE")
		paused = true
	elif map_enemy_count > 0 and not enemy_hq:
		_status_label.text = tr("SIEG!")
		paused = true


# --------------------------------------------------------------------------
#  UI: Bau-Menü, Statusleiste, Vorrats-Anzeige, Minikarte
# --------------------------------------------------------------------------

const BUILD_GROUPS := [
	["Bergwerk", "mine", "mine"],
	["Klein", "hut", "hut"],
	["Mittel", "house", "house"],
	["Groß", "castle", "castle"],
]
const BUILD_MIN_PANEL_SIZE := Vector2(280, 172)


func _build_ui() -> void:
	_saveload_panel = null
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	var edge := UISkin.layout_num("edge_margin", 8)
	var top_h := UISkin.layout_num("top_bar_height", 72)
	var right_w := UISkin.layout_num("right_panel_width", 286)
	var bottom_h := UISkin.layout_num("bottom_bar_height", 138)
	var mini_size := UISkin.layout_num("minimap_size", 188)
	var build_w := UISkin.layout_num("build_panel_width", 520)
	var build_h := UISkin.layout_num("build_panel_height", 320)

	_ui_root = Control.new()
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Wichtig: der bildschirmfuellende Wurzel-Control darf KEINE Maus-Events
	# schlucken, sonst erreicht das Kamera-Schwenken (rechte/mittlere Taste)
	# und Welt-Klicks nie _unhandled_input. Die echten Panels (PanelContainer)
	# behalten ihren eigenen STOP-Filter und fangen ihre Klicks weiterhin ab.
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui_root)

	# Oben: optionale Waren-Iconleiste. Im Original gibt es keine dauerhafte
	# Leiste — sie erscheint nur, wenn in den Einstellungen aktiviert.
	_top_bar = PanelContainer.new()
	_top_bar.add_theme_stylebox_override("panel", UISkin.panel_style("panel"))
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_left = edge
	_top_bar.offset_top = edge
	_top_bar.offset_right = -edge
	_top_bar.offset_bottom = edge + top_h
	_top_bar.visible = UISkin.option_bool("show_resource_bar", false)
	_ui_root.add_child(_top_bar)
	var stock_grid := GridContainer.new()
	stock_grid.columns = Goods.COUNT
	stock_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_child(stock_grid)
	_build_stock_cells(stock_grid)

	# Kurze Aktions-Rückmeldung (oben mittig), blendet nach wenigen Sekunden aus.
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = -240
	_toast_label.offset_right = 240
	_toast_label.offset_top = edge + 4
	_toast_label.offset_bottom = edge + 30
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UISkin.apply_label(_toast_label, false, 13)
	_toast_label.visible = false
	_ui_root.add_child(_toast_label)

	# Gebäudefenster werden beim Anklicken dynamisch erzeugt und bleiben parallel offen.

	_minimap_panel = _floating_panel(Vector2(1, 1), Vector2(-mini_size - edge, -mini_size - edge),
		Vector2(-edge, -edge))
	minimap = MiniMap.new()
	minimap.custom_minimum_size = Vector2(mini_size - 12, mini_size - 12)
	minimap.size = Vector2(mini_size - 12, mini_size - 12)
	minimap.setup(state, camera)
	_minimap_panel.add_child(minimap)

	# Unten: nur drei Hauptzugriffe. Alles Weitere sind Fenster, wie im S2-Vorbild.
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UISkin.panel_style("panel"))
	bar.anchor_left = 0.0
	bar.anchor_top = 1.0
	bar.anchor_right = 0.0
	bar.anchor_bottom = 1.0
	bar.offset_left = edge
	bar.offset_top = -bottom_h - edge
	bar.offset_right = edge + 292
	bar.offset_bottom = -edge
	_ui_root.add_child(bar)
	var main_buttons := HBoxContainer.new()
	main_buttons.add_theme_constant_override("separation", 4)
	bar.add_child(main_buttons)
	_tbutton(main_buttons, tr("Bauen"), _toggle_build_panel)
	_tbutton(main_buttons, tr("Verwaltung"), _toggle_mainsel)
	_tbutton(main_buttons, tr("System"), _toggle_settings)

	_build_panel = _floating_panel(Vector2(0, 1), Vector2(edge, -bottom_h - build_h - edge * 2.0),
		Vector2(edge + build_w, -bottom_h - edge * 2.0))
	_build_panel.visible = false
	_build_panel.resized.connect(_refresh_build_panel_layout)
	var build_box := _add_window_chrome(_build_panel, tr("Bauen"), _toggle_build_panel)
	_build_caption = Label.new()
	UISkin.apply_label(_build_caption, true, 12)
	build_box.add_child(_build_caption)
	_build_action_row = HBoxContainer.new()
	_build_action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_action_row.add_theme_constant_override("separation", 5)
	build_box.add_child(_build_action_row)
	_build_icon_button(_build_action_row, "", _set_mode.bind(MODE_FLAG), tr("Flagge setzen"),
		GameTheme.build_spot_texture("flag"), Vector2(42, 34))
	_build_icon_button(_build_action_row, "", _set_mode.bind(MODE_ROAD), tr("Straße bauen"),
		GameTheme.build_spot_texture("road_flag"), Vector2(42, 34))
	_build_icon_button(_build_action_row, "X", _set_mode.bind(MODE_DELETE), tr("Abriss"),
		null, Vector2(42, 34))
	_build_icon_button(_build_action_row, "?", _toggle_build_spots, tr("Bauhilfe ein/aus"),
		null, Vector2(42, 34))
	_build_group_row = HBoxContainer.new()
	_build_group_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_group_row.add_theme_constant_override("separation", 5)
	build_box.add_child(_build_group_row)
	_build_group_buttons.clear()
	for c in BUILD_GROUPS:
		var cat_btn := _build_icon_button(_build_group_row, String(c[0]), _show_category.bind(c[1]),
			_group_label(c[1]), GameTheme.build_spot_texture(String(c[2])), Vector2(88, 44))
		cat_btn.toggle_mode = true
		_build_group_buttons[c[1]] = cat_btn
	_build_scroll = ScrollContainer.new()
	_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_scroll.custom_minimum_size = Vector2(0, 184.0 * UISkin.ui_scale())
	build_box.add_child(_build_scroll)
	_build_row = GridContainer.new()
	_build_row.columns = 4
	_build_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_row.add_theme_constant_override("h_separation", 5)
	_build_row.add_theme_constant_override("v_separation", 5)
	_build_scroll.add_child(_build_row)
	_show_category(ui_category)

	_economy_panel = _floating_panel(Vector2(0, 1), Vector2(edge + 304, -bottom_h - 300 - edge * 2.0),
		Vector2(edge + 632, -bottom_h - edge * 2.0))
	_economy_panel.visible = false
	var economy_box := _add_window_chrome(_economy_panel, tr("Inventur (HQ-Lager)"), _toggle_economy_panel)
	_build_inventory_content(economy_box)

	# Hauptauswahl (S2-artig): öffnet die Verwaltungsfenster.
	_mainsel_panel = _floating_panel(Vector2(0, 1), Vector2(edge, -bottom_h - 250 - edge * 2.0),
		Vector2(edge + 200, -bottom_h - edge * 2.0))
	_mainsel_panel.visible = false
	var mainsel_box := _add_window_chrome(_mainsel_panel, tr("Verwaltung"), _toggle_mainsel)
	_tbutton(mainsel_box, tr("Inventur"), _open_inventory)
	_tbutton(mainsel_box, tr("Gebaeude"), _open_buildings)
	_tbutton(mainsel_box, tr("Statistik"), _open_stats)
	_tbutton(mainsel_box, tr("Werkzeuge"), _toggle_tools_settings)
	_tbutton(mainsel_box, tr("Militaer"), _toggle_military_settings)
	var dist_btn := _tbutton(mainsel_box, tr("Verteilung"), _toggle_distribution_settings)
	dist_btn.tooltip_text = tr("Warenverteilung: welcher Abnehmer eine knappe Ware bevorzugt bekommt (#43).")
	var trans_btn := _tbutton(mainsel_box, tr("Transport"), _toggle_transport_settings)
	trans_btn.tooltip_text = tr("Transport-Priorität: welche Ware bei Stau zuerst befördert wird (#43).")
	for stub in [tr("Produktivitaet")]:
		var sb := _tbutton(mainsel_box, stub, _noop)
		sb.disabled = true
		sb.tooltip_text = tr("Noch nicht implementiert")

	# Gebäude-Übersicht (Anzahl je Typ).
	_buildings_panel = _floating_panel(Vector2(0, 1), Vector2(edge + 224, -bottom_h - 300 - edge * 2.0),
		Vector2(edge + 524, -bottom_h - edge * 2.0))
	_buildings_panel.visible = false
	var buildings_box := _add_window_chrome(_buildings_panel, tr("Gebaeude"), _open_buildings)
	_buildings_label = Label.new()
	_buildings_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UISkin.apply_label(_buildings_label, true, 11)
	_buildings_label.mouse_filter = Control.MOUSE_FILTER_PASS
	buildings_box.add_child(_buildings_label)

	# Statistik (Kennzahlen).
	_stats_panel = _floating_panel(Vector2(0, 1), Vector2(edge + 224, -bottom_h - 220 - edge * 2.0),
		Vector2(edge + 484, -bottom_h - edge * 2.0))
	_stats_panel.visible = false
	var stats_box := _add_window_chrome(_stats_panel, tr("Statistik"), _open_stats)
	_stats_label = Label.new()
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UISkin.apply_label(_stats_label, true, 11)
	_stats_label.mouse_filter = Control.MOUSE_FILTER_PASS
	stats_box.add_child(_stats_label)

	_settings_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-260, -180), Vector2(260, 180))
	_settings_panel.visible = false
	var settings_box := _add_window_chrome(_settings_panel, tr("Einstellungen & Design"), _toggle_settings)
	get_node("/root/Localization").add_selector(settings_box)
	_settings_body = Label.new()
	_settings_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UISkin.apply_label(_settings_body, true, 12)
	_settings_body.mouse_filter = Control.MOUSE_FILTER_PASS
	var settings_scroll := ScrollContainer.new()
	settings_scroll.custom_minimum_size = Vector2(0, 250)
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_box.add_child(settings_scroll)
	settings_scroll.add_child(_settings_body)
	var settings_actions := HBoxContainer.new()
	settings_actions.add_theme_constant_override("separation", 4)
	settings_box.add_child(settings_actions)
	_tbutton(settings_actions, tr("Bauplaetze"), _toggle_build_spots)
	_tbutton(settings_actions, tr("Nebel"), _toggle_fog)
	_tbutton(settings_actions, tr("KI"), _toggle_ai)
	_tbutton(settings_actions, tr("Warenleiste"), _toggle_resource_bar)
	_settings_pause_button = _tbutton(settings_actions, tr("Pause"), _toggle_pause)
	var save_actions := HBoxContainer.new()
	save_actions.add_theme_constant_override("separation", 4)
	settings_box.add_child(save_actions)
	_tbutton(save_actions, tr("Speichern"), _save_game)
	_tbutton(save_actions, tr("Laden"), _load_game)
	_tbutton(save_actions, "Handbuch", func(): get_node("/root/Localization").open_manual(self))
	var menu_btn := _tbutton(save_actions, tr("Hauptmenue"), _back_to_menu)
	menu_btn.tooltip_text = tr("Zurück zum Hauptmenü. Bei ungespeicherten Änderungen erscheint eine Speicherabfrage.")
	var scale_actions := HBoxContainer.new()
	scale_actions.add_theme_constant_override("separation", 4)
	settings_box.add_child(scale_actions)
	_tbutton(scale_actions, tr("UI klein"), _set_ui_scale.bind("klein"))
	_tbutton(scale_actions, tr("UI mittel"), _set_ui_scale.bind("mittel"))
	_tbutton(scale_actions, tr("UI gross"), _set_ui_scale.bind("gross"))
	var rules_actions := HBoxContainer.new()
	rules_actions.add_theme_constant_override("separation", 4)
	settings_box.add_child(rules_actions)
	var beer_btn := _tbutton(rules_actions, tr("Bier→Minen"), _toggle_mines_beer)
	beer_btn.tooltip_text = tr("Hausregel: Minen nehmen auch Bier als Nahrung (Original: nur Fisch/Fleisch/Brot).")
	var outc_btn := _tbutton(rules_actions, tr("Outbox"), _toggle_output_via_carrier)
	outc_btn.tooltip_text = tr("Ressourcen-Outbox: AUS = Arbeiter/Tuer-Traeger bringen die fertige Ware selbst zur Flagge (Default). AN = die Strassentraeger holen die Ware durch die Tuer aus Haus/Lager; der Tuer-Traeger des Lagers ruht dann (#66, #67, #68).")
	_update_settings_text()
	_build_pause_menu()

	_build_tools_panel()
	_build_military_panel()
	_build_distribution_panel()
	_build_transport_panel()

	# Flaggen-Kontextmenü (S2-artig): erscheint an der angeklickten Flagge.
	_flag_menu = _floating_panel(Vector2(0, 0), Vector2(0, 0), Vector2(168, 0))
	_flag_menu.visible = false
	var flag_box := _add_window_chrome(_flag_menu, tr("Flagge"), _close_flag_menu)
	_tbutton(flag_box, tr("Weg bauen"), _flag_menu_build_road)
	_tbutton(flag_box, tr("Flagge entfernen"), _flag_menu_remove)
	var geo := _tbutton(flag_box, tr("Geologe"), _noop)
	geo.disabled = true
	geo.tooltip_text = tr("Noch nicht implementiert")
	var scout := _tbutton(flag_box, tr("Spaeher"), _noop)
	scout.disabled = true
	scout.tooltip_text = tr("Noch nicht implementiert")

	# Straßen-Kontextmenü (S2-artig): erscheint an der angeklickten Straße.
	_road_menu = _floating_panel(Vector2(0, 0), Vector2(0, 0), Vector2(180, 0))
	_road_menu.visible = false
	var road_box := _add_window_chrome(_road_menu, tr("Strasse"), _close_road_menu)
	_tbutton(road_box, tr("Strasse entfernen"), _road_menu_remove)
	_tbutton(road_box, tr("Flagge einfuegen"), _road_menu_insert_flag)

	# Sieg/Niederlage-Anzeige (zentriert)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 52)
	_status_label.anchor_left = 0.5
	_status_label.anchor_top = 0.5
	_status_label.anchor_right = 0.5
	_status_label.anchor_bottom = 0.5
	_status_label.offset_left = -140
	_status_label.offset_top = -30
	_status_label.offset_right = 180
	_status_label.offset_bottom = 40
	_status_label.add_theme_color_override("font_color", Color(1, 0.95, 0.4))
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_status_label)


func _floating_panel(anchor: Vector2, from: Vector2, to: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UISkin.panel_style("panel"))
	panel.anchor_left = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_right = anchor.x
	panel.anchor_bottom = anchor.y
	panel.offset_left = from.x
	panel.offset_top = from.y
	panel.offset_right = to.x
	panel.offset_bottom = to.y
	_ui_root.add_child(panel)
	return panel


## Gibt einem Fenster eine S2-artige Kopfzeile: Titel (Drag), Park- und Schließen-
## Button, Rechtsklick-zum-Schließen. Liefert den Inhalts-Container zurück.
func _add_window_chrome(panel: PanelContainer, title: String, on_close: Callable) -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", roundi(6.0 * UISkin.ui_scale()))
	outer.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(outer)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(6.0 * UISkin.ui_scale()))
	# Kopfzeile ist Ziehfläche: Maus-Events hier bewegen das Fenster.
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	var drag := {active = false, start_mouse = Vector2.ZERO, start = Vector2.ZERO}
	head.gui_input.connect(func(ev): _window_header_input(panel, drag, ev))
	outer.add_child(head)

	var title_label := Label.new()
	UISkin.apply_label(title_label, false, 14)
	title_label.text = title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(title_label)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", roundi(6.0 * UISkin.ui_scale()))
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_PASS

	# Park/Einklappen (obere rechte Ecke): klappt das Fenster auf die Titelleiste ein
	# (Rollup) — die Höhe schrumpft wirklich, nicht nur der Inhalt verschwindet.
	var park := _chrome_button("_", func(): _toggle_park(panel, content, head))
	park.tooltip_text = tr("Einklappen / Ausklappen")
	head.add_child(park)
	# Schließen (obere Ecke) — zusätzlich schließt Rechtsklick im Fenster.
	var close := _chrome_button("X", on_close)
	close.tooltip_text = tr("Schliessen (oder Rechtsklick im Fenster)")
	head.add_child(close)

	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(func(ev): _window_panel_input(on_close, ev))

	outer.add_child(content)

	# Größengriff unten rechts: zieht offset_right/offset_bottom (Fenster skalieren).
	var grip_row := HBoxContainer.new()
	grip_row.alignment = BoxContainer.ALIGNMENT_END
	grip_row.mouse_filter = Control.MOUSE_FILTER_PASS
	outer.add_child(grip_row)
	var grip := ColorRect.new()
	grip.color = UISkin.color("accent", Color(0.9, 0.74, 0.33)).darkened(0.1)
	grip.custom_minimum_size = Vector2(14, 14) * UISkin.ui_scale()
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.tooltip_text = tr("Groesse ziehen")
	var rs := {active = false, start_mouse = Vector2.ZERO, w = 0.0, h = 0.0}
	grip.gui_input.connect(func(ev): _window_resize_input(panel, rs, ev))
	grip_row.add_child(grip)

	panel.set_meta("title_label", title_label)
	panel.set_meta("content", content)
	panel.set_meta("head", head)
	# Neu geöffnete Fenster starten IMMER ausgeklappt (Park-Zustand zurücksetzen).
	panel.visibility_changed.connect(func():
		if panel.visible:
			_window_expand(panel))
	return content


## Klappt ein Fenster auf seine Titelleiste ein bzw. wieder aus (echtes Rollup).
func _toggle_park(panel: PanelContainer, content: Control, head: Control) -> void:
	if content.visible:
		# Volle Höhe merken (robust gegen späteres Verschieben), dann auf Titel kürzen.
		panel.set_meta("full_height", panel.offset_bottom - panel.offset_top)
		content.visible = false
		var hh := head.get_combined_minimum_size().y + 14.0
		panel.offset_bottom = panel.offset_top + hh
	else:
		_window_expand(panel)


## Setzt ein Fenster in den ausgeklappten Vollzustand zurück.
func _window_expand(panel: PanelContainer) -> void:
	if panel.has_meta("content"):
		(panel.get_meta("content") as Control).visible = true
	if panel.has_meta("full_height"):
		panel.offset_bottom = panel.offset_top + float(panel.get_meta("full_height"))


func _chrome_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(24, 22) * UISkin.ui_scale()
	b.add_theme_font_size_override("font_size", maxi(8, roundi(12.0 * UISkin.ui_scale())))
	b.add_theme_color_override("font_color", UISkin.color("font", Color.WHITE))
	b.add_theme_stylebox_override("normal", UISkin.button_style("button"))
	b.add_theme_stylebox_override("hover", UISkin.button_style("button_hover"))
	b.add_theme_stylebox_override("pressed", UISkin.button_style("button_pressed"))
	b.pressed.connect(cb)
	return b


## Drag des Fensters an der Titelleiste (Offsets in Pixeln, unabhängig vom Anker).
func _window_header_input(panel: PanelContainer, drag: Dictionary, ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			drag.active = true
			drag.start_mouse = panel.get_global_mouse_position()
			drag.start = Vector2(panel.offset_left, panel.offset_top)
		else:
			drag.active = false
	elif ev is InputEventMouseMotion and drag.active:
		var delta: Vector2 = panel.get_global_mouse_position() - (drag.start_mouse as Vector2)
		var start: Vector2 = drag.start
		var w := panel.offset_right - panel.offset_left
		var h := panel.offset_bottom - panel.offset_top
		panel.offset_left = start.x + delta.x
		panel.offset_top = start.y + delta.y
		panel.offset_right = panel.offset_left + w
		panel.offset_bottom = panel.offset_top + h


## Rechtsklick irgendwo im Fenster schließt es (wie im Original).
func _window_panel_input(on_close: Callable, ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
		on_close.call()
		# Event verschlucken, sonst läuft der Rechtsklick weiter zu right_click_tap und
		# schließt zusätzlich ein zweites Fenster (Schließen nur das Fenster unter der Maus).
		get_viewport().set_input_as_handled()


## Skaliert das Fenster über den Griff unten rechts (Breite/Höhe per Maus ziehen).
func _window_resize_input(panel: PanelContainer, rs: Dictionary, ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			rs.active = true
			rs.start_mouse = panel.get_global_mouse_position()
			rs.w = panel.offset_right - panel.offset_left
			rs.h = panel.offset_bottom - panel.offset_top
		else:
			rs.active = false
	elif ev is InputEventMouseMotion and rs.active:
		var delta: Vector2 = panel.get_global_mouse_position() - (rs.start_mouse as Vector2)
		var min_size := BUILD_MIN_PANEL_SIZE * UISkin.ui_scale() if panel == _build_panel \
			else Vector2(140, 70) * UISkin.ui_scale()
		var nw: float = maxf(min_size.x, float(rs.w) + delta.x)
		var nh: float = maxf(min_size.y, float(rs.h) + delta.y)
		panel.offset_right = panel.offset_left + nw
		panel.offset_bottom = panel.offset_top + nh
		# Volle Höhe nachführen, damit Ein-/Ausklappen die neue Größe behält.
		if panel.has_meta("full_height"):
			panel.set_meta("full_height", nh)
		if panel == _build_panel:
			_refresh_build_panel_layout()


func _build_stock_cells(parent: GridContainer) -> void:
	_stock_counts.clear()
	for g in Goods.COUNT:
		var cell := HBoxContainer.new()
		cell.custom_minimum_size = Vector2(UISkin.layout_num("good_cell_width", 56),
			UISkin.layout_num("good_cell_height", 24))
		cell.tooltip_text = tr(Goods.name_of(g))
		parent.add_child(cell)
		var icon := TextureRect.new()
		var icon_px := UISkin.layout_num("good_icon_size", 18)
		icon.custom_minimum_size = Vector2(icon_px, icon_px)
		# WICHTIG: ohne EXPAND_IGNORE_SIZE erzwingt die 64x64-Quelltextur ihre
		# eigene Mindestgroesse und macht die Icons riesig — custom_minimum_size
		# wuerde ignoriert.
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = UISkin.good_texture(g)
		cell.add_child(icon)
		var label := Label.new()
		UISkin.apply_label(label, false, 13)
		label.text = "0"
		cell.add_child(label)
		_stock_counts[g] = label


func _open_general_build_menu() -> void:
	build_filter_bq = -1
	build_window_spot = Vector2i(-1, -1)
	if _build_panel != null:
		_hide_management_panels(_build_panel)
		_position_build_panel_default()
		_build_panel.visible = true
	_show_category(ui_category)
	_flash(tr("Baufenster: alle Gebaeude. Space zeigt Bauplaetze; Klick auf Marker filtert passend."))


func _position_build_panel_default() -> void:
	if _build_panel == null:
		return
	var edge := UISkin.layout_num("edge_margin", 8)
	var bottom_h := UISkin.layout_num("bottom_bar_height", 46)
	var build_w := UISkin.layout_num("build_panel_width", 430)
	var build_h := UISkin.layout_num("build_panel_height", 245)
	var view := get_viewport_rect().size
	var size := Vector2(build_w, build_h)
	var pos := Vector2(edge, view.y - bottom_h - size.y - edge * 2.0)
	pos.x = clampf(pos.x, edge, maxf(edge, view.x - size.x - edge))
	pos.y = clampf(pos.y, edge, maxf(edge, view.y - size.y - edge))
	_set_panel_screen_rect(_build_panel, pos, size)
	_refresh_build_panel_layout()


func _position_build_panel_near_node(node: Vector2i) -> void:
	if _build_panel == null:
		return
	var world := map.node_world(node.x, node.y)
	var screen: Vector2 = get_viewport().get_canvas_transform() * world
	var size := _panel_size(_build_panel)
	var edge := UISkin.layout_num("edge_margin", 8)
	var gap := 18.0 * UISkin.ui_scale()
	var view := get_viewport_rect().size
	var pos := screen + Vector2(gap, -size.y * 0.5)
	if pos.x + size.x > view.x - edge:
		pos.x = screen.x - size.x - gap
	pos.x = clampf(pos.x, edge, maxf(edge, view.x - size.x - edge))
	pos.y = clampf(pos.y, edge, maxf(edge, view.y - size.y - edge))
	_set_panel_screen_rect(_build_panel, pos, size)
	_refresh_build_panel_layout()


func _set_panel_screen_rect(panel: PanelContainer, pos: Vector2, size: Vector2) -> void:
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = pos.x
	panel.offset_top = pos.y
	panel.offset_right = pos.x + size.x
	panel.offset_bottom = pos.y + size.y


func _panel_size(panel: PanelContainer) -> Vector2:
	return Vector2(panel.offset_right - panel.offset_left, panel.offset_bottom - panel.offset_top)


func _build_content_scale() -> float:
	if _build_panel == null:
		return 1.0
	var base := Vector2(UISkin.layout_num("build_panel_width", 520),
		UISkin.layout_num("build_panel_height", 320))
	var size := _panel_size(_build_panel)
	if base.x <= 0.0 or base.y <= 0.0:
		return 1.0
	return clampf(minf(size.x / base.x, size.y / base.y), 0.82, 1.55)


func _build_columns_for_width(content_scale: float) -> int:
	if _build_panel == null:
		return 4
	var usable := maxf(_panel_size(_build_panel).x - 32.0 * UISkin.ui_scale(), 120.0)
	var cell := (BUILD_TILE_SIZE.x * UISkin.ui_scale() * content_scale) + 6.0 * UISkin.ui_scale()
	return clampi(int(floor(usable / maxf(cell, 1.0))), 2, 6)


func _refresh_build_panel_layout() -> void:
	if _build_panel == null or _build_row == null:
		return
	var content_scale := _build_content_scale()
	var sep := maxi(3, roundi(5.0 * UISkin.ui_scale() * content_scale))
	if _build_action_row != null:
		_build_action_row.add_theme_constant_override("separation", sep)
	if _build_group_row != null:
		_build_group_row.add_theme_constant_override("separation", sep)
	if _build_scroll != null:
		_build_scroll.custom_minimum_size = Vector2(0,
			maxf(160.0, 184.0 * UISkin.ui_scale() * content_scale))
	_build_row.columns = _build_columns_for_width(content_scale)
	_build_row.add_theme_constant_override("h_separation", sep)
	_build_row.add_theme_constant_override("v_separation", sep)
	_rescale_build_buttons(_build_panel, content_scale)


func _rescale_build_buttons(root: Node, content_scale: float) -> void:
	for child in root.get_children():
		if child is Button and child.has_meta("base_size"):
			var btn := child as Button
			var base: Vector2 = btn.get_meta("base_size")
			btn.custom_minimum_size = base * UISkin.ui_scale() * content_scale
			btn.add_theme_font_size_override("font_size",
				maxi(8, roundi(12.0 * UISkin.ui_scale() * content_scale)))
		if child is Control and child.has_meta("base_min_size"):
			var ctrl := child as Control
			var base_min: Vector2 = ctrl.get_meta("base_min_size")
			ctrl.custom_minimum_size = base_min * UISkin.ui_scale() * content_scale
		if child is Label and child.has_meta("base_font_size"):
			var lab := child as Label
			var font_size := int(lab.get_meta("base_font_size"))
			lab.add_theme_font_size_override("font_size",
				maxi(8, roundi(float(font_size) * UISkin.ui_scale() * content_scale)))
		_rescale_build_buttons(child, content_scale)


func _toggle_build_panel() -> void:
	if _build_panel == null:
		return
	var next := not _build_panel.visible
	_build_panel.visible = next
	if next:
		_build_panel.move_to_front()
		build_filter_bq = -1
		build_window_spot = Vector2i(-1, -1)
		build_harbor = false
		if ui_category == "harbor":   # Hafen nur über Hafenpunkt-Klick, nicht im allg. Menü
			ui_category = "house"
		_position_build_panel_default()
		_show_category(ui_category)


func _toggle_economy_panel() -> void:
	if _economy_panel == null:
		return
	var next := not _economy_panel.visible
	_economy_panel.visible = next
	if next:
		if economy != null:
			_inventory_storage_flag = economy.hq_flag
		_economy_panel.move_to_front()
		_update_economy_panel()


func _toggle_mainsel() -> void:
	if _mainsel_panel == null:
		return
	var next := not _mainsel_panel.visible
	_mainsel_panel.visible = next
	if next:
		_mainsel_panel.move_to_front()


func _open_inventory(storage_flag := -1) -> void:
	if _economy_panel == null or economy == null:
		return
	_inventory_storage_flag = storage_flag if storage_flag >= 0 else economy.hq_flag
	_economy_panel.visible = true
	_economy_panel.move_to_front()
	_update_economy_panel()


func _storage_flag_for_building(b: WorldState.Building) -> int:
	if b == null or economy == null:
		return -1
	var flag_idx := state.map.idx(b.flag_pos.x, b.flag_pos.y)
	return flag_idx if economy._storage_by_flag(flag_idx) != null else -1


func _open_buildings() -> void:
	var next := _buildings_panel == null or not _buildings_panel.visible
	if _buildings_panel != null:
		_buildings_panel.visible = next
		if next:
			_buildings_panel.move_to_front()
			_update_buildings_panel()


func _open_stats() -> void:
	var next := _stats_panel == null or not _stats_panel.visible
	if _stats_panel != null:
		_stats_panel.visible = next
		if next:
			_stats_panel.move_to_front()
			_update_stats_panel()


func _update_buildings_panel() -> void:
	if _buildings_label == null:
		return
	var built := {}        # def_id -> Anzahl fertig
	var building := {}     # def_id -> Anzahl im Bau
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.owner != 0:
			continue
		if b.under_construction:
			building[b.def_id] = int(building.get(b.def_id, 0)) + 1
		else:
			built[b.def_id] = int(built.get(b.def_id, 0)) + 1
	var keys := {}
	for k in built: keys[k] = true
	for k in building: keys[k] = true
	var names := keys.keys()
	names.sort()
	var lines := PackedStringArray()
	lines.append(tr("Gebaeude (fertig | im Bau):"))
	if names.is_empty():
		lines.append("—")
	for k in names:
		var nm := tr(String(BuildingCatalog.get_def(k).get("name", k)))
		lines.append(tr("%s: %d | %d") % [nm, int(built.get(k, 0)), int(building.get(k, 0))])
	_buildings_label.text = "\n".join(lines)


func _update_stats_panel() -> void:
	if _stats_label == null:
		return
	var own_b := 0
	var in_build := 0
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.owner != 0:
			continue
		own_b += 1
		if b.under_construction:
			in_build += 1
	var active_carriers := 0
	for r in economy.carriers:
		var c: Economy.Carrier = economy.carriers[r]
		if c.active:
			active_carriers += 1
	var lines := PackedStringArray()
	lines.append(tr("Statistik"))
	lines.append(tr("Gebaeude: %d  (im Bau: %d)") % [own_b, in_build])
	lines.append(tr("Flaggen: %d") % state.flags.size())
	lines.append(tr("Wege: %d") % state.roads.size())
	lines.append(tr("Traeger (aktiv): %d") % active_carriers)
	lines.append(tr("Soldaten (Lager): %d") % economy.soldiers)
	var rrt := economy.reserve_rank_text(tr)
	if rrt != "":
		lines.append(tr("  %s") % rrt)
	lines.append(tr("Land (Knoten): %d") % state.territory.size())
	_stats_label.text = "\n".join(lines)


func _toggle_settings() -> void:
	if _settings_panel == null:
		return
	var next := not _settings_panel.visible
	_settings_panel.visible = next
	if next:
		_settings_pause_button.disabled = _pause_panel != null and _pause_panel.visible
		_settings_panel.move_to_front()
		_update_settings_text()


func _build_pause_menu() -> void:
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.color = Color(0.0, 0.0, 0.0, 0.48)
	_pause_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_backdrop.mouse_force_pass_scroll_events = false
	_pause_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.hide()
	_ui_root.add_child(_pause_backdrop)
	_pause_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-135, -130), Vector2(135, 130))
	_pause_panel.hide()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_pause_panel.add_child(box)
	var title := Label.new()
	title.text = "Spielmenü"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UISkin.apply_label(title, false, 20)
	box.add_child(title)
	_tbutton(box, "Fortsetzen", _close_pause_menu)
	_tbutton(box, "Speichern", _save_game)
	_tbutton(box, "Laden", _load_game)
	_tbutton(box, "Einstellungen", _toggle_settings)
	_tbutton(box, "Hauptmenü", _back_to_menu)
	_tbutton(box, "Beenden", func(): _request_leave("quit"))


func _show_pause_menu() -> void:
	_paused_before_menu = paused
	paused = true
	_ui_root.show()
	_pause_backdrop.show()
	_pause_backdrop.move_to_front()
	_pause_panel.show()
	_pause_panel.move_to_front()
	_update_labels()


func _close_pause_menu() -> void:
	if _pause_panel == null or not _pause_panel.visible:
		return
	_pause_panel.hide()
	_pause_backdrop.hide()
	paused = _paused_before_menu
	_update_labels()


func _escape_game() -> void:
	if is_instance_valid(_saveload_panel) and _saveload_panel.visible:
		_close_saveload()
	elif _settings_panel.is_visible_in_tree():
		_toggle_settings()
	elif _pause_panel.visible:
		_close_pause_menu()
	elif mode != MODE_SELECT:
		_set_mode(MODE_SELECT)
	else:
		_close_flag_menu()
		_close_road_menu()
		_show_pause_menu()


## Kompakter Schrittbutton (◄ ► bzw. + −) mit fester kleiner Größe.
func _step_btn(row: Container, text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	UISkin.apply_button(btn)
	btn.custom_minimum_size = Vector2(22, 22) * UISkin.ui_scale()
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(cb)
	row.add_child(btn)
	return btn


## Werkzeug-Fenster (#41): je Werkzeug ein Regler (Priorität) mit ◄/►-Schrittbuttons
## und eine Sofort-Bestellung mit +/−. Einstieg: Verwaltung → „Werkzeuge" und der
## Werkzeugmacher-Button. Mausrad scrollt nur den Inhalt (Slider: scrollable = false).
func _build_tools_panel() -> void:
	_tools_prio_sliders.clear()
	_tools_prio_labels.clear()
	_tools_order_labels.clear()
	_tools_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-225, -200), Vector2(225, 200))
	_tools_panel.visible = false
	var box := _add_window_chrome(_tools_panel, tr("Werkzeug-Produktion"), _toggle_tools_settings)

	var px0 := UISkin.layout_num("good_icon_size", 18)
	# Spaltenüberschriften: erklären Regler (laufende Produktion) vs. Bestellung (sofort).
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 3)
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(header)
	var hspacer := Control.new()
	hspacer.custom_minimum_size = Vector2(px0 + 77, 0)  # über Icon + Name
	header.add_child(hspacer)
	var h_prio := Label.new()
	h_prio.text = tr("Priorität – laufende Produktion (gewichtet)")
	h_prio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_prio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UISkin.apply_label(h_prio, true, 9)
	header.add_child(h_prio)
	var h_order := Label.new()
	h_order.text = tr("Sofort")
	h_order.custom_minimum_size = Vector2(80, 0)
	h_order.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_order.tooltip_text = tr("Sofort-Bestellung: einmalige feste Menge, wird mit Vorrang produziert.")
	UISkin.apply_label(h_order, true, 9)
	header.add_child(h_order)
	var hsep := HSeparator.new()
	box.add_child(hsep)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 250)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var px := UISkin.layout_num("good_icon_size", 18)
	for g in Goods.tools():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		list.add_child(row)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(px, px)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = UISkin.good_texture(g)
		row.add_child(icon)
		var name_lbl := Label.new()
		name_lbl.text = tr(Goods.name_of(g))
		name_lbl.custom_minimum_size = Vector2(74, 0)
		UISkin.apply_label(name_lbl, false, 10)
		row.add_child(name_lbl)
		# Priorität: ◄ [Regler] ► [Wert]
		_step_btn(row, "◄", _step_tool_priority.bind(g, -1))
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 10
		slider.step = 1
		slider.scrollable = false   # Mausrad darf nur den Inhalt scrollen, nicht den Wert ändern
		slider.custom_minimum_size = Vector2(70, 0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_tool_priority_changed.bind(g))
		row.add_child(slider)
		_tools_prio_sliders[g] = slider
		_step_btn(row, "►", _step_tool_priority.bind(g, 1))
		var val := Label.new()
		val.custom_minimum_size = Vector2(16, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UISkin.apply_label(val, true, 10)
		row.add_child(val)
		_tools_prio_labels[g] = val
		# Sofort-Bestellung: − [Menge] +
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(6, 0)
		row.add_child(gap)
		_step_btn(row, "−", _step_tool_order.bind(g, -1)).tooltip_text = tr("Bestellmenge −1")
		var ord := Label.new()
		ord.custom_minimum_size = Vector2(18, 0)
		ord.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ord.tooltip_text = tr("Sofort-Bestellung (mit Vorrang produziert)")
		UISkin.apply_label(ord, false, 10)
		row.add_child(ord)
		_tools_order_labels[g] = ord
		_step_btn(row, "+", _step_tool_order.bind(g, 1)).tooltip_text = tr("Bestellmenge +1")


## Militär-Fenster (#41): Rekrutierungsrate als Regler mit −/+ Schrittbuttons.
## Einstieg: Verwaltung → „Militaer" und der Schmiede-Button.
func _build_military_panel() -> void:
	_mil_sliders.clear()
	_mil_labels.clear()
	_military_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-210, -165), Vector2(210, 165))
	_military_panel.visible = false
	var box := _add_window_chrome(_military_panel, tr("Militär"), _toggle_military_settings)

	var hint := Label.new()
	hint.text = tr("RTTR-Militäreinstellungen: Rekrutierung, Stärke und Besatzung nach Grenznähe.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	UISkin.apply_label(hint, true, 10)
	box.add_child(hint)

	# Rekrutierungsrate (#41) — eigener Regler 0..10.
	var mil := HBoxContainer.new()
	mil.add_theme_constant_override("separation", 4)
	mil.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(mil)
	var mil_label := Label.new()
	mil_label.text = tr("Rekrutierung")
	mil_label.custom_minimum_size = Vector2(118, 0)
	UISkin.apply_label(mil_label, false, 11)
	mil.add_child(mil_label)
	_step_btn(mil, "−", _step_recruit.bind(-1))
	_recruit_slider = HSlider.new()
	_recruit_slider.min_value = 0
	_recruit_slider.max_value = 10
	_recruit_slider.step = 1
	_recruit_slider.scrollable = false
	_recruit_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recruit_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_recruit_slider.value_changed.connect(_on_recruit_changed)
	mil.add_child(_recruit_slider)
	_step_btn(mil, "+", _step_recruit.bind(1))
	_recruit_value_label = Label.new()
	_recruit_value_label.custom_minimum_size = Vector2(22, 0)
	_recruit_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UISkin.apply_label(_recruit_value_label, true, 11)
	mil.add_child(_recruit_value_label)

	box.add_child(HSeparator.new())
	# Stärke- und Besatzungsregler (#52). Skala: Verteidiger/Angriff 0..5, Besatzung 0..8.
	_mil_row(box, "defense", tr("Verteidigerstärke"), Economy.MIL_SCALE_DEFENSE)
	_mil_row(box, "attack", tr("Angriffsstärke"), Economy.MIL_SCALE_ATTACK)
	_mil_row(box, "interior", tr("Besatzung Inneres"), Economy.MIL_SCALE_OCCUPY)
	_mil_row(box, "center", tr("Besatzung Mitte"), Economy.MIL_SCALE_OCCUPY)
	_mil_row(box, "border", tr("Besatzung Grenze"), Economy.MIL_SCALE_OCCUPY)

	var std := Button.new()
	std.text = tr("Standard")
	std.tooltip_text = tr("Alle Militär-Regler auf die S2-Standardwerte zurücksetzen.")
	std.pressed.connect(_on_military_reset)
	UISkin.apply_button(std)
	box.add_child(std)


## Eine Reglerzeile für einen Militär-Regler (#52): Beschriftung, −/Slider/+, Wert.
func _mil_row(box: VBoxContainer, key: String, title: String, maxv: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(row)
	var lab := Label.new()
	lab.text = title
	lab.custom_minimum_size = Vector2(118, 0)
	UISkin.apply_label(lab, false, 11)
	row.add_child(lab)
	_step_btn(row, "−", _step_mil.bind(key, -1))
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = maxv
	sl.step = 1
	sl.scrollable = false
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(_on_mil_changed.bind(key))
	row.add_child(sl)
	_step_btn(row, "+", _step_mil.bind(key, 1))
	var val := Label.new()
	val.custom_minimum_size = Vector2(22, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UISkin.apply_label(val, true, 11)
	row.add_child(val)
	_mil_sliders[key] = sl
	_mil_labels[key] = val


## Verteilungs-Fenster (#43): je knapper Mehrfach-Ware ein Abschnitt (Waren-Icon +
## Name) mit einer Reglerzeile pro Abnehmer (Gewicht 0..10, ◄/► wie #41). Muster
## und Bedienung wie Werkzeug-/Militärfenster. Mausrad scrollt nur den Inhalt.
func _build_distribution_panel() -> void:
	_dist_sliders.clear()
	_dist_labels.clear()
	_distribution_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-235, -210), Vector2(235, 210))
	_distribution_panel.visible = false
	var box := _add_window_chrome(_distribution_panel, tr("Warenverteilung"), _toggle_distribution_settings)

	var hint := Label.new()
	hint.text = tr("Wer bekommt eine knappe Ware bevorzugt? Höheres Gewicht = größerer Anteil.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	UISkin.apply_label(hint, true, 10)
	box.add_child(hint)
	box.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 300)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var px := UISkin.layout_num("good_icon_size", 18)
	if economy == null:
		return
	for good in economy.distribution:
		var g := int(good)
		# Abschnittskopf: Waren-Icon + Name.
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 4)
		head.mouse_filter = Control.MOUSE_FILTER_PASS
		list.add_child(head)
		var gi := TextureRect.new()
		gi.custom_minimum_size = Vector2(px, px)
		gi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gi.texture = UISkin.good_texture(g)
		head.add_child(gi)
		var gname := Label.new()
		gname.text = tr(Goods.name_of(g))
		UISkin.apply_label(gname, true, 11)
		head.add_child(gname)
		# Je Abnehmer eine Reglerzeile.
		for def_id in (economy.distribution[good] as Dictionary):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 3)
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			list.add_child(row)
			var indent := Control.new()
			indent.custom_minimum_size = Vector2(px, 0)
			row.add_child(indent)
			var name_lbl := Label.new()
			name_lbl.text = tr(String(BuildingCatalog.get_def(def_id).get("name", def_id)))
			name_lbl.custom_minimum_size = Vector2(96, 0)
			UISkin.apply_label(name_lbl, false, 10)
			row.add_child(name_lbl)
			_step_btn(row, "◄", _step_distribution.bind(g, def_id, -1))
			var slider := HSlider.new()
			slider.min_value = 0
			slider.max_value = 10
			slider.step = 1
			slider.scrollable = false
			slider.custom_minimum_size = Vector2(70, 0)
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.value_changed.connect(_on_distribution_changed.bind(g, def_id))
			row.add_child(slider)
			_step_btn(row, "►", _step_distribution.bind(g, def_id, 1))
			var val := Label.new()
			val.custom_minimum_size = Vector2(16, 0)
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			UISkin.apply_label(val, true, 10)
			row.add_child(val)
			var key := "%d:%s" % [g, def_id]
			_dist_sliders[key] = slider
			_dist_labels[key] = val


func _toggle_distribution_settings() -> void:
	if _distribution_panel == null:
		return
	_distribution_panel.visible = not _distribution_panel.visible
	if _distribution_panel.visible:
		_distribution_panel.move_to_front()
		_refresh_distribution_panel()


func _refresh_distribution_panel() -> void:
	if economy == null or _distribution_panel == null:
		return
	_tools_loading = true
	for key in _dist_sliders:
		var parts := String(key).split(":")
		var g := int(parts[0])
		var def_id := String(parts[1])
		var w := economy._dist_weight(g, def_id)
		(_dist_sliders[key] as HSlider).set_value_no_signal(w)
		(_dist_labels[key] as Label).text = str(w)
	_tools_loading = false


func _on_distribution_changed(value: float, good: int, def_id: String) -> void:
	if _tools_loading or economy == null:
		return
	economy.set_distribution(good, def_id, int(value))
	var key := "%d:%s" % [good, def_id]
	if _dist_labels.has(key):
		(_dist_labels[key] as Label).text = str(int(value))


func _step_distribution(good: int, def_id: String, delta: int) -> void:
	if economy == null:
		return
	var v := clampi(economy._dist_weight(good, def_id) + delta, 0, 10)
	economy.set_distribution(good, def_id, v)
	var key := "%d:%s" % [good, def_id]
	if _dist_sliders.has(key):
		(_dist_sliders[key] as HSlider).set_value_no_signal(v)
	if _dist_labels.has(key):
		(_dist_labels[key] as Label).text = str(v)


## Transport-Prioritäten-Fenster (#43): Liste aller Waren nach Priorität (oben =
## fährt bei Stau zuerst), je Zeile ▲/▼ zum Umsortieren — wie S2 iwTransport.
func _build_transport_panel() -> void:
	_transport_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-210, -220), Vector2(210, 220))
	_transport_panel.visible = false
	var box := _add_window_chrome(_transport_panel, tr("Transport-Priorität"), _toggle_transport_settings)

	var hint := Label.new()
	hint.text = tr("Welche Ware fährt bei Stau zuerst? Oben = höchste Priorität. ▲/▼ verschiebt, ⤒ ganz nach oben.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	UISkin.apply_label(hint, true, 10)
	box.add_child(hint)
	var reset_btn := _tbutton(box, tr("Zurücksetzen"), _reset_transport)
	reset_btn.tooltip_text = tr("Transport-Priorität auf die Standardreihenfolge zurücksetzen.")
	box.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 320)
	box.add_child(scroll)
	_transport_list = VBoxContainer.new()
	_transport_list.add_theme_constant_override("separation", 2)
	_transport_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_transport_list)
	_rebuild_transport_list()


## Baut die Prioritätsliste in aktueller Reihenfolge neu auf (nach jedem Verschieben).
func _rebuild_transport_list() -> void:
	if _transport_list == null or economy == null:
		return
	for c in _transport_list.get_children():
		_transport_list.remove_child(c)
		c.queue_free()
	var px := UISkin.layout_num("good_icon_size", 18)
	var n := economy.transport_order.size()
	for rank in n:
		var g := int(economy.transport_order[rank])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		_transport_list.add_child(row)
		var num := Label.new()
		num.text = "%2d" % (rank + 1)
		num.custom_minimum_size = Vector2(22, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UISkin.apply_label(num, true, 10)
		row.add_child(num)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(px, px)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = UISkin.good_texture(g)
		row.add_child(icon)
		var name_lbl := Label.new()
		name_lbl.text = tr(Goods.name_of(g))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UISkin.apply_label(name_lbl, false, 10)
		row.add_child(name_lbl)
		var top := _step_btn(row, "⤒", _step_transport_top.bind(g))
		top.disabled = rank == 0
		top.tooltip_text = tr("Ganz nach oben (höchste Priorität)")
		var up := _step_btn(row, "▲", _step_transport.bind(g, -1))
		up.disabled = rank == 0
		var down := _step_btn(row, "▼", _step_transport.bind(g, 1))
		down.disabled = rank == n - 1


func _step_transport(g: int, dir: int) -> void:
	if economy == null:
		return
	economy.move_transport(g, dir)
	_rebuild_transport_list()


func _step_transport_top(g: int) -> void:
	if economy == null:
		return
	economy.move_transport_top(g)
	_rebuild_transport_list()


func _reset_transport() -> void:
	if economy == null:
		return
	economy.reset_transport_default()
	_rebuild_transport_list()


func _toggle_transport_settings() -> void:
	if _transport_panel == null:
		return
	_transport_panel.visible = not _transport_panel.visible
	if _transport_panel.visible:
		_transport_panel.move_to_front()
		_rebuild_transport_list()


func _toggle_tools_settings() -> void:
	if _tools_panel == null:
		return
	_tools_panel.visible = not _tools_panel.visible
	if _tools_panel.visible:
		_tools_panel.move_to_front()
		_refresh_tools_panel()


func _toggle_military_settings() -> void:
	if _military_panel == null:
		return
	_military_panel.visible = not _military_panel.visible
	if _military_panel.visible:
		_military_panel.move_to_front()
		_refresh_military_panel()


## Aus dem Gebäudefenster: Werkzeugmacher → Werkzeug-Fenster, Schmiede → Militär.
## Öffnet (statt zu toggeln), damit der Button nie versehentlich zumacht.
func _open_building_settings(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	var b: WorldState.Building = state.buildings[idx]
	if b.def_id == "smithy":
		if _military_panel != null:
			_military_panel.visible = true
			_military_panel.move_to_front()
			_refresh_military_panel()
	else:
		if _tools_panel != null:
			_tools_panel.visible = true
			_tools_panel.move_to_front()
			_refresh_tools_panel()


## Reglerwerte aus dem Modell setzen, ohne die value_changed-Callbacks auszulösen.
func _refresh_tools_panel() -> void:
	if economy == null or _tools_panel == null:
		return
	_tools_loading = true
	for g in _tools_prio_sliders:
		var w := int(economy.tool_priority.get(g, 0))
		(_tools_prio_sliders[g] as HSlider).set_value_no_signal(w)
		(_tools_prio_labels[g] as Label).text = str(w)
		(_tools_order_labels[g] as Label).text = str(int(economy.tool_orders.get(g, 0)))
	_tools_loading = false


func _refresh_military_panel() -> void:
	if economy == null or _recruit_slider == null:
		return
	_tools_loading = true
	_recruit_slider.set_value_no_signal(economy.recruiting_ratio)
	_recruit_value_label.text = str(economy.recruiting_ratio)
	for key in _mil_sliders:
		var v := _mil_get(String(key))
		(_mil_sliders[key] as HSlider).set_value_no_signal(v)
		(_mil_labels[key] as Label).text = str(v)
	_tools_loading = false


## Aktueller Wert eines Militär-Reglers (#52).
func _mil_get(key: String) -> int:
	match key:
		"defense": return economy.mil_defense
		"attack": return economy.mil_attack
		"interior": return economy.occupy_interior
		"center": return economy.occupy_center
		"border": return economy.occupy_border
	return 0


## Setzt einen Militär-Regler über die geclampte Economy-API (#52).
func _mil_set(key: String, v: int) -> void:
	match key:
		"defense": economy.set_mil_defense(v)
		"attack": economy.set_mil_attack(v)
		"interior": economy.set_occupy_interior(v)
		"center": economy.set_occupy_center(v)
		"border": economy.set_occupy_border(v)


func _on_mil_changed(value: float, key: String) -> void:
	if _tools_loading or economy == null:
		return
	_mil_set(key, int(value))
	if _mil_labels.has(key):
		(_mil_labels[key] as Label).text = str(_mil_get(key))


func _step_mil(key: String, delta: int) -> void:
	if economy == null:
		return
	_mil_set(key, _mil_get(key) + delta)
	var v := _mil_get(key)
	if _mil_sliders.has(key):
		(_mil_sliders[key] as HSlider).set_value_no_signal(v)
	if _mil_labels.has(key):
		(_mil_labels[key] as Label).text = str(v)


func _on_military_reset() -> void:
	if economy == null:
		return
	economy.reset_military_settings()
	_refresh_military_panel()


func _on_tool_priority_changed(value: float, tool_good: int) -> void:
	if _tools_loading or economy == null:
		return
	economy.set_tool_priority(tool_good, int(value))
	if _tools_prio_labels.has(tool_good):
		(_tools_prio_labels[tool_good] as Label).text = str(int(value))


func _step_tool_priority(tool_good: int, delta: int) -> void:
	if economy == null:
		return
	var v := clampi(int(economy.tool_priority.get(tool_good, 0)) + delta, 0, 10)
	economy.set_tool_priority(tool_good, v)
	if _tools_prio_sliders.has(tool_good):
		(_tools_prio_sliders[tool_good] as HSlider).set_value_no_signal(v)
	if _tools_prio_labels.has(tool_good):
		(_tools_prio_labels[tool_good] as Label).text = str(v)


func _step_tool_order(tool_good: int, delta: int) -> void:
	if economy == null:
		return
	var v := maxi(int(economy.tool_orders.get(tool_good, 0)) + delta, 0)
	economy.set_tool_order(tool_good, v)
	if _tools_order_labels.has(tool_good):
		(_tools_order_labels[tool_good] as Label).text = str(v)


func _on_recruit_changed(value: float) -> void:
	if _tools_loading or economy == null:
		return
	economy.set_recruiting_ratio(int(value))
	if _recruit_value_label != null:
		_recruit_value_label.text = str(int(value))


func _step_recruit(delta: int) -> void:
	if economy == null:
		return
	var v := clampi(economy.recruiting_ratio + delta, 0, 10)
	economy.set_recruiting_ratio(v)
	if _recruit_slider != null:
		_recruit_slider.set_value_no_signal(v)
		_recruit_value_label.text = str(v)


func _set_ui_scale(name: String) -> void:
	UISkin.set_ui_scale_name(name)
	call_deferred("_rebuild_ui_after_scale")


func _rebuild_ui_after_scale() -> void:
	var reopen_pause := _pause_panel != null and _pause_panel.visible
	var previous_pause := _paused_before_menu
	var old_layer: Node = _ui_root.get_parent() if _ui_root != null else null
	if old_layer != null:
		old_layer.queue_free()
	_ui_root = null
	_building_windows.clear()
	_build_ui()
	_update_labels()
	_update_stock()
	if reopen_pause:
		_show_pause_menu()
		_paused_before_menu = previous_pause
	_toggle_settings()
	_flash(tr("UI-Groesse: ") + UISkin.ui_scale_name())


## Blendet die LEGACY-Verwaltungsfenster aus (Map-Kontextmenüs nutzen das). Die
## Werkzeug-/Militär-Fenster bleiben bewusst offen — sie schließen nur per Toggle,
## X oder Rechtsklick/ESC.
func _hide_management_panels(except: Control = null) -> void:
	for p in [_build_panel, _economy_panel, _settings_panel, _mainsel_panel,
			_buildings_panel, _stats_panel]:
		if p != null and p != except:
			p.visible = false


func _map_settings_text() -> String:
	var size_label := "%dx%d" % [map.width, map.height] if map != null else "?"
	var type_label := tr(map_type)
	if map_type == "zufall":
		type_label = tr("%s (zufall)") % tr(map_resolved_type)
	return tr("Welt-Seed: %s | Hash: %d\nGroesse: %s | Gegner: %d | Typ: %s | Generator: %s\n") % [
		map_seed_text, map_seed_value, size_label, map_enemy_count, type_label,
		map_generator_version]


func _option_line(label: String, on: bool) -> String:
	return "  %s %s\n" % ["[x]" if on else "[ ]", label]


## #67: Read-only Uebersicht ALLER aktiven Optionen (im Hauptmenue vorgewaehlt). So sieht
## man im Spiel auf einen Blick, mit welchen Regeln/Startoptionen gespielt wird. Aenderbar
## sind nur die wenigen unten als Buttons gespiegelten (Nebel/KI/Warenleiste/Regeln).
func _options_overview_text() -> String:
	var spots := renderer != null and renderer.show_build_spots
	var fog := renderer != null and renderer.fog_enabled
	var ai := economy != null and economy.ai_enabled
	var bar := UISkin.option_bool("show_resource_bar", false)
	var cluster := UISkin.option_bool("goods_cluster_layout", true)
	var gold := UISkin.option_bool("map_replace_gold", false)
	var outc := economy != null and economy.output_via_carrier
	var beer := economy != null and economy.mines_accept_beer
	var s := tr("Aktive Optionen:\n")
	s += _option_line(tr("Bauhilfe beim Start"), spots)
	s += _option_line(tr("Nebel des Krieges"), fog)
	s += _option_line(tr("KI-Gegner aktiv"), ai)
	s += _option_line(tr("Warenleiste oben"), bar)
	s += _option_line(tr("Waren dicht stapeln"), cluster)
	s += _option_line(tr("Gold durch Kohle ersetzt"), gold)
	s += _option_line(tr("Ressourcen-Outbox (Strassentraeger holt aus dem Haus)"), outc)
	s += _option_line(tr("Minen nehmen auch Bier"), beer)
	if UISkin.option_bool("dev_menu_unlocked", false):
		s += _option_line(tr("Dev: Startterritorium = ganze Karte"),
			UISkin.option_bool("dev_full_territory", false))
		s += _option_line(tr("Dev: Erze sichtbar"), UISkin.option_bool("dev_show_ore", false))
		s += _option_line(tr("Dev: Alles aufgedeckt"), UISkin.option_bool("dev_reveal_all", false))
	return s


func _update_settings_text() -> void:
	if _settings_body == null:
		return
	_settings_body.text = \
		tr("Hotkeys: Space Bauplaetze, B Baufenster, S Optionen, I Waren, ") + \
		tr("M Minikarte, H HQ, F Nebel, Y UI aus/an.\n\n") + \
		tr("UI-Groesse: %s\n\n") % tr(UISkin.ui_scale_name()) + \
		_map_settings_text() + "\n" + \
		_options_overview_text() + "\n" + \
		tr("Anpassbar:\n") + \
		tr("- assets/ui.json: UI-Farben, Randabstaende, Panel-/Button-Groessen\n") + \
		tr("- assets/design.json: Gebaeude-/Flaggen-/Bauplatzgroessen und Eingange\n") + \
		tr("- assets/tuning.json: Arbeitergeschwindigkeit, Aktions-/Wartezeiten, Baumwachstum\n") + \
		tr("- assets/ui/build_spots/*.png: Bauplatzmarker\n") + \
		tr("- assets/ui/flag_*.png und assets/buildings/*_<spieler>.png: Spielerfarben\n\n") + \
		tr("Naechste Skin-Stufe: 9-Patch-Panels, Icon-Set und ein eigener UI-Editor.")


func _toggle_build_spots() -> void:
	renderer.show_build_spots = not renderer.show_build_spots
	UISkin.set_option_bool("start_build_spots", renderer.show_build_spots)
	_sync_hover_context()
	renderer.queue_redraw()
	_update_labels()


func _toggle_fog() -> void:
	renderer.fog_enabled = not renderer.fog_enabled
	UISkin.set_option_bool("start_fog", renderer.fog_enabled)
	if minimap != null:
		minimap.set_fog_enabled(renderer.fog_enabled)
	renderer.queue_redraw()
	_flash(tr("Nebel ") + (tr("AN") if renderer.fog_enabled else tr("AUS")))


## Hausregel: Minen nehmen zusätzlich Bier als Nahrung (Original: nur Fisch/Fleisch/Brot).
func _toggle_mines_beer() -> void:
	if economy == null:
		return
	economy.set_mines_accept_beer(not economy.mines_accept_beer)
	UISkin.set_option_bool("rule_mines_accept_beer", economy.mines_accept_beer)
	_update_settings_text()
	_flash(tr("Bier als Minennahrung ") + (tr("AN") if economy.mines_accept_beer else tr("AUS")))


## #66: Ausgangsweg umschalten — Arbeiter traegt selbst (Default) ⟷ Strassentraeger holt.
func _toggle_output_via_carrier() -> void:
	if economy == null:
		return
	economy.set_output_via_carrier(not economy.output_via_carrier)
	UISkin.set_option_bool("rule_output_via_carrier", economy.output_via_carrier)
	_update_settings_text()
	_flash(tr("Ressourcen-Outbox ") + (tr("AN (Strassentraeger holt)") if economy.output_via_carrier else tr("AUS (Arbeiter/Tuer-Traeger bringt)")))


## Optionale obere Warenleiste ein-/ausblenden (im Original nicht dauerhaft da).
func _toggle_resource_bar() -> void:
	var on := not UISkin.option_bool("show_resource_bar", false)
	UISkin.set_option_bool("show_resource_bar", on)
	if _top_bar != null:
		_top_bar.visible = on
	_flash(tr("Warenleiste ") + (tr("AN") if on else tr("AUS")))
	_update_settings_text()


func _toggle_ai() -> void:
	economy.ai_enabled = not economy.ai_enabled
	UISkin.set_option_bool("start_ai", economy.ai_enabled)
	_flash(tr("KI ") + (tr("AN") if economy.ai_enabled else tr("AUS")))
	_update_labels()


func _toggle_pause() -> void:
	paused = not paused
	_update_labels()


## Rechtsklick (ohne Schwenk) = universeller Abbrechen/Schließen wie in S2.
## Rechtsklick auf der KARTE (nicht über einem Fenster — dort schließt das gui_input
## des Fensters bereits gezielt). Hier nur Kontextmenüs/Modus abbrechen, damit nicht
## irgendein Verwaltungsfenster fern der Maus geschlossen wird.
func _on_right_click_cancel() -> void:
	if _flag_menu != null and _flag_menu.visible:
		_close_flag_menu()
		return
	if _road_menu != null and _road_menu.visible:
		_close_road_menu()
		return
	_set_mode(MODE_SELECT)


func _escape_or_select() -> void:
	if _flag_menu != null and _flag_menu.visible:
		_close_flag_menu()
		return
	if _road_menu != null and _road_menu.visible:
		_close_road_menu()
		return
	for p in [_tools_panel, _military_panel, _distribution_panel, _transport_panel,
			_build_panel, _economy_panel, _settings_panel, _mainsel_panel,
			_buildings_panel, _stats_panel]:
		if p != null and p.visible:
			p.visible = false
			return
	_set_mode(MODE_SELECT)


# --------------------------------------------------------------------------
#  Flaggen-Kontextmenü (S2-artig)
# --------------------------------------------------------------------------

func _open_flag_menu(flagpos: Vector2i) -> void:
	_flag_menu_pos = flagpos
	selected = null
	_hide_management_panels()
	# Welt-Knoten → Bildschirmkoordinate, Menü daneben platzieren (im Bild halten).
	var world := map.node_world(flagpos.x, flagpos.y)
	var screen := get_viewport().get_canvas_transform() * world
	var vp := get_viewport().get_visible_rect().size
	var w := 168.0
	var h := 150.0
	var x: float = clampf(screen.x + 10.0, 4.0, vp.x - w - 4.0)
	var y: float = clampf(screen.y - h * 0.4, 4.0, vp.y - h - 4.0)
	_flag_menu.offset_left = x
	_flag_menu.offset_top = y
	_flag_menu.offset_right = x + w
	_flag_menu.offset_bottom = y + h
	_flag_menu.visible = true


func _close_flag_menu() -> void:
	if _flag_menu != null:
		_flag_menu.visible = false
	_flag_menu_pos = Vector2i(-1, -1)


func _flag_menu_build_road() -> void:
	var fp := _flag_menu_pos
	if fp.x < 0:
		return
	_close_flag_menu()
	_set_mode(MODE_ROAD)
	road_start = fp
	unit_renderer.road_start = fp
	_flash(tr("Weg bauen: Ziel-Flagge anklicken."))


func _flag_menu_remove() -> void:
	var fp := _flag_menu_pos
	_close_flag_menu()
	if fp.x < 0:
		return
	if state.remove_at(fp):
		economy.resync()
		renderer.queue_redraw()
		_flash(tr("Flagge entfernt."))
	else:
		_flash(tr("Flagge laesst sich nicht entfernen."))


## Straße, die [param pos] als Zwischenknoten (keine Endflagge) enthält — oder null.
func _road_at(pos: Vector2i) -> WorldState.Road:
	for r in state.roads:
		if pos != r.a and pos != r.b and r.nodes.has(pos):
			return r
	return null


func _open_road_menu(roadpos: Vector2i) -> void:
	_road_menu_pos = roadpos
	selected = null
	_close_flag_menu()
	_hide_management_panels()
	var world := map.node_world(roadpos.x, roadpos.y)
	var screen := get_viewport().get_canvas_transform() * world
	var vp := get_viewport().get_visible_rect().size
	var w := 180.0
	var h := 116.0
	var x: float = clampf(screen.x + 10.0, 4.0, vp.x - w - 4.0)
	var y: float = clampf(screen.y - h * 0.4, 4.0, vp.y - h - 4.0)
	_road_menu.offset_left = x
	_road_menu.offset_top = y
	_road_menu.offset_right = x + w
	_road_menu.offset_bottom = y + h
	_road_menu.visible = true


func _close_road_menu() -> void:
	if _road_menu != null:
		_road_menu.visible = false
	_road_menu_pos = Vector2i(-1, -1)


func _road_menu_remove() -> void:
	var rp := _road_menu_pos
	_close_road_menu()
	if rp.x < 0:
		return
	if state.remove_at(rp):
		economy.resync()
		renderer.queue_redraw()
		_flash(tr("Strasse entfernt."))
	else:
		_flash(tr("Strasse laesst sich nicht entfernen."))


func _road_menu_insert_flag() -> void:
	var rp := _road_menu_pos
	_close_road_menu()
	if rp.x < 0:
		return
	if state.place_flag(rp.x, rp.y) != null:
		economy.resync()
		renderer.queue_redraw()
		_flash(tr("Flagge in die Strasse eingefuegt."))
	else:
		_flash(tr("Hier laesst sich keine Flagge einfuegen."))


func _noop() -> void:
	pass


func _focus_headquarters() -> void:
	var hq := economy.hq_pos_of(0)
	if hq.x >= 0:
		camera.position = map.node_world(hq.x, hq.y)
		_flash(tr("Zum HQ gesprungen."))


func _toggle_selected_production() -> void:
	if selected == null or selected.is_hq or selected.owner != 0:
		_flash(tr("Kein eigenes Produktionsgebaeude gewaehlt."))
		return
	var stopped := economy.toggle_production(selected)
	_flash(tr("Produktion ") + (tr("gestoppt") if stopped else tr("laeuft")))
	_update_building_windows()


func _delete_selected() -> void:
	if selected == null or selected.is_hq or selected.owner != 0:
		_flash(tr("Abriss: eigenes Nicht-HQ-Gebaeude waehlen."))
		return
	var pos := selected.pos
	selected = null
	if state.remove_at(pos):
		economy.resync()
		renderer.queue_redraw()
		_flash(tr("Gebaeude abgerissen."))
		_update_building_windows()


func _clear_selection() -> void:
	selected = null
	if _selection_panel != null:
		_selection_panel.visible = false


func _selection_goto() -> void:
	if selected == null:
		return
	camera.position = map.node_world(selected.pos.x, selected.pos.y)
	_flash(tr("Zum Gebaeude gesprungen."))


func _open_building_window(b: WorldState.Building) -> void:
	if b == null:
		return
	var idx := map.idx(b.pos.x, b.pos.y)
	selected = b
	if _building_windows.has(idx):
		var existing: Dictionary = _building_windows[idx]
		var panel: PanelContainer = existing["panel"]
		panel.visible = true
		panel.move_to_front()
		_update_one_building_window(idx)
		return
	var world := map.node_world(b.pos.x, b.pos.y)
	var screen := get_viewport().get_canvas_transform() * world
	var vp := get_viewport().get_visible_rect().size
	var w := UISkin.layout_num("selection_panel_width", 260)
	# Soll/Ist-Warenzeilen und Produktivität brauchen zusätzliche Fensterhöhe.
	var d := BuildingCatalog.get_def(b.def_id)
	var cost_rows := (d.get("cost", {}) as Dictionary).size()
	if b.influence > 0 and not b.under_construction:
		cost_rows = 0 # Fertige Militärgebäude zeigen keine Baumaterialien mehr.
	var goods_rows := maxi((d.get("inputs", {}) as Dictionary).size(), cost_rows) \
		+ (1 if int(d.get("output", -1)) != -1 else 0)
	var h := UISkin.layout_num("selection_panel_height", 205) + 20.0 \
		+ float(goods_rows) * (UISkin.layout_num("good_icon_size", 18) + 6.0)
	var cascade := float(_building_windows.size() % 5) * UISkin.layout_num("window_cascade", 22)
	var x: float = clampf(screen.x + 16.0 + cascade, 4.0, vp.x - w - 4.0)
	var y: float = clampf(screen.y - h * 0.55 + cascade, 4.0, vp.y - h - 4.0)
	var panel := _floating_panel(Vector2.ZERO, Vector2(x, y), Vector2(x + w, y + h))
	var content := _add_window_chrome(panel, _building_window_title(b), _close_building_window.bind(idx))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(head)
	var icon := TextureRect.new()
	var icon_size := UISkin.layout_num("selection_icon_size", 52)
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	var title := Label.new()
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	UISkin.apply_label(title, false, 14)
	head.add_child(title)

	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	UISkin.apply_label(info, true, 11)
	content.add_child(info)

	var prod := Label.new()
	prod.mouse_filter = Control.MOUSE_FILTER_PASS
	UISkin.apply_label(prod, false, 12)
	prod.visible = false
	content.add_child(prod)

	var goods_box := VBoxContainer.new()
	goods_box.add_theme_constant_override("separation", 2)
	goods_box.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(goods_box)

	# Auch neun Garnisonsplätze passen mit großen Abzeichen in ein schmales Fenster.
	var mil_box := GridContainer.new()
	mil_box.columns = 5
	var badge_gap := roundi(4.0 * UISkin.ui_scale())
	mil_box.add_theme_constant_override("h_separation", badge_gap)
	mil_box.add_theme_constant_override("v_separation", badge_gap)
	mil_box.mouse_filter = Control.MOUSE_FILTER_PASS
	mil_box.visible = false
	content.add_child(mil_box)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	content.add_child(actions)
	var stop := _tbutton(actions, tr("Stop"), _toggle_production_window.bind(idx))
	var coins := _tbutton(actions, tr("Münzen"), _toggle_coins_window.bind(idx))
	var goto_btn := _tbutton(actions, tr("Zum Geb."), _goto_building_window.bind(idx))
	var demolish := _tbutton(actions, tr("Abriss"), _delete_building_window.bind(idx))
	var attack := _tbutton(actions, tr("Angriff"), _attack_building_window.bind(idx))
	# Direkter Einstieg in die passende Einstellungsseite (Werkzeugmacher → Werkzeug,
	# Schmiede → Militär). Label/Sichtbarkeit setzt _update_one_building_window.
	var settings_btn := _tbutton(actions, tr("Werkzeuge"), _open_building_settings.bind(idx))
	# Werft (#46): zwischen Boot- und Schiffbau umschalten.
	var shipmode_btn := _tbutton(actions, tr("Baut: Boote"), _toggle_shipyard_mode_window.bind(idx))
	# Hafen (#46): Expedition vorbereiten + Seeangriff vorbereiten.
	var expedition_btn := _tbutton(actions, tr("Expedition"), _start_expedition_window.bind(idx))
	var raid_btn := _tbutton(actions, tr("Seeangriff"), _start_raid_window.bind(idx))

	_building_windows[idx] = {
		panel = panel, title = title, icon = icon, info = info,
		prod = prod, goods_box = goods_box, goods_sig = "", goods_icons = [],
		mil_box = mil_box, mil_sig = "",
		stop = stop, coins = coins,
		goto_btn = goto_btn, demolish = demolish, attack = attack,
		settings_btn = settings_btn, shipmode_btn = shipmode_btn,
		expedition_btn = expedition_btn, raid_btn = raid_btn,
	}
	_update_one_building_window(idx)
	if b.influence > 0:
		# Nach dem Layout stehen die tatsächlichen Maße der Aktionen und Rangreihen fest.
		(func():
			panel.size = Vector2(w, h).max(panel.get_combined_minimum_size())
			panel.position = panel.position.min(vp - panel.size - Vector2(4, 4)).max(Vector2(4, 4))
		).call_deferred()


func _close_building_window(idx: int) -> void:
	if not _building_windows.has(idx):
		return
	var entry: Dictionary = _building_windows[idx]
	var panel: PanelContainer = entry["panel"]
	panel.queue_free()
	_building_windows.erase(idx)
	if selected != null and map.idx(selected.pos.x, selected.pos.y) == idx:
		selected = null


func _update_building_windows() -> void:
	if _building_windows.is_empty():
		return
	var gone := []
	for idx in _building_windows.keys():
		if not state.buildings.has(idx):
			gone.append(idx)
		else:
			_update_one_building_window(int(idx))
	for idx in gone:
		_close_building_window(int(idx))


func _update_one_building_window(idx: int) -> void:
	if not _building_windows.has(idx) or not state.buildings.has(idx):
		return
	var b: WorldState.Building = state.buildings[idx]
	var entry: Dictionary = _building_windows[idx]
	var title_text := _building_window_title(b)
	var panel: PanelContainer = entry["panel"]
	var title_label: Label = entry["title"]
	var icon: TextureRect = entry["icon"]
	var info: Label = entry["info"]
	var stop: Button = entry["stop"]
	var coins: Button = entry["coins"]
	var goto_btn: Button = entry["goto_btn"]
	var demolish: Button = entry["demolish"]
	var attack: Button = entry["attack"]
	var settings_btn: Button = entry["settings_btn"]
	if panel.has_meta("title_label"):
		(panel.get_meta("title_label") as Label).text = title_text
	title_label.text = title_text
	icon.texture = GameTheme.building_texture(b.def_id, b.owner)
	var own := b.owner == 0
	var data := economy.building_info(b, tr)
	var parts := PackedStringArray()
	if String(data.status) != "":
		parts.append(String(data.status))
	if String(data.warning) != "":
		parts.append(tr("! %s") % data.warning)
	info.text = "\n".join(parts)
	var prod_label: Label = entry["prod"]
	prod_label.visible = int(data.productivity) >= 0
	if prod_label.visible:
		prod_label.text = tr("Produktivität: %d %%") % int(data.productivity)
	var rows := _window_goods_rows(data)
	var sig := TranslationServer.get_locale() + _window_goods_sig(rows)
	if sig != String(entry.get("goods_sig", "")):
		_rebuild_window_goods(entry, rows)
		entry["goods_sig"] = sig
	_color_window_goods(entry, data)
	_update_window_military(entry, b)
	stop.visible = own and not b.is_hq
	# "Münzen an/aus" nur für eigene Militärgebäude (fordern Gold zur Beförderung).
	coins.visible = own and not b.is_hq and b.influence > 0
	coins.text = tr("Münzen: an") if b.wants_coins else tr("Münzen: aus")
	demolish.visible = own and not b.is_hq
	goto_btn.visible = true
	attack.visible = (not own) and b.influence > 0
	# Passende Einstellungsseite direkt aus dem Gebäude öffnen.
	settings_btn.visible = own and (b.def_id == "smithy" or b.def_id == "toolmaker")
	settings_btn.text = tr("Militär") if b.def_id == "smithy" else tr("Werkzeuge")
	# Werft-Modus-Umschalter (#46): nur an der eigenen Werft.
	var shipmode_btn: Button = entry["shipmode_btn"]
	shipmode_btn.visible = own and b.def_id == "shipyard"
	if shipmode_btn.visible:
		var sm_bs: Economy.BState = economy.bstates.get(idx)
		shipmode_btn.text = tr("Baut: Schiffe") if (sm_bs != null and sm_bs.build_ships) else tr("Baut: Boote")
	# Expeditions-Knopf nur am eigenen Hafen (#46): zeigt Vorbereitungs-Status.
	var expedition_btn: Button = entry["expedition_btn"]
	expedition_btn.visible = own and b.def_id == "harbor"
	var raid_btn: Button = entry["raid_btn"]
	raid_btn.visible = own and b.def_id == "harbor"
	if expedition_btn.visible:
		var hflag := state.map.idx(b.flag_pos.x, b.flag_pos.y)
		if economy.is_expedition_prep(hflag):
			expedition_btn.text = tr("Exp. läuft…")
			expedition_btn.tooltip_text = economy.expedition_status(hflag, tr)
		else:
			expedition_btn.text = tr("Expedition")
			expedition_btn.tooltip_text = tr("Expedition vorbereiten (ordert Material + Schiff)")
		if economy.is_raid_prep(hflag):
			raid_btn.text = tr("Angriff läuft…")
			raid_btn.tooltip_text = economy.raid_status(hflag, tr)
		else:
			raid_btn.text = tr("Seeangriff")
			raid_btn.tooltip_text = tr("Seeangriff vorbereiten (Schiff lädt Soldaten, erobert feindlichen Hafen)")


## Besetzte Garnisonsplätze zeigen Rangabzeichen, freie Plätze sind in Spielerfarbe gedimmt.
func _update_window_military(entry: Dictionary, b: WorldState.Building) -> void:
	var mil_box: GridContainer = entry["mil_box"]
	if b.influence <= 0:
		mil_box.visible = false
		return
	mil_box.visible = true
	var rn := b.ranks_normalized()
	var sig := "%s/%d/%d/%d/%s" % [TranslationServer.get_locale(), b.garrison, b.capacity, b.owner, str(rn)]
	if sig == String(entry.get("mil_sig", "")):
		return
	entry["mil_sig"] = sig
	for c in mil_box.get_children():
		mil_box.remove_child(c)
		c.queue_free()
	var px := roundi(UISkin.layout_num("rank_badge_size", 42))
	var col := GameTheme.player_color(b.owner)
	# Besetzte Plätze nach absteigendem Rang sortieren.
	var slot_ranks: Array[int] = []
	for r in range(Economy.RANK_MAX, -1, -1):
		for _k in rn[r]:
			slot_ranks.append(r)
	for i in maxi(b.capacity, b.garrison):
		if i < slot_ranks.size():
			var rr: int = slot_ranks[i]
			var badge := GameTheme.rank_badge_texture(rr)
			if badge != null:
				var icon := TextureRect.new()
				icon.custom_minimum_size = Vector2(px, px)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.texture = badge
				icon.tooltip_text = tr("%s (Garnison %d/%d)") % [tr(Economy.RANK_NAMES[rr]), b.garrison, b.capacity]
				icon.mouse_filter = Control.MOUSE_FILTER_PASS
				mil_box.add_child(icon)
			else:
				var slot := ColorRect.new()
				slot.custom_minimum_size = Vector2(px, px)
				slot.color = col.lightened(rr * 0.16)
				slot.tooltip_text = tr("%s (%d/%d)") % [tr(Economy.RANK_NAMES[rr]), b.garrison, b.capacity]
				slot.mouse_filter = Control.MOUSE_FILTER_PASS
				mil_box.add_child(slot)
		else:
			var empty := ColorRect.new()
			empty.custom_minimum_size = Vector2(px, px)
			empty.color = Color(col.r, col.g, col.b, 0.22)
			empty.tooltip_text = tr("Freier Platz (%d/%d)") % [b.garrison, b.capacity]
			empty.mouse_filter = Control.MOUSE_FILTER_PASS
			mil_box.add_child(empty)


func _building_window_title(b: WorldState.Building) -> String:
	var d := BuildingCatalog.get_def(b.def_id)
	var title := tr(String(d.get("name", b.def_id)))
	if b.owner != 0:
		title += tr(" (Gegner)")
	if b.under_construction:
		title += tr(" (Bau)")
	return title


## Zeilenstruktur der Soll/Ist-Warenanzeige: erst alle Eingänge (bzw. Baustoffe
## der Baustelle), dann der Ausgangspuffer.
func _window_goods_rows(data: Dictionary) -> Array:
	var rows := []
	for inp in data.inputs:
		rows.append({kind = "in", good = int(inp.good), want = int(inp.want)})
	var out: Dictionary = data.output
	if not out.is_empty():
		rows.append({kind = "out", good = int(out.good), want = int(out.cap)})
	return rows


func _window_goods_sig(rows: Array) -> String:
	var parts := PackedStringArray()
	for r in rows:
		parts.append("%s:%d:%d" % [r.kind, r.good, r.want])
	return ";".join(parts)


## Baut die Icon-Zeilen neu auf — nur wenn sich die Struktur ändert (z. B.
## Baustelle wird fertig). Füllstände werden pro Frame nur umgefärbt.
func _rebuild_window_goods(entry: Dictionary, rows: Array) -> void:
	var box: VBoxContainer = entry["goods_box"]
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var built := []
	var icon_px := UISkin.layout_num("good_icon_size", 18)
	for r in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.tooltip_text = tr(Goods.name_of(int(r.good))) \
			+ (tr(" (Ausgang)") if r.kind == "out" else tr(" (Bedarf: hell = vorhanden)"))
		box.add_child(row)
		var prefix := Label.new()
		UISkin.apply_label(prefix, true, 11)
		prefix.text = "→" if r.kind == "out" else ""
		prefix.custom_minimum_size = Vector2(14, 0)
		prefix.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(prefix)
		var icons := []
		for k in int(r.want):
			var ic := TextureRect.new()
			ic.custom_minimum_size = Vector2(icon_px, icon_px)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture = UISkin.good_texture(int(r.good))
			ic.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(ic)
			icons.append(ic)
		built.append(icons)
	entry["goods_icons"] = built


## Färbt die Soll/Ist-Icons wie im Original: hell = Ist-Bestand, gedimmt = Soll.
func _color_window_goods(entry: Dictionary, data: Dictionary) -> void:
	var built: Array = entry.get("goods_icons", [])
	var fills := []
	for inp in data.inputs:
		fills.append(int(inp.have))
	var out: Dictionary = data.output
	if not out.is_empty():
		fills.append(int(out.stock))
	for i in mini(built.size(), fills.size()):
		var icons: Array = built[i]
		for k in icons.size():
			(icons[k] as TextureRect).modulate = \
				Color.WHITE if k < int(fills[i]) else Color(1, 1, 1, 0.28)


func _toggle_production_window(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	selected = state.buildings[idx]
	_toggle_selected_production()
	_update_one_building_window(idx)


## Werft (#46): zwischen Boot- und Schiffbau umschalten.
func _toggle_shipyard_mode_window(idx: int) -> void:
	var bs: Economy.BState = economy.bstates.get(idx)
	if bs == null or String(bs.def.get("id", "")) != "shipyard":
		return
	bs.build_ships = not bs.build_ships
	bs.ship_progress = 0
	_flash(tr("Werft baut jetzt %s.") % (tr("Schiffe") if bs.build_ships else tr("Boote")))
	_update_one_building_window(idx)


## Hafen (#46): Expedition VORBEREITEN (wie im Original) — ordert Material + Schiff und
## startet automatisch, sobald alles da ist. Erneuter Klick bricht ab.
func _start_expedition_window(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	var b: WorldState.Building = state.buildings[idx]
	if b.owner != 0 or b.def_id != "harbor":
		return
	var msg := economy.prepare_expedition(state.map.idx(b.flag_pos.x, b.flag_pos.y), 0, tr)
	if msg == "":
		_flash(tr("Expedition wird vorbereitet — Material & Schiff werden geordert."))
	else:
		_flash(msg)
	_update_one_building_window(idx)
	renderer.queue_redraw()


## Hafen (#46): Seeangriff VORBEREITEN — Schiff lädt Soldaten aus der Hafen-Garnison und
## greift den nächsten erreichbaren feindlichen Hafen an. Erneuter Klick bricht ab.
func _start_raid_window(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	var b: WorldState.Building = state.buildings[idx]
	if b.owner != 0 or b.def_id != "harbor":
		return
	var msg := economy.prepare_raid(state.map.idx(b.flag_pos.x, b.flag_pos.y), 0, tr)
	if msg == "":
		_flash(tr("Seeangriff wird vorbereitet — Schiff lädt Soldaten, sobald bereit."))
	else:
		_flash(msg)
	_update_one_building_window(idx)
	renderer.queue_redraw()


## Münzanforderung eines Militärgebäudes an-/abschalten (S2: Goldmünzen an/aus).
func _toggle_coins_window(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	var b: WorldState.Building = state.buildings[idx]
	if b.owner != 0 or b.influence <= 0:
		return
	b.wants_coins = not b.wants_coins
	_flash(tr("Münzanforderung %s.") % (tr("AN") if b.wants_coins else tr("AUS")))
	_update_one_building_window(idx)


func _goto_building_window(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	var b: WorldState.Building = state.buildings[idx]
	selected = b
	camera.position = map.node_world(b.pos.x, b.pos.y)
	_flash(tr("Zum Gebaeude gesprungen."))


func _delete_building_window(idx: int) -> void:
	if not state.buildings.has(idx):
		_close_building_window(idx)
		return
	var b: WorldState.Building = state.buildings[idx]
	if b.is_hq or b.owner != 0:
		_flash(tr("Abriss: eigenes Nicht-HQ-Gebaeude waehlen."))
		return
	selected = b
	var pos := b.pos
	if state.remove_at(pos):
		_close_building_window(idx)
		economy.resync()
		renderer.queue_redraw()
		_flash(tr("Gebaeude abgerissen."))


func _attack_building_window(idx: int) -> void:
	if not state.buildings.has(idx):
		return
	var target: WorldState.Building = state.buildings[idx]
	selected = target
	_attack_target(target)
	_update_one_building_window(idx)


## Greift das ausgewählte Gegner-Militärgebäude an — wählt automatisch das eigene
## Militärgebäude mit den meisten Soldaten in Reichweite (siehe Issue #16).
func _attack_selected() -> void:
	if selected == null or selected.owner != 1 or selected.influence <= 0:
		return
	_attack_target(selected)
	_update_building_windows()


func _attack_target(target: WorldState.Building) -> void:
	if target == null or target.owner != 1 or target.influence <= 0:
		return
	var best: WorldState.Building = null
	var best_g := 0
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.owner != 0 or b.influence <= 0 or b.garrison <= 0:
			continue
		if WorldState.hex_distance(b.pos, target.pos) > b.influence + target.influence + 2:
			continue
		if b.garrison > best_g:
			best_g = b.garrison
			best = b
	if best == null:
		_flash(tr("Kein eigenes Militaergebaeude mit Soldaten in Reichweite."))
		return
	var n := economy.send_attackers(best, target)
	if n <= 0:
		_flash(tr("Zu wenige Soldaten oder Angriffsstärke zu niedrig (Militär-Regler)."))
		return
	_flash(tr("Angriff mit %d Soldaten!") % n)


func _show_category(cat: String) -> void:
	ui_category = cat
	if _build_row == null:
		return
	var content_scale := _build_content_scale()
	for group in _build_group_buttons:
		var group_btn: Button = _build_group_buttons[group]
		group_btn.button_pressed = String(group) == cat
	for ch in _build_row.get_children():
		ch.queue_free()
	if _build_caption != null:
		if build_window_spot.x >= 0:
			_build_caption.text = tr("Bauen (%d,%d): bis %s - %s") % [
				build_window_spot.x, build_window_spot.y, _bq_name(build_filter_bq), _group_label(cat)]
		else:
			_build_caption.text = tr("Bauen - %s") % _group_label(cat)
	for id in BuildingCatalog.menu_order():
		if _building_in_group(id, cat) and _building_allowed_by_filter(id):
			var cb := _build_from_spot.bind(id) if build_window_spot.x >= 0 else _select_building.bind(id)
			_build_building_button(_build_row, id, cb, content_scale)
	if _build_row.get_child_count() == 0:
		var empty := Label.new()
		empty.text = tr("Keine passenden Gebäude in dieser Kategorie.")
		UISkin.apply_label(empty, true, 12)
		_build_row.add_child(empty)
	_refresh_build_panel_layout()


func _group_label(group: String) -> String:
	match group:
		"mine": return tr("Bergwerke")
		"hut": return tr("Kleine Häuser")
		"house": return tr("Mittlere Häuser")
		"castle": return tr("Große Häuser")
		"harbor": return tr("Hafen")
	return group


func _building_in_group(id: String, group: String) -> bool:
	if group == "harbor":   # #46: Hafenpunkt-Auswahl zeigt nur den Hafen
		return id == "harbor"
	if id == "harbor":      # Hafen erscheint NUR in der Hafenpunkt-Auswahl, nicht regulär
		return false
	var size: int = BuildingCatalog.get_def(id).get("size", WorldState.BQ_HUT)
	match group:
		"hut": return size == WorldState.BQ_HUT
		"house": return size == WorldState.BQ_HOUSE
		"castle": return size == WorldState.BQ_CASTLE
		"mine": return size == WorldState.BQ_MINE
	return false


func _building_allowed_by_filter(id: String) -> bool:
	if build_filter_bq < 0:
		return true
	var size: int = BuildingCatalog.get_def(id).get("size", WorldState.BQ_HUT)
	if build_filter_bq == WorldState.BQ_MINE:
		return size == WorldState.BQ_MINE
	if size == WorldState.BQ_MINE:
		return false
	return size <= build_filter_bq


func _first_category_for_bq(bq: int) -> String:
	match bq:
		WorldState.BQ_MINE: return "mine"
		WorldState.BQ_CASTLE: return "castle"
		WorldState.BQ_HOUSE: return "house"
		WorldState.BQ_HUT: return "hut"
	return "hut"


## Tooltip-Text eines Gebäudes: Name, Baukosten, Ein-/Ausgänge.
func _building_tooltip(id: String) -> String:
	var d := BuildingCatalog.get_def(id)
	var t := tr(String(d.get("name", id)))
	var cost: Dictionary = d.get("cost", {})
	if not cost.is_empty():
		var parts := PackedStringArray()
		for g in cost:
			parts.append(tr("%dx %s") % [int(cost[g]), tr(Goods.name_of(int(g)))])
		t += tr("\nKosten: ") + ", ".join(parts)
	var inp: Dictionary = d.get("inputs", {})
	if not inp.is_empty():
		var ip := PackedStringArray()
		for g in inp:
			ip.append(tr("%dx %s") % [int(inp[g]), tr(Goods.name_of(int(g)))])
		t += tr("\nEingang: ") + ", ".join(ip)
	var outp: int = int(d.get("output", -1))
	if outp >= 0:
		t += tr("\nAusgang: ") + tr(Goods.name_of(outp))
	return t


func _make_label(layer: Node, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	UISkin.apply_label(l, false, 13)
	layer.add_child(l)
	return l


func _row(layer: Node, pos: Vector2) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.position = pos
	h.add_theme_constant_override("separation", 4)
	layer.add_child(h)
	return h


func _tbutton(row: Container, text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	UISkin.apply_button(btn)
	btn.pressed.connect(cb)
	row.add_child(btn)
	return btn


func _build_building_button(row: Container, id: String, cb: Callable, content_scale := 1.0) -> Button:
	var d := BuildingCatalog.get_def(id)
	var name := tr(String(d.get("name", id)))
	var btn := Button.new()
	btn.text = ""
	btn.tooltip_text = _building_tooltip(id)
	UISkin.apply_button(btn)
	btn.custom_minimum_size = BUILD_TILE_SIZE * UISkin.ui_scale() * content_scale
	btn.set_meta("base_size", BUILD_TILE_SIZE)
	btn.pressed.connect(cb)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 5
	box.offset_top = 4
	box.offset_right = -5
	box.offset_bottom = -4
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	btn.add_child(box)

	var tex := GameTheme.building_texture(id)
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon.custom_minimum_size = Vector2(76, 66) * UISkin.ui_scale() * content_scale
		icon.set_meta("base_min_size", Vector2(76, 66))
		box.add_child(icon)
	else:
		var fallback := Label.new()
		fallback.text = GameTheme.building_label(id)
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UISkin.apply_label(fallback, false, 16)
		fallback.set_meta("base_font_size", 16)
		fallback.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(fallback)

	var label := Label.new()
	label.text = name
	label.tooltip_text = name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.max_lines_visible = 2
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size = Vector2(BUILD_TILE_SIZE.x - 10, 28) \
		* UISkin.ui_scale() * content_scale
	label.set_meta("base_min_size", Vector2(BUILD_TILE_SIZE.x - 10, 28))
	label.set_meta("base_font_size", 9)
	UISkin.apply_label(label, false, 9)
	box.add_child(label)

	row.add_child(btn)
	return btn


func _build_icon_button(row: Container, text: String, cb: Callable, tooltip := "",
		icon: Texture2D = null, min_size := Vector2(64, 38), content_scale := 1.0) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	UISkin.apply_button(btn)
	btn.custom_minimum_size = min_size * UISkin.ui_scale() * content_scale
	btn.add_theme_font_size_override("font_size",
		maxi(8, roundi(12.0 * UISkin.ui_scale() * content_scale)))
	btn.set_meta("base_size", min_size)
	btn.pressed.connect(cb)
	if icon != null:
		btn.icon = icon
		btn.expand_icon = true
	row.add_child(btn)
	return btn


func _select_building(id: String) -> void:
	mode = MODE_BUILD
	build_def_id = id
	road_start = Vector2i(-1, -1)
	build_filter_bq = -1
	build_window_spot = Vector2i(-1, -1)
	if _build_panel != null:
		_build_panel.visible = false
	_show_category(ui_category)
	_clear_preview()
	if unit_renderer != null:
		unit_renderer.build_preview_id = id
	_sync_hover_context()
	_update_labels()


func _build_from_spot(id: String) -> void:
	var pos := build_window_spot
	if pos.x < 0:
		_select_building(id)
		return
	build_def_id = id
	if _place_building_at(pos, id):
		economy.resync()
		renderer.queue_redraw()
		_flash(tr("Baustelle gesetzt: ") + tr(String(BuildingCatalog.get_def(id).get("name", id))))
		build_window_spot = Vector2i(-1, -1)
		build_filter_bq = -1
		build_harbor = false
		if _build_panel != null:
			_build_panel.visible = false
		if ui_category == "harbor":
			ui_category = "house"
		_show_category(ui_category)
	else:
		_flash(tr("Passt hier nicht mehr."))


## Die frühere Debug-HUD (Modus/Knoten-Info oben links) ist entfernt — im Original
## gibt es sie nicht. Bleibt als No-Op, damit bestehende Aufrufer gültig bleiben.
func _update_labels() -> void:
	pass


func _update_stock() -> void:
	# Obere Leiste nur aktualisieren, wenn sie überhaupt sichtbar ist.
	if _top_bar != null and _top_bar.visible:
		for g in Goods.COUNT:
			if _stock_counts.has(g):
				var n: int = economy.hq_stock.get(g, 0)
				var l: Label = _stock_counts[g]
				l.text = str(n)
				l.modulate = Color(1, 1, 1, 1.0 if n > 0 else 0.35)
	if _economy_panel != null and _economy_panel.visible:
		_update_economy_panel()


## S2-Inventur: Waren als Icon+Zahl-Raster, darunter Bevölkerung/Berufe als
## Liste. Wird einmal aufgebaut (`_build_inventory_content`), hier nur befüllt.
func _build_inventory_content(parent: VBoxContainer) -> void:
	_inv_goods.clear()
	_inv_people.clear()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 240.0 * UISkin.ui_scale())
	parent.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	scroll.add_child(body)

	var goods_cap := Label.new()
	UISkin.apply_label(goods_cap, false, 12)
	goods_cap.text = tr("Waren")
	body.add_child(goods_cap)
	# Dev/Test (#): "Ressourcen manipulierbar" blendet hinter jeder Ware −/+ ein, um den
	# HQ-Lagerbestand zur Laufzeit von Hand zu ändern (z. B. prüfen, ob Nahrung korrekt
	# entnommen wird). Schmaleres Raster, weil die Zellen mit Buttons breiter werden.
	var editable := UISkin.option_bool("dev_resources_editable", false)
	var goods_grid := GridContainer.new()
	goods_grid.columns = 3 if editable else 6
	goods_grid.add_theme_constant_override("h_separation", 4)
	goods_grid.add_theme_constant_override("v_separation", 4)
	body.add_child(goods_grid)
	var icon_px := UISkin.layout_num("good_icon_size", 18)
	for g in Goods.COUNT:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		cell.custom_minimum_size = Vector2(96 if editable else 48, icon_px + 2)
		cell.tooltip_text = tr(Goods.name_of(g))
		goods_grid.add_child(cell)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(icon_px, icon_px)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = UISkin.good_texture(g)
		cell.add_child(ic)
		if editable:
			cell.add_child(_dev_stock_button("−", g, -DEV_STOCK_STEP))
		var lbl := Label.new()
		UISkin.apply_label(lbl, false, 12)
		lbl.text = "0"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if editable:
			lbl.custom_minimum_size = Vector2(24, 0)
		cell.add_child(lbl)
		if editable:
			cell.add_child(_dev_stock_button("+", g, DEV_STOCK_STEP))
		_inv_goods[g] = lbl

	var ppl_cap := Label.new()
	UISkin.apply_label(ppl_cap, false, 12)
	ppl_cap.text = tr("Bevölkerung & Berufe")
	body.add_child(ppl_cap)
	var ppl_grid := GridContainer.new()
	ppl_grid.columns = 3
	ppl_grid.add_theme_constant_override("h_separation", 6)
	ppl_grid.add_theme_constant_override("v_separation", 2)
	body.add_child(ppl_grid)
	for j in Jobs.COUNT:
		var pl := Label.new()
		UISkin.apply_label(pl, true, 11)
		pl.custom_minimum_size = Vector2(104, 0)
		ppl_grid.add_child(pl)
		_inv_people[j] = pl

	var sep := HSeparator.new()
	body.add_child(sep)
	var soldiers := Label.new()
	UISkin.apply_label(soldiers, false, 12)
	soldiers.name = "SoldiersLine"
	body.add_child(soldiers)
	_economy_panel.set_meta("soldiers_label", soldiers)


## Dev/Test: kleiner -/+ Button fuer die Hand-Manipulation des angezeigten Lagers.
func _dev_stock_button(text: String, good: int, delta: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(18, 18) * UISkin.ui_scale()
	b.add_theme_font_size_override("font_size", roundi(12 * UISkin.ui_scale()))
	b.pressed.connect(_dev_adjust_stock.bind(good, delta))
	return b


## Aktuelles Lager fuer die Inventur. Ohne konkrete Auswahl faellt es auf das HQ zurueck.
func _inventory_storage() -> Economy.Storage:
	if economy == null:
		return null
	var st: Economy.Storage = economy._storage_by_flag(_inventory_storage_flag)
	if st == null and not economy.storages.is_empty():
		st = economy.storages[0]
		_inventory_storage_flag = st.flag_idx
	return st


func _inventory_title(st: Economy.Storage) -> String:
	if st == null:
		return tr("Inventur")
	if economy != null and st.flag_idx == economy.hq_flag:
		return tr("Inventur (HQ-Lager)")
	if st.bld != null:
		var bname := tr(String(BuildingCatalog.get_def(st.bld.def_id).get("name", st.bld.def_id)))
		return tr("Inventur (%s)") % bname
	return tr("Inventur (HQ-Lager)")


func _dev_adjust_stock(good: int, delta: int) -> void:
	var st := _inventory_storage()
	if st == null:
		return
	var cur: int = int(st.stock.get(good, 0))
	var nv: int = maxi(0, cur + delta)
	if nv == 0:
		st.stock.erase(good)
	else:
		st.stock[good] = nv
	_update_economy_panel()
	_update_stock()


func _update_economy_panel() -> void:
	if _inv_goods.is_empty():
		return
	var st := _inventory_storage()
	if st == null:
		return
	if _economy_panel != null and _economy_panel.has_meta("title_label"):
		(_economy_panel.get_meta("title_label") as Label).text = _inventory_title(st)
	for g in _inv_goods:
		var n: int = st.stock.get(g, 0)
		var l: Label = _inv_goods[g]
		l.text = str(n)
		l.modulate = Color(1, 1, 1, 1.0 if n > 0 else 0.32)
	for j in _inv_people:
		var c: int = st.people.get(j, 0)
		var pl: Label = _inv_people[j]
		pl.text = tr("%s: %d") % [tr(Jobs.name_of(j)), c]
		pl.modulate = Color(1, 1, 1, 1.0 if c > 0 else 0.3)
	if _economy_panel != null and _economy_panel.has_meta("soldiers_label"):
		var soldiers_text := ""
		if st.bld != null and st.bld.def_id == "harbor":
			soldiers_text = tr("Hafen-Garnison: siehe Hafenfenster")
		else:
			# Soldaten werden je Rang einzeln eingebucht (Gefreiter … Brigadegeneral), #52.
			var rc := economy.reserve_rank_counts()
			var sl: Array[String] = [tr("Soldaten (Lager):")]
			for r in range(Economy.RANK_MAX, -1, -1):
				sl.append(tr("  %s: %d") % [tr(Economy.RANK_NAMES[r]), rc[r]])
			soldiers_text = "\n".join(sl)
		(_economy_panel.get_meta("soldiers_label") as Label).text = soldiers_text


func _update_selection_panel() -> void:
	if _selection_panel == null or _sel_label == null:
		return
	if selected == null:
		if _selection_panel != null:
			_selection_panel.visible = false
		return
	if _selection_panel != null:
		_selection_panel.visible = true
	var d := BuildingCatalog.get_def(selected.def_id)
	var bname := tr(String(d.get("name", selected.def_id)))
	if selected.owner != 0:
		bname += tr(" (Gegner)")
	# Titelleiste des Fensters zeigt den Gebäudenamen (wie im Original).
	if _selection_panel != null and _selection_panel.has_meta("title_label"):
		(_selection_panel.get_meta("title_label") as Label).text = bname
	if _sel_title_label != null:
		_sel_title_label.text = bname
	if _sel_icon != null:
		_sel_icon.texture = GameTheme.building_texture(selected.def_id, selected.owner)
	var lines := economy.building_status(selected, tr)
	if selected.influence > 0:
		lines += tr("\nGarnison: %d/%d") % [selected.garrison, selected.capacity]
		var rtext := economy.garrison_rank_text(selected, tr)
		if rtext != "":
			lines += tr("\nRänge: %s") % rtext
	_sel_label.text = lines
	# Aktionen kontextabhängig: eigene Gebäude verwalten, Gegner-Militär angreifen.
	var own := selected.owner == 0
	_sel_btn_stop.visible = own and not selected.is_hq
	_sel_btn_demolish.visible = own and not selected.is_hq
	_sel_btn_goto.visible = true
	_sel_btn_attack.visible = (not own) and selected.influence > 0


# --------------------------------------------------------------------------
#  Eingabe
# --------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _loading_layer != null:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_escape_game()
			get_viewport().set_input_as_handled()
			return
		if _pause_panel.visible:
			return
		match event.keycode:
			KEY_1: _set_mode(MODE_FLAG)
			KEY_2: _set_mode(MODE_ROAD)
			KEY_9, KEY_DELETE: _set_mode(MODE_DELETE)
			KEY_0: _escape_or_select()
			KEY_F2: _quick_save()
			KEY_F3: _quick_load()
			KEY_F5: _open_save_dialog()
			KEY_F9: _open_load_browser()
			KEY_B: _toggle_build_panel()
			KEY_S: _toggle_settings()
			KEY_I: _toggle_economy_panel()
			KEY_M:
				if _minimap_panel != null:
					_minimap_panel.visible = not _minimap_panel.visible
			KEY_H: _focus_headquarters()
			KEY_Y:
				if _ui_root != null:
					_ui_root.visible = not _ui_root.visible
			KEY_K: _toggle_ai()
			KEY_J: _cycle_ai()
			KEY_P:
				_toggle_selected_production()
			KEY_SPACE:
				_toggle_build_spots()
			KEY_F:
				_toggle_fog()
			KEY_PAUSE: _toggle_pause()
			KEY_EQUAL, KEY_KP_ADD: sim_speed = minf(sim_speed * 2.0, 8.0); _update_labels()
			KEY_MINUS, KEY_KP_SUBTRACT: sim_speed = maxf(sim_speed * 0.5, 0.25); _update_labels()
		return

	if event is InputEventMouseMotion:
		_update_hover()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_update_hover()
		_handle_click()


func _set_mode(m: int) -> void:
	mode = m
	road_start = Vector2i(-1, -1)
	build_filter_bq = -1
	build_window_spot = Vector2i(-1, -1)
	if _flag_menu != null:
		_flag_menu.visible = false
	if _road_menu != null:
		_road_menu.visible = false
	if _build_panel != null:
		_build_panel.visible = false
	_show_category(ui_category)
	_clear_preview()
	if unit_renderer != null:
		unit_renderer.build_preview_id = ""   # Geist-Vorschau nur im Bau-Modus
	_sync_hover_context()
	_update_labels()


func _sync_hover_context() -> void:
	if unit_renderer == null:
		return
	var build_context := mode == MODE_FLAG or mode == MODE_ROAD or mode == MODE_BUILD \
		or (renderer != null and renderer.show_build_spots)
	unit_renderer.show_hover_build_marker = build_context
	unit_renderer.show_harbor_build_marker = (renderer != null and renderer.show_build_spots) or build_harbor


func _update_hover() -> void:
	var n := _pick_node(get_global_mouse_position())
	if n != hover:
		hover = n
		unit_renderer.hover = hover
		if mode == MODE_ROAD and map.in_bounds(road_start.x, road_start.y):
			_update_preview()
		_update_labels()
		# Keine Terrain-Neuzeichnung bei Hover — der Overlay genügt.


func _handle_click() -> void:
	if not map.in_bounds(hover.x, hover.y):
		return
	if renderer.show_build_spots and mode == MODE_SELECT and _handle_build_spot_click():
		return
	# Nur echte Struktur-Änderungen lösen ein (teures) resync + Neuzeichnen aus.
	# Reine Auswahl/Angriff NICHT — das war die Ursache für den Klick-Lag.
	var changed := false
	match mode:
		MODE_SELECT:
			var clicked := state.building_at(hover)
			var road := _road_at(hover) if clicked == null else null
			if clicked == null and state.flag_at(hover) != null \
					and not state.enemy_territory.has(map.idx(hover.x, hover.y)):
				_open_flag_menu(hover)   # eigene Flagge angeklickt → Kontextmenü
			elif road != null and road.owner == 0:
				_open_road_menu(hover)   # eigene Straße angeklickt → Kontextmenü
			else:
				# Gebäude (eigen ODER Gegner) auswählen; Angriff läuft über das
				# kontextabhängige Auswahlfenster (Issue #16).
				selected = clicked
				if clicked != null and clicked.owner == 0 and clicked.is_hq:
					# Wie im Original: Klick aufs eigene HQ öffnet DIREKT die
					# Inventur (Waren + Berufe), kein Zwischenfenster (#10).
					_open_inventory(_storage_flag_for_building(clicked))
				elif clicked != null and clicked.owner == 0 and _storage_flag_for_building(clicked) >= 0:
					# Lagerhaus/Hafen sind Lager UND Gebäude: beide Infofenster zeigen.
					# Beim Hafen steht die Garnison im Gebäudefenster, der Bestand in der Inventur.
					_open_building_window(clicked)
					_open_inventory(_storage_flag_for_building(clicked))
				elif clicked != null:
					_open_building_window(clicked)
				_close_flag_menu()
				_close_road_menu()
		MODE_FLAG:
			changed = state.place_flag(hover.x, hover.y) != null
		MODE_BUILD:
			changed = _place_building_here()
			if changed:
				# Wie im Original: ein Gebäude pro Auswahl. Danach zurück in den
				# Auswahlmodus, statt den Geist weiter am Cursor zu lassen.
				_set_mode(MODE_SELECT)
		MODE_ROAD:
			changed = _handle_road_click()
		MODE_DELETE:
			if selected == state.building_at(hover):
				selected = null
			changed = state.remove_at(hover)
	if changed:
		economy.resync()
		renderer.queue_redraw()


func _handle_build_spot_click() -> bool:
	# Hafenpunkt (#46) ZUERST prüfen — Vorrang vor der Straßen-Flagge: auf einem Hafenpunkt
	# ist NUR der Hafen baubar (das Küsten-Sondergebäude, das compute_bq am Ufer nicht als
	# Bauplatz ausweist). Sonst würde hier eine Flagge gesetzt statt das Hafen-Fenster zu öffnen.
	if state.map.is_harbor_point(hover.x, hover.y) \
			and state._occ(hover.x, hover.y) == WorldState.OBJ_NONE \
			and state.has_building_territory_margin(hover.x, hover.y):
		build_window_spot = hover
		build_filter_bq = -1
		build_harbor = true
		ui_category = "harbor"
		if _build_panel != null:
			_hide_management_panels(_build_panel)
			_build_panel.visible = true
			_position_build_panel_near_node(hover)
		_show_category("harbor")
		_flash(tr("Hafenpunkt gewaehlt: Hafen baubar."))
		return true
	if state.can_place_road_flag(hover.x, hover.y):
		var f := state.place_flag(hover.x, hover.y)
		if f != null:
			economy.resync()
			renderer.queue_redraw()
			_flash(tr("Strassen-Flagge gesetzt."))
		return true
	var bq := state.actual_build_spot_bq(hover.x, hover.y)
	if bq < WorldState.BQ_FLAG:
		return false
	if bq == WorldState.BQ_FLAG:
		var f := state.place_flag(hover.x, hover.y)
		if f != null:
			economy.resync()
			renderer.queue_redraw()
			_flash(tr("Flagge gesetzt."))
		return true
	build_window_spot = hover
	build_filter_bq = bq
	build_harbor = false
	ui_category = _first_category_for_bq(bq)
	if _build_panel != null:
		_hide_management_panels(_build_panel)
		_build_panel.visible = true
		_position_build_panel_near_node(hover)
	_show_category(ui_category)
	_flash(tr("Bauplatz gewaehlt: %s. Im Baufenster Gebaeude waehlen.") % _bq_name(bq))
	return true


func _place_building_here() -> bool:
	return _place_building_at(hover, build_def_id)


func _place_building_at(pos: Vector2i, id: String) -> bool:
	var d := BuildingCatalog.get_def(id)
	if d.is_empty():
		return false
	var size: int = d.get("size", WorldState.BQ_HUT)
	return state.place_building(pos.x, pos.y, size, false, id,
		int(d.get("influence", 0)), true) != null


func _handle_road_click() -> bool:
	if not map.in_bounds(road_start.x, road_start.y):
		if state.flag_at(hover) != null:
			road_start = hover
			unit_renderer.road_start = road_start
		return false  # nur Startflagge gewählt — keine Struktur-Änderung
	var r := state.build_road(road_start, hover)
	# Fähre/Wasserstraße (#46): klappt kein Landweg, aber eine kurze Wasserquerung, dann mit
	# Wasserstraße bauen. Das Boot wird später vom Wasserstraßen-Träger aus dem Lager geholt.
	if r == null and not state.plan_waterway(road_start, hover).is_empty():
		var has_boat := economy.has_boat_near(state.map.idx(road_start.x, road_start.y))
		r = state.build_waterway(road_start, hover)
		if r != null:
			economy.resync()
			_flash(tr("Wasserstrasse gebaut; Traeger holt Boot.") if has_boat else
				tr("Wasserstrasse gebaut; wartet auf Boot aus der Werft."))
	if r != null:
		road_start = r.b
		unit_renderer.road_start = road_start
	_clear_preview()
	return r != null


func _update_preview() -> void:
	var path := state.plan_road(road_start, hover)  # gleiches optimales A* wie der Bau
	if path.is_empty():
		# Kein Landweg → evtl. eine Wasserstraße/Fähre? (#46) Vorschau in Wasserfarbe.
		path = state.plan_waterway(road_start, hover)
	unit_renderer.preview_path = path
	unit_renderer.preview_ok = not path.is_empty()


func _clear_preview() -> void:
	if unit_renderer != null:
		unit_renderer.preview_path = []
		unit_renderer.road_start = road_start


func _pick_node(world_pos: Vector2) -> Vector2i:
	# Höhenkompensierte Näherung: der gerenderte Knoten ist um h*HEIGHT_PER_LEVEL nach
	# OBEN verschoben; world_to_node_approx ignoriert die Höhe und liegt bei hohem
	# Gelände viele Zeilen daneben (#50-Regress). Geschätzte Höhe iterativ einrechnen,
	# danach die kleine Feinsuche (mit echter Höhe) wie gehabt.
	var approx := Grid.world_to_node_approx(world_pos)
	for _i in 4:
		var cx := clampi(approx.x, 0, map.width - 1)
		var cy := clampi(approx.y, 0, map.height - 1)
		var hh := map.get_height(cx, cy)
		var corrected := Grid.world_to_node_approx(world_pos + Vector2(0.0, hh * Grid.HEIGHT_PER_LEVEL))
		if corrected == approx:
			break
		approx = corrected
	var best := Vector2i(-1, -1)
	var best_d := INF
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var x := approx.x + dx
			var y := approx.y + dy
			if not map.in_bounds(x, y):
				continue
			var dd := map.node_world(x, y).distance_to(world_pos)
			if dd < best_d:
				best_d = dd
				best = Vector2i(x, y)
	return best


func _bq_name(bq: int) -> String:
	match bq:
		WorldState.BQ_NOTHING: return "-"
		WorldState.BQ_FLAG:    return tr("Flagge")
		WorldState.BQ_HUT:     return tr("Hütte")
		WorldState.BQ_HOUSE:   return tr("Haus")
		WorldState.BQ_CASTLE:  return tr("Burg")
		WorldState.BQ_MINE:    return tr("Mine")
	return "?"


# --------------------------------------------------------------------------
#  Speichern / Laden  (Struktur + HQ-Lager; Produktionsfortschritt setzt neu auf)
# --------------------------------------------------------------------------

## "Speichern"-Button/Taste: öffnet den Benennen-Dialog (benannte Speicherpunkte).
func _save_game() -> void:
	_open_save_dialog()


## Zurück ins Hauptmenü; ungespeicherte Änderungen vorher bestätigen lassen.
func _back_to_menu() -> void:
	_request_leave("menu")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _loading_layer != null and economy == null:
			_quit_after_loading = true
		elif economy == null:
			get_tree().quit()
		elif _loading_layer == null:
			_request_leave("quit")


func _exit_tree() -> void:
	if _loading_thread != null and _loading_thread.is_started():
		_loading_thread.wait_to_finish()
	get_tree().auto_accept_quit = true


func _save_signature() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(_build_save_data()))
	return digest.finish().hex_encode()


func _request_leave(target: String) -> void:
	if _leave_dialog != null and _leave_dialog.visible:
		return
	_leave_target = target
	if _saved_signature != "" and _saved_signature == _save_signature():
		_finish_leave()
		return
	_paused_before_leave = paused
	paused = true
	if _leave_dialog == null:
		_leave_dialog = ConfirmationDialog.new()
		_leave_dialog.exclusive = true
		_leave_dialog.dialog_hide_on_ok = false
		_leave_dialog.confirmed.connect(_save_and_leave)
		_leave_dialog.canceled.connect(_cancel_leave)
		_leave_dialog.custom_action.connect(func(action: StringName):
			if action == &"discard":
				_finish_leave())
		_leave_dialog.add_button("Nicht speichern", false, "discard")
		add_child(_leave_dialog)
	_leave_dialog.title = tr("Ungespeicherter Fortschritt")
	_leave_dialog.dialog_text = tr("Vor dem Verlassen speichern?")
	_leave_dialog.ok_button_text = tr("Speichern und verlassen")
	_leave_dialog.cancel_button_text = tr("Abbrechen")
	_leave_dialog.popup_centered(Vector2i(500, 160))


func _cancel_leave() -> void:
	paused = _paused_before_leave
	_leave_target = ""


func _save_and_leave() -> void:
	var name := _last_save_name if _last_save_name != "" else "Schnellspeicher"
	if _save_to(SaveManager.slugify(name), name):
		_finish_leave()
	else:
		_leave_dialog.dialog_text = tr("Speichern fehlgeschlagen.")


func _finish_leave() -> void:
	if _leave_target == "quit":
		get_tree().quit()
	else:
		get_tree().change_scene_to_file("res://game/menu.tscn")


## Schnellspeichern (F2): in den zuletzt benutzten Slot, sonst "Schnellspeicher".
func _quick_save() -> void:
	var name := _last_save_name if _last_save_name != "" else tr("Schnellspeicher")
	_save_to(SaveManager.slugify(name), name)


## Baut die komplette Spielstand-Struktur (ohne Datei-IO).
func _build_save_data() -> Dictionary:
	var data := {
		w = map.width, h = map.height,
		map_source = map_source,
		map_seed_text = map_seed_text,
		map_seed_value = map_seed_value,
		map_generator_version = map_generator_version,
		map_type = map_type,
		map_resolved_type = map_resolved_type,
		# Kameraposition/-zoom, damit man nach dem Laden dort weitermacht, wo man war.
		camera_pos = camera.position if camera != null else Vector2.ZERO,
		camera_zoom = camera.zoom if camera != null else Vector2.ONE,
		map_enemy_count = map_enemy_count,
		heights = map.heights, terr_r = map.terr_r, terr_d = map.terr_d,
		objects = map.objects.duplicate(),
		ore_kind = map.ore_kind.duplicate(),
		ore_deposit_kind = map.ore_deposit_kind.duplicate(),
		ore_deposit_amount = map.ore_deposit_amount.duplicate(),
		ore_deposit_found = map.ore_deposit_found.duplicate(),
		fish_stock = map.fish_stock.duplicate(),
		harbor_points = map.harbor_points.duplicate(),  # #46
		tree_stage = map.tree_stage.duplicate(),
		tree_type = map.tree_type.duplicate(),
		stone_stage = map.stone_stage.duplicate(),
		stone_hits_left = map.stone_hits_left.duplicate(),
		field_stage = map.field_stage.duplicate(),
		field_decay = map.field_decay.duplicate(),
		tree_growth = economy.tree_growth_state(),
		field_growth = economy.field_growth_state(),
		decay_fields = economy.decay_fields_state(),
		ships = economy.ships_state(),  # #46: See-Schiffe inkl. Fracht
		buildings = [], flags = [], roads = [],
		hq_stock = economy.total_hq_stock(),
		# Gesamtbevölkerung (Reserve + eingesetzte Träger/Arbeiter), Issue #9: beim
		# Laden verteilt resync() daraus alles neu (Personen laufen wieder vom Lager los).
		hq_people = economy.total_people(),
		soldiers = economy.soldiers,
		soldier_ranks = economy.soldier_ranks.duplicate(),  # Reserve je Rang (#52)
		soldier_marches = economy.soldier_marches_state(),  # #73: Tür-/Rückmärsche
		# Spieler-Regler (Werkzeug-Prioritäten/-Bestellungen, Rekrutierungsrate, #41).
		tool_priority = economy.tool_priority.duplicate(),
		tool_orders = economy.tool_orders.duplicate(),
		recruiting_ratio = economy.recruiting_ratio,
		recruit_accum = economy._recruit_accum,
		# Militär-Regler (#52)
		mil_defense = economy.mil_defense,
		mil_attack = economy.mil_attack,
		occupy_interior = economy.occupy_interior,
		occupy_center = economy.occupy_center,
		occupy_border = economy.occupy_border,
		mines_accept_beer = economy.mines_accept_beer,
		output_via_carrier = economy.output_via_carrier,  # Ausgangsweg (#66)
		distribution = economy.distribution.duplicate(true),  # Warenverteilung (#43)
		transport_order = economy.transport_order.duplicate(),  # Transport-Prioritäten (#43)
		# Bestände der baubaren Lagerhäuser (#31); HQ-Lager steckt in hq_stock.
		extra_storages = economy.extra_storages_state(),
	}
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		data.buildings.append({
			pos = b.pos, size = b.size, flag = b.flag_pos, hq = b.is_hq,
			def = b.def_id, infl = b.influence, build = b.under_construction,
			gar = b.garrison, cap = b.capacity, owner = b.owner,
			ranks = b.ranks.duplicate(),  # Soldaten je Rang (#52)
			coins = b.wants_coins,
		})
	for i in state.flags:
		var f: WorldState.Flag = state.flags[i]
		data.flags.append({ pos = f.pos, owner = f.owner })
	for r in state.roads:
		data.roads.append({
			nodes = r.nodes.duplicate(), a = r.a, b = r.b,
			owner = r.owner, traffic = r.traffic, level = r.level,
			waterway = r.waterway,  # #46
		})
	return data


## Speichert unter einem benannten Slot (überschreibt gleichnamige Slots).
func _save_to(slug: String, name: String) -> bool:
	if SaveManager.write(slug, name, _build_save_data()):
		_last_save_name = name
		_saved_signature = _save_signature()
		_flash(tr("Gespeichert: %s") % name)
		return true
	else:
		_flash(tr("Speichern fehlgeschlagen."))
		return false


## "Laden"-Button/Taste: öffnet den Lade-Browser.
func _load_game() -> void:
	_open_load_browser()


## Schnellladen (F3): jüngsten Spielstand laden.
func _quick_load() -> void:
	var path := SaveManager.latest_path()
	if path == "":
		_flash(tr("Kein Spielstand."))
		return
	_load_with_progress(path)


## Lädt einen Spielstand aus einer Datei (benannter Slot oder alter Einzelstand).
func _load_from(path: String) -> void:
	var data := SaveManager.read_world(path)
	if data.is_empty():
		_flash(tr("Spielstand nicht lesbar."))
		return
	_last_save_name = String(data.get("save_name", _last_save_name))
	_apply_save_data(data)
	_saved_signature = _save_signature()


func _apply_save_data(data: Dictionary) -> void:
	_close_pause_menu()
	selected = null
	paused = false

	map_source = String(data.get("map_source", map_source))
	map_seed_text = String(data.get("map_seed_text", map_seed_text))
	map_seed_value = int(data.get("map_seed_value", map_seed_value))
	map_generator_version = String(data.get("map_generator_version", MapGenerator.MAP_GENERATOR_VERSION))
	map_enemy_count = clampi(int(data.get("map_enemy_count", map_enemy_count)), 0, MAX_ENEMY_COUNT)
	map_type = String(data.get("map_type", map_type))
	map_resolved_type = String(data.get("map_resolved_type", map_type))

	map = MapData.new(int(data.w), int(data.h))
	map.heights = data.heights
	map.terr_r = data.terr_r
	map.terr_d = data.terr_d
	map.objects = data.objects
	map.ore_kind = data.get("ore_kind", {})
	var saved_dep_kind = data.get("ore_deposit_kind", {})
	if saved_dep_kind is Dictionary:
		map.ore_deposit_kind = saved_dep_kind
	var saved_dep_amount = data.get("ore_deposit_amount", {})
	if saved_dep_amount is Dictionary:
		map.ore_deposit_amount = saved_dep_amount
	var saved_dep_found = data.get("ore_deposit_found", {})
	if saved_dep_found is Dictionary:
		map.ore_deposit_found = saved_dep_found
	var saved_fish = data.get("fish_stock", {})
	if saved_fish is Dictionary:
		map.fish_stock = saved_fish
	var saved_harbor = data.get("harbor_points", {})  # #46
	if saved_harbor is Dictionary:
		map.harbor_points = saved_harbor
	var saved_tree_stage = data.get("tree_stage", {})
	if saved_tree_stage is Dictionary:
		map.tree_stage = saved_tree_stage
	var saved_tree_type = data.get("tree_type", {})
	if saved_tree_type is Dictionary:
		map.tree_type = saved_tree_type
	var saved_stone_stage = data.get("stone_stage", {})
	if saved_stone_stage is Dictionary:
		map.stone_stage = saved_stone_stage
	var saved_stone_hits_left = data.get("stone_hits_left", {})
	if saved_stone_hits_left is Dictionary:
		map.stone_hits_left = saved_stone_hits_left
	var saved_field_stage = data.get("field_stage", {})
	if saved_field_stage is Dictionary:
		map.field_stage = saved_field_stage
	var saved_field_decay = data.get("field_decay", {})
	if saved_field_decay is Dictionary and not saved_field_decay.is_empty():
		map.field_decay = saved_field_decay
	elif data.get("field_cut", {}) is Dictionary:
		# Rückwärtskompat: altes Stoppelfeld-Flag → CUT-Deko.
		for k in data.get("field_cut", {}):
			map.field_decay[int(k)] = MapData.FIELD_DECAY_CUT
	state = WorldState.new(map)

	for fp in data.flags:
		if fp is Dictionary:
			var pos: Vector2i = fp.pos
			state.ensure_flag(pos.x, pos.y, int(fp.get("owner", 0)))
		else:
			state.place_flag(fp.x, fp.y)
	for bd in data.buildings:
		var bb := WorldState.Building.new()
		bb.pos = bd.pos; bb.size = bd.size; bb.flag_pos = bd.flag
		bb.is_hq = bd.hq; bb.def_id = bd.def; bb.influence = bd.infl
		bb.under_construction = bd.build
		bb.garrison = bd.get("gar", 0); bb.capacity = bd.get("cap", 0)
		bb.owner = bd.get("owner", 0)
		var saved_ranks = bd.get("ranks", null)  # Soldaten je Rang (#52)
		if saved_ranks is Array and (saved_ranks as Array).size() == 5:
			for ri in 5:
				bb.ranks[ri] = int(saved_ranks[ri])
		bb.wants_coins = bool(bd.get("coins", true))
		var i := map.idx(bb.pos.x, bb.pos.y)
		state.buildings[i] = bb
		state.occupied[i] = WorldState.OBJ_BUILDING
	for rd in data.roads:
		var rr := WorldState.Road.new()
		rr.nodes.assign(rd.nodes); rr.a = rd.a; rr.b = rd.b
		rr.owner = int(rd.get("owner", 0))
		rr.traffic = int(rd.get("traffic", 0))
		rr.level = int(rd.get("level", WorldState.ROAD_DIRT))
		rr.waterway = bool(rd.get("waterway", false))  # #46
		for k in range(1, rr.nodes.size() - 1):
			state.occupied[map.idx(rr.nodes[k].x, rr.nodes[k].y)] = WorldState.OBJ_ROAD
		state.roads.append(rr)
	state.invalidate_routes()  # geladene Straßen umgehen build_road → Cache verwerfen (#30)

	# Extension-Knoten großer Gebäude (Burg/HQ) erst nach allen echten Objekten
	# reservieren, damit nichts überschrieben wird.
	for bi in state.buildings:
		state.reserve_building_extensions(state.buildings[bi])

	economy = Economy.new(state)
	economy._hq_inited = true
	economy.hq_stock = data.hq_stock
	# Personen-Inventar (S2-Lagermodell, Issue #9). Gespeichert ist die GESAMT-
	# bevölkerung; resync() unten setzt davon die eingesetzten Träger/Arbeiter wieder
	# ab. Alt-Spielstände ohne Sektion bekommen die Standard-Startpersonen.
	economy.hq_people = data.get("hq_people", Tuning.hq_start_people())
	economy.soldiers = int(data.get("soldiers", 0))
	# Reserve-Ränge (#52); ältere Saves ohne Sektion → alle als Gefreite.
	var sr = data.get("soldier_ranks", null)
	if sr is Array and (sr as Array).size() == 5:
		for ri in 5:
			economy.soldier_ranks[ri] = int(sr[ri])
	else:
		economy.soldier_ranks = [economy.soldiers, 0, 0, 0, 0]
	# Spieler-Regler zurückspielen (Defaults stehen schon aus _init_settings, #41).
	var tp = data.get("tool_priority", null)
	if tp is Dictionary and not (tp as Dictionary).is_empty():
		economy.tool_priority = tp
	var to = data.get("tool_orders", null)
	if to is Dictionary:
		economy.tool_orders = to
	economy.recruiting_ratio = clampi(int(data.get("recruiting_ratio", economy.recruiting_ratio)), 0, 10)
	economy._recruit_accum = int(data.get("recruit_accum", 0))
	# Militär-Regler (#52); ältere Saves ohne diese Schlüssel behalten die Defaults.
	economy.set_mil_defense(int(data.get("mil_defense", economy.mil_defense)))
	economy.set_mil_attack(int(data.get("mil_attack", economy.mil_attack)))
	economy.set_occupy_interior(int(data.get("occupy_interior", economy.occupy_interior)))
	economy.set_occupy_center(int(data.get("occupy_center", economy.occupy_center)))
	economy.set_occupy_border(int(data.get("occupy_border", economy.occupy_border)))
	economy.mines_accept_beer = bool(data.get("mines_accept_beer", false))
	economy.output_via_carrier = bool(data.get("output_via_carrier", false))  # Ausgangsweg (#66)
	var dist = data.get("distribution", null)
	if dist is Dictionary and not (dist as Dictionary).is_empty():
		economy.distribution = dist  # Warenverteilung (#43); sonst bleiben die Defaults
	var torder = data.get("transport_order", null)
	if torder is Array and not (torder as Array).is_empty():
		# Vollständigkeit absichern: fehlende Waren hinten ergänzen (vorwärtskompatibel).
		var ord: Array = []
		for g in torder:
			if int(g) >= 0 and int(g) < Goods.COUNT and not ord.has(int(g)):
				ord.append(int(g))
		for g in range(Goods.COUNT):
			if not ord.has(g):
				ord.append(g)
		economy.transport_order = ord
	var tree_growth = data.get("tree_growth", {})
	if tree_growth is Dictionary:
		economy.restore_tree_growth(tree_growth)
	var field_growth = data.get("field_growth", {})
	if field_growth is Dictionary:
		economy.restore_field_growth(field_growth)
	var decay_fields = data.get("decay_fields", data.get("cut_fields", {}))
	if decay_fields is Dictionary:
		economy.restore_decay_fields(decay_fields)
	_wire_world()
	_apply_ai()
	_apply_start_options()
	economy.resync()
	# Lagerhaus-Bestände (#31) zurückspielen — erst nach resync(), das die Lager aus
	# den geladenen Gebäuden anlegt. Alt-Spielstände ohne Sektion bleiben unberührt.
	var extra_storages = data.get("extra_storages", [])
	if extra_storages is Array:
		economy.restore_extra_storages(extra_storages)
	# See-Schiffe (#46) nach den Lagern zurückspielen (Fracht/Heimathafen referenzieren sie).
	economy.restore_ships(data.get("ships", []))
	economy.restore_soldier_marches(data.get("soldier_marches", []))
	# Geladene Gebäude/Straßen werden direkt erzeugt (umgehen das inkrementelle
	# Aufdecken) — daher hier einmalig die Sichtbarkeit voll aufbauen (Issue #30).
	state.recompute_visibility()
	_apply_dev_world_overrides()
	# Kamera dorthin zurück, wo gespeichert wurde (sonst Start oben links). Alt-Spielstände
	# ohne Sektion: aufs HQ zentrieren statt 0,0.
	if camera != null:
		if data.has("camera_pos"):
			camera.position = data.camera_pos
			camera.zoom = data.get("camera_zoom", camera.zoom)
		else:
			var hq := _owner_hq_pos(0)
			if hq.x >= 0:
				camera.position = map.node_world(hq.x, hq.y)
	renderer.queue_redraw()
	var loaded_name := String(data.get("save_name", ""))
	_flash(tr("Geladen: %s") % loaded_name if loaded_name != "" else tr("Geladen."))


# --------------------------------------------------------------------------
#  Speichern/Laden-UI: benannte Speicherpunkte (Dialog + Browser)
# --------------------------------------------------------------------------

func _ensure_saveload_panel() -> void:
	if _saveload_panel != null:
		return
	_saveload_panel = _floating_panel(Vector2(0.5, 0.5), Vector2(-200, -190), Vector2(200, 190))
	_saveload_panel.visible = false
	var box := _add_window_chrome(_saveload_panel, tr("Speichern / Laden"), _close_saveload)
	_saveload_body = VBoxContainer.new()
	_saveload_body.add_theme_constant_override("separation", roundi(6.0 * UISkin.ui_scale()))
	_saveload_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_saveload_body)


func _close_saveload() -> void:
	if _saveload_panel != null:
		_saveload_panel.visible = false


func _clear_saveload_body() -> void:
	for c in _saveload_body.get_children():
		c.queue_free()


## Speichern-Dialog: Namensfeld + Liste vorhandener Slots (anklicken = überschreiben).
func _open_save_dialog() -> void:
	_ensure_saveload_panel()
	_saveload_panel.visible = true
	_saveload_panel.move_to_front()
	_clear_saveload_body()

	var caption := Label.new()
	caption.text = tr("Name des Speicherpunkts:")
	UISkin.apply_label(caption, true, 12)
	_saveload_body.add_child(caption)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_saveload_body.add_child(row)
	_saveload_name_edit = LineEdit.new()
	_saveload_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saveload_name_edit.text = _last_save_name if _last_save_name != "" else _default_save_name()
	_saveload_name_edit.add_theme_font_size_override("font_size", maxi(9, roundi(12.0 * UISkin.ui_scale())))
	_saveload_name_edit.text_submitted.connect(func(_t): _confirm_save())
	row.add_child(_saveload_name_edit)
	var save_btn := _tbutton(row, tr("Speichern"), _confirm_save)
	save_btn.tooltip_text = tr("Unter diesem Namen speichern (überschreibt gleichnamigen Slot)")

	var saves := SaveManager.list_saves()
	if saves.size() > 0:
		var hint := Label.new()
		hint.text = tr("oder vorhandenen Slot überschreiben:")
		UISkin.apply_label(hint, true, 11)
		_saveload_body.add_child(hint)
		_add_saves_list(saves, false)


## Lade-Browser: Liste aller Spielstände mit Laden/Löschen.
func _open_load_browser() -> void:
	_ensure_saveload_panel()
	_saveload_panel.visible = true
	_saveload_panel.move_to_front()
	_clear_saveload_body()

	var caption := Label.new()
	caption.text = tr("Spielstand laden:")
	UISkin.apply_label(caption, true, 12)
	_saveload_body.add_child(caption)

	var saves := SaveManager.list_saves()
	if saves.is_empty():
		var none := Label.new()
		none.text = tr("Keine Spielstände vorhanden.")
		UISkin.apply_label(none, true, 11)
		_saveload_body.add_child(none)
		return
	_add_saves_list(saves, true)


## Baut die scrollbare Liste der Spielstände. with_delete=true zeigt Lösch-Buttons.
func _add_saves_list(saves: Array, with_delete: bool) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 200) * UISkin.ui_scale()
	_saveload_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", roundi(3.0 * UISkin.ui_scale()))
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	for entry in saves:
		var e: Dictionary = entry
		var rowc := HBoxContainer.new()
		rowc.add_theme_constant_override("separation", 4)
		rowc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(rowc)
		var label := "%s   (%s, %s)" % [
			String(e.get("name", "?")), String(e.get("size", "?")),
			SaveManager.format_date(int(e.get("saved_at", 0)))]
		var pick := Button.new()
		pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pick.text = label
		UISkin.apply_button(pick)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.clip_text = true
		var path := String(e.get("path", ""))
		var name := String(e.get("name", ""))
		if with_delete:
			pick.pressed.connect(func(): _close_saveload(); _load_with_progress(path))
		else:
			# Im Speichern-Dialog: Klick übernimmt den Namen ins Feld (Überschreiben).
			pick.pressed.connect(func(): _saveload_name_edit.text = name)
		rowc.add_child(pick)
		var del := _tbutton(rowc, "X", _delete_save.bind(String(e.get("slug", "")), bool(e.get("legacy", false))))
		del.tooltip_text = tr("Diesen Spielstand löschen")


func _confirm_save() -> void:
	var name := _saveload_name_edit.text.strip_edges()
	if name == "":
		name = _default_save_name()
	_save_to(SaveManager.slugify(name), name)
	_close_saveload()


func _delete_save(slug: String, legacy: bool) -> void:
	if legacy:
		if FileAccess.file_exists(SaveManager.LEGACY_PATH):
			DirAccess.remove_absolute(SaveManager.LEGACY_PATH)
	else:
		SaveManager.delete(slug)
	# Liste neu aufbauen (im aktuellen Modus bleiben).
	if _saveload_panel != null and _saveload_panel.visible:
		_open_load_browser()


func _default_save_name() -> String:
	var dt := Time.get_datetime_dict_from_system()
	return tr("Spielstand %02d.%02d %02d:%02d") % [dt.day, dt.month, dt.hour, dt.minute]


func _flash(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.visible = true
	_toast_t = 3.0
