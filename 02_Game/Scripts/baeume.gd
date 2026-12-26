class_name Baeume
extends RefCounted
## Bäume mit dichten, gezeichneten Laubkronen. Wenige gemeinsame Netze, viele Exemplare (MultiMesh),
## damit die Welt auch auf dem Handy flüssig bleibt.

const GREENS := ["#6F9A4E", "#5C8A48", "#84A656", "#4E7D4A", "#97AD5C", "#6E9458"]

const GRID := 60.0            # Kantenlänge der Gebiete in Metern
const HOEHE := 6.8           # Höhe eines Baums in Größe 1
const NEAR := 75.0            # bis hier volle Baumkronen

var w: WorldBuilder
var _crowns: Array[ArrayMesh] = []
var _trunk: ArrayMesh
var _far: ArrayMesh
var _wood_mesh: ArrayMesh
var _bush: ArrayMesh
var _bushes := []
var _inst := [[], [], []]     # je Kronenform: [Transform3D, Color]
var _wood: Array[Transform3D] = []

func _init(world: WorldBuilder) -> void:
	w = world
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in range(3):
		_crowns.append(_crown(rng, 10, 7, 4, k))
	_far = _crown(rng, 3, 6, 4, 1)
	_wood_mesh = _crown(rng, 2, 6, 4, 1)
	_bush = _crown(rng, 5, 6, 4, 2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_limb(st, Vector3.ZERO, Vector3(0.05, 3.6, 0.0), 0.32, 0.16)
	for k in range(4):
		var a := TAU * k / 4.0 + 0.4
		_limb(st, Vector3(0.02, 2.1 + 0.2 * k, 0), Vector3(cos(a) * 1.25, 3.7 + 0.15 * k, sin(a) * 1.25), 0.12, 0.05)
	_trunk = st.commit()

func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3(0.3, 0.1, 1)).normalized()
	var t := d.cross(s)
	for k in range(6):
		var o0 := s * cos(TAU * k / 6.0) + t * sin(TAU * k / 6.0)
		var o1 := s * cos(TAU * (k + 1) / 6.0) + t * sin(TAU * (k + 1) / 6.0)
		var v := [a + o0 * r0, a + o1 * r0, b + o1 * r1, b + o0 * r1]
		WorldBuilder.tri(st, v[0], v[1], v[2], o0 + o1)
		WorldBuilder.tri(st, v[0], v[2], v[3], o0 + o1)

## Krone aus verbeulten Laubballen; unten dunkel, oben hell
func _crown(rng: RandomNumberGenerator, blobs: int, seg: int, rings: int, form: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide: float = [1.75, 1.45, 2.05][form]
	var tall: float = [2.0, 2.7, 1.5][form]
	var mid := Vector3(0, 3.2 + tall * 0.75, 0)
	for k in range(blobs):
		var u := (k + 0.5) / blobs
		var ang := k * 2.4 + rng.randf() * 0.4
		var y := lerpf(-1.0, 1.0, u)
		var ring := sqrt(maxf(0.0, 1.0 - y * y))
		var c := mid + Vector3(cos(ang) * ring * wide, y * tall * 0.62, sin(ang) * ring * wide)
		var r := rng.randf_range(1.05, 1.5) * (0.92 if y > 0.6 else 1.0)
		if blobs < 6:
			r *= 1.35
		var seedv := rng.randf() * 10.0
		var pt := func(i: int, j: int) -> Vector3:
			var th := TAU * (i % seg) / seg
			var ph := PI * j / rings
			var dir := Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
			return c + dir * r * (1.0 + 0.13 * sin(th * 4.0 + seedv) * sin(ph * 3.0 + seedv))
		for i in range(seg):
			for j in range(rings):
				var p := [pt.call(i, j), pt.call(i + 1, j), pt.call(i + 1, j + 1), pt.call(i, j + 1)]
				var uv := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]
				for t in [[0, 2, 1], [0, 3, 2]]:
					if (j == 0 and t[2] == 1) or (j == rings - 1 and t[1] == 3):
						continue
					var tv := [p[t[0]], p[t[1]], p[t[2]]]
					var fn: Vector3 = (tv[1] - tv[0]).cross(tv[2] - tv[0])
					if fn.dot(tv[0] + tv[1] + tv[2] - c * 3.0) > 0.0:
						t = [t[0], t[2], t[1]]
					for q in t:
						var pos: Vector3 = p[q]
						var shade := clampf(0.62 + 0.42 * (pos.y - 2.6) / (tall * 1.5 + 1.4), 0.5, 1.12)
						st.set_color(Color(shade, shade, shade * 0.95))
						st.set_normal(((pos - c).normalized() + (pos - mid).normalized() * 0.5).normalized())
						st.set_uv(uv[q] * Vector2(0.42, 0.36) + Vector2(seedv, seedv * 0.7))
						st.add_vertex(pos)
	return st.commit()

func tree(p: Vector2, s: float, rng: RandomNumberGenerator, parent: Node3D) -> void:
	var y := w.terrain.surface(p.x, p.y)
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s))
	var t := Transform3D(b, Vector3(p.x, y - 0.1, p.y))
	_inst[rng.randi() % 3].append([t, Color(GREENS[rng.randi() % GREENS.size()])])
	_wood.append(t)
	var body := StaticBody3D.new()
	body.position = Vector3(p.x, y, p.y)
	body.collision_layer = 2          # hält die Figur auf, nicht die Kamera
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.36 * s
	cyl.height = 3.0
	cs.shape = cyl
	cs.position.y = 1.5
	body.add_child(cs)
	parent.add_child(body)

## Busch: Krone ohne Stamm, in den Boden gesetzt
func bush(p: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	var y := w.terrain.surface(p.x, p.y)
	var k := 0.34 * s
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k * 1.25, k, k * 1.1))
	_bushes.append([Transform3D(b, Vector3(p.x, y - 2.9 * k, p.y)), Color(GREENS[rng.randi() % GREENS.size()])])

func flush(parent: Node3D) -> void:
	var leaf := w.tex("laub", 0.0, true, {"shade_floor": 0.55, "hatch_strength": 0.22, "watercolor": 0.1})
	# nahe Bäume mit voller Krone und Kontur, ferne als einfaches Laub: das schont Handys
	var all := []
	for k in range(3):
		_multi(_crowns[k], _inst[k], leaf, parent, true, 0.0, NEAR)
		for e in _inst[k]:
			all.append(e)
	_multi(_far, all, w.tex("laub", 0.0, false, {"shade_floor": 0.55, "hatch_strength": 0.0, "watercolor": 0.1}), parent, false, NEAR, 0.0)
	_multi(_bush, _bushes, leaf, parent, true, 0.0, 90.0)
	var wood := []
	for t in _wood:
		wood.append([t, Color.WHITE])
	_multi(_trunk, wood, w.mat(Color("#6A4C38"), true), parent, true, 0.0, 150.0)

func _multi(mesh: Mesh, list: Array, m: Material, parent: Node3D, shadow := true, from := 0.0, to := 0.0, grid := GRID) -> void:
	# nach Gebieten teilen, damit nur gezeichnet wird, was im Bild ist
	var cells := {}
	for e in list:
		var key := Vector2i(floori(e[0].origin.x / grid), floori(e[0].origin.z / grid))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(e)
	for key in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = cells[key].size()
		for i in range(cells[key].size()):
			mm.set_instance_transform(i, cells[key][i][0])
			mm.set_instance_color(i, cells[key][i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.visibility_range_begin = from
		mi.visibility_range_end = to
		if from + to > 0.0:
			mi.add_to_group("sichtweite")
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

## Wald und Gebüsch in den Flächen aus der Karte
func forest(parent: Node3D, woods: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 44
	var list := []
	for f in woods:
		var poly := PackedVector2Array()
		var box := Rect2(f["points"][0][0], f["points"][0][1], 0, 0)
		for q in f["points"]:
			var v := Vector2(q[0], q[1])
			poly.append(v)
			box = box.expand(v)
		var scrub: bool = f["art"] == "busch"
		var gap := 9.0 if scrub else 11.5
		var x := box.position.x
		while x < box.end.x:
			var z := box.position.y
			while z < box.end.y:
				var p := Vector2(x + rng.randf_range(-0.42, 0.42) * gap, z + rng.randf_range(-0.42, 0.42) * gap)
				z += gap
				if not Geometry2D.is_point_in_polygon(p, poly) or w.road_distance(p) < 7.0 or w.in_house(p, 4.0) or w.in_water(p, 3.4):
					continue
				var s := rng.randf_range(0.8, 1.2) if scrub else rng.randf_range(1.9, 2.7)
				var y := w.terrain.surface(p.x, p.y) - (1.9 if scrub else 1.3) * s
				list.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 1.1, s)), Vector3(p.x, y, p.y)), Color(GREENS[rng.randi() % GREENS.size()]).darkened(0.02 if scrub else 0.14)])
			x += gap
	# Stämme nur in der Nähe, sonst schweben die Kronen am Hang
	var staemme := []
	for e in list:
		if e[0].basis.y.length() > 1.6:
			staemme.append([e[0], Color.WHITE])
	_multi(_trunk, staemme, w.mat(Color("#6A4C38"), true), parent, false, 0.0, 170.0)
	_multi(_wood_mesh, list, w.tex("laub", 0.0, false, {"shade_floor": 0.55, "hatch_strength": 0.0, "watercolor": 0.1}), parent, false, 0.0, 0.0, 140.0)
