class_name Echthaus
extends RefCounted
## Baut Häuser aus dem amtlichen 3D-Gebäudemodell (LoD2): echter Umriss, echte Trauf- und Firsthöhen, echte Dachflächen.
## Fachwerk, Fenster, Türen und Ziegel sind die gezeichneten Kacheln.
## Felder je Haus (tools/amtliche_daten.py): waende = [x0, z0, x1, z1, nach außen x, z, [Weg, Höhe, …]],
## eg = Kachel fürs Erdgeschoss zur Straße (mit eg_rundum an allen Wänden), farbe = Putzton (beides von Hand, siehe "aussehen" in dorfmitte.json),
## seiten = [{nach: [x, z], wand, farbe}] eigene Kachel für Wände in eine Richtung, oben = Kachel fürs oberste Geschoss,
## giebel = "wand" heißt: Giebel wie die Wand darunter,
## dach = [freie Kanten als 0/1, [x, Höhe, z, …]], gauben, kamine.

const JOCH := Haus.JOCH
const GESCHOSS := 2.85
const TUER := 0.45                 # so viel der Kachel nimmt die Tür samt Rahmen ein

var w: WorldBuilder
var b: Batch
var far: Batch

func _init(world: WorldBuilder, batch: Batch, far_batch: Batch) -> void:
	w = world
	b = batch
	far = far_batch

func build(d: Dictionary, parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d["id"])
	var art: String = d["art"]
	var lo := 1e9
	var hi := -1e9
	for p in d["footprint"]:
		var y := w.terrain.surface(p[0], p[1])
		lo = minf(lo, y)
		hi = maxf(hi, y)
	var eave := 1e9               # niedrigste Traufe
	for wl in d["waende"]:
		eave = minf(eave, _eave(wl[6]))
	# Fußboden knapp über dem Hang, aber so, dass unten ein ganzes Geschoss bleibt
	var level := maxf(minf(hi + 0.15, eave - 2.3), lo + 0.1)
	var fw: bool = d["style"] == "fachwerk"
	var tint := Color((Haus.TINTS if fw else Haus.PUTZ)[rng.randi() % 5])
	if d.has("farbe"):
		tint = Color(d["farbe"])
	var plain := art == "anbau" and not fw and not d.has("wand")
	var name := _tile(d, fw, art, rng)
	var faces := PackedVector3Array()
	var door := _door_wall(d, level) if art != "dach" and not d.has("neben") else -1
	if art == "anbau" and door >= 0 and Vector2(d["waende"][door][0], d["waende"][door][1]).distance_to(Vector2(d["waende"][door][2], d["waende"][door][3])) < 2.4:
		door = -1
	if art == "dach":
		_posts(d, eave)
	else:
		for i in range(d["waende"].size()):
			_wall(d["waende"][i], d, level, lo, fw, name, plain, tint, rng, i == door, faces)
	_roof(d, rng, faces)
	if art == "wohnhaus":
		for g in d.get("gauben", []):
			_dormer(g, d, tint, fw)
		_chimneys(d, rng)
	if d.has("extra"):
		_extra(d, level, eave, parent)
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = d["id"]
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)

static func _eave(prof: Array) -> float:
	return minf(prof[1], prof[-1])

func _tile(d: Dictionary, fw: bool, art: String, rng: RandomNumberGenerator) -> String:
	if d.has("wand"):
		return d["wand"]
	if not fw:
		return "putz_a"
	return "fachwerk_scheune" if art != "wohnhaus" else ["fachwerk_a", "fachwerk_b"][rng.randi() % 2]

## Wand mit der Haustür: nah an der Straße, breit und hoch genug
func _door_wall(d: Dictionary, level: float) -> int:
	var best := -1
	var bd := 1e9
	for i in range(d["waende"].size()):
		var wl: Array = d["waende"][i]
		var a := Vector2(wl[0], wl[1])
		var c := Vector2(wl[2], wl[3])
		if a.distance_to(c) < 1.9 or _eave(wl[6]) - level < 2.0:
			continue
		var m := (a + c) * 0.5
		var dd := m.distance_to(Vector2(d["zur"][0], d["zur"][1])) if d.has("zur") else w.road_distance(m)
		dd -= minf(a.distance_to(c), 9.0) * 0.35
		if dd < bd:
			bd = dd
			best = i
	return best

func _to_road(m: Vector2, o: Vector2) -> bool:
	var r := w.nearest_road(m) - m
	return r.length() < 16.0 and r.normalized().dot(o) > 0.35

func _wall(wl: Array, d: Dictionary, level: float, lo: float, fw: bool, name: String, plain: bool, tint: Color, rng: RandomNumberGenerator, door: bool, faces: PackedVector3Array) -> void:
	var a := Vector2(wl[0], wl[1])
	var c := Vector2(wl[2], wl[3])
	var o := Vector2(wl[4], wl[5])
	var on := Haus.v3(o, 0.0)
	var ln := a.distance_to(c)
	var u := (c - a) / ln
	var prof: Array = wl[6]
	var eave := _eave(prof)
	var top := eave
	for k in range(1, prof.size(), 2):
		top = maxf(top, prof[k])
	if top - eave < 0.35:
		eave = top
	var foot := lo - 0.8
	var art: String = d["art"]
	# Sockel aus Bruchstein, steht ein wenig vor
	var so := o * 0.06
	var ground := minf(w.terrain.surface(a.x, a.y), w.terrain.surface(c.x, c.y)) - 0.7
	b.quad(w.tex("bruchstein", 3.0), Haus.v3(a + so, ground), Haus.v3(c + so, ground), Haus.v3(c + so, minf(level, eave)), Haus.v3(a + so, minf(level, eave)), on, Rect2(0, 0, 1, 1), Color("#D8D2C4"))
	var h := eave - level
	var n := maxi(1, roundi(ln / (4.4 if name == "rolltor" else JOCH)))
	var blank := plain or ln < 1.7
	for s in d.get("seiten", []):
		if o.dot(Vector2(s["nach"][0], s["nach"][1]).normalized()) > 0.8:
			name = s["wand"]
			tint = Color(s.get("farbe", "#FFFFFF"))
			break
	var bare: String = {"stein_fenster": "bruchstein", "backstein": "giebel_backstein"}.get(d.get("wand", ""), "fachwerk_scheune" if fw else "putz_glatt")
	var m := w.tex(bare if blank else name, 3.0 if blank and bare == "bruchstein" else 0.0)
	if h > 0.3:
		var floors: int = clampi(d["geschosse"], 1, maxi(1, floori(h / 2.4))) if d.has("geschosse") else maxi(1, roundi(h / GESCHOSS))
		var fh := h / floors
		var y0 := level
		for f in range(floors):
			var t: Material = m
			if fw and art == "wohnhaus" and not blank and not d.has("wand"):
				t = w.tex("putz_a") if f == 0 and hash(d["id"] + "eg") % 10 < 3 else w.tex(["fachwerk_a", "fachwerk_b"][(hash(d["id"]) + f) % 2])
			if f == 0 and d.has("eg") and not blank and ln > 3.5 and (d.has("eg_rundum") or _to_road((a + c) * 0.5, o)):
				t = w.tex(d["eg"])      # Ladenfront zur Straße
			var hoch: bool = d.has("oben") and f == floors - 1 and floors > 1
			if hoch:
				t = w.tex(d["oben"])
			b.quad(t, Haus.v3(a, y0), Haus.v3(c, y0), Haus.v3(c, y0 + fh), Haus.v3(a, y0 + fh), on, Rect2(0.5 * (rng.randi() % 2), 0, n * 0.5, 1), Color.WHITE if hoch else tint)
			if f > 0 and fw and art == "wohnhaus":
				# Balkenkopfzone zwischen den Geschossen
				var p := o * 0.09
				b.quad(w.tex("holz", 1.0), Haus.v3(a + p, y0 - 0.12), Haus.v3(c + p, y0 - 0.12), Haus.v3(c + p, y0 + 0.12), Haus.v3(a + p, y0 + 0.12), on)
			if f == 0 and door:
				_door(a, u, o, ln, n, y0, minf(fh, 3.1), d, fw, tint, rng)
			y0 += fh
	# Giebel über der Traufe
	if top > eave:
		_gable(a, u, ln, on, prof, eave, top, d, fw, m, blank, tint)
	# Kollision und Fernansicht
	var pts := PackedVector3Array([Haus.v3(a, foot), Haus.v3(c, foot), Haus.v3(c, eave), Haus.v3(a, foot), Haus.v3(c, eave), Haus.v3(a, eave)])
	faces.append_array(pts)
	var rows := maxi(1, roundi((eave - ground) / 3.0))
	var ins := o * -0.12
	var fm := w.tex(bare if blank else name, 3.0 if blank and bare == "bruchstein" else 0.0, false)
	far.quad(fm, Haus.v3(a + ins, ground), Haus.v3(c + ins, ground), Haus.v3(c + ins, eave), Haus.v3(a + ins, eave), on, Rect2(0, 0, n * 0.5, rows), tint)
	if top > eave:
		var mid := a + u * ln * 0.5
		for k in range(0, prof.size() - 2, 2):
			var p: Vector2 = a + u * prof[k]
			var q: Vector2 = a + u * prof[k + 2]
			var tr := [Haus.v3(mid, eave), Haus.v3(p, prof[k + 1]), Haus.v3(q, prof[k + 3])]
			faces.append_array(PackedVector3Array(tr))
			var fi := Haus.v3(ins, 0.0)
			far.tri(fm, tr[0] + fi, tr[1] + fi, tr[2] + fi, on, [Vector2(0.5, 0.5), Vector2(0.2, 0.3), Vector2(0.8, 0.3)], tint)

func _gable(a: Vector2, u: Vector2, ln: float, on: Vector3, prof: Array, eave: float, top: float, d: Dictionary, fw: bool, wall: Material, blank: bool, tint: Color) -> void:
	# Lage und Breite des Firsts auf der Wand
	var t0 := 1e9
	var t1 := -1e9
	for k in range(0, prof.size(), 2):
		if prof[k + 1] > top - 0.15:
			t0 = minf(t0, prof[k])
			t1 = maxf(t1, prof[k])
	var mid := (t0 + t1) * 0.5
	var drawn: bool = not blank and d.get("giebel", "") != "wand" and ln > 3.4 and top - eave > 1.3 and mid > ln * 0.22 and mid < ln * 0.78
	var m := wall
	var col := tint
	if drawn:
		var kinds := ["giebel", "giebel", "giebel_bretter", "giebel_dunkel", "giebel_dunkel", "giebel_schiefer"]
		if not fw:
			kinds = ["giebel_hell", "giebel_hell", "giebel_hell", "giebel_bretter", "giebel_dunkel", "giebel_schiefer"]
		m = w.tex(d.get("giebel", kinds[hash(d["id"] + "g") % kinds.size()]))
		col = tint if fw else Color.WHITE
	var peak := (top - eave) / maxf(1.0 - (t1 - t0) / ln, 0.3)      # gedachte Spitze, beim Krüppelwalm über dem Dach
	var uv := func(t: float, y: float) -> Vector2:
		if drawn:
			return Vector2(0.5 * t / mid if t < mid else 0.5 + 0.5 * (t - mid) / (ln - mid), 1.0 - (y - eave) / peak)
		return Vector2(t / JOCH * 0.5, 0.9 - (y - eave) / GESCHOSS * 0.4)
	var c := Haus.v3(a + u * mid, eave)
	for k in range(0, prof.size() - 2, 2):
		var p := Haus.v3(a + u * prof[k], prof[k + 1])
		var q := Haus.v3(a + u * prof[k + 2], prof[k + 3])
		b.tri(m, c, p, q, on, [uv.call(mid, eave), uv.call(prof[k], prof[k + 1]), uv.call(prof[k + 2], prof[k + 3])], col)
	for e in [[0.0, prof[1]], [ln, prof[-1]]]:
		if e[1] > eave + 0.05:
			var p := Haus.v3(a + u * e[0], e[1])
			b.tri(m, c, Haus.v3(a + u * e[0], eave), p, on, [uv.call(mid, eave), uv.call(e[0], eave), uv.call(e[0], e[1])], col)

func _door(a: Vector2, u: Vector2, o: Vector2, ln: float, n: int, y0: float, fh: float, d: Dictionary, fw: bool, tint: Color, rng: RandomNumberGenerator) -> void:
	var art: String = d["art"]
	var bw := ln / n
	var p := a + u * bw * (n / 2) + o * 0.04
	var name: String = d.get("tuer", "scheunentor" if art != "wohnhaus" else ("fachwerk_tuer" if fw else "putz_tuer"))
	var platz := 9.0
	if art == "wohnhaus":
		platz = _vorplatz(p + u * bw * 0.5, u, o, bw * TUER * 0.5)
		if platz < 0.5:
			# die Straße reicht bis an die Wand: Haustür zu ebener Erde statt Treppe auf der Fahrbahn
			y0 = minf(y0, w.terrain.surface(p.x + u.x * bw * 0.5 + o.x * 0.3, p.y + u.y * bw * 0.5 + o.y * 0.3) + 0.12)
			p += o * 0.05
	b.quad(w.tex(name), Haus.v3(p, y0), Haus.v3(p + u * bw, y0), Haus.v3(p + u * bw, y0 + fh), Haus.v3(p, y0 + fh), Haus.v3(o, 0.0), Rect2(0, 0, 1, 1), tint)
	if art != "wohnhaus" or platz < 0.5:
		return
	var m := p + u * bw * 0.5
	_treppe(m, u, o, bw * TUER + 0.24, y0, platz)
	if rng.randf() < 0.4:
		b.box(w.mat(Color("#33343A"), false), Haus.v3(m + u * 0.95 + o * 0.14, y0 + 2.15), Vector3(0.16, 0.3, 0.16))

## So weit reicht der eigene Grund vor der Tür, bevor Gehweg oder Straße anfangen (höchstens 3 m)
func _vorplatz(m: Vector2, u: Vector2, o: Vector2, halb: float) -> float:
	var t := 0.2
	while t < 3.0:
		for s in [-halb, 0.0, halb]:
			if w.strassenrand(m + u * s + o * t) < 0.0:
				return t - 0.2
		t += 0.2
	return 3.0

## Stufen so breit wie die Tür: geradeaus, wenn davor Platz ist, sonst ein Podest mit Stufen an der Wand entlang
func _treppe(m: Vector2, u: Vector2, o: Vector2, breit: float, y0: float, platz: float) -> void:
	const HOCH := 0.18
	const TIEF := 0.3
	var stein := w.tex("bruchstein", 3.0)
	var hell := Color("#E4DED0")
	var rot := -atan2(u.y, u.x)
	var vorn := w.terrain.surface(m.x + o.x, m.y + o.y)
	var n := clampi(ceili((y0 - vorn) / HOCH), 1, 12)
	if n * TIEF <= platz:
		for s in range(n):
			var q := m + o * ((s + 0.5) * TIEF)
			var boden := w.terrain.surface(q.x, q.y)
			var top := y0 - 0.02 - s * HOCH
			if s > 0 and top < boden + 0.04:
				break
			b.box(stein, Haus.v3(q, (top + boden - 0.4) * 0.5), Vector3(breit, top - boden + 0.4, TIEF + 0.03), rot, hell)
		return
	var tief := minf(platz, 1.1)
	# zur höheren Seite, dort braucht es weniger Stufen
	var weit := breit * 0.5 + 1.2
	var dir := 1.0 if w.terrain.surface(m.x + u.x * weit, m.y + u.y * weit) >= w.terrain.surface(m.x - u.x * weit, m.y - u.y * weit) else -1.0
	var mitte := m + o * tief * 0.5
	b.box(stein, Haus.v3(mitte, (y0 - 0.02 + vorn - 0.5) * 0.5), Vector3(breit, y0 - 0.02 - vorn + 0.5, tief), rot, hell)
	var zuletzt := mitte
	for s in range(1, 13):
		var q := mitte + u * dir * (breit * 0.5 + (s - 0.5) * TIEF)
		var boden := w.terrain.surface(q.x, q.y)
		var top := y0 - 0.02 - s * HOCH
		if top < boden + 0.04:
			break
		b.box(stein, Haus.v3(q, (top + boden - 0.4) * 0.5), Vector3(TIEF + 0.03, top - boden + 0.4, tief), rot, hell)
		zuletzt = q
	if y0 - vorn > 0.7:                        # Geländer an der Straßenseite
		var eisen := w.mat(Color("#33343A"), false)
		var g0 := m + o * (tief - 0.05) - u * dir * breit * 0.5
		var g1 := m + o * (tief - 0.05) + u * dir * breit * 0.5
		for g: Vector2 in [g0, (g0 + g1) * 0.5, g1]:
			b.box(eisen, Haus.v3(g, y0 + 0.45), Vector3(0.05, 0.95, 0.05), rot)
		b.box(eisen, Haus.v3((g0 + g1) * 0.5, y0 + 0.92), Vector3(breit, 0.05, 0.05), rot)

func _roof(d: Dictionary, rng: RandomNumberGenerator, faces: PackedVector3Array) -> void:
	var slate: bool = d["roof_color"] != "#7A2B30"
	var flat: bool = d.get("flach", false)
	var col := (Color.WHITE if slate else Color(Haus.DACH[rng.randi() % Haus.DACH.size()]))
	var m: Material = w.mat(Color("#8B8A85"), true) if flat else w.tex("schiefer" if slate else "dachziegel")
	var fm: Material = w.mat(Color("#8B8A85"), false) if flat else w.tex("schiefer" if slate else "dachziegel", 0.0, false)
	var under := w.mat(Color("#3A2C24"), false)
	var board := w.mat(Color("#4A362A") if not flat else Color("#6B6A65"), false)
	for r in d["dach"]:
		var q: Array = r[1]
		var pts := PackedVector3Array()
		var flat2 := PackedVector2Array()
		for i in range(0, q.size(), 3):
			pts.append(Vector3(q[i], q[i + 1], q[i + 2]))
			flat2.append(Vector2(q[i], q[i + 2]))
		var tris := Geometry2D.triangulate_polygon(flat2)
		if tris.is_empty():
			for i in range(1, pts.size() - 1):
				tris.append_array([0, i, i + 1])
		var cen := Vector3.ZERO
		for p in pts:
			cen += p / pts.size()
		for i in range(0, tris.size(), 3):
			var t := [pts[tris[i]], pts[tris[i + 1]], pts[tris[i + 2]]]
			b.slope(m, t, Vector3.UP, 2.4, col)
			b.tri(under, t[0] + Vector3.DOWN * 0.06, t[1] + Vector3.DOWN * 0.06, t[2] + Vector3.DOWN * 0.06, Vector3.DOWN)
			var dn := Vector3.DOWN * 0.18
			far.slope(fm, [t[0] + dn, t[1] + dn, t[2] + dn], Vector3.UP, 2.4, col)
			faces.append_array(PackedVector3Array(t))
		# Trauf- und Windbretter an den freien Kanten
		var free: String = r[0]
		for i in range(pts.size()):
			if free[i] == "1":
				var e0 := pts[i]
				var e1 := pts[(i + 1) % pts.size()]
				var out := (e1 - e0).cross(Vector3.UP).normalized()
				if out.dot((e0 + e1) * 0.5 - cen) < 0.0:
					out = -out
				var dn2 := Vector3.DOWN * (0.34 if flat else 0.22)
				b.quad(board, e0 + dn2, e1 + dn2, e1, e0, out)

## Offene Unterstände (Carports, Überdachungen): nur Pfosten
func _posts(d: Dictionary, eave: float) -> void:
	for p in d["footprint"]:
		var y := w.terrain.surface(p[0], p[1])
		var top := eave if eave < 1e8 else y + 2.4
		b.box(w.mat(Color("#6A4A36"), true), Vector3(p[0], (y + top) * 0.5, p[1]), Vector3(0.18, maxf(top - y, 0.5) + 0.1, 0.18))

## Gaube an der gemessenen Stelle: [x, Höhe, z, hangabwärts x, z, Dachneigung, halbe Breite]
func _dormer(g: Array, d: Dictionary, tint: Color, fw: bool) -> void:
	var slate: bool = d["roof_color"] != "#7A2B30"
	var m := w.tex("schiefer" if slate else "dachziegel")
	var out := Vector2(g[3], g[4])
	var u := Vector2(-out.y, out.x)
	var front := Vector2(g[0], g[2])
	var pitch: float = g[5]
	var hw: float = g[6]
	var yb: float = g[1] - 0.05
	var h := 1.4
	var no := Haus.v3(out, 0.0)
	var a := front - u * hw
	var e := front + u * hw
	var n := maxi(1, roundi(hw * 2.0 / 1.5))
	for k in range(n):
		var p := a.lerp(e, float(k) / n)
		var q := a.lerp(e, float(k + 1) / n)
		b.quad(w.tex("fachwerk_a" if fw else "putz_a"), Haus.v3(p, yb), Haus.v3(q, yb), Haus.v3(q, yb + h), Haus.v3(p, yb + h), no, Rect2(0.16, 0.15, 0.18, 0.55), tint)
	var wide := hw > 1.3
	var up := 0.3 if wide else 0.62         # breite Gauben mit Schleppdach, schmale mit Giebel
	var ru := Haus.v3(u, 0.0)
	var f := Haus.v3(front, 0.0)
	for s in [-1.0, 1.0]:
		var p: Vector2 = front + u * hw * s
		b.tri(w.tex("schiefer"), Haus.v3(p, yb), Haus.v3(p, yb + h), Haus.v3(p - out * h / pitch, yb + h), Haus.v3(u * s, 0.0), [Vector2(0, 0.6), Vector2(0, 0), Vector2(0.6, 0)])
		if not wide:
			var ev: Vector3 = f + ru * (hw + 0.18) * s + Vector3.UP * (yb + h - 0.12)
			var tp: Vector3 = f + Vector3.UP * (yb + h + up)
			b.slope(m, [ev + no * 0.2, tp + no * 0.2, tp - no * ((h + up) / pitch), ev - no * (h / pitch)], Vector3.UP + ru * s, 2.4)
	if wide:
		var y1 := yb + h
		var back := (h + up) / maxf(pitch - 0.12, 0.3)
		b.slope(m, [f - ru * (hw + 0.2) + no * 0.25 + Vector3.UP * (y1 - 0.03), f + ru * (hw + 0.2) + no * 0.25 + Vector3.UP * (y1 - 0.03),
			f + ru * (hw + 0.2) - no * back + Vector3.UP * (y1 + back * 0.12), f - ru * (hw + 0.2) - no * back + Vector3.UP * (y1 + back * 0.12)], Vector3.UP, 2.4)
	else:
		b.tri(w.tex("holz"), Haus.v3(a, yb + h), Haus.v3(e, yb + h), f + Vector3.UP * (yb + h + up), no, [Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0)])

func _chimneys(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var list: Array = d.get("kamine", [])
	if list.is_empty() and not d.has("neben") and not d.get("flach", false):
		# nichts gemessen: einer am First
		var best := Vector3(0, -1e9, 0)
		var prev := Vector3.ZERO
		for r in d["dach"]:
			for i in range(0, r[1].size(), 3):
				var p := Vector3(r[1][i], r[1][i + 1], r[1][i + 2])
				if p.y > best.y - 0.3 and best.y > -1e8 and p.distance_to(best) > 2.0:
					prev = p
				if p.y > best.y:
					best = p
		var at := best.lerp(prev, rng.randf_range(0.25, 0.75)) if prev != Vector3.ZERO else best
		list = [[at.x, at.y - 0.3, at.z]]
	for c in list:
		b.box(w.tex("bruchstein", 1.6), Vector3(c[0], c[1] + 0.35, c[2]), Vector3(0.62, 1.9, 0.62), 0.0, Color("#C08A72"))
		b.box(w.mat(Color("#6B6A65"), false), Vector3(c[0], c[1] + 1.35, c[2]), Vector3(0.8, 0.12, 0.8))

## Besondere Bauteile rechnen mit einem Rechteck: kleinstes umschließendes Rechteck, Längsseite zuerst
func _extra(d: Dictionary, level: float, eave: float, parent: Node3D) -> void:
	var best := 1e9
	var ring: Array[Vector2] = []
	var f: Array = d["footprint"]
	for i in range(f.size()):
		var u := (Vector2(f[(i + 1) % f.size()][0], f[(i + 1) % f.size()][1]) - Vector2(f[i][0], f[i][1])).normalized()
		var v := Vector2(-u.y, u.x)
		var r := Rect2(Vector2(f[0][0], f[0][1]).dot(u), Vector2(f[0][0], f[0][1]).dot(v), 0, 0)
		for p in f:
			r = r.expand(Vector2(Vector2(p[0], p[1]).dot(u), Vector2(p[0], p[1]).dot(v)))
		if r.get_area() < best:
			best = r.get_area()
			var x := [u * r.position.x, u * r.end.x]
			var y := [v * r.position.y, v * r.end.y]
			ring = [x[0] + y[0], x[1] + y[0], x[1] + y[1], x[0] + y[1]] as Array[Vector2]
	if ring[1].distance_to(ring[2]) > ring[0].distance_to(ring[1]):
		ring = [ring[1], ring[2], ring[3], ring[0]] as Array[Vector2]
	var first := -1e9
	for r in d["dach"]:
		for i in range(1, r[1].size(), 3):
			first = maxf(first, r[1][i])
	d["neigung"] = (first - eave) / (ring[1].distance_to(ring[2]) * 0.5)
	w.marks(b).call(d["extra"], ring, (ring[0] + ring[2]) * 0.5, level, eave, parent, d)
