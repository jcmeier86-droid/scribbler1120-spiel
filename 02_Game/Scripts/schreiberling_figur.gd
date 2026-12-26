class_name SchreiberlingFigur
extends Node3D
## Der Schreiberling rundum, nach dem Charakterbogen: Schiebermütze, Brille, Schnauzer, blauer Gehrock,
## Kniebundhose, weiße Strümpfe, Schnallenschuhe, Feder und Buch. Blickt nach -Z, Füße bei y = 0.
## Jedes bewegliche Teil ist ein Netz mit Eckpunktfarben (wenig Zeichenaufrufe fürs Handy).

const FARBE := preload("res://02_Game/Shaders/figur3d.gdshader")
const KONTUR := preload("res://02_Game/Shaders/kontur.gdshader")

const BLAU := Color("#1F3A7A")
const KRAGEN := Color("#16295A")
const SCHWARZ := Color("#26262B")
const MUETZE := Color("#323238")
const STRUMPF := Color("#F1ECDD")
const HEMD := Color("#FAF9F6")
const HAUT := Color("#E8B48F")
const HAAR := Color("#6B4327")
const GOLD := Color("#C99A3C")
const TINTE := Color("#1E1E1C")
const LEDER := Color("#8A5A35")
const GESTELL := Color("#55565C")

var rock_farbe := BLAU
var _material: ShaderMaterial
var _rumpf: Node3D
var _kopf: Node3D
var _schoesse: Node3D
var _beine: Array[Node3D] = []
var _knie: Array[Node3D] = []
var _arme: Array[Node3D] = []
var _ellen: Array[Node3D] = []
var _schritt := 0.0
var _gang := 0.0
var _luft := 0.0
var _zeit := 0.0

func _init(farbe := BLAU) -> void:
	rock_farbe = farbe

func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = FARBE
	var rand := ShaderMaterial.new()
	rand.shader = KONTUR
	_material.next_pass = rand
	_bauen()

## tempo: 0 steht, 1 volles Lauftempo · strecke: in diesem Bild zurückgelegte Meter
func bewegen(delta: float, tempo: float, strecke: float, am_boden: bool) -> void:
	_zeit += delta
	_gang = move_toward(_gang, clampf(tempo, 0.0, 1.0) if am_boden else 0.0, delta * 5.0)
	_luft = move_toward(_luft, 0.0 if am_boden else 1.0, delta * 6.0)
	if am_boden:
		_schritt += strecke * 2.1
	var s := sin(_schritt) * _gang
	for i in range(2):
		var v := s if i == 0 else -s
		var heben := maxf(0.0, cos(_schritt) * (1.0 if i == 0 else -1.0)) * _gang
		_beine[i].rotation.x = v * 0.75 + _luft * (0.7 if i == 0 else -0.25)
		_knie[i].rotation.x = -heben * 1.1 - _luft * (1.2 if i == 0 else 0.5) - 0.05
		_arme[i].rotation.x = -v * 0.65 - _luft * 0.4
		_arme[i].rotation.z = (-1.0 if i == 0 else 1.0) * (0.09 + _luft * 0.7)
		_ellen[i].rotation.x = 0.2 + _gang * 0.55
	_rumpf.position.y = absf(cos(_schritt)) * 0.05 * _gang + sin(_zeit * 1.8) * 0.006 * (1.0 - _gang)
	_rumpf.rotation.x = -0.14 * _gang
	_rumpf.rotation.y = s * 0.09
	_kopf.rotation.y = -s * 0.07 + sin(_zeit * 0.5) * 0.25 * (1.0 - _gang)
	_schoesse.rotation.x = -0.12 * _gang - absf(s) * 0.1 - _luft * 0.25

## Zuletzt gemachter Schritt (für das Geräusch)
func schritt_nummer() -> int:
	return floori(_schritt / PI + 0.5)

# ---------------------------------------------------------------- Aufbau
func _bauen() -> void:
	for i in range(2):
		var x := -0.12 if i == 0 else 0.12
		var bein := _gelenk(self, Vector3(x, 0.92, 0))
		var st := _netz()
		_rohr(st, SCHWARZ, 0.105, 0.082, Vector3(0, 0.02, 0), Vector3(0, -0.4, 0))
		_kugel(st, SCHWARZ, Vector3(0, -0.4, 0), Vector3(0.09, 0.075, 0.09))
		_fertig(st, bein)
		var knie := _gelenk(bein, Vector3(0, -0.42, 0))
		st = _netz()
		_rohr(st, STRUMPF, 0.078, 0.05, Vector3.ZERO, Vector3(0, -0.42, 0))
		_rohr(st, SCHWARZ, 0.084, 0.084, Vector3(0, 0.02, 0), Vector3(0, -0.04, 0))
		_kugel(st, SCHWARZ, Vector3(0, -0.45, -0.045), Vector3(0.075, 0.055, 0.14))
		_kugel(st, SCHWARZ, Vector3(0, -0.485, -0.04), Vector3(0.082, 0.022, 0.15))
		_kugel(st, GOLD, Vector3(0, -0.4, -0.085), Vector3(0.042, 0.018, 0.035))
		_fertig(st, knie)
		_beine.append(bein)
		_knie.append(knie)

	_rumpf = _gelenk(self, Vector3.ZERO)
	var r := _netz()
	# Oberkörper mit Hemdbrust, Halstuch und Knöpfen
	_dreh(r, rock_farbe, [[0.9, 0.19], [1.02, 0.18], [1.22, 0.215], [1.4, 0.24], [1.48, 0.2], [1.52, 0.09]], 0.72)
	_kugel(r, HEMD, Vector3(0, 1.3, -0.12), Vector3(0.075, 0.2, 0.06))
	for k in range(3):
		_kugel(r, HEMD, Vector3(0, 1.44 - k * 0.06, -0.165), Vector3(0.06 - k * 0.012, 0.04, 0.03))
	for k in range(4):
		for x in [-0.1, 0.1]:
			_kugel(r, GOLD, Vector3(x, 1.36 - k * 0.11, -0.15 - (0.01 if k < 2 else -0.008)), Vector3(0.02, 0.02, 0.015))
	_dreh(r, KRAGEN, [[1.47, 0.145], [1.54, 0.11]], 0.8, 0.45)
	_fertig(r, _rumpf)

	# Rockschöße: vorn offen, hinten mit Schlitz
	_schoesse = _gelenk(_rumpf, Vector3(0, 1.02, 0))
	var sch := _netz()
	var bahn := [[0.02, 0.19], [-0.2, 0.29], [-0.46, 0.34]]
	_dreh(sch, rock_farbe, bahn, 0.86, 0.55, PI - 0.03)
	_dreh(sch, rock_farbe, bahn, 0.86, PI + 0.03, TAU - 0.55)
	_fertig(sch, _schoesse)

	for i in range(2):
		var seite := -1.0 if i == 0 else 1.0
		var arm := _gelenk(_rumpf, Vector3(seite * 0.27, 1.43, 0))
		var st := _netz()
		_kugel(st, rock_farbe, Vector3.ZERO, Vector3(0.095, 0.095, 0.095))
		_rohr(st, rock_farbe, 0.085, 0.07, Vector3.ZERO, Vector3(seite * 0.02, -0.29, 0))
		_fertig(st, arm)
		var elle := _gelenk(arm, Vector3(seite * 0.02, -0.29, 0))
		st = _netz()
		_rohr(st, rock_farbe, 0.07, 0.06, Vector3.ZERO, Vector3(0, -0.2, 0))
		_rohr(st, KRAGEN, 0.084, 0.084, Vector3(0, -0.15, 0), Vector3(0, -0.24, 0))
		for k in range(3):
			_kugel(st, GOLD, Vector3(seite * 0.082, -0.195, -0.04 + k * 0.04), Vector3(0.016, 0.016, 0.016))
		_rohr(st, HEMD, 0.055, 0.05, Vector3(0, -0.23, 0), Vector3(0, -0.27, 0))
		_kugel(st, HAUT, Vector3(0, -0.31, 0), Vector3(0.048, 0.062, 0.048))
		if i == 1:
			# Schreibfeder
			_kugel(st, HEMD, Vector3(0.01, -0.27, -0.2), Vector3(0.01, 0.035, 0.15), Vector3(0.45, 0, 0))
			_rohr(st, TINTE, 0.008, 0.004, Vector3(0.01, -0.3, -0.05), Vector3(0.01, -0.35, 0.05))
		else:
			# Notizbuch
			_quader(st, LEDER, Vector3(0.015, -0.34, -0.03), Vector3(0.075, 0.2, 0.15))
			_quader(st, HEMD, Vector3(0.015, -0.34, -0.04), Vector3(0.055, 0.205, 0.14))
		_fertig(st, elle)
		_arme.append(arm)
		_ellen.append(elle)

	_kopf = _gelenk(_rumpf, Vector3(0, 1.54, 0))
	var k := _netz()
	var brille := _netz()
	_rohr(k, HAUT, 0.065, 0.065, Vector3(0, -0.03, 0), Vector3(0, 0.08, 0))
	_kugel(k, HAUT, Vector3(0, 0.17, 0), Vector3(0.14, 0.16, 0.14))
	_kugel(k, HAAR, Vector3(0, 0.19, 0.035), Vector3(0.155, 0.15, 0.135))
	for x in [-1.0, 1.0]:
		_kugel(k, HAUT, Vector3(x * 0.142, 0.16, 0.0), Vector3(0.022, 0.045, 0.032))
		_kugel(k, HAAR, Vector3(x * 0.12, 0.15, -0.05), Vector3(0.035, 0.07, 0.05))
		_kugel(k, TINTE, Vector3(x * 0.052, 0.18, -0.133), Vector3(0.017, 0.019, 0.01))
		_kugel(k, HAAR, Vector3(x * 0.035, 0.105, -0.137), Vector3(0.045, 0.018, 0.018), Vector3(0, 0, -x * 0.25))
		_ring(brille, GESTELL, Vector3(x * 0.056, 0.178, -0.152), 0.04)
		_quader(brille, GESTELL, Vector3(x * 0.12, 0.185, -0.085), Vector3(0.006, 0.006, 0.13))
	_quader(brille, GESTELL, Vector3(0, 0.185, -0.152), Vector3(0.032, 0.006, 0.006))
	_fertig(brille, _kopf, false)
	_kugel(k, HAUT, Vector3(0, 0.14, -0.143), Vector3(0.028, 0.036, 0.032))
	# Schiebermütze: breiter, flacher Deckel, Band und Schirm
	_rohr(k, SCHWARZ, 0.15, 0.162, Vector3(0, 0.25, 0.01), Vector3(0, 0.3, 0.01))
	_kugel(k, MUETZE, Vector3(0, 0.325, 0.015), Vector3(0.21, 0.08, 0.215), Vector3(-0.1, 0, 0))
	_kugel(k, SCHWARZ, Vector3(0, 0.405, 0.015), Vector3(0.028, 0.014, 0.028))
	_kugel(k, SCHWARZ, Vector3(0, 0.27, -0.165), Vector3(0.12, 0.018, 0.085), Vector3(-0.18, 0, 0))
	_fertig(k, _kopf)

func _gelenk(eltern: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	eltern.add_child(n)
	return n

func _netz() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _fertig(st: SurfaceTool, eltern: Node3D, kontur := true) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material
	if not kontur:
		mi.material_override = _material.duplicate()
		mi.material_override.next_pass = null
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eltern.add_child(mi)

func _teil(st: SurfaceTool, mesh: PrimitiveMesh, farbe: Color, t: Transform3D) -> void:
	var a := mesh.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var nb := t.basis.inverse().transposed()
	st.set_color(farbe)
	for i in a[Mesh.ARRAY_INDEX]:
		st.set_normal((nb * n[i]).normalized())
		st.add_vertex(t * v[i])

## Kugel bzw. Ei mit den Halbachsen r
func _kugel(st: SurfaceTool, farbe: Color, pos: Vector3, r: Vector3, dreh := Vector3.ZERO) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 12
	m.rings = 7
	_teil(st, m, farbe, Transform3D(Basis.from_euler(dreh) * Basis.from_scale(r), pos))

## Rundstab von a (Radius ra) nach b (Radius rb)
func _rohr(st: SurfaceTool, farbe: Color, ra: float, rb: float, a: Vector3, b: Vector3) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = 1.0
	m.top_radius = rb / ra
	m.height = 1.0
	m.radial_segments = 10
	m.rings = 0
	var hoch := b - a
	var y := hoch.normalized()
	var x := y.cross(Vector3.BACK).normalized()
	var z := x.cross(y)
	_teil(st, m, farbe, Transform3D(Basis(x * ra, y * hoch.length(), z * ra), (a + b) * 0.5))

func _quader(st: SurfaceTool, farbe: Color, pos: Vector3, groesse: Vector3) -> void:
	var m := BoxMesh.new()
	m.size = groesse
	_teil(st, m, farbe, Transform3D(Basis.IDENTITY, pos))

func _ring(st: SurfaceTool, farbe: Color, pos: Vector3, radius: float) -> void:
	var m := TorusMesh.new()
	m.inner_radius = radius - 0.004
	m.outer_radius = radius + 0.002
	m.rings = 14
	m.ring_segments = 4
	_teil(st, m, farbe, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), pos))

## Drehkörper aus [Höhe, Radius]-Paaren, in der Tiefe gestaucht; Winkel 0 = vorn (-Z)
func _dreh(st: SurfaceTool, farbe: Color, profil: Array, tiefe := 1.0, von := 0.0, bis := TAU) -> void:
	var teile := 18
	st.set_color(farbe)
	for i in range(profil.size() - 1):
		for k in range(teile):
			var ecken := []
			for e in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var p: Array = profil[i + e[0]]
				var q: Array = profil[i + 1]
				var o: Array = profil[i]
				var w := lerpf(von, bis, float(k + e[1]) / teile)
				var steig: float = (q[1] - o[1]) / (q[0] - o[0])
				var aussen := Vector3(sin(w), 0, -cos(w) / tiefe).normalized()
				ecken.append([Vector3(sin(w) * p[1], p[0], -cos(w) * p[1] * tiefe), (aussen - Vector3(0, steig, 0)).normalized()])
			var reihe := [0, 2, 1, 0, 3, 2]
			if profil[1][0] < profil[0][0]:
				reihe = [0, 1, 2, 0, 2, 3]
			for j in reihe:
				st.set_normal(ecken[j][1])
				st.add_vertex(ecken[j][0])
