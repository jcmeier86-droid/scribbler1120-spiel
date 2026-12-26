class_name WorldBuilder
extends RefCounted
## Baut einen Ortsteil aus den Kartendaten (03_World/Geographic_Data/<ortsteil>.json):
## Straßen, Bäche, Gebäude als 3D-Körper, Plattformen, Stationen und Federn.
## Gezeichnete Fassaden: liegt unter 03_World/Buildings/<id>/fassade.png ein Bild,
## wird es automatisch auf die Wände des Gebäudes gelegt.

const TOON := preload("res://02_Game/Shaders/ink_toon.gdshader")
const OUTLINE := preload("res://02_Game/Shaders/ink_outline.gdshader")
const CUTOUT := preload("res://02_Game/Shaders/ink_cutout.gdshader")
const KACHEL_SHADER := preload("res://02_Game/Shaders/ink_kacheln.gdshader")
const WOLKEN := preload("res://03_World/Textures/wolken.png")
const INK := Color("#1E1E1C")

var terrain: Terrain
var root: Node3D
var _mats := {}
var stations: Array[Area3D] = []
var church_tip := Vector3.ZERO
var church_wall: Array = []
var _houses: Array = []          # Baukörper als [Mitte, Richtung, halbe Länge, halbe Breite]
var _house_cells := {}
var feathers: Array[Area3D] = []

func _init(t: Terrain, parent: Node3D) -> void:
	terrain = t
	root = parent

## Tusche-Material mit Kontur, je Farbe nur einmal erzeugt.
func mat(color: Color, outline := true, tex: Texture2D = null) -> ShaderMaterial:
	var key := "%s|%s|%s" % [color.to_html(), outline, tex.get_instance_id() if tex else 0]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", color)
	if tex:
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("use_texture", true)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("ink", INK)
		m.next_pass = o
	m.set_shader_parameter("wolken", WOLKEN)
	if tex == null:
		_mark(m, -1, 0.0, color, outline)
	_mats[key] = m
	return m

## Ein gemeinsames Material für alles aus dem Kachelstapel, einmal mit und einmal ohne Kontur
var _stacks := {}
func _mark(m: ShaderMaterial, layer: int, tile_m: float, color: Color, outline: bool) -> void:
	if not _stacks.has(outline):
		var s := ShaderMaterial.new()
		s.shader = KACHEL_SHADER
		s.set_shader_parameter("kacheln", preload("res://03_World/Textures/kacheln.png"))
		s.set_shader_parameter("wolken", WOLKEN)
		s.set_shader_parameter("watercolor", 0.06)
		if outline:
			var o := ShaderMaterial.new()
			o.shader = OUTLINE
			o.set_shader_parameter("ink", INK)
			s.next_pass = o
		_stacks[outline] = s
	m.set_meta("stapel", _stacks[outline])
	m.set_meta("kachel", Vector2(layer, tile_m))
	m.set_meta("farbe", color)

## Gezeichnete Kachel aus 03_World/Textures. tile_m > 0: liegt in Weltmetern auf (Pflaster, Mauer).
func tex(name: String, tile_m := 0.0, outline := true, extra := {}) -> ShaderMaterial:
	var key := "tex|%s|%s|%s|%s" % [name, tile_m, outline, str(extra)]
	if not _mats.has(key):
		var layer := Batch.KACHELN.find(name) if extra.is_empty() else -1
		# Kacheln aus dem Stapel brauchen kein eigenes Bild, sie werden immer über Batch gezeichnet
		var m: ShaderMaterial = mat(Color.WHITE, false, null if layer >= 0 else load("res://03_World/Textures/%s.png" % name)).duplicate()
		if layer >= 0:
			_mark(m, layer, tile_m, Color.WHITE, outline)
		m.set_shader_parameter("tile_m", tile_m)
		m.set_shader_parameter("watercolor", 0.06)
		if outline:
			m.next_pass = mat(Color.WHITE, true).next_pass
		for k in extra:
			m.set_shader_parameter(k, extra[k])
		_mats[key] = m
	return _mats[key]

## Freigestellte Kachel (Bogenfenster, Uhr, Feder)
func cut(name: String) -> ShaderMaterial:
	var key := "cut|" + name
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = CUTOUT
		m.set_shader_parameter("albedo_tex", load("res://03_World/Textures/%s.png" % name))
		m.set_shader_parameter("use_texture", true)
		m.set_shader_parameter("watercolor", 0.0)
		m.set_shader_parameter("wolken", WOLKEN)
		_mats[key] = m
	return _mats[key]

## Dreieck so einfügen, dass die Vorderseite nach außen zeigt (Godot: Vorderseite im Uhrzeigersinn).
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
	var n := (b - a).cross(c - a)
	var ua: Vector2 = uv[0]
	var ub: Vector2 = uv[1]
	var uc: Vector2 = uv[2]
	if n.dot(outward) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	var nn := outward.normalized()
	st.set_normal(nn); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(nn); st.set_uv(ub); st.add_vertex(b)
	st.set_normal(nn); st.set_uv(uc); st.add_vertex(c)

## Variante des Tusche-Materials mit Zusatz-Parametern (Ziegelreihen, Gras)
func mat_ex(color: Color, params: Dictionary, outline := true) -> ShaderMaterial:
	var key := "ex|%s|%s|%s" % [color.to_html(), str(params), outline]
	if _mats.has(key):
		return _mats[key]
	var m: ShaderMaterial = mat(color, false).duplicate()
	if outline:
		m.next_pass = mat(color, true).next_pass
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mark(m, -1, 0.0, color, outline)
	_mats[key] = m
	return m

# ---------------------------------------------------------------- Straßen und Wasser
## Fertige Flächen aus tools/strassen.py: [Kachel, Weltmeter, Farbe, Höhe über dem Boden, Sichtweite (0 = unbegrenzt)].
## Sie sind an den Maschen des Geländes zerschnitten und liegen daher überall genau auf.
const LAGEN := {
	"ufer": ["bruchstein", 1.8, Color.WHITE, 0.03, 0.0],
	"wasser": ["wasser", 5.0, Color.WHITE, 0.05, 0.0],
	"saum": ["", 0.0, Color("#A5AB66"), 0.02, 130.0],
	"feldweg": ["", 0.0, Color("#C9B188"), 0.04, 0.0],
	"fahrbahn": ["pflaster", 3.0, Color.WHITE, 0.05, 0.0],
	"platz": ["pflaster", 2.2, Color("#F1E6D2"), 0.05, 0.0],
	"hof": ["pflaster", 1.8, Color("#E9E2D6"), 0.04, 0.0],
	"rinne": ["bruchstein", 2.2, Color.WHITE, 0.07, 170.0],
	"gehweg": ["putz_glatt", 2.5, Color("#CFCABF"), 0.17, 0.0],
	"bord": ["", 0.0, Color("#DAD4C6"), 0.18, 170.0],
}
const BEGEHBAR := ["fahrbahn", "gehweg", "bord", "platz", "hof"]

static func _zahlen(packed: Array) -> PackedInt32Array:
	return Marshalls.base64_to_raw(packed[1]).decompress(int(packed[0]), FileAccess.COMPRESSION_DEFLATE).to_int32_array()

func _lage(batch: Batch, name: String, d: Dictionary) -> void:
	var art: Array = LAGEN[name]
	var m: Material = mat_ex(art[2], {}, false) if art[0] == "" else tex(art[0], art[1], false)
	var tint: Color = Color.WHITE if art[0] == "" else art[2]
	var solid: bool = name in BEGEHBAR
	var p := _zahlen(d["p"])
	var v := PackedVector3Array()
	v.resize(p.size() / 2)
	for i in range(v.size()):
		var x := p[i * 2] * 0.01
		var z := p[i * 2 + 1] * 0.01
		v[i] = Vector3(x, terrain.surface(x, z) + art[3], z)
	var idx := _zahlen(d["i"]) if d.has("i") else PackedInt32Array()
	batch.flaechen(m, v, idx, tint)
	if solid:
		for i in range(0, idx.size(), 3):
			var a := v[idx[i]]
			var key := Vector2i(floori(a.x / Batch.CELL), floori(a.z / Batch.CELL))
			if not _road_faces.has(key):
				_road_faces[key] = PackedVector3Array()
			_road_faces[key].append_array([a, v[idx[i + 1]], v[idx[i + 2]]])
	if not d.has("k"):
		return
	if name == "wasser":
		_ufersperre(v, _zahlen(d["k"]))
		return
	# freie Kanten bis in den Boden ziehen: Bordstein statt schwebender Platte
	var down := Vector3.DOWN * (float(art[3]) + 0.12)
	var k := _zahlen(d["k"])
	var side := tint.darkened(0.45)
	var no_uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i in range(0, k.size(), 2):
		var a := v[k[i]]
		var b := v[k[i + 1]]
		var out := Vector3(b.z - a.z, 0, a.x - b.x)
		batch.tri(m, a, b, b + down, out, no_uv, side)
		batch.tri(m, a, b + down, a + down, out, no_uv, side)

## Unsichtbare Wand rund um das Wasser: niemand läuft über den Bach. Straßen und Wege sind aus dem Wasser
## ausgespart und bleiben als Übergänge frei. Ebene 2 hält Figuren auf, nicht die Kamera.
func _ufersperre(v: PackedVector3Array, k: PackedInt32Array) -> void:
	var faces := PackedVector3Array()
	var up := Vector3.UP * 3.0
	var down := Vector3.DOWN
	for i in range(0, k.size(), 2):
		var a := v[k[i]]
		var b := v[k[i + 1]]
		faces.append_array([a + down, b + down, b + up, a + down, b + up, a + up])
	if faces.is_empty():
		return
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var body := StaticBody3D.new()
	body.name = "Ufersperre"
	body.collision_layer = 2
	body.add_child(cs)
	_strassen.add_child(body, true)

var court := Vector2.ZERO        # Hof des Burgguts
var _road_segs: Array = []
var _seg_cells := {}             # Suchraster: Feld -> Nummern der Straßenstücke
var _road_faces := {}
var _brook: Array = []
var _brook_cells := {}
const SUCH := 30.0

func build_roads(roads: Array, water: Array, belag: Dictionary, mitte: Vector2) -> void:
	for r in roads:
		var pts: Array = r["points"]
		# halbe Breite samt Gehweg, wie GEHWEG und SCHMAL in tools/strassen.py
		var breit: float = r["width"]
		var rand := breit * 0.5 + (0.0 if breit < 4.0 or r["name"] == "" or r.get("aussen", false) else (1.5 if breit >= 5.0 else 1.1))
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			for s in range(maxi(1, ceili(a.distance_to(b) / SUCH))):
				var n := maxi(1, ceili(a.distance_to(b) / SUCH))
				var p := a.lerp(b, float(s) / n)
				var q := a.lerp(b, float(s + 1) / n)
				var key := Vector2i(((p + q) * 0.5 / SUCH).floor())
				if not _seg_cells.has(key):
					_seg_cells[key] = []
				_seg_cells[key].append(_road_segs.size())
				_road_segs.append([p, q, rand])
	var node := Node3D.new()
	node.name = "Strassen"
	root.add_child(node)
	for w in water:
		for i in range(w["points"].size() - 1):
			_brook.append([Vector2(w["points"][i][0], w["points"][i][1]), Vector2(w["points"][i + 1][0], w["points"][i + 1][1])])
	_strassen = node
	for key: String in belag:
		var k := key.split("|")
		var c := (Vector2(int(k[0]), int(k[1])) + Vector2(0.5, 0.5)) * VIERTEL
		if c.distance_to(mitte) < SOFORT + VIERTEL * 0.4:
			_belag(belag[key])
		else:
			_belag_offen.append([c.distance_to(mitte), belag[key], c])
	_belag_offen.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])

var _strassen: Node3D
var _belag_offen: Array = []     # Gebiete am Ortsrand, das nächste liegt hinten

func _belag(d: Dictionary) -> void:
	var fern := Batch.new()
	var nah := Batch.new()
	for name in LAGEN:
		if d.has(name):
			_lage(nah if LAGEN[name][4] > 0.0 else fern, name, d[name])
	fern.flush(_strassen, false)
	nah.flush(_strassen, false, 0.0, 170.0)
	for key in _road_faces:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(_road_faces[key])
		sh.backface_collision = true
		cs.shape = sh
		body.add_child(cs)
		_strassen.add_child(body)
	_road_faces.clear()

# ---------------------------------------------------------------- Gebäude
## Alle Gebäude eines Ortsteils: Kirche und Häuser aus gezeichneten Kacheln, als wenige Netze gebündelt.
## Häuser rund um den Ortskern sofort, die Ortsränder danach stückweise mit nachbauen()
const SOFORT := 270.0            # Umkreis in Metern
const VIERTEL := 240.0           # Kantenlänge der später gebauten Stücke
var _offen: Array = []           # noch zu bauende Viertel, jeweils eine Liste von Häusern
var _bau: Array = []             # angefangenes Viertel: [Häuser, nächstes, Batch nah, Batch fern]
var _haeuser: Node3D

func build_buildings(list: Array, mitte: Vector2) -> void:
	_haeuser = Node3D.new()
	_haeuser.name = "Gebaeude"
	root.add_child(_haeuser)
	var gleich := []
	var viertel := {}
	for b in list:
		var p := Vector2(b["footprint"][0][0], b["footprint"][0][1])
		if p.distance_to(mitte) < SOFORT:
			gleich.append(b)
			continue
		var key := Vector2i((p / VIERTEL).floor())
		if not viertel.has(key):
			viertel[key] = []
		viertel[key].append(b)
	_offen = viertel.values()
	var weit := func(l: Array) -> float: return Vector2(l[0]["footprint"][0][0], l[0]["footprint"][0][1]).distance_to(mitte)
	_offen.sort_custom(func(x: Array, y: Array) -> bool: return weit.call(x) > weit.call(y))   # das nächste liegt hinten
	_bau = [gleich, 0, Batch.new(), Batch.new()]
	while not _bau.is_empty():
		_baue_weiter(1 << 30)

## Baut höchstens usec Mikrosekunden lang an den Ortsrändern weiter. Gibt true zurück, solange etwas offen ist.
func nachbauen(usec: int) -> bool:
	if _bau.is_empty():
		if not _belag_offen.is_empty():
			_belag(_belag_offen.pop_back()[1])
			return true
		if _offen.is_empty():
			return false
		_bau = [_offen.pop_back(), 0, Batch.new(), Batch.new()]
	_baue_weiter(usec)
	return true

## Alles rund um einen Punkt sofort bauen, der Rest folgt weiter nach und nach
func nachbauen_bei(p: Vector2, umkreis: float) -> void:
	while not _bau.is_empty():
		_baue_weiter(1 << 30)
	var hier := func(l: Array) -> bool: return l.any(func(b: Dictionary) -> bool: return Vector2(b["footprint"][0][0], b["footprint"][0][1]).distance_to(p) < umkreis)
	for l: Array in _offen.filter(hier):
		_offen.erase(l)
		_bau = [l, 0, Batch.new(), Batch.new()]
		_baue_weiter(1 << 30)
	for b: Array in _belag_offen.filter(func(e: Array) -> bool: return e[2].distance_to(p) < umkreis + VIERTEL * 0.7):
		_belag_offen.erase(b)
		_belag(b[1])

func _baue_weiter(usec: int) -> void:
	var ende := Time.get_ticks_usec() + usec
	var batch: Batch = _bau[2]
	var far: Batch = _bau[3]
	var haus := Haus.new(self, batch, far)
	var echt := Echthaus.new(self, batch, far)
	while _bau[1] < _bau[0].size():
		var b: Dictionary = _bau[0][_bau[1]]
		_bau[1] += 1
		if b["id"] == "kirche":
			var tower := Batch.new()             # die Kirche bleibt von überall zu sehen
			var k := Kirche.new(self, tower)
			k.build(b, _haeuser)
			church_tip = k.tower_top
			church_wall = k.wall_n
			tower.flush(_haeuser)
		else:
			if b.has("waende"):
				echt.build(b, _haeuser)
			else:
				haus.build(b, _haeuser)
			_facade(b, _haeuser)
		if Time.get_ticks_usec() > ende:
			return
	batch.flush(_haeuser, true, 0.0, 200.0)
	far.flush(_haeuser, false, 125.0, 0.0)      # ferne Häuser vereinfacht und ohne Kontur
	_bau = []

## Liegt unter 03_World/Buildings/<id>/fassade.png eine Zeichnung, wird sie auf die Straßenseite gelegt.
func _facade(b: Dictionary, node: Node3D) -> void:
	var path := "res://03_World/Buildings/%s/fassade.png" % b["id"]
	if not ResourceLoader.exists(path):
		return
	var cen := Vector2.ZERO
	for p in b["footprint"]:
		cen += Vector2(p[0], p[1]) / b["footprint"].size()
	var best := []
	for i in range(b["footprint"].size()):
		var a := Vector2(b["footprint"][i][0], b["footprint"][i][1])
		var c := Vector2(b["footprint"][(i + 1) % b["footprint"].size()][0], b["footprint"][(i + 1) % b["footprint"].size()][1])
		var dd := road_distance((a + c) * 0.5)
		if best.is_empty() or dd < best[0]:
			best = [dd, a, c]
	var out := Haus._out(best[1], best[2], cen) * 0.5
	var y := terrain.surface(best[1].x, best[1].y)
	var batch := Batch.new()
	batch.quad(mat(Color.WHITE, false, load(path)), Haus.v3(best[1] + out, y), Haus.v3(best[2] + out, y), Haus.v3(best[2] + out, y + b["height"]), Haus.v3(best[1] + out, y + b["height"]), Haus.v3(out, 0.0))
	batch.flush(node)

## Grundrisse merken, damit Bäume, Autos und Bänke nicht in Häusern stehen
func remember_houses(list: Array) -> void:
	_houses.clear()
	for b in list:
		var ring := PackedVector2Array()
		var box := Rect2(b["footprint"][0][0], b["footprint"][0][1], 0, 0)
		for p in b["footprint"]:
			ring.append(Vector2(p[0], p[1]))
			box = box.expand(ring[-1])
		box = box.grow(4.5)
		for ix in range(floori(box.position.x / SUCH), floori(box.end.x / SUCH) + 1):
			for iz in range(floori(box.position.y / SUCH), floori(box.end.y / SUCH) + 1):
				var key := Vector2i(ix, iz)
				if not _house_cells.has(key):
					_house_cells[key] = []
				_house_cells[key].append(_houses.size())
		_houses.append([box, ring])

## gap höchstens 4,5 m
func in_house(p: Vector2, gap: float) -> bool:
	for i in _house_cells.get(Vector2i((p / SUCH).floor()), []):
		if not _houses[i][0].has_point(p):
			continue
		var ring: PackedVector2Array = _houses[i][1]
		if Geometry2D.is_point_in_polygon(p, ring):
			return true
		for k in range(ring.size()):
			if _dist_seg(p, ring[k], ring[(k + 1) % ring.size()]) < gap:
				return true
	return false

## Nächster Punkt auf einer Straße (bis etwa 70 m)
func nearest_road(p: Vector2) -> Vector2:
	var best := p
	var bd := 1e9
	for sg in _road_segs:
		if sg[0].distance_to(p) > 70.0:
			continue
		var ab: Vector2 = sg[1] - sg[0]
		var q: Vector2 = sg[0] + ab * clampf((p - sg[0]).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		if p.distance_to(q) < bd:
			bd = p.distance_to(q)
			best = q
	return best

func marks(batch: Batch) -> Wahrzeichen:
	return Wahrzeichen.new(self, batch)

func in_water(p: Vector2, gap: float) -> bool:
	# Suchraster von 10 m, reicht für Abstände bis 5 m
	if _brook_cells.is_empty():
		for s in _brook:
			var n := maxi(1, ceili(s[0].distance_to(s[1]) / 5.0))
			for k in range(n + 1):
				var c := Vector2i((s[0].lerp(s[1], float(k) / n) / 10.0).floor())
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						var key := c + Vector2i(dx, dy)
						if not _brook_cells.has(key):
							_brook_cells[key] = []
						if not s in _brook_cells[key]:
							_brook_cells[key].append(s)
	for s in _brook_cells.get(Vector2i((p / 10.0).floor()), []):
		if _dist_seg(p, s[0], s[1]) < gap:
			return true
	return false

## Abstand bis zur Kante der nächsten Straße samt Gehweg, negativ heißt: der Punkt liegt darauf (Umkreis etwa 30 m)
func strassenrand(p: Vector2) -> float:
	var best := 30.0
	var c := Vector2i((p / SUCH).floor())
	for ix in range(-1, 2):
		for iz in range(-1, 2):
			for i in _seg_cells.get(c + Vector2i(ix, iz), []):
				best = minf(best, _dist_seg(p, _road_segs[i][0], _road_segs[i][1]) - float(_road_segs[i][2]))
	return best

func road_distance(p: Vector2) -> float:
	var best := 1e9
	var c := Vector2i((p / SUCH).floor())
	for ring in range(3):                  # bis etwa 75 m, weiter weg zählt nicht
		for ix in range(-ring, ring + 1):
			for iz in range(-ring, ring + 1):
				if maxi(absi(ix), absi(iz)) == ring:
					for i in _seg_cells.get(c + Vector2i(ix, iz), []):
						best = minf(best, _dist_seg(p, _road_segs[i][0], _road_segs[i][1]))
		if ring > 0 and best < SUCH * (ring - 0.5):
			break
	return best

# ---------------------------------------------------------------- Plattformen
func build_platforms(list: Array) -> void:
	for p in list:
		var c := Vector2(p["center"][0], p["center"][1])
		var size := Vector2(p["size"][0], p["size"][1])
		var h: float = p["height"]
		var g: float = terrain.surface(c.x, c.y)
		var body := StaticBody3D.new()
		body.name = p["name"]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size.x, h + 1.0, size.y)
		mi.mesh = bm
		mi.material_override = mat(Color("#C9C6BD"), true)
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = bm.size
		cs.shape = shape
		body.add_child(cs)
		body.position = Vector3(c.x, g + h * 0.5 - 0.5, c.y)
		root.add_child(body)

# ---------------------------------------------------------------- Bäume und Büsche
func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

## spots: gemessene Bäume und Büsche als [x, z, Höhe], keep_free: [x, z, Radius]
func build_trees(spots: Array, keep_free: Array, woods: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var node := Node3D.new()
	node.name = "Baeume"
	root.add_child(node)
	var trees := Baeume.new(self)
	for t in spots:
		var p := Vector2(t[0], t[1])
		var ok := not in_house(p, 0.8)
		for f in keep_free:
			if p.distance_to(Vector2(f[0], f[1])) < (f[2] if f.size() > 2 else 4.0):
				ok = false
				break
		if not ok:
			continue
		if t[2] > 3.6:
			trees.tree(p, clampf(t[2] / Baeume.HOEHE, 0.55, 2.6), rng, node)
		else:
			trees.bush(p, clampf(t[2] / 1.7, 0.7, 1.5), rng)
	trees.flush(node)
	trees.forest(node, woods)

# ---------------------------------------------------------------- Requisiten im Tusche-Stil
func _solid(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D, shape: Shape3D = null, rot := 0.0, m: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = rot
	mi.material_override = m if m else mat(color, true)
	parent.add_child(mi)
	if shape:
		var body := StaticBody3D.new()
		body.collision_layer = 2          # hält die Figur auf, nicht die Kamera
		body.position = pos
		body.rotation.y = rot
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		parent.add_child(body)
	return mi

func crate(p: Vector3, parent: Node3D, size := 0.8, rot := 0.0) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(size, size, size)
	var sh := BoxShape3D.new()
	sh.size = bm.size
	_solid(bm, Color("#A07A52"), p + Vector3(0, size * 0.5, 0), parent, sh, rot, tex("holz"))

const CAR_COLORS := ["#1A2E61", "#6B6A65", "#7A2B30", "#E7E5DF", "#2E6B3E", "#33343A", "#9A9992"]

## Geparktes Auto im Tusche-Stil (Kombi/Kleinwagen), Dach begehbar
func car(p: Vector3, rot: float, color: Color, parent: Node3D) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = rot
	parent.add_child(n)
	var paint := mat_ex(color, {"watercolor": 0.15})
	var body := BoxMesh.new()
	body.size = Vector3(1.75, 0.7, 4.2)
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.75, 1.5, 4.2)
	_solid(body, color, Vector3(0, 0.62, 0), n, null, 0.0, paint)
	var col := StaticBody3D.new()
	col.collision_layer = 2
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = Vector3(0, 0.75, 0)
	col.add_child(cs)
	n.add_child(col)
	var cab := BoxMesh.new()
	cab.size = Vector3(1.55, 0.62, 2.3)
	_solid(cab, color, Vector3(0, 1.28, -0.25), n, null, 0.0, paint)
	var glass := mat(Color("#8FA6B4"), false)
	for side in [-0.79, 0.79]:
		var win := BoxMesh.new()
		win.size = Vector3(0.02, 0.42, 2.0)
		_solid(win, Color("#8FA6B4"), Vector3(side, 1.3, -0.25), n, null, 0.0, glass)
	for zz in [0.92, -1.42]:
		var ws := BoxMesh.new()
		ws.size = Vector3(1.4, 0.44, 0.02)
		_solid(ws, Color("#8FA6B4"), Vector3(0, 1.3, zz), n, null, 0.0, glass)
	for x in [-0.82, 0.82]:
		for z in [1.35, -1.35]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.33
			wheel.bottom_radius = 0.33
			wheel.height = 0.24
			wheel.radial_segments = 12
			var w := _solid(wheel, Color("#1E1E1C"), Vector3(x, 0.33, z), n)
			w.rotation.z = PI / 2.0
	for x in [-0.6, 0.6]:
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.35, 0.14, 0.04)
		_solid(lamp, Color("#FAF0C8"), Vector3(x, 0.78, 2.11), n, null, 0.0, mat(Color("#FAF0C8"), false))
		_solid(lamp, Color("#A8463E"), Vector3(x, 0.78, -2.11), n, null, 0.0, mat(Color("#A8463E"), false))

func bin(p: Vector3, color: Color, parent: Node3D) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 1.05, 0.7)
	var sh := BoxShape3D.new()
	sh.size = bm.size
	_solid(bm, color, p + Vector3(0, 0.52, 0), parent, sh)
	var lid := BoxMesh.new()
	lid.size = Vector3(0.66, 0.08, 0.76)
	_solid(lid, color.darkened(0.25), p + Vector3(0, 1.08, 0), parent)

func bench(p: Vector3, rot: float, parent: Node3D) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = rot
	parent.add_child(n)
	var seat := BoxMesh.new()
	seat.size = Vector3(1.8, 0.08, 0.45)
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.8, 0.5, 0.5)
	_solid(seat, Color("#8A6446"), Vector3(0, 0.46, 0), n, sh, 0.0, tex("holz"))
	var back := BoxMesh.new()
	back.size = Vector3(1.8, 0.4, 0.06)
	_solid(back, Color("#8A6446"), Vector3(0, 0.78, -0.22), n)
	for x in [-0.75, 0.75]:
		var leg := BoxMesh.new()
		leg.size = Vector3(0.08, 0.46, 0.45)
		_solid(leg, Color("#33343A"), Vector3(x, 0.23, 0), n)

func planter(p: Vector3, parent: Node3D, rng: RandomNumberGenerator) -> void:
	var pot := CylinderMesh.new()
	pot.top_radius = 0.5
	pot.bottom_radius = 0.4
	pot.height = 0.6
	pot.radial_segments = 10
	var sh := CylinderShape3D.new()
	sh.radius = 0.5
	sh.height = 0.6
	_solid(pot, Color("#9A9992"), p + Vector3(0, 0.3, 0), parent, sh)
	for k in range(5):
		var ball := SphereMesh.new()
		ball.radius = rng.randf_range(0.2, 0.3)
		ball.height = ball.radius * 1.8
		ball.radial_segments = 8
		ball.rings = 4
		var a := TAU * k / 5.0
		_solid(ball, Color(["#5C8A48", "#A8463E", "#84A656", "#D9A441", "#5C8A48"][k]), p + Vector3(cos(a) * 0.24, 0.72 + 0.1 * (k % 2), sin(a) * 0.24), parent)

func fountain(c: Vector2, parent: Node3D) -> void:
	var y := terrain.surface(c.x, c.y)
	var basin := CylinderMesh.new()
	basin.top_radius = 2.0
	basin.bottom_radius = 2.1
	basin.height = 0.8
	basin.radial_segments = 8
	var sh := CylinderShape3D.new()
	sh.radius = 2.1
	sh.height = 0.8
	_solid(basin, Color("#9A9992"), Vector3(c.x, y + 0.4, c.y), parent, sh, 0.0, tex("bruchstein", 3.0))
	var water := CylinderMesh.new()
	water.top_radius = 1.75
	water.bottom_radius = 1.75
	water.height = 0.05
	water.radial_segments = 8
	_solid(water, Color("#7E97A8"), Vector3(c.x, y + 0.79, c.y), parent, null, 0.0, mat(Color("#7E97A8"), false))
	var col := CylinderMesh.new()
	col.top_radius = 0.22
	col.bottom_radius = 0.3
	col.height = 1.8
	col.radial_segments = 8
	var csh := CylinderShape3D.new()
	csh.radius = 0.3
	csh.height = 1.8
	_solid(col, Color("#9A9992"), Vector3(c.x, y + 1.3, c.y), parent, csh)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.6
	bowl.bottom_radius = 0.25
	bowl.height = 0.3
	bowl.radial_segments = 8
	_solid(bowl, Color("#9A9992"), Vector3(c.x, y + 2.25, c.y), parent)

## Hof des Burgguts: gepflastert, mit ovaler Raseninsel (Lage nach Plan und Luftbild)
func domaene(court: Vector2, size: Vector2, parent: Node3D) -> void:
	var y := -1e9
	for k in range(24):
		var ang := TAU * k / 24.0
		for rr in [0.0, 0.5, 1.0]:
			y = maxf(y, terrain.surface(court.x + cos(ang) * rr * size.x, court.y + sin(ang) * rr * size.y))
	y += 0.15
	var sx := size.x / 13.0
	var sz := size.y / 13.0
	var pave := CylinderMesh.new()
	pave.top_radius = 13.0
	pave.bottom_radius = 19.0
	pave.height = 3.0
	pave.radial_segments = 32
	var pm := _solid(pave, Color("#9A9992"), Vector3(court.x, y - 1.45, court.y), parent, null, 0.0, tex("pflaster", 3.0, false))
	pm.scale = Vector3(sx, 1, sz)
	pm.create_trimesh_collision()
	var lawn := CylinderMesh.new()
	lawn.top_radius = 6.0
	lawn.bottom_radius = 6.0
	lawn.height = 0.35
	lawn.radial_segments = 32
	var lm := _solid(lawn, Color("#2E6B3E"), Vector3(court.x, y + 0.08, court.y), parent, null, 0.0, tex("gras", 6.0))
	lm.scale = Vector3(sx, 1, sz)
	lm.create_trimesh_collision()
	var edge := CylinderMesh.new()
	edge.top_radius = 6.25
	edge.bottom_radius = 6.25
	edge.height = 0.25
	edge.radial_segments = 32
	var em := _solid(edge, Color("#E7E5DF"), Vector3(court.x, y + 0.02, court.y), parent, null, 0.0, tex("bruchstein", 1.6))
	em.scale = Vector3(sx, 1, sz)
	# Mülltonnen und Kisten im Hof
	var c := Vector3(court.x - size.x * 0.72, y, court.y - size.y * 0.35)
	for k in range(3):
		bin(c + Vector3(k * 0.75, 0, 0), Color("#33343A") if k != 1 else Color("#2B4A7A"), parent)
	crate(c + Vector3(-1.4, 0, 0.4), parent)
	crate(c + Vector3(-2.3, 0, 0.6), parent, 0.8, 0.3)
	crate(c + Vector3(-1.8, 0.8, 0.5), parent, 0.7, 0.6)

## Requisiten an den Hauswänden entlang der Straßen verteilen
func scatter_props(roads: Array, keep_free: Array, count: int, parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var node := Node3D.new()
	node.name = "Requisiten"
	parent.add_child(node)
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 20:
		tries += 1
		var r: Dictionary = roads[rng.randi() % roads.size()]
		var pts: Array = r["points"]
		var i := rng.randi() % (pts.size() - 1)
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var d := (b - a).normalized()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p: Vector2 = a.lerp(b, rng.randf()) + Vector2(-d.y, d.x) * side * (float(r["width"]) * 0.5 + 1.6)
		var ok := true
		for f in keep_free:
			if p.distance_to(Vector2(f[0], f[1])) < 7.0:
				ok = false
		if not ok or in_house(p, 2.0) or in_water(p, 3.5) or road_distance(p) < float(r["width"]) * 0.4:
			continue
		placed += 1
		var y := terrain.surface(p.x, p.y)
		var kind := rng.randi() % 6
		if float(r["width"]) < 3.0:
			kind = 4 + kind % 2      # auf Fußwegen nur Bänke und Blumen
		if kind <= 2:
			# geparktes Auto längs am Straßenrand
			var cp: Vector2 = p - Vector2(-d.y, d.x) * side * 0.4
			car(Vector3(cp.x, terrain.surface(cp.x, cp.y), cp.y), atan2(d.x, d.y) + (PI if rng.randf() < 0.5 else 0.0), Color(CAR_COLORS[rng.randi() % CAR_COLORS.size()]), node)
		elif kind == 3:
			bin(Vector3(p.x, y, p.y), Color("#33343A"), node)
			bin(Vector3(p.x + d.x * 0.75, y, p.y + d.y * 0.75), Color("#2B4A7A") if rng.randf() < 0.5 else Color("#6E4A33"), node)
		elif kind == 4:
			bench(Vector3(p.x, y, p.y), atan2(d.x, d.y) + PI / 2.0 * side, node)
		else:
			planter(Vector3(p.x, y, p.y), node, rng)
			planter(Vector3(p.x + d.x * 1.4, y, p.y + d.y * 1.4), node, rng)

# ---------------------------------------------------------------- Stationen und Federn
func build_stations(list: Array) -> void:
	for s in list:
		var p := Vector2(s["pos"][0], s["pos"][1])
		var area := Area3D.new()
		area.name = "Station_" + s["id"]
		area.position = Vector3(p.x, terrain.surface(p.x, p.y), p.y)
		area.set_meta("station", s)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 4.2
		cs.shape = sph
		area.add_child(cs)
		var mark := Label3D.new()
		mark.name = "Marker"
		mark.text = "!"
		mark.font = preload("res://02_Game/UI/fonts/Fraunces-600.woff2")
		mark.font_size = 200
		mark.outline_size = 44
		mark.modulate = Color("#7A2B30")
		mark.outline_modulate = Color("#FAF9F6")
		mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mark.position = Vector3(0, 3.4, 0)
		area.add_child(mark)
		root.add_child(area)
		stations.append(area)
		_board(area, s["title"])

## Schautafel des Schreiberlings, zur Straße gedreht
func _board(area: Area3D, title: String) -> void:
	var p := Vector2(area.position.x, area.position.z)
	var best := Vector2.ZERO
	var bd := 1e9
	for sg in _road_segs:
		if sg[0].distance_to(p) > 60.0:
			continue
		var ab: Vector2 = sg[1] - sg[0]
		var t := clampf((p - sg[0]).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var q: Vector2 = sg[0] + ab * t
		if p.distance_to(q) < bd:
			bd = p.distance_to(q)
			best = q
	var n := Node3D.new()
	n.rotation.y = atan2(best.x - p.x, best.y - p.y)
	area.add_child(n)
	var panel := BoxMesh.new()
	panel.size = Vector3(1.9, 1.42, 0.08)
	var psh := BoxShape3D.new()
	psh.size = Vector3(1.9, 2.2, 0.3)
	_solid(panel, Color("#7A543A"), Vector3(0, 1.55, 0), n, psh)
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 2.5, 0.12)
	for x in [-0.98, 0.98]:
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.14, 2.5, 0.14)
		_solid(post, Color("#5A3F2C"), Vector3(x, 1.1, 0), n, sh)
	for side in [0.0, PI]:
		var s := Node3D.new()
		s.rotation.y = side
		n.add_child(s)
		_board_face(s, title)

func _board_face(n: Node3D, title: String) -> void:
	var face := QuadMesh.new()
	face.size = Vector2(1.86, 1.4)
	_solid(face, Color.WHITE, Vector3(0, 1.55, 0.05), n, null, 0.0, tex("tafel", 0.0, false))
	var l := Label3D.new()
	l.text = title
	l.font = preload("res://02_Game/UI/fonts/Fraunces-600.woff2")
	l.font_size = 60
	l.pixel_size = minf(0.0033, 0.052 / title.length())
	l.outline_size = 0
	l.modulate = Color("#7A2B30")
	l.position = Vector3(0, 2.02, 0.07)
	l.double_sided = false
	n.add_child(l)

func build_feathers(roads: Array, start: Vector2) -> void:
	var spots: Array[Vector3] = []
	for r in roads.slice(0, 7):
		var pts: Array = r["points"]
		for i in range(0, pts.size() - 1, 2):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var m := a.lerp(b, 0.5)
			if m.distance_to(start) < 8.0:
				continue      # nicht direkt vor der Kamera am Start
			spots.append(Vector3(m.x, terrain.surface(m.x, m.y) + 1.35, m.y))
	# Wegweiser aus Federn zu den Geschichten außerhalb des Ortskerns
	for r in roads:
		if not r["name"] in ["Rhenegger Straße", "Schöne Aussicht"]:
			continue
		var line: Array = r["points"]
		for i in range(line.size() - 1):
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			for k in range(int(a.distance_to(b) / 40.0)):
				var m := a.lerp(b, (k + 0.5) / int(a.distance_to(b) / 40.0))
				if m.x > (-520.0 if r["name"] == "Rhenegger Straße" else -60.0):
					spots.append(Vector3(m.x, terrain.surface(m.x, m.y) + 1.35, m.y))
	# oben auf der Kirchhofmauer
	for k in range(5):
		var m: Vector2 = church_wall[0].lerp(church_wall[1], 0.12 + k * 0.19)
		spots.append(Vector3(m.x, terrain.surface(m.x, m.y) + 2.5, m.y))
	for s in spots:
		var area := Area3D.new()
		area.name = "Feder"
		area.position = s
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 1.0
		cs.shape = sph
		area.add_child(cs)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.55, 1.1)
		mi.mesh = q
		mi.rotation.z = -0.4
		mi.material_override = cut("feder")
		area.add_child(mi)
		root.add_child(area)
		feathers.append(area)

## Zwei Windräder „Auf dem Pöhlen“ am Horizont
var rotors: Array[Node3D] = []
func windmills(spots: Array) -> void:
	for s in spots:
		var y := terrain.surface(s[0], s[1])
		var n := Node3D.new()
		n.position = Vector3(s[0], y - 1.0, s[1])
		n.rotation.y = atan2(-s[0], -s[1])
		root.add_child(n)
		n.scale = Vector3.ONE * 1.35
		var white := mat(Color("#C9CCC8"), true)
		var mast := CylinderMesh.new()
		mast.top_radius = 0.7
		mast.bottom_radius = 1.5
		mast.height = 44.0
		mast.radial_segments = 8
		_solid(mast, Color.WHITE, Vector3(0, 22, 0), n, null, 0.0, white)
		var hub := Node3D.new()
		hub.position = Vector3(0, 44, 2.0)
		n.add_child(hub)
		var head := BoxMesh.new()
		head.size = Vector3(2, 2, 5)
		_solid(head, Color.WHITE, Vector3(0, 0, -1.5), hub, null, 0.0, white)
		for k in range(3):
			var blade := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(1.9, 19.0, 0.3)
			blade.mesh = pm
			blade.material_override = white
			var arm := Node3D.new()
			arm.rotation.z = TAU * k / 3.0
			blade.position = Vector3(0, 9.6, 1.3)
			arm.add_child(blade)
			hub.add_child(arm)
		rotors.append(hub)
