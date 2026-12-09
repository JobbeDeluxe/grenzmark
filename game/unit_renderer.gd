class_name UnitRenderer
extends Node2D

## DYNAMISCHE Ebene (pro Frame): bewegte Träger & Arbeiter, wartende Waren,
## sowie Hover-Marker und Straßen-Vorschau. Günstig zu zeichnen, deshalb stört
## das Neuzeichnen die Bedienung nicht (anders als die Terrain-Ebene).

var economy: Economy
var state: WorldState

# Von World gesetzt:
var hover := Vector2i(-1, -1)
var road_start := Vector2i(-1, -1)
var preview_path: Array[Vector2i] = []
var preview_ok := false
var build_preview_id := ""   # im Bau-Modus: Geist dieses Gebäudes am Mauszeiger
var show_hover_build_marker := false # Bauplatz-Badge nur in explizitem Baukontext
var show_harbor_build_marker := false # Hafen-Sonderbadge nur in der Bauhilfe/Harbor-Auswahl
var _anim_time := 0.0
var _font: Font = ThemeDB.fallback_font


func setup(eco: Economy) -> void:
	economy = eco
	state = eco.state
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


## Einheit zeichnen: gerichtetes Sprite-Sheet, vorhandene Einzelpose oder Platzhalter.
func _unit(kind: String, p: Vector2, facing: Vector2, owner := 0, carrying := -1) -> void:
	_unit_scaled(kind, p, facing, owner, carrying, GameTheme.unit_size())


func _unit_scaled(kind: String, p: Vector2, facing: Vector2, owner := 0,
		carrying := -1, target_h := 18.0) -> void:
	if kind == "carrier" and _draw_land_carrier(p, facing, owner, carrying, target_h):
		return
	var tex := GameTheme.unit_texture(kind, owner)
	var still := tex == null
	if still:
		tex = GameTheme.unit_texture(kind + "_still", owner)
	if tex == null:
		_figure(p, GameTheme.player_color(owner), carrying)
		return
	var cols := 1 if still else GameTheme.ANIM_FRAMES
	var rows := 1 if still else GameTheme.ANIM_DIRS
	var cw := float(tex.get_width()) / cols    # Zellengröße im Sheet
	var ch := float(tex.get_height()) / rows
	# Auf Ziel-Höhe skalieren (Config), damit große PNGs nicht riesig wirken.
	var sc := target_h / maxf(ch, 1.0)
	var dw := cw * sc
	var dh := ch * sc
	var moving := facing.length() > 0.01
	if still:
		var bob := absf(sin(_anim_time * 9.0)) * 0.7 if moving else 0.0
		var flip := -1.0 if facing.x < -0.01 else 1.0
		draw_set_transform(p - Vector2(0, bob), 0.0, Vector2(flip, 1))
		draw_texture_rect(tex, Rect2(-dw * 0.5, -dh, dw, dh), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var diri := _dir6(facing) if moving else 2
		var frame := (int(_anim_time * 7.0) % cols) if moving else 0
		var region := Rect2(frame * cw, diri * ch, cw, ch)
		draw_texture_rect_region(tex, Rect2(p.x - dw * 0.5, p.y - dh, dw, dh), region)
	if carrying >= 0:
		var gt := GameTheme.good_texture(carrying)
		if gt != null:
			draw_texture_rect(gt, Rect2(p.x - 5.0, p.y - dh - 8.0, 10.0, 10.0), false)
		else:
			draw_rect(Rect2(p.x - 2.0, p.y - dh - 6.0, 4.0, 4.0), GameTheme.good_color(carrying))


## Lauf- und Wartephasen des Landträgers sind separate Sheets. Die Fracht folgt
## dem Simulationszustand und liegt an der Hand in Blickrichtung.
func _draw_land_carrier(p: Vector2, facing: Vector2, owner: int, carrying: int, target_h: float) -> bool:
	var tex := GameTheme.carrier_walk_texture(owner)
	var columns := GameTheme.carrier_walk_frames()
	if not _carrier_sheet_fits(tex, columns):
		return false
	var direction := _dir6(facing)
	var frame := 0
	var height := target_h
	if facing.length_squared() > 0.0001:
		# Ein kompletter Schrittzyklus dauert unabhängig von der Anzahl Bilder gleich lang.
		frame = int(_anim_time * columns * 1.75) % columns
	else:
		var idle := GameTheme.unit_texture("carrier_idle", owner)
		if _carrier_sheet_fits(idle, 4):
			tex = idle
			columns = 4
			height *= 1.1 # Platz über dem Kopf für die Streckbewegung.
			if carrying < 0:
				frame = _carrier_idle_frame(_anim_time + p.x * 0.025 + p.y * 0.019)
	var cell := tex.get_size() / Vector2(columns, GameTheme.ANIM_DIRS)
	var width := height * cell.x / cell.y
	var source := Rect2(Vector2(frame, direction) * cell, cell)
	draw_texture_rect_region(tex, Rect2(p - Vector2(width * 0.5, height), Vector2(width, height)), source)
	if carrying >= 0:
		_draw_carrier_cargo(p, direction, carrying, target_h)
	return true


func _carrier_sheet_fits(tex: Texture2D, columns: int) -> bool:
	return tex != null and tex.get_width() > 0 and tex.get_height() > 0 \
		and tex.get_width() % columns == 0 and tex.get_height() % GameTheme.ANIM_DIRS == 0


func _carrier_idle_frame(time: float) -> int:
	var phase := fposmod(time, 6.0)
	# Nach einer kurzen Ruhepause folgen Umschauen, Strecken und Arme senken.
	return clampi(1 + floori((phase - 4.35) / 0.55), 0, 3)


func _draw_carrier_cargo(p: Vector2, direction: int, good: int, height: float) -> void:
	var side := 1.0 if direction < 3 else -1.0
	var level: float = [0.65, 0.55, 0.49, 0.49, 0.55, 0.65][direction]
	var center := p + Vector2(0.25 * side, -level) * height
	var cargo := GameTheme.carrier_cargo_texture(good)
	if cargo == null:
		draw_rect(Rect2(center - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), GameTheme.good_color(good))
		return
	var size := cargo.get_size()
	size *= height * 0.52 / maxf(size.x, size.y)
	draw_texture_rect(cargo, Rect2(center - size * 0.5, size), false)


## Richtungsindex 0..5: NE, E, SE, SW, W, NW.
func _dir6(v: Vector2) -> int:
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


func _sheet_region(tex: Texture2D, facing: Vector2, frame: int) -> Rect2:
	var cols := GameTheme.ANIM_FRAMES
	var rows := GameTheme.ANIM_DIRS
	var cw := float(tex.get_width()) / cols
	var ch := float(tex.get_height()) / rows
	var diri := _dir6(facing)
	var f := clampi(frame, 0, cols - 1)
	return Rect2(f * cw, diri * ch, cw, ch)


func _draw_vehicle_sheet(tex: Texture2D, p: Vector2, facing: Vector2, sz: Vector2) -> void:
	if tex == null:
		return
	var frame := int(_anim_time * 5.0) % GameTheme.ANIM_FRAMES
	var region := _sheet_region(tex, facing, frame)
	draw_texture_rect_region(tex, Rect2(p.x - sz.x * 0.5, p.y - sz.y * 0.5, sz.x, sz.y), region)


func _draw_vehicle_sheet_grow(tex: Texture2D, p: Vector2, facing: Vector2, sz: Vector2,
		frac: float) -> void:
	if tex == null:
		return
	var f := clampf(frac, 0.0, 1.0)
	if f <= 0.0:
		return
	var frame := int(_anim_time * 5.0) % GameTheme.ANIM_FRAMES
	var region := _sheet_region(tex, facing, frame)
	var vis := sz.y * f
	region.position.y += region.size.y * (1.0 - f)
	region.size.y *= f
	draw_texture_rect_region(tex, Rect2(p.x - sz.x * 0.5, p.y + sz.y * 0.5 - vis, sz.x, vis), region)


var _occluders: Array = []   # Gebäude/Bäume mit Sprite (für Y-Occlusion); gecacht
var _occ_dirty := true        # neu aufbauen? (von World bei Karten-Änderung gesetzt)

const BUILDING_SIDE_CLEAR_DEPTH := 22.0
const BUILDING_RIGHT_OCCLUSION_MAX := 30.0
const BUILDING_RIGHT_OCCLUSION_FACTOR := 0.32
const BUILDING_RIGHT_DEPTH_SLOPE := 0.85


## Von World aufgerufen, wenn sich die statische Karte ändert (Bau/Abriss/Baum).
func invalidate_occluders() -> void:
	_occ_dirty = true


func _draw() -> void:
	if economy == null:
		return
	if _occ_dirty:
		_occ_dirty = false
		_collect_occluders()
	_draw_preview()
	_draw_goods()
	_draw_construction()
	_draw_shipyard_progress()
	_draw_carriers()
	_draw_workers()
	_draw_marchers()
	_draw_strays()
	# See-Schiffe zeichnet jetzt der map_renderer (im y-Pass HINTER den Ufer-Gebäuden, #46).
	# Tür-Träger zuletzt → IMMER im Vordergrund (läuft technisch vor dem Gebäude).
	_draw_house_carrier()
	_draw_build_preview()
	_draw_hover()


## Alle Sprites sammeln, die Einheiten verdecken können (fertige Gebäude + Bäume).
## Eine Einheit wird verdeckt, wenn ihr Fußpunkt HINTER dem Sprite-Fuß liegt
## (kleineres y) und sie im Sprite-Rechteck steht. Läuft sie davor (größeres y),
## bleibt sie sichtbar — wie bei Straßen, die hinter Gebäuden verschwinden.
func _collect_occluders() -> void:
	_occluders.clear()
	var map := state.map
	for i in state.buildings:
		var b: WorldState.Building = state.buildings[i]
		if b.under_construction:
			continue
		var tex := GameTheme.building_texture(b.def_id, b.owner)
		if tex == null:
			continue
		var node := map.node_world(b.pos.x, b.pos.y)
		var basep := node + GameTheme.building_offset(b.def_id)
		var sc := GameTheme.texture_scale()
		if b.is_hq:
			sc *= GameTheme.hq_scale()
		var sz := GameTheme.building_dims(b.size, b.def_id).x * sc
		_occluders.append({
			base = basep,
			foot = node,   # Bodenknoten OHNE building_offset → Tiefen-/Seiten-Anker (#39)
			tex = tex,
			w = sz,
			h = sz,
			kind = "building",
			right_core = minf(sz * BUILDING_RIGHT_OCCLUSION_FACTOR, BUILDING_RIGHT_OCCLUSION_MAX),
			clear_depth = BUILDING_SIDE_CLEAR_DEPTH,
		})
	for i in map.objects:
		if int(map.objects[i]) != MapData.MO_TREE:
			continue
		var x := int(i) % map.width
		var y := int(i) / map.width
		var spr := GameTheme.tree_sprite(map.tree_type_name(map.tree_type_at(x, y)),
			map.tree_stage_at(x, y))
		if spr.tex == null:
			continue
		var sz2: Vector2 = spr.size
		_occluders.append({ base = map.node_world(x, y), tex = spr.tex, w = sz2.x, h = sz2.y })
	# Flaggen sind ebenfalls Okkluder: ein Arbeiter/Träger HINTER einer (Gebäude-)Flagge
	# muss von ihr verdeckt werden — sonst „läuft" er über die Flagge.
	var flag_sz := GameTheme.flag_draw_size()
	for i in state.flags:
		var f: WorldState.Flag = state.flags[i]
		var ftex := GameTheme.flag_texture(f.owner)
		if ftex == null:
			continue
		_occluders.append({ base = map.node_world(f.pos.x, f.pos.y), tex = ftex,
			w = flag_sz.x, h = flag_sz.y })
	# Hinten -> vorne sortieren, damit beim Neuzeichnen ueberlappende Okkluder
	# (z. B. zwei dicht stehende Baeume) ihre korrekte Tiefenreihenfolge behalten.
	_occluders.sort_custom(func(a, b): return a.base.y < b.base.y)


## Verdeckt die Einheit an [param p], indem davorliegende Okkluder erneut über sie
## gezeichnet werden (opake Pixel verdecken, transparente lassen sie durchscheinen).
func _occlude(p: Vector2, exclude_foot := Vector2.INF) -> void:
	# Bounding-Box der Einheit (Sprite-Hoehe + getragene Ware darueber).
	var us := GameTheme.unit_size()
	_occlude_box(p.y, p.x - us * 0.7, p.y - us - 18.0, p.x + us * 0.7, p.y + 3.0, exclude_foot)


## Zeichnet alle Okkluder, die VOR der Bezugslinie [param ref_y] stehen (größeres y),
## beschnitten auf das Rechteck [left,top]..[right,bottom] erneut darüber. Das Beschneiden
## verhindert, dass z. B. ein Baum in voller Größe über benachbarte Sprites „überspillt".
func _occlude_box(ref_y: float, left: float, top: float, right: float, bottom: float,
		exclude_foot := Vector2.INF) -> void:
	for o in _occluders:
		# Tiefenanker = BODENKNOTEN (foot), nicht die optisch weit nach unten reichende
		# Sprite-Unterkante (base): Ein Haus reicht als Sprite tief unter seinen Standknoten;
		# mit base.y verdeckte es Einheiten, die sichtbar DAVOR stehen (Arbeiter vor dem
		# eigenen Haus, #64-Folge). Bäume/Flaggen haben kein foot → base (Sprite = Stand).
		var anchor_y: float = o.get("foot", o.base).y
		if anchor_y <= ref_y:
			continue  # Okkluder steht hinter/neben → Objekt bleibt davor
		# Eigenes Gebäude ausschließen (#64): Tür-Träger läuft vor seinem HQ aus der Tür,
		# soll also nicht vom eigenen HQ verdeckt werden — wohl aber von ANDEREN Gebäuden.
		if exclude_foot != Vector2.INF:
			var ofoot: Vector2 = o.get("foot", o.base)
			if ofoot.distance_to(exclude_foot) < 1.0:
				continue
		if _is_building_side_lane_clear(o, ref_y, (left + right) * 0.5):
			continue
		var ox: float = o.base.x - o.w * 0.5
		var oy: float = o.base.y - o.h
		var ow: float = o.w
		var oh: float = o.h
		var ix0 := maxf(ox, left)
		var iy0 := maxf(oy, top)
		var ix1 := minf(ox + ow, right)
		var iy1 := minf(oy + oh, bottom)
		if ix1 <= ix0 or iy1 <= iy0:
			continue
		# Nur den passenden Textur-Ausschnitt zeichnen, damit nichts ueberspillt.
		var tw := float(o.tex.get_width())
		var th := float(o.tex.get_height())
		var rx := (ix0 - ox) / ow * tw
		var ry := (iy0 - oy) / oh * th
		var rw := (ix1 - ix0) / ow * tw
		var rh := (iy1 - iy0) / oh * th
		draw_texture_rect_region(o.tex, Rect2(ix0, iy0, ix1 - ix0, iy1 - iy0),
			Rect2(rx, ry, rw, rh))


func _is_building_side_lane_clear(o: Dictionary, ref_y: float, center_x: float) -> bool:
	if String(o.get("kind", "")) != "building":
		return false
	# Anker ist der BODENKNOTEN (ohne building_offset), nicht das optisch nach
	# rechts/unten verschobene Sprite. Sonst schiebt ein versetztes Sprite (HQ:
	# +20/+22) seine Okklusion künstlich über die östliche Straße und verschluckt
	# dort laufende Träger (#39). Für Gebäude ohne Offset ist foot == base.
	var foot: Vector2 = o.get("foot", o.base)
	var depth := foot.y - ref_y
	if depth > float(o.get("clear_depth", 0.0)):
		return false
	var side_x := foot.x + float(o.get("right_core", 999999.0)) \
		+ depth * BUILDING_RIGHT_DEPTH_SLOPE
	return center_x > side_x


## Geist-Vorschau des gewählten Gebäudes am Mauszeiger (Stufe 8):
## grün = baubar / rot = nicht baubar, plus Eingangsflagge und kurzer Eingangsweg.
func _draw_build_preview() -> void:
	if build_preview_id == "" or not state.map.in_bounds(hover.x, hover.y):
		return
	var d := BuildingCatalog.get_def(build_preview_id)
	if d.is_empty():
		return
	var size: int = d.get("size", WorldState.BQ_HUT)
	var ok := state.can_place_building(hover.x, hover.y, size, 0,
		int(d.get("influence", 0)))
	var p := state.map.node_world(hover.x, hover.y) + GameTheme.building_offset(build_preview_id)
	var tint := Color(0.45, 1.0, 0.45, 0.55) if ok else Color(1.0, 0.4, 0.4, 0.55)
	var tex := GameTheme.building_texture(build_preview_id)
	if tex != null:
		var sz := _bld_dims(size, build_preview_id).x * GameTheme.texture_scale()
		draw_texture_rect(tex, Rect2(p.x - sz * 0.5, p.y - sz, sz, sz), false, tint)
	else:
		var base := _bld_dims(size, build_preview_id)
		draw_rect(Rect2(p.x - base.x * 0.5, p.y - base.y, base.x, base.y), tint)
	# Eingangsflagge am SE-Nachbarn + kurzer Eingangsweg (wie im fertigen Bau).
	var fl := state.map.neighbor(hover.x, hover.y, Grid.SE)
	if state.map.in_bounds(fl.x, fl.y):
		var fp := state.map.node_world(fl.x, fl.y)
		draw_line(fp, p, Color(1, 1, 1, 0.35), 1.5)
		draw_circle(fp, 3.0, Color(0.95, 0.85, 0.2, 0.7))
	# Markierung am Bauknoten: grün (geht) / rot (geht nicht).
	var mark := Color(0.2, 0.95, 0.2, 0.9) if ok else Color(0.95, 0.2, 0.2, 0.9)
	draw_circle(state.map.node_world(hover.x, hover.y), 5.0, mark)


func _draw_house_carrier() -> void:
	var h: Economy.HouseCarrier = economy.hq_house
	if h == null or economy.hq_idx < 0:
		return
	if h.state == Economy.H_IDLE:
		return  # wartet im HQ → nicht zeichnen (erscheint erst beim Tragen)
	var hqpos := economy.hq_building_pos()
	var flagpos := economy.hq_flag_node()
	if hqpos.x < 0 or flagpos.x < 0:
		return
	var door := state.map.node_world(hqpos.x, hqpos.y) + GameTheme.entrance_offset("hq")
	var flag := state.map.node_world(flagpos.x, flagpos.y)
	var p := door.lerp(flag, clampf(h.t, 0.0, 1.0))
	var facing := (flag - door) if (h.state == Economy.H_OUT or h.state == Economy.H_FETCH) else (door - flag)
	var carry := h.carrying.type if h.carrying != null else -1
	_unit("carrier", p, facing, 0, carry)
	# Vor dem EIGENEN HQ sichtbar (aus der Tür), aber von anderen davor gebauten
	# Gebäuden korrekt verdeckt (#64).
	_occlude(p, state.map.node_world(hqpos.x, hqpos.y))


## Kleine Menschen-Figur (Körper + Kopf + Schatten).
func _figure(p: Vector2, body: Color, carrying := -1) -> void:
	draw_circle(p + Vector2(0, 1), 3.2, Color(0, 0, 0, 0.22))
	draw_rect(Rect2(p.x - 2.0, p.y - 6.0, 4.0, 6.0), body)
	draw_circle(p + Vector2(0, -7.0), 2.2, Color(0.95, 0.82, 0.62))
	if carrying >= 0:
		var tex := GameTheme.good_texture(carrying)
		if tex != null:
			draw_texture_rect(tex, Rect2(p.x - 5.0, p.y - 16.0, 10.0, 10.0), false)
		else:
			draw_rect(Rect2(p.x - 2.0, p.y - 12.0, 4.0, 4.0), GameTheme.good_color(carrying))


func _draw_construction() -> void:
	for i in economy.bstates:
		var bs: Economy.BState = economy.bstates[i]
		if not bs.is_construction:
			continue
		var def_id: String = bs.bld.def_id
		var ground := state.map.node_world(bs.bld.pos.x, bs.bld.pos.y)
		var p := ground + GameTheme.building_offset(def_id)
		var base := _bld_dims(bs.bld.size, def_id)
		var sz := base.x * GameTheme.texture_scale()
		var fin := GameTheme.building_texture(def_id, bs.bld.owner)  # fertiges Gebäude (Stufe 2)
		var stage1 := GameTheme.construction_stage1_texture(def_id)  # Holzbau (Stufe 1)
		var info := economy.construct_stage_info(bs)
		var overall: float = info.overall

		# Planierphase (#49): Statt des (noch nicht begonnenen) Gebäudes eine sichtbare
		# „Baustelle wird eingeebnet"-Markierung zeichnen, damit man sieht, dass hier erst
		# planiert werden muss. Der Planierer laeuft punktweise darum herum (Figur unten).
		if bs.planing:
			_draw_planing_site(ground)
			if economy.has_build_figure(bs):
				var wp := economy.build_figure_world(bs)
				_unit("planer", wp, economy.build_figure_facing(bs), bs.bld.owner)
				_occlude(wp)  # hinter davorstehenden Gebäuden (z. B. HQ) verdecken (#64)
			continue

		if stage1 != null:
			# ZWEI STUFEN: erst Holzkonstruktion, dann fertiger Bau (Stein) darüber.
			if int(info.stage) == 1:
				_grow_tex(stage1, p, sz, maxf(float(info.stage_frac), 0.02))
			else:
				draw_texture_rect(stage1, Rect2(p.x - sz * 0.5, p.y - sz, sz, sz), false)
				if float(info.stage_frac) > 0.02:
					_grow_finished(p, base, sz, fin, def_id, float(info.stage_frac))
		else:
			# EINE STUFE: alles ins fertige PNG aufteilen (wie bisher).
			if overall > 0.02:
				_grow_finished(p, base, sz, fin, def_id, overall)

		# Baustelle liegt auf der dynamischen Ebene über allem — davorstehende Bäume
		# müssen sie verdecken (sonst überdeckt das wachsende Gebäude die Bäume).
		var foot := state.map.node_world(bs.bld.pos.x, bs.bld.pos.y).y
		_occlude_box(foot, p.x - sz * 0.6, p.y - sz, p.x + sz * 0.6, p.y + 4.0)

		# Fortschrittsbalken
		var w := 22.0
		var bar := Vector2(p.x - w * 0.5, p.y - 34)
		draw_rect(Rect2(bar, Vector2(w, 4)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar, Vector2(w * overall, 4)), Color(0.4, 0.85, 0.4))

		# Bauarbeiter sichtbar an der Baustelle (S2: die ganze Bauzeit über, nicht nur
		# auf dem Anmarsch) — solange die Baustelle besetzt ist.
		if economy.has_build_figure(bs):
			var wp := economy.build_figure_world(bs)
			_unit("builder", wp, economy.build_figure_facing(bs), bs.bld.owner)
			_occlude(wp)  # hinter davorstehenden Gebäuden (z. B. HQ) verdecken (#64)


## Markierung einer noch zu planierenden Haus-/Burg-Baustelle (#49/#65): flaches
## Planierkreuz am Boden. Solange diese sichtbar ist, kommt erst der Planierer,
## bevor das Gebaeude ueberhaupt zu wachsen beginnt.
func _draw_planing_site(g: Vector2) -> void:
	var tex := GameTheme.construction_planing_texture()
	if tex != null:
		# Nur eine kleine Boden-Markierung, kein riesiges Kreuz (~80% kleiner als zuvor).
		var sz := 10.0 * GameTheme.texture_scale()
		draw_texture_rect(tex, Rect2(g.x - sz * 0.5, g.y - sz * 0.55, sz, sz), false)
		return
	# Fallback: schlichtes Planierkreuz, kein Fortschrittsring.
	var dirt := Color(0.46, 0.32, 0.18, 0.9)
	var paint := Color(0.92, 0.88, 0.72, 0.95)
	var shadow := Color(0.0, 0.0, 0.0, 0.25)
	var pad := PackedVector2Array([
		g + Vector2(-18, 1), g + Vector2(0, -8), g + Vector2(18, 1), g + Vector2(0, 10)])
	draw_colored_polygon(pad, dirt)
	draw_line(g + Vector2(-13, -7), g + Vector2(13, 7), shadow, 5.0)
	draw_line(g + Vector2(13, -7), g + Vector2(-13, 7), shadow, 5.0)
	draw_line(g + Vector2(-13, -8), g + Vector2(13, 6), paint, 3.0)
	draw_line(g + Vector2(13, -8), g + Vector2(-13, 6), paint.lightened(0.12), 3.0)


## Eine Textur von unten nach oben "wachsen" lassen (Baufortschritt).
func _grow_tex(tex: Texture2D, p: Vector2, sz: float, frac: float) -> void:
	var f: float = clampf(frac, 0.0, 1.0)
	var vis := sz * f
	var region := Rect2(0, tex.get_height() * (1.0 - f), tex.get_width(), tex.get_height() * f)
	draw_texture_rect_region(tex, Rect2(p.x - sz * 0.5, p.y - vis, sz, vis), region)


## Fertiges Gebäude wachsend zeichnen — Textur wenn vorhanden, sonst Platzhalter.
func _grow_finished(p: Vector2, base: Vector2, sz: float, fin: Texture2D, def_id: String, frac: float) -> void:
	if fin != null:
		_grow_tex(fin, p, sz, frac)
	else:
		var col := GameTheme.building_color(def_id)
		draw_rect(Rect2(p.x - base.x * 0.5, p.y - base.y * frac, base.x, base.y * frac), col.darkened(0.1))


func _bld_dims(size: int, def_id := "") -> Vector2:
	return GameTheme.building_dims(size, def_id)


func base_offset(size: int) -> float:
	return _bld_dims(size).x * 0.5 + 6.0


# Dichter Original-Warenhaufen rund um den Flaggenfuß (#38).
# Übernommen aus RTTR `noFlag::Draw` (WARES_POS): die Waren liegen in einem flachen
# Fächer abwechselnd links/rechts der Flagge, leicht nach hinten ansteigend — NICHT
# als vertikaler Stapel, der den Pfahl überdeckt. Werte sind die Original-Offsets
# (Anker = Unterkante/Mitte der Ware am Flaggenfuß), ~×1.15 auf den größeren
# Grenzmark-Knoten (64 vs. 56 px) skaliert. Reihenfolge = Waren-Index; gezeichnet
# wird hinten→vorne (Index hoch→0), Index 0 liegt vorn auf. KEIN RNG → deterministisch.
const GOODS_HEAP: Array[Vector2] = [
	Vector2(0, 0), Vector2(-5, 0), Vector2(3, -1), Vector2(-8, -1),
	Vector2(7, -2), Vector2(-12, -2), Vector2(10, -6), Vector2(-15, -6),
]
const GOOD_ICON_DENSE := 9.0   # Haufen-Icons minimal größer („satter", #38)
const GOOD_ICON_GRID := 8.0


func _draw_goods() -> void:
	var map := state.map
	# Darstellung wählbar (#38): Standard „Dicht (Original)", alternativ altes Raster.
	var dense := UISkin.option_bool("goods_cluster_layout", true)
	for fi in economy.flag_goods:
		var queue: Array = economy.flag_goods[fi]
		if queue.is_empty():
			continue
		var x := int(fi) % map.width
		var y := int(fi) / map.width
		var node := map.node_world(x, y)
		var n := mini(queue.size(), Economy.FLAG_CAP)
		if dense:
			# Wie im Original von hinten (höchster Index) nach vorne (Index 0) zeichnen,
			# damit die vorderen Waren die hinteren korrekt überlappen. Offset ist die
			# Unterkante/Mitte der Ware → top-left = Anker − (Icon/2, Icon).
			var anchor := Vector2(GOOD_ICON_DENSE * 0.5, GOOD_ICON_DENSE)
			for k in range(n - 1, -1, -1):
				var gt: int = (queue[k] as Economy.Good).type
				var pos := node + GOODS_HEAP[k] - anchor
				var tex := GameTheme.good_texture(gt)
				if tex != null:
					draw_texture_rect(tex, Rect2(pos, Vector2(GOOD_ICON_DENSE, GOOD_ICON_DENSE)), false)
				else:
					draw_rect(Rect2(pos, Vector2(5, 5)), GameTheme.good_color(gt))
			# Fächer reicht seitlich über den Knoten hinaus → Okklusionsbox anpassen.
			_occlude_box(node.y, node.x - 22.0, node.y - 40.0, node.x + 18.0, node.y + 4.0)
		else:
			var base := node + Vector2(6, -2)
			for k in n:
				var gt: int = (queue[k] as Economy.Good).type
				var off := Vector2(9.0 * (k % 4), -9.0 * (k / 4))
				var tex := GameTheme.good_texture(gt)
				if tex != null:
					draw_texture_rect(tex, Rect2(base + off, Vector2(GOOD_ICON_GRID, GOOD_ICON_GRID)), false)
				else:
					draw_rect(Rect2(base + off, Vector2(5, 5)), GameTheme.good_color(gt))
			# Waren liegen am Flaggenknoten — davorstehende Bäume müssen sie verdecken.
			_occlude_box(node.y, node.x - 2.0, node.y - 40.0, node.x + 42.0, node.y + 4.0)


func _draw_carriers() -> void:
	for r in economy.carriers:
		var c: Economy.Carrier = economy.carriers[r]
		if not c.active:
			continue  # unbesetzte Straße (kein Träger zugeteilt) → nichts zeichnen
		if c.dphase != Economy.D_NONE:
			_draw_carrier_door(c)   # Tür-Exkursion: Flagge↔Tür statt Straßenlauf (#66)
			continue
		var p := economy.carrier_world(c)
		var carry := c.carrying.type if c.carrying != null else -1
		if c.road.waterway:
			_draw_boat_driver(p, economy.carrier_facing(c), c.road.owner, carry)
		else:
			_unit("carrier", p, economy.carrier_facing(c), c.road.owner, carry)
		_occlude(p)


## Straßenträger während seiner Tür-Exkursion (#66): läuft sichtbar zwischen der
## Gebäudeflagge (dt 0) und der Tür (dt 1) und trägt dabei die Ware ins Haus. Vor dem
## bedienten Gebäude sichtbar, von davor gebauten Gebäuden korrekt verdeckt (#64).
func _draw_carrier_door(c: Economy.Carrier) -> void:
	if c.dflag < 0:
		return
	var bpos: Vector2i
	var def_id: String
	if c.dstorage >= 0:   # Exkursion an einem HQ/Lager (#67)
		var b := economy.storage_building_at_flag(c.dstorage)
		if b == null:
			return
		bpos = b.pos
		def_id = b.def_id
	else:
		var bs: Economy.BState = economy.bstates.get(c.dbidx)
		if bs == null:
			return
		bpos = bs.bld.pos
		def_id = bs.bld.def_id
	var fx := c.dflag % state.map.width
	var fy := c.dflag / state.map.width
	var flag := state.map.node_world(fx, fy)
	var door := state.map.node_world(bpos.x, bpos.y) + GameTheme.entrance_offset(def_id)
	var p := flag.lerp(door, clampf(c.dt, 0.0, 1.0))
	var facing := (door - flag) if c.dphase == Economy.D_IN else (flag - door)
	var carry := c.carrying.type if c.carrying != null else -1
	_unit("carrier", p, facing, c.road.owner, carry)
	_occlude(p, state.map.node_world(bpos.x, bpos.y))


func _draw_workers() -> void:
	for i in economy.bstates:
		var bs: Economy.BState = economy.bstates[i]
		if not economy.has_worker(bs):
			continue
		var p := economy.worker_world(bs)
		_unit("worker", p, economy.worker_facing(bs), bs.bld.owner, economy.worker_carry(bs))
		_occlude(p)


func _draw_marchers() -> void:
	for m in economy.marchers:
		var p := economy.marcher_world(m)
		var facing := economy.marcher_facing(m)
		var door_foot := Vector2.INF
		if m.dphase != Economy.D_NONE:
			# Grafik-Anker bleiben in game/: core kennt nur Knoten und Türfortschritt.
			door_foot = state.map.node_world(m.door_pos.x, m.door_pos.y)
			var door := economy.marcher_endpoint(m)
			if not m.site_endpoint.is_finite():
				door += GameTheme.entrance_offset(m.door_def)
			var flag := state.map.node_world(m.door_flag.x, m.door_flag.y)
			p = flag.lerp(door, m.dt)
			facing = (door - flag) if m.dphase == Economy.D_IN else (flag - door)
		if m.purpose_carrier:
			if m.car_road != null and m.car_road.waterway and m.dphase == Economy.D_NONE:
				_unit_scaled("boat_carrier", p, facing, m.attacker_owner, -1,
					GameTheme.boat_carrier_size())
			else:
				_unit("carrier", p, facing, m.attacker_owner)
		elif m.purpose_worker or m.purpose_return:
			var kind := GameTheme.worker_sprite_kind(m.person_job)
			_unit(kind, p, facing, m.attacker_owner)
		else:
			_unit_tex(GameTheme.soldier_rank_texture(m.rank, m.attacker_owner),
				p, facing, m.attacker_owner)  # eigenes Rang-Sprite (#52/#28)
		_occlude(p, door_foot)


## Zeichnet eine Einheit mit einer KONKRETEN Sheet-Textur (z. B. rang-spezifisches
## Soldaten-Sprite); fällt auf die Platzhalter-Figur zurück, wenn die Textur fehlt.
func _unit_tex(tex: Texture2D, p: Vector2, facing: Vector2, owner := 0) -> void:
	if tex == null:
		_figure(p, GameTheme.player_color(owner))
		return
	var cols := GameTheme.ANIM_FRAMES
	var rows := GameTheme.ANIM_DIRS
	var cw := float(tex.get_width()) / cols
	var ch := float(tex.get_height()) / rows
	var sc := GameTheme.unit_size() / maxf(ch, 1.0)
	var dw := cw * sc
	var dh := ch * sc
	var moving := facing.length() > 0.01
	var diri := _dir6(facing) if moving else 2
	var frame := (int(_anim_time * 7.0) % cols) if moving else 0
	var region := Rect2(frame * cw, diri * ch, cw, ch)
	draw_texture_rect_region(tex, Rect2(p.x - dw * 0.5, p.y - dh, dw, dh), region)


## Verirrte Träger (Straße abgerissen): laufen frei mit ihrer Ware herum.
func _draw_strays() -> void:
	for s in economy.strays:
		var p: Vector2 = s.pos
		var carry: int = s.good.type if s.good != null else -1
		_unit("carrier", p, s.facing, 0, carry)
		_occlude(p)


func _draw_boat_driver(p: Vector2, facing: Vector2, owner: int, carrying := -1) -> void:
	var tex := GameTheme.water_carrier_texture(owner)
	if tex != null:
		var sz := GameTheme.boat_draw_size()
		_draw_vehicle_sheet(tex, p, facing, sz)
		if carrying >= 0:
			var gt := GameTheme.good_texture(carrying)
			if gt != null:
				draw_texture_rect(gt, Rect2(p.x - 5.0, p.y - sz.y * 0.5 - 6.0, 10.0, 10.0), false)
			else:
				draw_rect(Rect2(p.x - 2.0, p.y - sz.y * 0.5 - 4.0, 4.0, 4.0),
					GameTheme.good_color(carrying))
		return
	var boat := GameTheme.boat_texture(owner)
	if boat != null:
		var sz := GameTheme.boat_draw_size()
		_draw_oriented_texture(boat, p, facing, sz)
		if carrying >= 0:
			draw_rect(Rect2(p.x - 2.0, p.y - sz.y * 0.5 - 4.0, 4.0, 4.0),
				GameTheme.good_color(carrying))
		return
	_draw_ship_fallback(p, facing, owner)


## Sichtbarer Schiffsbau in der Werft: erst Gerippe, dann das fertige Schiff darueber.
func _draw_shipyard_progress() -> void:
	for i in economy.bstates:
		var bs: Economy.BState = economy.bstates[i]
		if String(bs.def.get("id", "")) != "shipyard":
			continue
		if bs.is_construction or not bs.build_ships:
			continue
		var progress := _shipyard_ship_progress(bs)
		if progress <= 0.01:
			continue
		var base_p := state.map.node_world(bs.bld.pos.x, bs.bld.pos.y)
		var dock := state.dock_node(bs.bld.pos, Economy.ORE_RADIUS)
		var p := base_p + GameTheme.ship_build_offset()
		var facing := Vector2.RIGHT
		if dock.x >= 0:
			# Schiff wird AUF LAND an der Wasserkante gebaut (Helling), nicht im Wasser:
			# Bauplatz liegt nah am Werft-Knoten Richtung Dock, aber landseitig (Anteil < 0.5).
			var dock_p := state.map.node_world(dock.x, dock.y)
			p = base_p.lerp(dock_p, 0.35) + GameTheme.ship_build_offset()
			facing = dock_p - base_p
		var stage1_sheet := GameTheme.ship_construction_stage1_sheet_texture(bs.bld.owner)
		var fin_sheet := GameTheme.ship_sheet_texture(bs.bld.owner)
		var stage1 := GameTheme.ship_construction_stage1_texture(bs.bld.owner)
		var fin := GameTheme.ship_texture(bs.bld.owner)
		var sz := GameTheme.ship_draw_size()
		if stage1_sheet == null and fin_sheet == null and stage1 == null and fin == null:
			_draw_ship_fallback(p, facing, bs.bld.owner)
			continue
		var split := 0.58
		if progress < split:
			if stage1_sheet != null:
				_draw_vehicle_sheet_grow(stage1_sheet, p, facing, sz, progress / split)
			else:
				_draw_oriented_grow_texture(stage1 if stage1 != null else fin, p, facing, sz, progress / split)
		else:
			if stage1_sheet != null:
				_draw_vehicle_sheet(stage1_sheet, p, facing, sz)
			elif stage1 != null:
				_draw_oriented_texture(stage1, p, facing, sz)
			if fin_sheet != null:
				_draw_vehicle_sheet_grow(fin_sheet, p, facing, sz, (progress - split) / (1.0 - split))
			elif fin != null:
				_draw_oriented_grow_texture(fin, p, facing, sz, (progress - split) / (1.0 - split))


func _shipyard_ship_progress(bs: Economy.BState) -> float:
	var cycle_frac := 0.0
	if bs.producing and bs.cur_output == Goods.BOAT and bs.wphase == Economy.WK_WORK:
		cycle_frac = clampf(1.0 - bs.ph_t / maxf(bs.ph_total, 1.0), 0.0, 1.0)
	var cycles := maxf(float(Economy.SHIP_BUILD_CYCLES), 1.0)
	return clampf((float(bs.ship_progress) + cycle_frac) / cycles, 0.0, 1.0)


func _draw_oriented_texture(tex: Texture2D, p: Vector2, facing: Vector2, sz: Vector2) -> void:
	if tex == null:
		return
	var angle := facing.angle() if facing.length() > 0.01 else 0.0
	draw_set_transform(p, angle, Vector2.ONE)
	draw_texture_rect(tex, Rect2(-sz.x * 0.5, -sz.y * 0.5, sz.x, sz.y), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_oriented_grow_texture(tex: Texture2D, p: Vector2, facing: Vector2, sz: Vector2, frac: float) -> void:
	if tex == null:
		return
	var f := clampf(frac, 0.0, 1.0)
	if f <= 0.0:
		return
	var vis := sz.y * f
	var region := Rect2(0, tex.get_height() * (1.0 - f), tex.get_width(), tex.get_height() * f)
	var angle := facing.angle() if facing.length() > 0.01 else 0.0
	draw_set_transform(p, angle, Vector2.ONE)
	draw_texture_rect_region(tex, Rect2(-sz.x * 0.5, sz.y * 0.5 - vis, sz.x, vis), region)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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


func _draw_preview() -> void:
	if preview_path.size() < 2:
		return
	var pts := PackedVector2Array()
	for n in preview_path:
		pts.append(state.map.node_world(n.x, n.y))
	var col := Color(0.3, 1.0, 0.4, 0.9) if preview_ok else Color(1.0, 0.3, 0.3, 0.9)
	draw_polyline(pts, col, 3.0, true)


func _draw_hover() -> void:
	if not state.map.in_bounds(hover.x, hover.y):
		return
	var p := state.map.node_world(hover.x, hover.y)
	if show_hover_build_marker:
		if show_harbor_build_marker and _is_harbor_build_spot(hover.x, hover.y):
			_draw_hover_build_marker(p, WorldState.BQ_CASTLE, false, true)
			return
		var road_flag := state.can_place_road_flag(hover.x, hover.y)
		var build_bq := state.actual_build_spot_bq(hover.x, hover.y)
		var shown_bq := build_bq if build_bq != WorldState.BQ_NOTHING \
			else (WorldState.BQ_FLAG if road_flag else WorldState.BQ_NOTHING)
		var shown_as_road_flag := road_flag and build_bq == WorldState.BQ_NOTHING
		_draw_hover_build_marker(p, shown_bq, shown_as_road_flag)
	else:
		draw_circle(p, 2.0, Color(1.0, 1.0, 1.0, 0.72))
	if state.map.in_bounds(road_start.x, road_start.y):
		var sp := state.map.node_world(road_start.x, road_start.y)
		draw_circle(sp, 7.0, Color(0.3, 0.6, 1.0, 0.85))


func _is_harbor_build_spot(x: int, y: int) -> bool:
	return state.map.is_harbor_point(x, y) \
		and state._occ(x, y) == WorldState.OBJ_NONE \
		and state.has_building_territory_margin(x, y)


func _draw_hover_build_marker(p: Vector2, bq: int, road_flag := false, harbor := false) -> void:
	var col := GameTheme.HARBOR_SPOT_GOLD if harbor else _bq_color(bq)
	if bq < WorldState.BQ_FLAG:
		draw_circle(p, 4.0, Color(0.6, 0.6, 0.6, 0.55))
		return
	var key := "harbor" if harbor else _bq_key(bq, road_flag)
	var tex := GameTheme.build_spot_texture(key)
	var icon_p := p + Vector2(0.0, 22.0)
	if tex != null:
		var sz := Vector2(22, 22)
		draw_texture_rect(tex, Rect2(icon_p.x - sz.x * 0.5, icon_p.y - sz.y - 8.0, sz.x, sz.y), false,
			Color(1, 1, 1, 0.78))
	else:
		match bq:
			WorldState.BQ_CASTLE:
				draw_rect(Rect2(icon_p.x - 10, icon_p.y - 24, 20, 15), col, false, 2.0)
				draw_rect(Rect2(icon_p.x - 5, icon_p.y - 31, 10, 8), col.lightened(0.15), false, 1.4)
			WorldState.BQ_HOUSE:
				draw_rect(Rect2(icon_p.x - 8, icon_p.y - 22, 16, 12), col, false, 1.8)
				draw_line(icon_p + Vector2(-8, -22), icon_p + Vector2(0, -30), col, 1.5, true)
				draw_line(icon_p + Vector2(8, -22), icon_p + Vector2(0, -30), col, 1.5, true)
			WorldState.BQ_HUT:
				draw_rect(Rect2(icon_p.x - 6, icon_p.y - 20, 12, 10), col, false, 1.7)
			WorldState.BQ_MINE:
				draw_polyline(PackedVector2Array([
					icon_p + Vector2(-9, -10), icon_p + Vector2(9, -10),
					icon_p + Vector2(0, -28), icon_p + Vector2(-9, -10)
				]), col, 1.8, true)
			WorldState.BQ_FLAG:
				draw_line(icon_p + Vector2(0, -24), icon_p + Vector2(0, -10), col, 1.5, true)
				draw_rect(Rect2(icon_p.x, icon_p.y - 24, 9, 6), col)
	var text := tr("Hafen") if harbor else (tr("Weg-F") if road_flag else _bq_short(bq))
	var badge := Rect2(icon_p.x + 11, icon_p.y - 31, maxf(30.0, float(text.length()) * 6.2), 14)
	draw_rect(badge, Color(0.05, 0.04, 0.03, 0.72))
	draw_rect(badge, col, false, 1.0)
	draw_string(_font, badge.position + Vector2(3, 10), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.95, 0.82))
	draw_circle(p, 3.0, col)


func _bq_key(bq: int, road_flag := false) -> String:
	if road_flag:
		return "road_flag"
	match bq:
		WorldState.BQ_CASTLE: return "castle"
		WorldState.BQ_HOUSE: return "house"
		WorldState.BQ_HUT: return "hut"
		WorldState.BQ_MINE: return "mine"
		WorldState.BQ_FLAG: return "flag"
	return ""


func _bq_short(bq: int) -> String:
	match bq:
		WorldState.BQ_CASTLE: return tr("Burg")
		WorldState.BQ_HOUSE: return tr("Haus")
		WorldState.BQ_HUT: return tr("Hütte")
		WorldState.BQ_MINE: return tr("Mine")
		WorldState.BQ_FLAG: return tr("Flagge")
	return "-"


func _bq_color(bq: int) -> Color:
	match bq:
		WorldState.BQ_CASTLE: return Color(0.2, 0.9, 0.2)
		WorldState.BQ_HOUSE:  return Color(0.7, 0.9, 0.2)
		WorldState.BQ_HUT:    return Color(0.95, 0.85, 0.2)
		WorldState.BQ_MINE:   return Color(0.6, 0.4, 0.9)
		WorldState.BQ_FLAG:   return Color(0.95, 0.55, 0.2)
	return Color(0.6, 0.6, 0.6, 0.6)
