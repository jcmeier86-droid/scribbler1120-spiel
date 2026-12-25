class_name Haus
extends RefCounted
## Baut Wohnhäuser aus gezeichneten Kacheln: Sockel, vorkragende Geschosse, Haustür zur Straße,
## Giebel mit Fachwerk oder Schiefer, Ziegeldach mit Überstand, Gauben und Schornstein.

const JOCH := 2.8          # Breite eines Fachwerkjochs in Metern (halbe Wandkachel)
const TINTS := ["#FFFFFF", "#FFFFFF", "#FFFCF4", "#FBF3E4", "#F6F6F0"]
const PUTZ := ["#FFFFFF", "#FFFFFF", "#FBEFD2", "#F3E2D2", "#EDEBE4"]
const DACH := ["#FFFFFF", "#FFE2CC", "#E4C8C2", "#B79C94", "#FFEBDC"]

var w: WorldBuilder
var b: Batch
var far: Batch          # vereinfachte Häuser für die Ferne

func _init(world: WorldBuilder, batch: Batch, far_batch: Batch) -> void:
	w = world
	b = batch
	far = far_batch

static func v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

func build(d: Dictionary, parent: Node3D) -> void:
	var fp: Array[Vector2] = []
	for p in d["footprint"]:
		fp.append(Vector2(p[0], p[1]))
	# Traufe über der langen Seite: fp[0]-fp[1] ist immer die Längswand
	if fp[1].distance_to(fp[2]) > fp[0].distance_to(fp[1]):
		fp = [fp[1], fp[2], fp[3], fp[0]] as Array[Vector2]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d["id"])
	var lo := 1e9
	var hi := -1e9
	for p in fp:
		var y := w.terrain.surface(p.x, p.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	var level := maxf(lo + 0.5, hi + 0.15)
	var art: String = d.get("art", "wohnhaus")
	var floors := clampi(roundi(d["height"] / 3.2), 1, 3)
	var fh := clampf(d["height"] / floors, 2.6, 3.1)
	var fw: bool = d.get("style", "") == "fachwerk"
	var tint := Color((TINTS if fw else PUTZ)[rng.randi() % 5])
	var cen := (fp[0] + fp[2]) * 0.5
	var rot := -atan2(fp[1].y - fp[0].y, fp[1].x - fp[0].x)
	var lx := fp[0].distance_to(fp[1])
	var lz := fp[1].distance_to(fp[2])
	# Sockel
	b.box(w.tex("bruchstein", 3.0), v3(cen, (level + lo - 0.8) * 0.5), Vector3(lx + 0.16, level - lo + 0.8, lz + 0.16), rot, Color("#D8D2C4"))
	# Geschosse
	var jut := 0.0
	var ring := fp
	var y0 := level
	var walls := ["fachwerk_a", "fachwerk_b"]
	for f in range(floors):
		if f > 0 and fw and art == "wohnhaus":
			jut += 0.2
			var wide := _grow(fp, cen, jut)
			for i in range(4):
				b.quad(w.tex("holz", 1.0), v3(ring[i], y0), v3(ring[(i + 1) % 4], y0), v3(wide[(i + 1) % 4], y0), v3(wide[i], y0), Vector3.DOWN)
			ring = wide
		var tex: String = "putz_a"
		if fw:
			tex = walls[(rng.randi() + f) % 2]
			if f == 0 and rng.randf() < 0.3:
				tex = "putz_a"
			if art != "wohnhaus":
				tex = "fachwerk_scheune"
		tex = d.get("wand", tex)
		for i in range(4):
			var a := ring[i]
			var c := ring[(i + 1) % 4]
			var n := maxi(1, roundi(a.distance_to(c) / JOCH))
			var out := _out(a, c, cen)
			b.quad(w.tex(tex), v3(a, y0), v3(c, y0), v3(c, y0 + fh), v3(a, y0 + fh), v3(out, 0), Rect2(0.5 * (rng.randi() % 2), 0, n * 0.5, 1), tint)
		if f == 0:
			_door(ring, cen, y0, fh, fw, tint, rng, art == "scheune", d)
		y0 += fh
	_roof(ring, cen, y0, d, fw, tint, rng)
	if d.has("extra"):
		w.marks(b).call(d["extra"], ring, cen, level, y0, parent, d)
	_far_house(fp, cen, lo, y0, d, fw, art, tint)
	# Kollision: Baukörper mit Dach als konvexe Form (Kamera und Figur stoßen sauber an)
	var pts := PackedVector3Array()
	var rh := _ridge(lz)
	for p in ring:
		pts.append(v3(p, lo - 1.0))
		pts.append(v3(p, y0))
	pts.append(v3((ring[0] + ring[3]) * 0.5, y0 + rh))
	pts.append(v3((ring[1] + ring[2]) * 0.5, y0 + rh))
	var body := StaticBody3D.new()
	body.name = d["id"]
	var cs := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	cs.shape = hull
	body.add_child(cs)
	parent.add_child(body)

## Vier Wände und ein Dach mit denselben Kacheln, etwas kleiner, damit es nah im echten Haus verschwindet
func _far_house(fp: Array[Vector2], cen: Vector2, lo: float, top: float, d: Dictionary, fw: bool, art: String, tint: Color) -> void:
	var r := _grow(fp, cen, -0.12)
	var name := "putz_a" if not fw else ("fachwerk_b" if art == "wohnhaus" else "fachwerk_scheune")
	name = d.get("wand", name)
	var wall := w.tex(name, 0.0, false)
	var rows := maxi(1, roundi((top - lo) / 3.0))
	for i in range(4):
		var a := r[i]
		var c := r[(i + 1) % 4]
		var n := maxi(1, roundi(a.distance_to(c) / JOCH))
		far.quad(wall, v3(a, lo - 0.6), v3(c, lo - 0.6), v3(c, top), v3(a, top), v3(_out(a, c, cen), 0), Rect2(0, 0, n * 0.5, rows), tint)
	var m := w.tex("schiefer" if Color(d.get("roof_color", "#7A2B30")).r < 0.4 else "dachziegel", 0.0, false)
	var rh := _ridge(fp[1].distance_to(fp[2])) - 0.15
	var r0 := v3((r[0] + r[3]) * 0.5, top + rh)
	var r1 := v3((r[1] + r[2]) * 0.5, top + rh)
	var v := v3((r[2] - r[1]).normalized(), 0.0)
	far.slope(m, [v3(r[0], top), v3(r[1], top), r1, r0], Vector3.UP - v, 2.4)
	far.slope(m, [v3(r[2], top), v3(r[3], top), r0, r1], Vector3.UP + v, 2.4)
	for g in [[r[1], r[2], r1], [r[3], r[0], r0]]:
		far.tri(wall, v3(g[0], top), v3(g[1], top), g[2], v3(_out(g[0], g[1], cen), 0), [Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0.5, 0.1)], tint)

func _grow(fp: Array[Vector2], _cen: Vector2, by: float) -> Array[Vector2]:
	var u := (fp[1] - fp[0]).normalized() * by
	var v := (fp[2] - fp[1]).normalized() * by
	return [fp[0] - u - v, fp[1] + u - v, fp[2] + u + v, fp[3] - u + v] as Array[Vector2]

static func _out(a: Vector2, c: Vector2, cen: Vector2) -> Vector2:
	var d := (c - a).normalized()
	var o := Vector2(d.y, -d.x)
	return o if o.dot((a + c) * 0.5 - cen) > 0.0 else -o

## Firsthöhe: 45°, bei breiten Hallen flacher
static func _ridge(lz: float) -> float:
	return minf(lz * 0.5, 4.6 + lz * 0.12)

func _door(ring: Array[Vector2], cen: Vector2, y0: float, fh: float, fw: bool, tint: Color, rng: RandomNumberGenerator, barn := false, d := {}) -> void:
	var own: String = d.get("tuer", "")
	var best := 0
	var bd := 1e9
	for i in range(4):
		var wm := (ring[i] + ring[(i + 1) % 4]) * 0.5
		var dd := wm.distance_to(Vector2(d["zur"][0], d["zur"][1])) if d.has("zur") else w.road_distance(wm)
		if dd < bd:
			bd = dd
			best = i
	var a := ring[best]
	var c := ring[(best + 1) % 4]
	var n := maxi(1, roundi(a.distance_to(c) / JOCH))
	var bw := a.distance_to(c) / n
	var dir := (c - a).normalized()
	var out := _out(a, c, cen)
	var p := a + dir * bw * (n / 2) + out * 0.04
	var q := p + dir * bw
	b.quad(w.tex(own if own else ("scheunentor" if barn else ("fachwerk_tuer" if fw else "putz_tuer"))), v3(p, y0), v3(q, y0), v3(q, y0 + fh), v3(p, y0 + fh), v3(out, 0), Rect2(0, 0, 1, 1), tint)
	# Stufen bis zum Boden
	var m := (p + q) * 0.5
	var ground := w.terrain.surface(m.x + out.x, m.y + out.y)
	var steps := clampi(ceili((y0 - ground) / 0.2), 1, 6)
	if barn:
		return
	for s in range(steps):
		var top := y0 - s * 0.2
		var hgt := top - ground + 0.6
		b.box(w.tex("bruchstein", 3.0), v3(m + out * (0.3 + s * 0.3), top - hgt * 0.5), Vector3(1.7, hgt, 0.34), -atan2(dir.y, dir.x), Color("#E4DED0"))
	# Laterne neben der Tür
	if rng.randf() < 0.4:
		b.box(w.mat(Color("#33343A"), false), v3(m + dir * 0.95 + out * 0.14, y0 + 2.15), Vector3(0.16, 0.3, 0.16))

func _roof(r: Array[Vector2], cen: Vector2, top: float, d: Dictionary, fw: bool, tint: Color, rng: RandomNumberGenerator) -> void:
	var u := (r[1] - r[0]).normalized()
	var v := (r[2] - r[1]).normalized()
	var lx := r[0].distance_to(r[1])
	var lz := r[1].distance_to(r[2])
	var rh := _ridge(lz)
	var over := 0.55
	var art: String = d.get("art", "wohnhaus")
	var hip: bool = d.get("roof", "gable") == "hip"
	var slate: bool = Color(d.get("roof_color", "#7A2B30")).r < 0.4 or (not fw and rng.randf() < 0.25)
	var m := w.tex("schiefer" if slate else "dachziegel")
	var col := Color.WHITE if slate else Color(DACH[rng.randi() % DACH.size()])
	var ey := top - over * rh / (lz * 0.5)
	var inset := lz * 0.45 if hip else -0.45
	var r0 := v3(cen - u * (lx * 0.5 - inset), top + rh)
	var r1 := v3(cen + u * (lx * 0.5 - inset), top + rh)
	var ext := over if hip else 0.45
	var e0 := v3(r[0] - u * ext - v * over, ey)
	var e1 := v3(r[1] + u * ext - v * over, ey)
	var e2 := v3(r[2] + u * ext + v * over, ey)
	var e3 := v3(r[3] - u * ext + v * over, ey)
	var nv := v3(v, 0.0)
	var nu := v3(u, 0.0)
	b.slope(m, [e0, e1, r1, r0], Vector3.UP - nv, 2.4, col)
	b.slope(m, [e2, e3, r0, r1], Vector3.UP + nv, 2.4, col)
	if hip:
		b.slope(m, [e1, e2, r1], Vector3.UP + nu, 2.4, col)
		b.slope(m, [e3, e0, r0], Vector3.UP - nu, 2.4, col)
	else:
		# Giebel wie auf den Fotos der Ortschronik: Fachwerk, hell oder dunkel verbrettert, verschiefert
		var kinds := ["giebel", "giebel", "giebel_bretter", "giebel_dunkel", "giebel_dunkel", "giebel_schiefer"]
		if not fw:
			kinds = ["giebel_hell", "giebel_hell", "giebel_hell", "giebel_bretter", "giebel_dunkel", "giebel_schiefer"]
		var g := w.tex(d.get("giebel", kinds[hash(d["id"] + "g") % kinds.size()]))
		var gc := tint if fw else Color.WHITE
		b.tri(g, v3(r[1], top), v3(r[2], top), v3((r[1] + r[2]) * 0.5, top + rh), nu, [Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0)], gc)
		b.tri(g, v3(r[3], top), v3(r[0], top), v3((r[3] + r[0]) * 0.5, top + rh), -nu, [Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0)], gc)
		# Windbretter am Ortgang, darunter dunkle Dachuntersicht
		var board := w.mat(Color("#4A362A"), false)
		for s in [[e0, r0, -nu], [e3, r0, -nu], [e1, r1, nu], [e2, r1, nu]]:
			var dn := Vector3.DOWN * 0.24
			b.quad(board, s[0] + dn, s[1] + dn, s[1], s[0], s[2])
	var under := w.mat(Color("#3A2C24"), false)
	b.quad(under, e0, e1, r1, r0, Vector3.DOWN + nv * 0.5)
	b.quad(under, e2, e3, r0, r1, Vector3.DOWN - nv * 0.5)
	# Gauben auf einer Dachseite
	if art != "wohnhaus":
		return
	if lz < 11.0 and (lx > 9.0 and rng.randf() < 0.45 or hip):
		var cnt := 3 if hip else 2
		for side in ([-1.0, 1.0] if hip else [-1.0 if rng.randf() < 0.5 else 1.0]):
			for k in range(cnt):
				_dormer(cen + u * lx * (0.5 if hip else 0.42) * ((k + 0.5) / cnt - 0.5) * 1.2, u, v * side, lz, top, m, col, tint)
	# Schornstein
	var cp := cen + u * lx * rng.randf_range(-0.3, 0.3) + v * 0.5
	b.box(w.tex("bruchstein", 1.6), v3(cp, top + rh + 0.25), Vector3(0.62, 1.9, 0.62), -atan2(u.y, u.x), Color("#C08A72"))
	b.box(w.mat(Color("#6B6A65"), false), v3(cp, top + rh + 1.25), Vector3(0.8, 0.12, 0.8), -atan2(u.y, u.x))

func _dormer(c: Vector2, u: Vector2, out: Vector2, lz: float, top: float, m: Material, col: Color, tint: Color) -> void:
	var yb := top + 0.9
	var front := c + out * (lz * 0.5 - 0.75)       # Dach hat 45°: Höhe = Abstand von der Traufe
	var hw := 0.72
	var h := 1.35
	var a := front - u * hw
	var e := front + u * hw
	var no := v3(out, 0.0)
	b.quad(w.tex("fachwerk_a"), v3(a, yb), v3(e, yb), v3(e, yb + h), v3(a, yb + h), no, Rect2(0.16, 0.15, 0.18, 0.55), tint)
	var ap := v3(front, yb + h + 0.55)
	b.tri(w.tex("holz"), v3(a, yb + h), v3(e, yb + h), ap, no, [Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0)])
	for s in [-1.0, 1.0]:
		var p: Vector2 = front + u * hw * s
		var side := w.tex("schiefer")
		b.tri(side, v3(p, yb), v3(p, yb + h), v3(p - out * h, yb + h), v3(u * s, 0), [Vector2(0, 0.6), Vector2(0, 0), Vector2(0.6, 0)])
		var eave: Vector2 = front + u * (hw + 0.18) * s + out * 0.2
		var ey := yb + h - 0.14
		b.slope(m, [v3(eave, ey), v3(front + out * 0.2, yb + h + 0.55), v3(front - out * (h + 0.55), yb + h + 0.55), v3(eave - out * (h + 0.1), ey)], Vector3.UP + v3(u * s, 0), 2.4, col)
