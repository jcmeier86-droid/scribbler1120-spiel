class_name Kirche
extends RefCounted
## St.-Johannis-Kirche nach der Beschreibung in der Ortschronik (S. 70 und 169–172):
## wuchtiger Westturm mit Pyramidenhelm, hohes Schiff mit vier Fenstern je Seite, niedrige Seitenschiffe
## mit Pultdächern, halbrunde Apsis mit Kegeldach, das nördliche Seitenschiff endet rund, das südliche gerade,
## Strebemauern, die auf der Südseite über das Pultdach steigen, hohes Chorfenster (Foto S. 179), schlichter Turm und verschieferter Ostgiebel nach Fotos auf Wikimedia Commons. Grundriss und Höhen nach DOM1 und LoD2 (HVBG), Zugang nur durch den Turm von Süden. Ringsum die Mauer des Wehrkirchhofs mit Ost- und Westtor.

const STONE := Color("#D6CAB4")      # warmer Kalkstein wie auf dem Foto

var w: WorldBuilder
var b: Batch
var tower_top := Vector3.ZERO
var wall_n: Array = []       # nördlicher Mauerzug, dort liegen Federn

func _init(world: WorldBuilder, batch: Batch) -> void:
	w = world
	b = batch

func build(d: Dictionary, parent: Node3D) -> void:
	var x0 := 1e9
	var x1 := -1e9
	var z0 := 1e9
	var z1 := -1e9
	var base := 1e9
	for p in d["footprint"]:
		x0 = minf(x0, p[0]); x1 = maxf(x1, p[0]); z0 = minf(z0, p[1]); z1 = maxf(z1, p[1])
		base = minf(base, w.terrain.surface(p[0], p[1]))
	base -= 1.2
	var h: float = d["height"] + 1.2
	var top := base + h
	var zc := (z0 + z1) * 0.5
	var stone := w.tex("bruchstein", 3.0)
	var slate := w.tex("schiefer")
	var win := w.cut("bogenfenster")
	var body := StaticBody3D.new()
	body.name = "kirche"
	parent.add_child(body)
	# Hochschiff mit Satteldach
	b.box(stone, Vector3((x0 + x1) * 0.5, base + h * 0.5, zc), Vector3(x1 - x0, h, z1 - z0), 0.0, STONE)
	var rh := (z1 - z0) * 0.65
	var ov := 0.5
	for s in [-1.0, 1.0]:
		var ze: float = zc + s * ((z1 - z0) * 0.5 + ov)
		var ey := top - ov * 1.1
		b.slope(slate, [Vector3(x0, ey, ze), Vector3(x1 + ov, ey, ze), Vector3(x1 + ov, top + rh, zc), Vector3(x0, top + rh, zc)], Vector3(0, 1, s), 2.6)
	b.slope(slate, [Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x1, top + rh, zc)], Vector3.RIGHT, 2.6)
	_cs(body, Vector3((x0 + x1) * 0.5, base + (h + rh * 0.6) * 0.5, zc), Vector3(x1 - x0, h + rh * 0.6, z1 - z0))
	# Fenster im Hochschiff, am Chor ein hohes
	for s in [-1.0, 1.0]:
		var zw: float = zc + s * ((z1 - z0) * 0.5 + 0.05)
		for k in range(4):
			_panel(win, Vector3(lerpf(x0 + 3.5, x1 - 11.0, k / 3.0), top - 1.45, zw), Vector3(s, 0, 0), 1.0, 1.9, Vector3(0, 0, s))
		if s > 0.0:
			_panel(win, Vector3(x1 - 4.4, base + h * 0.56, zw), Vector3(s, 0, 0), 1.7, 6.6, Vector3(0, 0, s))
		else:
			_panel(win, Vector3(x1 - 4.4, top - 3.4, zw), Vector3(s, 0, 0), 1.2, 2.3, Vector3(0, 0, s))
	# Seitenschiffe mit Pultdach
	var ad := 4.2
	var ah := 4.7
	var rise := 5.6
	var ax0 := x0
	var ax1 := x1 - 7.8
	for s in [-1.0, 1.0]:
		if s > 0.0:             # Süden: schmaler, steht höher am Hang
			ad = 3.6
			ah = 5.6
			rise = 4.5
		var zi: float = zc + s * (z1 - z0) * 0.5
		var zo: float = zi + s * ad
		b.box(stone, Vector3((ax0 + ax1) * 0.5, base + ah * 0.5, (zi + zo) * 0.5), Vector3(ax1 - ax0, ah, ad), 0.0, STONE)
		_cs(body, Vector3((ax0 + ax1) * 0.5, base + ah * 0.5, (zi + zo) * 0.5), Vector3(ax1 - ax0, ah, ad))
		b.slope(slate, [Vector3(ax0 - 0.3, base + ah - 0.2, zo + s * 0.4), Vector3(ax1 + 0.3, base + ah - 0.2, zo + s * 0.4), Vector3(ax1 + 0.3, base + ah + rise, zi), Vector3(ax0 - 0.3, base + ah + rise, zi)], Vector3(0, 1, s), 2.6)
		for x in [ax0, ax1]:
			b.tri(stone, Vector3(x, base + ah, zi), Vector3(x, base + ah, zo), Vector3(x, base + ah + rise - 0.1, zi), Vector3(1 if x == ax1 else -1, 0, 0), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], STONE)
		for k in range(6):
			_panel(win, Vector3(lerpf(ax0 + 1.5, ax1 - 1.5, k / 5.0), base + ah * 0.7, zo + s * 0.05), Vector3(s, 0, 0), 0.6, 1.3, Vector3(0, 0, s))
	# Strebemauern an der Südseite: steigen mit Schieferabdeckung über das Pultdach
	for k in range(3):
		var bx := lerpf(ax0 + 6.6, ax1 - 0.4, k / 2.0)
		var zo2 := z1 + ad + 0.7
		var y_lo := base + ah * 0.98
		var y_hi := base + ah + rise + 0.7
		var hw := 0.42
		for sx in [-1.0, 1.0]:
			var x: float = bx + hw * sx
			b.quad(stone, Vector3(x, base, zo2), Vector3(x, base, z1), Vector3(x, y_hi, z1), Vector3(x, y_lo, zo2), Vector3(sx, 0, 0), Rect2(0, 0, 1, 1), STONE)
		b.quad(stone, Vector3(bx - hw, base, zo2), Vector3(bx + hw, base, zo2), Vector3(bx + hw, y_lo, zo2), Vector3(bx - hw, y_lo, zo2), Vector3.BACK, Rect2(0, 0, 1, 1), STONE)
		b.slope(slate, [Vector3(bx - hw - 0.12, y_lo + 0.05, zo2 + 0.15), Vector3(bx + hw + 0.12, y_lo + 0.05, zo2 + 0.15), Vector3(bx + hw + 0.12, y_hi + 0.1, z1), Vector3(bx - hw - 0.12, y_hi + 0.1, z1)], Vector3(0, 1, 1), 2.6)
		_cs(body, Vector3(bx, base + ah * 0.5, z1 + ad + 0.3), Vector3(0.9, ah, 0.9))
	# Apsiden: große im Osten, kleine am nördlichen Seitenschiff
	_apse(body, Vector3(x1, base, zc), (z1 - z0) * 0.36, h * 0.72, 3)
	_apse(body, Vector3(ax1, base, z0 - 2.1), 1.95, 3.8, 1)
	_tower(body, Vector2(x0 - 3.8, zc - 0.6), d["tower"], base)
	# eigener Körper auf Ebene 2: hält die Figur auf, schiebt aber nicht die Kamera
	var yard := StaticBody3D.new()
	yard.name = "kirchhofmauer"
	yard.collision_layer = 2
	parent.add_child(yard)
	_wall(yard, -60.5, -29.5, -2.4, 9.6)

func _cs(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = at
	body.add_child(cs)

## Freigestelltes Bauteil (Fenster, Uhr, Tür) mittig vor eine Wand setzen
func _panel(m: Material, c: Vector3, right: Vector3, pw: float, ph: float, out: Vector3) -> void:
	var r := right * pw * 0.5
	var u := Vector3.UP * ph * 0.5
	b.quad(m, c - r - u, c + r - u, c + r + u, c - r + u, out)

func _apse(body: StaticBody3D, c: Vector3, r: float, h: float, windows: int) -> void:
	var n := 12
	var stone := w.tex("bruchstein", 3.0)
	for k in range(n):
		var a0 := -PI / 2 + PI * k / n
		var a1 := -PI / 2 + PI * (k + 1) / n
		var p0 := c + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var out := (p0 + p1) * 0.5 - c
		b.quad(stone, p0, p1, p1 + Vector3.UP * h, p0 + Vector3.UP * h, out, Rect2(0, 0, 1, 1), STONE)
		var q0 := c + Vector3(cos(a0) * (r + 0.35), h - 0.2, sin(a0) * (r + 0.35))
		var q1 := c + Vector3(cos(a1) * (r + 0.35), h - 0.2, sin(a1) * (r + 0.35))
		b.slope(w.tex("schiefer"), [q0, q1, c + Vector3(0, h + r * 0.62, 0)], out + Vector3.UP * r, 2.6)
	for k in range(windows):
		var a := (k - (windows - 1) * 0.5) * 0.85
		var o := Vector3(cos(a), 0, sin(a))
		_panel(w.cut("bogenfenster"), c + o * (r + 0.03) + Vector3.UP * h * 0.58, Vector3(-o.z, 0, o.x), 0.95, 2.1, o)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = r
	cy.height = h
	cs.shape = cy
	cs.position = c + Vector3.UP * h * 0.5
	body.add_child(cs)

func _tower(body: StaticBody3D, c: Vector2, t: Dictionary, base: float) -> void:
	var tw: float = t.get("w", 8.0)
	var th := 23.2
	var stone := w.tex("bruchstein", 3.0)
	b.box(stone, Vector3(c.x, base + th * 0.5, c.y), Vector3(tw, th, tw), 0.0, STONE)
	_cs(body, Vector3(c.x, base + th * 0.5, c.y), Vector3(tw, th, tw))
	# Helm: schlichte Pyramide mit kleinem Überstand
	var y0 := base + th
	var r0 := tw * 0.5 + 0.35
	var r1 := tw * 0.5 - 0.35
	var y1 := y0 + 1.3
	var ytop := y0 + 10.6
	var tip := Vector3(c.x, ytop, c.y)
	for s in [[Vector2(1, 0), Vector2(0, 1)], [Vector2(0, 1), Vector2(-1, 0)], [Vector2(-1, 0), Vector2(0, -1)], [Vector2(0, -1), Vector2(1, 0)]]:
		var o: Vector2 = s[0]
		var a: Vector2 = s[1]
		var out := Vector3(o.x, 0.6, o.y)
		var low0 := c + (o - a) * r0
		var low1 := c + (o + a) * r0
		var mid0 := c + (o - a) * r1
		var mid1 := c + (o + a) * r1
		b.slope(w.tex("schiefer"), [Haus.v3(low0, y0 - 0.25), Haus.v3(low1, y0 - 0.25), Haus.v3(mid1, y1), Haus.v3(mid0, y1)], out, 2.6)
		b.slope(w.tex("schiefer"), [Haus.v3(mid0, y1), Haus.v3(mid1, y1), tip], out, 2.6)
		var on := Vector3(o.x, 0, o.y)
		var right := Vector3(a.x, 0, a.y)
		var face := Vector3(c.x, 0, c.y) + on * (tw * 0.5 + 0.06)
		if o == Vector2(1, 0) or o == Vector2(0, -1):
			_panel(w.cut("schalloeffnung"), face + Vector3.UP * (base + th * 0.9), right, 1.9, 1.9, on)
		else:
			_panel(w.cut("bogenfenster"), face + Vector3.UP * (base + th * 0.82), right, 0.6, 1.1, on)
		if o != Vector2(0, 1):
			_panel(w.cut("bogenfenster"), face + Vector3.UP * (base + th * 0.3), right, 0.6, 1.3, on)
	var iron := w.mat(Color("#C9A24A"), false)
	b.box(iron, tip + Vector3(0, 0.6, 0), Vector3(0.12, 1.6, 0.12))
	b.box(iron, tip + Vector3(0.2, 1.4, 0), Vector3(1.1, 0.4, 0.06))
	b.box(iron, tip + Vector3(0.62, 1.68, 0), Vector3(0.22, 0.4, 0.06))
	tower_top = tip
	# einzige Tür: Südseite des Turms
	var ground := w.terrain.surface(c.x, c.y + tw * 0.5 + 0.5)
	_panel(w.cut("kirchentuer"), Vector3(c.x, ground + 1.65, c.y + tw * 0.5 + 0.08), Vector3.RIGHT, 1.9, 3.6, Vector3.BACK)
	b.box(stone, Vector3(c.x, ground, c.y + tw * 0.5 + 0.7), Vector3(2.8, 0.34, 1.4), 0.0, Color("#DDD5C2"))

## Mauer des Wehrkirchhofs: folgt dem Gelände, begehbar, mit zwei Toren
func _wall(body: StaticBody3D, x0: float, x1: float, z0: float, z1: float) -> void:
	# Verlauf nach dem Lageplan; im Südwesten schließt das Nachbarhaus die Lücke
	var L := x0 - 22.5
	var R := x1 + 10.0
	var N := z0 - 7.2
	var S := z1 + 7.9
	var house_w := x0 - 18.0
	var house_e := x0 - 7.4
	var gate := (z0 + z1) * 0.5
	wall_n = [Vector2(L, N), Vector2(R, N)]
	for seg in [wall_n, [Vector2(R, N), Vector2(R, gate - 2.6)], [Vector2(R, gate + 2.6), Vector2(R, S)], [Vector2(R, S), Vector2(house_e, S)], [Vector2(house_w, S - 2.2), Vector2(L, S - 2.2)], [Vector2(L, S - 2.2), Vector2(L, gate + 2.6)], [Vector2(L, gate - 2.6), Vector2(L, N)]]:
		var a: Vector2 = seg[0]
		var e: Vector2 = seg[1]
		var n := maxi(1, roundi(a.distance_to(e) / 3.0))
		var dir := (e - a).normalized()
		var step := a.distance_to(e) / n
		for k in range(n):
			var m := a + dir * step * (k + 0.5)
			var g := w.terrain.surface(m.x, m.y)
			var size := Vector3(step + 0.02 + (0.8 if k == 0 or k == n - 1 else 0.0) * 0.5, 2.5, 0.8)
			var rot := -atan2(dir.y, dir.x)
			b.box(w.tex("bruchstein", 3.0), Vector3(m.x, g + 0.25, m.y), size, rot, Color("#E9E2D0"))
			b.box(w.tex("bruchstein", 3.0), Vector3(m.x, g + 1.55, m.y), Vector3(size.x, 0.14, 1.02), rot, Color("#C9C2B2"))
			if k % 2 == 1:   # Schießscharten
				for sd in [-1.0, 1.0]:
					b.box(w.mat(Color("#33343A"), false), Vector3(m.x, g + 0.95, m.y) + Vector3(-dir.y, 0, dir.x) * 0.4 * sd, Vector3(0.14, 0.5, 0.04), rot)
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(size.x, 2.75, 0.95)
			cs.shape = bx
			cs.position = Vector3(m.x, g + 0.25, m.y)
			cs.rotation.y = rot
			body.add_child(cs)
	for x in [L, R]:    # Torpfeiler
		for s in [-1.0, 1.0]:
			var pz: float = gate + s * 2.6
			var g := w.terrain.surface(x, pz)
			b.box(w.tex("bruchstein", 3.0), Vector3(x, g + 0.9, pz), Vector3(1.15, 3.6, 1.15), 0.0, STONE)
			b.box(w.tex("schiefer"), Vector3(x, g + 2.8, pz), Vector3(1.4, 0.2, 1.4))
			_cs(body, Vector3(x, g + 0.9, pz), Vector3(1.15, 3.6, 1.15))
