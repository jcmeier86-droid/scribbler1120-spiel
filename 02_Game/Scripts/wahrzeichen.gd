class_name Wahrzeichen
extends RefCounted
## Besondere Bauteile einzelner Häuser und Plätze, gezeichnet nach Fotos in der Ortschronik:
## Burggut (S. 385), Postamt (S. 370 und 372), Dorfplatz (S. 419 und 420), Wirme am Kattwinkel (S. 87 und 424),
## umgebaute Scheune in der Arolser Straße (S. 422). Telefonzelle, Wegweiser, Bank und Ehrenmal nach Ortsansicht.

const SANDSTEIN := Color("#DCC39A")
const DUNKEL := Color("#33343A")
const GELB := Color("#E9B93A")

var w: WorldBuilder
var b: Batch

func _init(world: WorldBuilder, batch: Batch) -> void:
	w = world
	b = batch

static func v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

## Hauswand, die am ehesten zu einem Punkt zeigt: [Anfang, Ende, Richtung nach außen]
static func seite(ring: Array[Vector2], cen: Vector2, to: Vector2, sides := [0, 1, 2, 3]) -> Array:
	var best := []
	for i in sides:
		var o := Haus._out(ring[i], ring[(i + 1) % 4], cen)
		if best.is_empty() or o.dot(to - cen) > best[2].dot(to - cen):
			best = [ring[i], ring[(i + 1) % 4], o]
	return best

## Flacher Dreiecksgiebel mit rundem Fenster über der Traufe, Vorbau mit Ziegeldach vor der Haustür
func burggut(ring: Array[Vector2], cen: Vector2, y0: float, top: float, _parent: Node3D, _d: Dictionary) -> void:
	var s := seite(ring, cen, w.court, [0, 2])
	var o: Vector2 = s[2]
	var u: Vector2 = (s[1] - s[0]).normalized()
	var m: Vector2 = (s[0] + s[1]) * 0.5
	var on := v3(o, 0.0)
	var ur := v3(u, 0.0)
	var tile := w.tex("dachziegel")
	var front := v3(m + o * 0.62, top + 0.1)
	var l := front - ur * 3.3
	var r := front + ur * 3.3
	var ap := front + Vector3.UP * 1.85
	b.tri(w.mat(Color("#8E929C"), true), l, r, ap, on)
	for e in [l, r]:
		var side: Vector3 = (e - front).normalized()
		b.slope(tile, [e + on * 0.2, ap + on * 0.2 + Vector3.UP * 0.12, ap - on * 2.6 + Vector3.UP * 0.12, e - on * 0.6], Vector3.UP * 2.0 + side, 2.4)
		var f: Vector3 = on * 0.22
		b.quad(w.mat(Color("#7A2B30"), true), e + f - Vector3.UP * 0.2, ap + f - Vector3.UP * 0.2, ap + f + Vector3.UP * 0.12, e + f + Vector3.UP * 0.12, on)
	var c := front + on * 0.04 + Vector3.UP * 0.74
	for k in range(16):
		var d0 := ur * cos(TAU * k / 16.0) + Vector3.UP * sin(TAU * k / 16.0)
		var d1 := ur * cos(TAU * (k + 1) / 16.0) + Vector3.UP * sin(TAU * (k + 1) / 16.0)
		b.tri(w.mat(Color("#FAF9F6"), false), c, c + d0 * 0.62, c + d1 * 0.62, on)
		b.tri(w.mat(Color("#7E92A0"), false), c + on * 0.03, c + on * 0.03 + d0 * 0.5, c + on * 0.03 + d1.lerp(d0, 0.3) * 0.5, on)
	# Vorbau: gemauerter Absatz, zwei Pfosten, heller Balken, kleines Walmdach
	var rot := -atan2(u.y, u.x)
	var pc := m + o * 1.35
	var ground := w.terrain.surface(pc.x, pc.y)
	var hgt := maxf(y0 - ground, 0.1) + 0.8
	b.box(w.tex("bruchstein", 3.0), v3(pc, y0 - hgt * 0.5), Vector3(3.4, hgt, 2.5), rot, Color("#E4DED0"))
	for k in [-1.45, 1.45]:
		b.box(w.mat(DUNKEL, true), v3(m + o * 2.35 + u * k, y0 + 1.3), Vector3(0.18, 2.6, 0.18), rot)
	b.box(w.mat(Color("#FAF9F6"), true), v3(m + o * 2.35, y0 + 2.62), Vector3(3.3, 0.32, 0.14), rot)
	var e0 := v3(m - u * 1.95, y0 + 2.75)
	var e1 := v3(m + u * 1.95, y0 + 2.75)
	var f0 := e0 + on * 2.75
	var f1 := e1 + on * 2.75
	var r0 := v3(m, y0 + 3.75)
	var r1 := r0 + on * 1.5
	b.slope(tile, [f0, f1, r1], Vector3.UP + on, 2.4)
	b.slope(tile, [e0, f0, r1, r0], Vector3.UP - ur, 2.4)
	b.slope(tile, [f1, e1, r0, r1], Vector3.UP + ur, 2.4)
	b.quad(w.mat(Color("#3A2C24"), false), e0, e1, f1, f0, Vector3.DOWN)
	var dp := v3(m + o * 0.3, y0)
	b.quad(w.tex("fachwerk_tuer"), dp - ur * 1.4, dp + ur * 1.4, dp + ur * 1.4 + Vector3.UP * 2.7, dp - ur * 1.4 + Vector3.UP * 2.7, on)

## Geschwungene Holzgauben im Walmdach, Schriftzug zur Straße
func postamt(ring: Array[Vector2], cen: Vector2, y0: float, top: float, parent: Node3D, d: Dictionary) -> void:
	var s := seite(ring, cen, Vector2(d["zur"][0], d["zur"][1]))
	var out: Vector2 = s[2]
	var l := Label3D.new()
	l.text = "Postamt"
	l.font = preload("res://02_Game/UI/fonts/Fraunces-600.woff2")
	l.font_size = 110
	l.pixel_size = 0.0075
	l.outline_size = 0
	l.modulate = Color("#1E1E1C")
	l.double_sided = false
	l.position = v3((s[0] + s[1]) * 0.5 + out * 0.12, (y0 + top) * 0.5 + 0.05)
	l.rotation.y = atan2(out.x, out.y)
	l.visibility_range_end = 90.0
	parent.add_child(l)
	for i in range(4):
		var no := v3(Haus._out(ring[i], ring[(i + 1) % 4], cen), 0.0)
		var ur := v3((ring[(i + 1) % 4] - ring[i]).normalized(), 0.0)
		var pitch: float = d["neigung"]
		var f := v3((ring[i] + ring[(i + 1) % 4]) * 0.5, top + pitch - 0.05) - no
		var pts: Array[Vector3] = []
		for k in range(13):
			var t := lerpf(-1.0, 1.0, k / 12.0)
			pts.append(f + ur * t * 3.6 + Vector3.UP * 1.5 * (0.5 + 0.5 * cos(PI * t)))
		for k in range(12):
			var p0 := pts[k]
			var p1 := pts[k + 1]
			b.quad(w.mat(Color("#B07A52"), false), Vector3(p0.x, f.y, p0.z), Vector3(p1.x, f.y, p1.z), p1, p0, no)
			b.slope(w.tex("schiefer"), [p0 + no * 0.3, p1 + no * 0.3, p1 - no * (p1.y - f.y) / pitch, p0 - no * (p0.y - f.y) / pitch], Vector3.UP * 2.0 + no, 2.4)
		for k in [-0.9, 0.9]:
			for q in [[0.42, 0.1, 1.0, "#FAF9F6", 0.04], [0.33, 0.18, 0.92, "#7E92A0", 0.07]]:
				var c: Vector3 = f + ur * k + no * q[4]
				b.quad(w.mat(Color(q[3]), false), c - ur * q[0] + Vector3.UP * q[1], c + ur * q[0] + Vector3.UP * q[1], c + ur * q[0] + Vector3.UP * q[2], c - ur * q[0] + Vector3.UP * q[2], no)

## Unterstand mit Türmchen, drei Fahnenmasten, Kranzbaum und Laternen am Dorfplatz
func dorfplatz(at: Vector2, masten: Array, baum: Vector2, laternen: Array, parent: Node3D) -> void:
	var road := w.nearest_road(at)
	var o := (road - at).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var g := -1e9
	for c in [at + u * 3.0 + o * 2.0, at - u * 3.0 + o * 2.0, at + u * 3.0 - o * 2.0, at - u * 3.0 - o * 2.0]:
		g = maxf(g, w.terrain.surface(c.x, c.y))
	g += 0.1
	var stone := w.tex("bruchstein", 3.0)
	var post := w.mat(Color("#6A3B30"), true)
	b.box(stone, v3(at, g - 0.6), Vector3(6.4, 1.3, 4.2), rot, Color("#D8CDB8"))
	b.box(stone, v3(at - o * 1.75, g + 1.3), Vector3(6.0, 2.6, 0.35), rot, SANDSTEIN)
	for k in [-2.85, 2.85]:
		b.box(stone, v3(at + u * k - o * 0.6, g + 1.3), Vector3(0.35, 2.6, 2.6), rot, SANDSTEIN)
	for k in [-2.6, -0.9, 0.9, 2.6]:
		b.box(post, v3(at + u * k + o * 1.7, g + 1.2), Vector3(0.18, 2.4, 0.18), rot)
	b.box(w.tex("holz"), v3(at - o * 1.25, g + 0.48), Vector3(5.0, 0.1, 0.5), rot)
	var ur := v3(u, 0.0)
	var on := v3(o, 0.0)
	var c0 := v3(at, g + 2.45)
	var tile := w.tex("dachziegel")
	b.slope(tile, [c0 - ur * 3.5 + on * 2.5, c0 + ur * 3.5 + on * 2.5, c0 + ur * 3.5 + Vector3.UP * 1.3, c0 - ur * 3.5 + Vector3.UP * 1.3], Vector3.UP + on, 2.4)
	b.slope(tile, [c0 + ur * 3.5 - on * 2.3, c0 - ur * 3.5 - on * 2.3, c0 - ur * 3.5 + Vector3.UP * 1.3, c0 + ur * 3.5 + Vector3.UP * 1.3], Vector3.UP - on, 2.4)
	b.quad(w.mat(Color("#3A2C24"), false), c0 - ur * 3.5 + on * 2.5, c0 + ur * 3.5 + on * 2.5, c0 + ur * 3.5 - on * 2.3, c0 - ur * 3.5 - on * 2.3, Vector3.DOWN)
	for k in [-1.0, 1.0]:
		b.tri(w.mat(Color("#5A4238"), true), c0 + ur * 3.3 * k + on * 2.3, c0 + ur * 3.3 * k - on * 2.2, c0 + ur * 3.3 * k + Vector3.UP * 1.25, ur * k)
	# Türmchen
	b.box(w.mat(Color("#2F5F9E"), true), v3(at - u * 1.4, g + 4.1), Vector3(1.6, 1.7, 1.6), rot)
	var t0 := v3(at - u * 1.4, g + 4.95)
	for q in [[ur, on], [on, -ur], [-ur, -on], [-on, ur]]:
		b.slope(tile, [t0 + (q[0] - q[1]) * 1.05, t0 + (q[0] + q[1]) * 1.05, t0 + Vector3.UP * 0.75], Vector3.UP + q[0], 2.4)
	_sperre(v3(at - o * 1.75, g + 1.3), Vector3(6.0, 2.6, 0.5), rot, parent)
	for k in [-2.85, 2.85]:
		_sperre(v3(at + u * k - o * 0.6, g + 1.3), Vector3(0.45, 2.6, 2.6), rot, parent)
	_sperre(v3(at, g + 1.9), Vector3(7.0, 3.8, 4.8), rot, parent, 4)      # Kamera bleibt draußen
	# Masten
	var white := w.mat(Color("#F2F2EE"), true)
	for p in masten:
		var y := w.terrain.surface(p.x, p.y)
		b.box(white, v3(p, y + 4.4), Vector3(0.13, 9.0, 0.13))
		b.box(w.mat(Color("#9A9992"), false), v3(p, y + 0.1), Vector3(0.45, 0.5, 0.45))
		_sperre(v3(p, y + 1.0), Vector3(0.3, 2.4, 0.3), 0.0, parent)
	# Baum mit Kranz
	var y1 := w.terrain.surface(baum.x, baum.y)
	b.box(w.tex("holz"), v3(baum, y1 + 5.0), Vector3(0.24, 10.4, 0.24), 0.4)
	_sperre(v3(baum, y1 + 1.0), Vector3(0.4, 2.4, 0.4), 0.0, parent)
	var green := w.mat(Color("#2E6B3E"), true)
	for k in range(12):
		var a := TAU * k / 12.0
		var r := Vector2.from_angle(a)
		b.box(green, v3(baum + r * 1.0, y1 + 8.7), Vector3(0.3, 0.3, 0.56), -a)
		if k % 3 == 0:
			b.box(w.mat(Color("#7A2B30"), false), v3(baum + r * 1.02, y1 + 8.15), Vector3(0.1, 0.9, 0.05), -a)
	for p in laternen:
		laterne(p, parent)

## Straßenlaterne vom Dorfplatz: schwarzer Mast mit zwei roten Schirmen
func laterne(p: Vector2, parent: Node3D) -> void:
	var y := w.terrain.surface(p.x, p.y)
	var o := (w.nearest_road(p) - p).normalized()
	var rot := -atan2(o.y, o.x)
	var iron := w.mat(DUNKEL, true)
	b.box(iron, v3(p, y + 2.0), Vector3(0.12, 4.2, 0.12), rot)
	b.box(iron, v3(p, y + 0.3), Vector3(0.26, 0.8, 0.26), rot)
	b.box(iron, v3(p, y + 4.1), Vector3(1.5, 0.08, 0.08), rot)
	for k in [-0.72, 0.72]:
		b.box(w.mat(Color("#A8322E"), true), v3(p + o * k, y + 3.92), Vector3(0.44, 0.2, 0.44), rot)
		b.box(w.mat(Color("#FFF3CC"), false), v3(p + o * k, y + 3.78), Vector3(0.3, 0.1, 0.3), rot)
	_sperre(v3(p, y + 1.0), Vector3(0.3, 2.4, 0.3), 0.0, parent)

## Geländer an der Wirme: Sandsteinpfosten mit Holzholmen und Blumen, auf der Straßenseite des Bachs
func gelaender(water: Array, parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424
	for line in water:
		if line.get("karte", false):
			continue
		var pts: Array = line["points"]
		var last := Vector2.INF
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var e := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := (e - a).normalized()
			var n := maxi(1, roundi(a.distance_to(e) / 3.2))
			for k in range(n):
				var m := a.lerp(e, float(k) / n)
				var near := w.nearest_road(m)
				var sd := 1.0 if Vector2(-d.y, d.x).dot(near - m) > 0.0 else -1.0
				# zwischen Bach und Fahrbahn, auch wenn dort wenig Platz ist
				var p := m + Vector2(-d.y, d.x) * sd * clampf(m.distance_to(near) - 3.5, 1.7, 2.5)
				if w.road_distance(p) < 2.7 or w.road_distance(p) > 14.0 or w.in_house(p, 0.5):
					last = Vector2.INF
					continue
				var y := w.terrain.surface(p.x, p.y)
				var rot := -atan2(d.y, d.x)
				b.box(w.tex("bruchstein", 1.6), v3(p, y + 0.45), Vector3(0.5, 1.2, 0.5), rot, SANDSTEIN)
				b.box(w.mat(SANDSTEIN.darkened(0.12), true), v3(p, y + 1.1), Vector3(0.64, 0.12, 0.64), rot)
				if rng.randf() < 0.45:
					_blumen(p, y + 1.16, rng)
				if last != Vector2.INF and last.distance_to(p) < 4.6:
					_holme(last, p)
					var mid := (last + p) * 0.5
					var dd := (p - last).normalized()
					_sperre(v3(mid, w.terrain.surface(mid.x, mid.y) + 0.5), Vector3(last.distance_to(p), 1.2, 0.3), -atan2(dd.y, dd.x), parent)
				last = p

func _holme(a: Vector2, e: Vector2) -> void:
	var ya := w.terrain.surface(a.x, a.y)
	var ye := w.terrain.surface(e.x, e.y)
	var o := Vector2(-(e - a).y, (e - a).x).normalized() * 0.07
	var wood := w.mat(Color("#7A5236"), true)
	for h in [0.42, 0.86]:
		for s in [-1.0, 1.0]:
			b.quad(wood, v3(a + o * s, ya + h - 0.09), v3(e + o * s, ye + h - 0.09), v3(e + o * s, ye + h + 0.09), v3(a + o * s, ya + h + 0.09), v3(o * s, 0.0))
		b.quad(wood, v3(a - o, ya + h + 0.09), v3(e - o, ye + h + 0.09), v3(e + o, ye + h + 0.09), v3(a + o, ya + h + 0.09), Vector3.UP)

func _blumen(p: Vector2, y: float, rng: RandomNumberGenerator) -> void:
	b.box(w.mat(Color("#8C5C3E"), true), v3(p, y + 0.11), Vector3(0.42, 0.22, 0.42))
	for k in range(6):
		var q := p + Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))
		b.box(w.mat(Color(["#A8322E", "#D9A441", "#5C8A48"][k % 3]), false), v3(q, y + rng.randf_range(0.26, 0.42)), Vector3(0.17, 0.17, 0.17), rng.randf() * PI)

## Umgebaute Scheune (S. 422): großes verglastes Tor, Holzbalkon mit Blumen, Kandelaber davor
func glastor(ring: Array[Vector2], cen: Vector2, y0: float, top: float, parent: Node3D, d: Dictionary) -> void:
	var s := seite(ring, cen, Vector2(d["zur"][0], d["zur"][1]), [0, 2])
	var o: Vector2 = s[2]
	var u := Vector2(-o.y, o.x)
	var on := v3(o, 0.0)
	var ur := v3(u, 0.0)
	var m: Vector2 = (s[0] + s[1]) * 0.5
	var rot := -atan2(u.y, u.x)
	var h := minf(top - y0 - 0.25, 5.2)
	var g := v3(m + o * 0.1, y0)
	# Bogenfeld als Fächer, damit die Ecken Fachwerk bleiben
	var pts := [Vector2(-0.48, 0.0), Vector2(0.48, 0.0)]
	for k in range(11):
		var a := PI * k / 10.0
		pts.append(Vector2(cos(a) * 0.48, 0.5 + sin(a) * 0.48))
	var gl := w.tex("glastor")
	for k in range(pts.size()):
		var p: Vector2 = pts[k]
		var q: Vector2 = pts[(k + 1) % pts.size()]
		b.tri(gl, g + Vector3.UP * h * 0.5, g + ur * p.x * h + Vector3.UP * p.y * h, g + ur * q.x * h + Vector3.UP * q.y * h, on,
			[Vector2(0.5, 0.5), Vector2(0.5 + p.x, 1.0 - p.y), Vector2(0.5 + q.x, 1.0 - q.y)])
	var bm := m + u * (h * 0.5 + 3.4) + o * 1.0
	var by := y0 + h * 0.52
	var wood := w.mat(Color("#33291F"), true)
	b.box(wood, v3(bm, by), Vector3(5.6, 0.2, 2.0), rot)
	b.box(wood, v3(bm + o * 0.95, by + 0.95), Vector3(5.6, 0.12, 0.14), rot)
	for k in range(15):
		b.box(wood, v3(bm + o * 0.95 + u * (k - 7) * 0.39, by + 0.5), Vector3(0.1, 0.86, 0.08), rot)
	for k in [-2.6, 2.6]:
		b.box(wood, v3(bm + u * k, by + 0.95), Vector3(0.14, 0.12, 2.0), rot)
		var post: Vector2 = bm + u * k + o * 0.85
		var gr := w.terrain.surface(post.x, post.y)
		b.box(wood, v3(post, (by + gr) * 0.5), Vector3(0.2, by - gr, 0.2), rot)
		_sperre(v3(post, gr + 1.0), Vector3(0.3, 2.4, 0.3), 0.0, parent)
	var rng := RandomNumberGenerator.new()
	rng.seed = 422
	for k in range(6):
		_blumen(bm + o * 1.1 + u * (k - 2.5) * 0.9, by + 0.95, rng)
	kandelaber(m + o * 6.5 - u * 3.5, parent)

func kandelaber(p: Vector2, parent: Node3D) -> void:
	var y := w.terrain.surface(p.x, p.y)
	var iron := w.mat(DUNKEL, true)
	b.box(iron, v3(p, y + 0.4), Vector3(0.36, 1.0, 0.36))
	b.box(iron, v3(p, y + 1.9), Vector3(0.14, 4.0, 0.14))
	b.box(iron, v3(p, y + 3.1), Vector3(1.6, 0.08, 0.08))
	for k in [[-0.75, 3.2], [0.0, 3.9], [0.75, 3.2]]:
		var c: Vector3 = v3(p, y + k[1]) + Vector3.RIGHT * k[0]
		b.box(w.mat(Color("#FFF3CC"), true), c + Vector3.UP * 0.25, Vector3(0.26, 0.42, 0.26))
		b.box(iron, c + Vector3.UP * 0.5, Vector3(0.38, 0.1, 0.38))
		b.box(iron, c + Vector3.UP * 0.6, Vector3(0.18, 0.14, 0.18))
	_sperre(v3(p, y + 1.0), Vector3(0.4, 2.4, 0.4), 0.0, parent)

## Trauerweide an der Wirme (S. 424): hängende Zweige rund um einen kurzen Stamm
func weide(p: Vector2, parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p)
	var y := w.terrain.surface(p.x, p.y)
	b.box(w.tex("holz"), v3(p, y + 2.4), Vector3(0.6, 5.6, 0.6), 0.5, Color("#9A8878"))
	_sperre(v3(p, y + 1.0), Vector3(0.7, 2.4, 0.7), 0.0, parent)
	var greens := ["#6F8F3F", "#5C7F3A", "#8AA24E", "#4B6B34"]
	for k in range(190):
		var a := rng.randf() * TAU
		var dir := v3(Vector2.from_angle(a), 0.0)
		var side := Vector3(-dir.z, 0.0, dir.x)
		var r := 3.5 * sqrt(rng.randf_range(0.1, 1.0))
		var c := v3(p, y + 7.4 - rng.randf() * 0.4)
		var sh := c + dir * r - Vector3.UP * (0.25 + r * r * 0.09)
		var end := sh + dir * rng.randf_range(0.2, 0.6)
		end.y = y + rng.randf_range(1.3, 3.4)
		var m := w.mat(Color(greens[rng.randi() % 4]), false)
		var wd := rng.randf_range(0.2, 0.38)
		b.quad(m, sh - side * wd, sh + side * wd, c + side * wd * 0.9, c - side * wd * 0.9, dir + Vector3.UP)
		for f in [1.0, -1.0]:
			b.tri(m, sh - side * wd, sh + side * wd, end, dir * f)

func _schrift(text: String, at: Vector3, face: Vector2, size: int, color: Color, parent: Node3D) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = preload("res://02_Game/UI/fonts/Fraunces-600.woff2")
	l.font_size = size
	l.pixel_size = 0.005
	l.outline_size = 0
	l.modulate = color
	l.double_sided = false
	l.position = at
	l.rotation.y = atan2(face.x, face.y)
	l.visibility_range_end = 60.0
	parent.add_child(l)

## Gelbe Ortstafel, Schrift zur Seite, von der man ins Dorf kommt
func ortstafel(p: Vector2, von: Vector2, parent: Node3D) -> void:
	var o := (von - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	for k in [-0.55, 0.55]:
		b.box(w.mat(Color("#9A9992"), true), v3(p + u * k - o * 0.06, y + 1.35), Vector3(0.08, 3.0, 0.08), rot)
	b.box(w.mat(GELB, true), v3(p, y + 2.3), Vector3(1.6, 1.05, 0.05), rot)
	for k in [-0.46, 0.46]:
		b.box(w.mat(Color("#1E1E1C"), false), v3(p + o * 0.03, y + 2.3 + k), Vector3(1.5, 0.03, 0.02), rot)
	for k in [-0.74, 0.74]:
		b.box(w.mat(Color("#1E1E1C"), false), v3(p + o * 0.03 + u * k, y + 2.3), Vector3(0.03, 0.94, 0.02), rot)
	var ink := Color("#1E1E1C")
	_schrift("Adorf", v3(p + o * 0.05, y + 2.5), o, 72, ink, parent)
	_schrift("Gemeinde Diemelsee", v3(p + o * 0.05, y + 2.16), o, 25, ink, parent)
	_schrift("Landkreis Waldeck-Frankenberg", v3(p + o * 0.05, y + 1.99), o, 18, ink, parent)
	_sperre(v3(p, y + 1.0), Vector3(1.4, 2.4, 0.3), rot, parent)

## Hölzernes Willkommensschild am Ortseingang nach einem Vereinsfoto von 2019: rote Giebeltafel mit Ziegeln, zwei Holztafeln
func ortsschild(p: Vector2, von: Vector2, parent: Node3D) -> void:
	var o := (von - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	var on := v3(o, 0.0)
	var ur := v3(u, 0.0)
	var dark := w.mat(Color("#4A322A"), true)
	for k in [-0.95, 0.95]:
		b.box(w.tex("bruchstein", 3.0), v3(p + u * k, y), Vector3(0.7, 0.4, 0.7), rot)
		b.box(dark, v3(p + u * k, y + 0.95), Vector3(0.16, 1.7, 0.16), rot)
	b.box(dark, v3(p, y + 0.28), Vector3(2.5, 0.16, 0.2), rot)
	for h in [[0.72, "Adorf"], [1.24, "Ferienort"]]:
		b.box(w.mat(Color("#B0713C"), true), v3(p + o * 0.12, y + h[0]), Vector3(2.5, 0.42, 0.07), rot)
		_schrift(h[1], v3(p + o * 0.17, y + h[0]), o, 62, Color("#1E1E1C"), parent)
	var c := v3(p + o * 0.05, y + 1.55)
	var ap := c + Vector3.UP * 2.1
	for f in [1.0, -1.0]:
		b.tri(w.mat(Color("#7A2B30"), true), c - ur * 1.55 + on * 0.05 * f, c + ur * 1.55 + on * 0.05 * f, ap + on * 0.05 * f, on * f)
	for k in [-1.0, 1.0]:
		var e: Vector3 = c + ur * 1.75 * k - Vector3.UP * 0.12
		var top := ap + Vector3.UP * 0.12
		b.slope(w.tex("dachziegel"), [e + on * 0.32, top + on * 0.32, top - on * 0.32, e - on * 0.32], Vector3.UP + ur * k, 1.4)
		b.quad(w.mat(Color("#3A2C24"), false), e + on * 0.32, top + on * 0.32, top - on * 0.32, e - on * 0.32, Vector3.DOWN - ur * k)
	_schrift("Adorf", c + on * 0.12 + Vector3.UP * 0.75, o, 80, Color("#FAF9F6"), parent)
	_schrift("1120", c + on * 0.12 + Vector3.UP * 0.35, o, 56, Color("#FAF9F6"), parent)
	_sperre(v3(p, y + 1.0), Vector3(2.8, 2.4, 0.5), rot, parent)

## Rote Telefonzelle am Dorfplatz
func telefonzelle(p: Vector2, parent: Node3D) -> void:
	var o := (w.nearest_road(p) - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	var red := w.mat(Color("#B3302C"), true)
	b.box(red, v3(p, y + 0.15), Vector3(1.04, 0.5, 1.04), rot)
	b.box(w.mat(Color("#8FA6AE"), false), v3(p, y + 1.3), Vector3(0.86, 1.9, 0.86), rot)
	for i in [-1.0, 1.0]:
		for k in [-1.0, 1.0]:
			b.box(red, v3(p + (u * i + o * k) * 0.46, y + 1.3), Vector3(0.13, 2.0, 0.13), rot)
	for k in range(5):
		b.box(red, v3(p, y + 0.62 + k * 0.36), Vector3(0.96, 0.05, 0.96), rot)
	b.box(red, v3(p, y + 2.36), Vector3(1.08, 0.3, 1.08), rot)
	b.box(red, v3(p, y + 2.58), Vector3(0.8, 0.16, 0.8), rot)
	for f in [o, -o, u, -u]:
		b.box(w.mat(Color("#F6EFD8"), false), v3(p + f * 0.545, y + 2.37), Vector3(0.8 if f in [o, -o] else 0.02, 0.17, 0.02 if f in [o, -o] else 0.8), rot)
	_sperre(v3(p, y + 1.2), Vector3(1.1, 2.6, 1.1), rot, parent)

## Gelber Vorwegweiser, lesbar für alle, die aus Richtung Gartenstraße kommen
func wegweiser(p: Vector2, von: Vector2, parent: Node3D) -> void:
	var o := (von - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	var ink := Color("#1E1E1C")
	b.box(w.mat(Color("#9A9992"), true), v3(p - o * 0.07, y + 1.9), Vector3(0.11, 4.0, 0.11), rot)
	for t in [[3.5, 0.72, "↑", "Bredelar", "Padberg"], [2.72, 0.72, "→", "Bad Arolsen", "Marsberg"]]:
		b.box(w.mat(ink, false), v3(p, y + t[0]), Vector3(2.06, t[1], 0.05), rot)
		b.box(w.mat(GELB, true), v3(p + o * 0.015, y + t[0]), Vector3(1.98, t[1] - 0.08, 0.05), rot)
		_schrift(t[3], v3(p + o * 0.05, y + t[0] + 0.16), o, 46, ink, parent)
		_schrift(t[4], v3(p + o * 0.05, y + t[0] - 0.16), o, 46, ink, parent)
		# Pfeil aus Balken, die Schrift hat keine Pfeilzeichen
		var side := u * (0.78 if t[2] == "→" else -0.78)
		var c := v3(p + o * 0.05 + side, y + t[0])
		if t[2] == "→":
			b.box(w.mat(ink, false), c - v3(u * 0.05, 0.0), Vector3(0.2, 0.05, 0.02), rot)
			b.tri(w.mat(ink, false), c + v3(u * 0.04, 0.11), c + v3(u * 0.04, -0.11), c + v3(u * 0.18, 0.0), v3(o, 0.0))
		else:
			b.box(w.mat(ink, false), c - Vector3.UP * 0.06, Vector3(0.05, 0.24, 0.02), rot)
			b.tri(w.mat(ink, false), c + v3(u * 0.11, 0.04), c + v3(-u * 0.11, 0.04), c + Vector3.UP * 0.19, v3(o, 0.0))
	_sperre(v3(p, y + 1.0), Vector3(0.3, 2.4, 0.3), rot, parent)

## Blaue Bank mit zwei Blumenkübeln am Dorfplatz
func bank(p: Vector2, parent: Node3D) -> void:
	var o := (w.nearest_road(p) - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	var blue := w.mat(Color("#2F5F9E"), true)
	b.box(blue, v3(p, y + 0.46), Vector3(1.9, 0.09, 0.5), rot)
	b.box(blue, v3(p - o * 0.26, y + 0.82), Vector3(1.9, 0.42, 0.07), rot)
	for k in [-0.8, 0.8]:
		b.box(blue, v3(p + u * k, y + 0.2), Vector3(0.09, 0.5, 0.46), rot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in [-1.9, 1.9]:
		var q: Vector2 = p + u * k
		b.box(w.mat(Color("#B9B4A6"), true), v3(q, y + 0.26), Vector3(0.9, 0.62, 0.9), rot)
		_blumen(q, y + 0.6, rng)
	_sperre(v3(p, y + 0.5), Vector3(4.6, 1.2, 0.8), rot, parent)

## Ehrenmal am Kirchturm: Pyramide aus groben Natursteinen mit drei Bogentafeln
func ehrenmal(p: Vector2, von: Vector2, parent: Node3D) -> void:
	var o := (von - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	for q in [u * 1.6 + o, u * -1.6 + o]:
		y = minf(y, w.terrain.surface(p.x + q.x, p.y + q.y))
	var stone := w.tex("bruchstein", 1.7)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1920
	b.box(stone, v3(p + o * 0.5, y), Vector3(4.6, 0.5, 2.9), rot, Color("#CFC7B4"))
	b.box(stone, v3(p + o * 0.3, y + 0.2), Vector3(4.0, 0.6, 2.3), rot, Color("#CFC7B4"))
	for k in range(9):
		var t := k / 9.0
		var wd := lerpf(3.3, 0.8, pow(t, 0.72))
		b.box(stone, v3(p + u * rng.randf_range(-0.06, 0.06), y + 0.8 + k * 0.52), Vector3(wd, 0.6, wd * 0.52), rot + rng.randf_range(-0.05, 0.05), Color("#B9AE98").lerp(Color("#E3D9C2"), rng.randf()))
	var front := p + o * 0.89
	b.box(w.mat(Color("#D8CBAE"), true), v3(front, y + 1.55), Vector3(2.3, 1.5, 0.16), rot)
	for k in [-0.68, 0.0, 0.68]:
		var hgt := 1.1 if k == 0.0 else 0.92
		b.box(w.mat(Color("#4B5148"), true), v3(front + u * k + o * 0.09, y + 0.95 + hgt * 0.5), Vector3(0.5, hgt, 0.05), rot)
	_sperre(v3(p + o * 0.3, y + 1.0), Vector3(4.0, 3.0, 2.2), rot, parent)

## Bergmann aus Bronze, der einen Fels anbohrt (Denkmal am Dorfplatz)
func bergmann(p: Vector2, zu: Vector2, parent: Node3D) -> void:
	var o := (zu - p).normalized()           # Blickrichtung, dort steht der Fels
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(o.y, o.x)
	var y := w.terrain.surface(p.x, p.y)
	var bronze := w.mat(Color("#4E5B5E"), true)
	var hell := w.mat(Color("#66767A"), true)
	_fels(v3(p, y - 0.2), 1.25, 0.46, Color("#8E877A"))
	var f := p + o * 1.9
	_fels(v3(f, y - 0.2), 1.05, 2.9, Color("#8E877A"))
	var g := y + 0.24
	for s in [-1.0, 1.0]:                    # Schrittstellung
		b.box(bronze, v3(p + u * 0.14 * s + o * 0.2 * s, g + 0.25), Vector3(0.2, 0.5, 0.18), rot)
		b.box(bronze, v3(p + u * 0.13 * s + o * 0.1 * s, g + 0.68), Vector3(0.23, 0.48, 0.21), rot)
		b.box(hell, v3(p + u * 0.14 * s + o * (0.2 * s + 0.07), g + 0.05), Vector3(0.36, 0.13, 0.2), rot)
		b.box(hell, v3(p + u * 0.29 * s + o * 0.16, g + 1.32), Vector3(0.36, 0.17, 0.16), rot)
		b.box(hell, v3(p + u * 0.2 * s + o * 0.46, g + 1.27), Vector3(0.36, 0.14, 0.14), rot + 0.3 * s)
	b.box(hell, v3(p + o * 0.03, g + 1.18), Vector3(0.32, 0.66, 0.5), rot)
	b.box(bronze, v3(p + o * 0.12, g + 1.63), Vector3(0.24, 0.27, 0.21), rot)
	b.box(hell, v3(p + o * 0.12, g + 1.8), Vector3(0.38, 0.1, 0.32), rot)
	b.box(hell, v3(p + o * 0.1, g + 1.87), Vector3(0.26, 0.09, 0.24), rot)
	b.box(bronze, v3(p + o * 0.72, g + 1.24), Vector3(0.6, 0.17, 0.17), rot)
	b.box(hell, v3(p + o * 1.2, g + 1.24), Vector3(0.6, 0.06, 0.06), rot)
	b.box(bronze, v3(p + o * 0.6, g + 0.6), Vector3(0.09, 1.2, 0.09), rot)
	_sperre(v3(p + o * 0.95, y + 1.0), Vector3(3.5, 2.4, 1.5), rot, parent)

## Unregelmäßiger Felsblock mit flacher Kuppe
func _fels(c: Vector3, r: float, h: float, col: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c)
	var rows := []
	for t in [[0.0, 1.0], [0.35, 0.95], [0.7, 0.72], [1.0, 0.38]]:
		var row := []
		for k in range(8):
			var a := TAU * (k + 0.5 * (rows.size() % 2)) / 8.0
			row.append(c + Vector3(cos(a), 0, sin(a)) * r * t[1] * rng.randf_range(0.82, 1.12) + Vector3.UP * h * t[0] * rng.randf_range(0.93, 1.04))
		rows.append(row)
	for i in range(3):
		for k in range(8):
			var n := (k + 1) % 8
			var o: Vector3 = (rows[i][k] + rows[i][n]) * 0.5 - c
			o.y = 0.2
			var m := w.mat(col.darkened(rng.randf_range(0.0, 0.2)), true)
			b.tri(m, rows[i][k], rows[i][n], rows[i + 1][n], o)
			b.tri(m, rows[i][k], rows[i + 1][n], rows[i + 1][k], o)
	for k in range(1, 7):
		b.tri(w.mat(col, true), rows[3][0], rows[3][k], rows[3][k + 1], Vector3.UP)

## Mühlrad der Alten Mühle, dreht sich nicht. o = von der Hauswand weg
func muehlrad(p: Vector2, haus: Vector2, parent: Node3D) -> void:
	var o := (p - haus).normalized()
	var u := Vector2(-o.y, o.x)
	var r := 1.75
	var y := w.terrain.surface(p.x, p.y) + r - 0.35
	var wood := w.mat(Color("#4A362A"), true)
	var pale := w.mat(Color("#6A4A36"), true)
	var c := v3(p, y)
	var on := v3(o, 0.0)
	var n := 16
	for s in [-0.45, 0.45]:
		for k in range(n):
			var a := TAU * k / n
			var e := TAU * (k + 1) / n
			var da := v3(u, 0.0) * cos(a) + Vector3.UP * sin(a)
			var de := v3(u, 0.0) * cos(e) + Vector3.UP * sin(e)
			for f in [1.0, -1.0]:
				b.quad(wood, c + on * s + da * (r - 0.3), c + on * s + de * (r - 0.3), c + on * s + de * r, c + on * s + da * r, on * f)
			if k % 2 == 0:
				var q := on.cross(da) * 0.07
				for f in [1.0, -1.0]:
					b.quad(pale, c + on * s - q, c + on * s + q, c + on * s + da * (r - 0.2) + q, c + on * s + da * (r - 0.2) - q, on * f)
	for k in range(n):                       # Schaufeln
		var a := TAU * k / n
		var da := v3(u, 0.0) * cos(a) + Vector3.UP * sin(a)
		var t := on.cross(da)
		for f in [1.0, -1.0]:
			b.quad(pale, c - on * 0.45 + da * (r - 0.36), c + on * 0.45 + da * (r - 0.36), c + on * 0.45 + da * (r + 0.05), c - on * 0.45 + da * (r + 0.05), t * f)
	b.box(wood, c - on * 0.2, Vector3(1.7, 0.26, 0.26), -atan2(o.y, o.x))
	for s in [-1.0, 1.0]:                    # Steinlager
		b.box(w.tex("bruchstein", 3.0), v3(p + o * 0.75 * s, y - 0.95), Vector3(0.4, 1.6, 0.8), -atan2(o.y, o.x), SANDSTEIN)
	_sperre(v3(p, y - 0.4), Vector3(1.5, 3.2, 3.6), -atan2(o.y, o.x), parent)

## Kleines Türmchen mit Zeltdach auf dem First (hohes Fachwerkhaus an der Flechtdorfer Straße)
func dachturm(_ring: Array[Vector2], _cen: Vector2, _y0: float, _top: float, _parent: Node3D, d: Dictionary) -> void:
	var first := Vector3(0, -1e9, 0)
	for r in d["dach"]:
		for i in range(0, r[1].size(), 3):
			if r[1][i + 1] > first.y:
				first = Vector3(r[1][i], r[1][i + 1], r[1][i + 2])
	var c := first + Vector3.UP * 0.7
	b.box(w.mat(Color("#F4F3EE"), true), c, Vector3(2.6, 2.2, 2.6), 0.0)
	for k in range(4):
		var o := Vector3.RIGHT.rotated(Vector3.UP, k * PI * 0.5)
		var u := o.cross(Vector3.UP)
		var f := c + o * 1.31
		b.quad(w.mat(DUNKEL, false), f - u * 0.4, f + u * 0.4, f + u * 0.4 + Vector3.UP * 0.7, f - u * 0.4 + Vector3.UP * 0.7, o)
		var e := c + o * 1.6 + Vector3.UP * 1.1
		b.tri(w.mat(DUNKEL, true), e - u * 1.6, e + u * 1.6, c + Vector3.UP * 2.5, o + Vector3.UP)

## Katholische Kapelle St. Marien: Portal mit Rundbogen unter einem kleinen Giebel, darüber der verschieferte
## Dachreiter mit roten Schalläden und spitzem Helm. p = Mitte des Portals an der Wand, o = von der Wand weg.
func kapelle(p: Vector2, o: Vector2, parent: Node3D) -> void:
	o = o.normalized()
	var u := Vector2(-o.y, o.x)
	var on := v3(o, 0.0)
	var ur := v3(u, 0.0)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x + o.x, p.y + o.y)
	var stein := w.tex("bruchstein", 3.0)
	var weiss := w.mat(Color("#F4F1E8"), true)
	var ziegel := w.tex("dachziegel")
	# Vorbau
	var m := p + o * 0.7
	b.box(weiss, v3(m, y + 1.7), Vector3(3.6, 3.4, 1.4), rot)
	var f := v3(p + o * 1.42, y)
	var l := f - ur * 1.8 + Vector3.UP * 3.4
	var r := f + ur * 1.8 + Vector3.UP * 3.4
	var spitze := f + Vector3.UP * 5.2
	b.tri(weiss, l, r, spitze, on)
	for e in [l, r]:
		var seit: Vector3 = (e - (f + Vector3.UP * 3.4)).normalized()
		b.slope(ziegel, [e + seit * 0.25 + on * 0.2, spitze + on * 0.2 + Vector3.UP * 0.15, spitze - on * 1.6 + Vector3.UP * 0.15, e + seit * 0.25 - on * 1.6], Vector3.UP * 2.0 + seit, 2.4)
	# Gewände aus Sandstein mit Rundbogen, darin die Tür
	for k in [-1.0, 1.0]:
		b.box(stein, v3(p + o * 1.45 + u * k * 0.95, y + 1.05), Vector3(0.4, 2.1, 0.18), rot, SANDSTEIN)
	var c := f + on * 0.06 + Vector3.UP * 2.1
	for i in range(10):
		var a0 := PI * i / 10.0
		var a1 := PI * (i + 1) / 10.0
		var d0 := ur * cos(a0) + Vector3.UP * sin(a0)
		var d1 := ur * cos(a1) + Vector3.UP * sin(a1)
		b.quad(w.mat(SANDSTEIN, true), c + d0 * 0.75 + on * 0.04, c + d1 * 0.75 + on * 0.04, c + d1 * 1.15 + on * 0.04, c + d0 * 1.15 + on * 0.04, on)
		b.tri(w.mat(Color("#5A2E24"), false), c, c + d0 * 0.75, c + d1 * 0.75, on)
	var t := f + on * 0.06
	b.quad(w.mat(Color("#5A2E24"), true), t - ur * 0.75, t + ur * 0.75, t + ur * 0.75 + Vector3.UP * 2.1, t - ur * 0.75 + Vector3.UP * 2.1, on)
	_sperre(v3(m, y + 1.7), Vector3(3.6, 3.4, 1.5), rot, parent)
	# Dachreiter
	var mitte := v3(p - o * 1.6, y + 8.2)
	b.box(w.tex("schiefer"), mitte, Vector3(2.3, 3.6, 2.3), rot)
	for k in range(4):
		var n := on.rotated(Vector3.UP, k * PI * 0.5)
		var q := n.cross(Vector3.UP)
		var s := mitte + n * 1.17 + Vector3.UP * 0.4
		b.quad(w.mat(Color("#8A2F2A"), true), s - q * 0.45, s + q * 0.45, s + q * 0.45 + Vector3.UP * 1.0, s - q * 0.45 + Vector3.UP * 1.0, n)
		var e := mitte + n * 1.4 + Vector3.UP * 1.8
		b.tri(w.mat(Color("#4A4E58"), true), e - q * 1.4, e + q * 1.4, mitte + Vector3.UP * 5.6, n + Vector3.UP)
	var kreuz := mitte + Vector3.UP * 6.1
	b.box(w.mat(DUNKEL, false), kreuz, Vector3(0.1, 1.1, 0.1), rot)
	b.box(w.mat(DUNKEL, false), kreuz + Vector3.UP * 0.2, Vector3(0.55, 0.1, 0.1), rot)

## Landgasthaus in der Alten Mühle: weißer Staketenzaun, ovales Wirtshausschild, Sonnenschirme mit Tischen
func gasthaus(g: Dictionary, parent: Node3D) -> void:
	var weiss := w.mat(Color("#FAF9F6"), true)
	var holz := w.mat(Color("#5A4238"), true)
	var gruen := w.mat(Color("#2E6B3E"), true)
	for stueck: Array in g["zaun"]:
		var a := Vector2(stueck[0][0], stueck[0][1])
		var e := Vector2(stueck[1][0], stueck[1][1])
		var u := (e - a).normalized()
		var rot := -atan2(u.y, u.x)
		var ln := a.distance_to(e)
		for k in range(int(ln / 0.3) + 1):
			var p := a + u * (k * 0.3)
			b.box(weiss, v3(p, w.terrain.surface(p.x, p.y) + 0.55), Vector3(0.12, 1.1, 0.05), rot)
		for k in range(ceili(ln / 2.0)):
			var p := a + u * minf(k * 2.0 + 1.0, ln - 0.5)
			var y := w.terrain.surface(p.x, p.y)
			for h in [0.35, 0.85]:
				b.box(weiss, v3(p, y + h), Vector3(minf(2.05, ln), 0.09, 0.08), rot)
			_sperre(v3(p, y + 0.6), Vector3(minf(2.0, ln), 1.2, 0.25), rot, parent)
	# Schild an grünem Mast, zur Straße
	var sp := Vector2(g["schild"][0], g["schild"][1])
	var o := (w.nearest_road(sp) - sp).normalized()
	var u := Vector2(-o.y, o.x)
	var y := w.terrain.surface(sp.x, sp.y)
	b.box(gruen, v3(sp - u * 1.6, y + 2.1), Vector3(0.18, 4.2, 0.18), -atan2(u.y, u.x))
	b.box(gruen, v3(sp - u * 0.7, y + 4.15), Vector3(1.9, 0.1, 0.1), -atan2(u.y, u.x))
	var c := v3(sp, y + 3.35)
	var ur := v3(u, 0.0)
	for seite_: float in [1.0, -1.0]:
		var n := v3(o, 0.0) * seite_
		for i in range(24):
			var a0 := TAU * i / 24.0
			var a1 := TAU * (i + 1) / 24.0
			var d0 := ur * cos(a0) * 1.45 + Vector3.UP * sin(a0) * 0.72
			var d1 := ur * cos(a1) * 1.45 + Vector3.UP * sin(a1) * 0.72
			b.tri(gruen, c + n * 0.04, c + n * 0.04 + d0, c + n * 0.04 + d1, n)
			b.tri(w.mat(Color("#FAF9F6"), false), c + n * 0.06, c + n * 0.06 + d0 * 0.9, c + n * 0.06 + d1 * 0.9, n)
		_schrift("Landgasthaus", v3(sp + o * 0.1 * seite_, y + 3.56), o * seite_, 46, Color("#1E1E1C"), parent)
		_schrift("Alte Mühle", v3(sp + o * 0.1 * seite_, y + 3.18), o * seite_, 62, Color("#2E6B3E"), parent)
	# Sonnenschirme mit runden Tischen und Bänken
	for s: Array in g["schirme"]:
		var p := Vector2(s[0], s[1])
		var gy := w.terrain.surface(p.x, p.y)
		b.box(holz, v3(p, gy + 1.15), Vector3(0.08, 2.3, 0.08), 0.0)
		b.box(holz, v3(p, gy + 0.74), Vector3(1.0, 0.06, 1.0), 0.6)
		for k: float in [-0.85, 0.85]:
			b.box(holz, v3(p + Vector2(k, 0), gy + 0.45), Vector3(0.4, 0.08, 1.1), 0.0)
		var top := v3(p, gy + 2.75)
		for i in range(8):
			var a0 := v3(Vector2.from_angle(TAU * i / 8.0) * 1.5, 0.0)
			var a1 := v3(Vector2.from_angle(TAU * (i + 1) / 8.0) * 1.5, 0.0)
			var h := v3(p, gy + 2.25)
			b.tri(weiss, h + a0, h + a1, top, Vector3.UP + (a0 + a1) * 0.3)
			b.tri(weiss, h + a0, h + a1, v3(p, gy + 2.5), Vector3.DOWN)
		_sperre(v3(p, gy + 0.5), Vector3(1.4, 1.0, 1.4), 0.0, parent)

## Schild an zwei Pfosten, zur Straße gedreht
func schild(p: Vector2, text: String, parent: Node3D) -> void:
	var o := (w.nearest_road(p) - p).normalized()
	var u := Vector2(-o.y, o.x)
	var rot := -atan2(u.y, u.x)
	var y := w.terrain.surface(p.x, p.y)
	for k in [-1.0, 1.0]:
		b.box(w.mat(Color("#4A322A"), true), v3(p + u * k, y + 1.25), Vector3(0.12, 2.7, 0.12), rot)
	b.box(w.mat(Color("#4A322A"), true), v3(p, y + 2.2), Vector3(2.4, 0.78, 0.08), rot)
	b.box(w.mat(Color("#FAF9F6"), false), v3(p + o * 0.03, y + 2.2), Vector3(2.26, 0.66, 0.06), rot)
	_schrift(text, v3(p + o * 0.07, y + 2.2), o, mini(72, 780 / text.length()), Color("#7A2B30"), parent)
	_sperre(v3(p, y + 1.0), Vector3(2.4, 2.4, 0.3), rot, parent)

## Grüne Förderwagen auf einem kurzen Gleis vor der Grube
func loren(von: Vector2, bis: Vector2, parent: Node3D) -> void:
	var u := (bis - von).normalized()
	var o := Vector2(-u.y, u.x)
	var rot := -atan2(u.y, u.x)
	var ln := von.distance_to(bis)
	var eisen := w.mat(DUNKEL, true)
	var rost := w.mat(Color("#7A4A34"), true)
	var gruen := w.mat(Color("#3F7A4C"), true)
	for k in range(int(ln / 0.8)):
		var p := von + u * (0.4 + k * 0.8)
		b.box(w.tex("holz"), v3(p, w.terrain.surface(p.x, p.y) + 0.06), Vector3(0.22, 0.16, 1.3), rot)
	for s: float in [-0.36, 0.36]:
		for k in range(int(ln / 2.0)):
			var p := von + u * (1.0 + k * 2.0) + o * s
			b.box(rost, v3(p, w.terrain.surface(p.x, p.y) + 0.19), Vector3(2.0, 0.1, 0.07), rot)
	for k in range(int(ln / 2.5)):
		var p := von + u * (1.3 + k * 2.5)
		var y := w.terrain.surface(p.x, p.y) + 0.24
		for s: float in [-0.6, 0.6]:
			for t: float in [-0.36, 0.36]:
				b.box(eisen, v3(p + u * s + o * t, y + 0.17), Vector3(0.34, 0.34, 0.08), rot)
		b.box(eisen, v3(p, y + 0.38), Vector3(1.9, 0.1, 0.7), rot)
		b.box(gruen, v3(p, y + 0.84), Vector3(1.85, 0.8, 0.95), rot)
		b.box(eisen, v3(p, y + 1.25), Vector3(1.65, 0.03, 0.75), rot)
		_sperre(v3(p, y + 0.6), Vector3(1.9, 1.3, 1.0), rot, parent)

## Stützmauer aus Sandstein mit Holzzaun, hält den Hang neben der Straße
func stuetzmauer(pts: Array, parent: Node3D) -> void:
	var cap := w.mat(Color("#CDBB98"), true)
	var wood := w.mat(Color("#5A4238"), true)
	for i in range(pts.size() - 1):
		var a := Vector2(pts[i][0], pts[i][1])
		var e := Vector2(pts[i + 1][0], pts[i + 1][1])
		var n := maxi(1, ceili(a.distance_to(e) / 4.0))
		for k in range(n):
			var p := a.lerp(e, float(k) / n)
			var q := a.lerp(e, float(k + 1) / n)
			var m := (p + q) * 0.5
			var o := (w.nearest_road(m) - m).normalized()
			var y := w.terrain.surface(m.x, m.y)
			var top := maxf(y + 1.5, w.terrain.surface(m.x - o.x * 2.0, m.y - o.y * 2.0) + 0.35)
			var u := (q - p).normalized()
			var rot := -atan2(u.y, u.x)
			var ln := p.distance_to(q) + 0.12
			b.box(w.tex("bruchstein", 3.0), v3(m, (y - 0.8 + top) * 0.5), Vector3(ln, top - y + 0.8, 0.5), rot, SANDSTEIN)
			b.box(cap, v3(m, top + 0.05), Vector3(ln, 0.12, 0.62), rot)
			b.box(wood, v3(p, top + 0.55), Vector3(0.1, 0.95, 0.1), rot)
			for h in [0.35, 0.65, 0.95]:
				b.box(wood, v3(m + o * 0.06, top + h), Vector3(ln, 0.13, 0.04), rot)
			_sperre(v3(m, (y + top) * 0.5 + 0.5), Vector3(ln, top - y + 1.6, 0.6), rot, parent)

## Hält die Figur auf, nicht die Kamera
func _sperre(at: Vector3, size: Vector3, rot: float, parent: Node3D, ebene := 2) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = ebene
	body.position = at
	body.rotation.y = rot
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	body.add_child(cs)
	parent.add_child(body)
