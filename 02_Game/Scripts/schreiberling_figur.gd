class_name SchreiberlingFigur
extends MeshInstance3D
## Der Schreiberling, wie er im Charakterbogen gezeichnet ist, als Legetrick-Figur mit drei Ansichten:
## von hinten (Original), von vorn und von der Seite (aus den sitzenden Zeichnungen zusammengesetzt,
## siehe 01_Character/Schreiberling/tools). Welche zu sehen ist, ergibt sich aus Laufrichtung und Kamera.
## Je Ansicht ein Netz und ein Zeichenaufruf; die Teile bewegt der Shader um ihre Gelenke.

enum Ansicht {HINTEN, VORN, SEITE}

const FIGUR := preload("res://02_Game/Shaders/figur.gdshader")
const BOGEN := {
	Ansicht.HINTEN: preload("res://02_Game/UI/bilder/schreiberling_teile.png"),
	Ansicht.VORN: preload("res://02_Game/UI/bilder/schreiberling_vorn.png"),
	Ansicht.SEITE: preload("res://02_Game/UI/bilder/schreiberling_seite.png"),
}
const M := 1.95 / 1688.0          # Meter je Bildpunkt der Zeichnung
const MITTE := {Ansicht.HINTEN: 310.0, Ansicht.VORN: 500.0, Ansicht.SEITE: 490.0}   # Spalte zwischen den Füßen

# Nummern der Teile; der Rumpf ist überall 4 (sein Saum schwingt)
enum {BEIN_LH, BEIN_LV, BEIN_RH, BEIN_RV, RUMPF, KOPF, ARM_L, ARM_R}
enum {FERN_OBEN, FERN_UNTEN, NAH_OBEN, NAH_UNTEN}
enum {VORN_L, VORN_R}
## [Ort in der Zeichnung, Ort im Bogen, Gelenk in der Zeichnung, Ebene, Spiegelachse (0 = keine), Helligkeit]
const TEILE := {
	Ansicht.HINTEN: {
		BEIN_LH: [Rect2(108, 1216, 196, 472), Vector2(620, 1015), Vector2(215, 1230), 0.0, 0.0, 1.0],
		BEIN_LV: [Rect2(304, 1228, 189, 412), Vector2(830, 1015), Vector2(215, 1230), 0.0, 306.5, 1.0],
		BEIN_RH: [Rect2(108, 1216, 196, 472), Vector2(620, 1015), Vector2(398, 1230), 0.0, 306.5, 1.0],
		BEIN_RV: [Rect2(304, 1228, 189, 412), Vector2(830, 1015), Vector2(398, 1230), 0.0, 0.0, 1.0],
		KOPF: [Rect2(170, -16, 293, 270), Vector2(620, 740), Vector2(320, 219), 1.0, 0.0, 1.0],
		RUMPF: [Rect2(8, 192, 566, 1057), Vector2(0, 0), Vector2(310, 1000), 2.0, 0.0, 1.0],
		ARM_L: [Rect2(1, 298, 133, 465), Vector2(850, 0), Vector2(98, 340), 3.0, 0.0, 1.0],
		ARM_R: [Rect2(458, 298, 196, 693), Vector2(620, 0), Vector2(510, 350), 3.0, 0.0, 1.0],
	},
	Ansicht.VORN: {
		VORN_L: [Rect2(280, 1137, 241, 544), Vector2(631, 0), Vector2(418, 1200), 0.0, 0.0, 1.0],
		VORN_R: [Rect2(479, 1137, 241, 544), Vector2(0, 1280), Vector2(582, 1200), 0.0, 0.0, 1.0],
		RUMPF: [Rect2(161, -33, 619, 1268), Vector2(0, 0), Vector2(500, 1000), 2.0, 0.0, 1.0],
	},
	Ansicht.SEITE: {
		FERN_OBEN: [Rect2(416, 826, 185, 491), Vector2(497, 0), Vector2(500, 880), 0.0, 0.0, 0.72],
		FERN_UNTEN: [Rect2(402, 1271, 231, 372), Vector2(694, 0), Vector2(500, 1290), -1.0, 0.0, 0.72],
		NAH_OBEN: [Rect2(416, 826, 185, 491), Vector2(497, 0), Vector2(500, 880), 2.0, 0.0, 1.0],
		NAH_UNTEN: [Rect2(402, 1271, 231, 372), Vector2(694, 0), Vector2(500, 1290), 1.0, 0.0, 1.0],
		RUMPF: [Rect2(330, 18, 485, 1220), Vector2(0, 0), Vector2(490, 950), 3.0, 0.0, 1.0],
	},
}

static var _netze := {}

var blick := 0.0                  # Laufrichtung als Drehung um die Hochachse, 0 = Norden (-Z)
var ansicht := -1
var _mat := ShaderMaterial.new()
var _schritt := 0.0
var _gang := 0.0
var _luft := 0.0
var _zeit := 0.0
var _flip := 1.0

func _init(rock := Color.TRANSPARENT) -> void:
	_mat.shader = FIGUR
	if rock.a > 0.0:
		_mat.set_shader_parameter("jacke", rock)
		_mat.set_shader_parameter("umfaerben", 1.0)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2.2, 2))
	zeige(Ansicht.HINTEN)
	bewegen(0.0, 0.0, 0.0, true)

func zeige(neu: int) -> void:
	if neu == ansicht:
		return
	ansicht = neu
	if not _netze.has(neu):
		_netze[neu] = _netz(neu)
	mesh = _netze[neu]
	_mat.set_shader_parameter("figur", BOGEN[neu])
	var g := PackedVector2Array()
	g.resize(8)
	for teil in TEILE[neu]:
		g[teil] = _ort(TEILE[neu][teil][2], neu)
	_mat.set_shader_parameter("gelenk", g)

static func _ort(p: Vector2, a: int) -> Vector2:
	return Vector2((p.x - MITTE[a]) * M, (1688.0 - p.y) * M)

static func _netz(a: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gross := Vector2(BOGEN[a].get_size())
	for teil in TEILE[a]:
		var d: Array = TEILE[a][teil]
		var r: Rect2 = d[0]
		var streifen := 8 if teil == RUMPF else 1
		st.set_color(Color(d[5], d[5], d[5]))
		for s in range(streifen):
			for e in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var o := Vector2(e[0], float(s + e[1]) / streifen) * r.size
				var x := r.position.x + o.x
				if d[4] > 0.0:
					x = 2.0 * d[4] - x
				var ort := _ort(Vector2(x, r.position.y + o.y), a)
				st.set_uv((Vector2(d[1]) + o) / gross)
				st.set_uv2(Vector2(teil, d[3]))
				st.add_vertex(Vector3(ort.x, ort.y, 0))
	return st.commit()

## Laufrichtung in der Welt (x, z)
func wenden(richtung: Vector2, delta := 1.0) -> void:
	if richtung.length() > 0.01:
		blick = lerp_angle(blick, atan2(-richtung.x, -richtung.y), minf(1.0, delta * 9.0))

## Ansicht passend zur Kamera: wohin schaut er, von uns aus gesehen?
func _ansicht_waehlen() -> void:
	var kamera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if kamera == null:
		return
	var zu := global_position - kamera.global_position
	var w := wrapf(blick - atan2(-zu.x, -zu.z), -PI, PI)     # 0: von uns weg, ±PI: auf uns zu, positiv: nach links
	var b := absf(w)
	# die gewählte Ansicht bleibt ein paar Grad länger stehen, damit nichts flackert
	var h := 0.12
	if b < 0.8 + (h if ansicht == Ansicht.HINTEN else -h):
		zeige(Ansicht.HINTEN)
	elif b > 2.25 - (h if ansicht == Ansicht.VORN else -h):
		zeige(Ansicht.VORN)
	else:
		zeige(Ansicht.SEITE)
	if ansicht == Ansicht.SEITE or (b > 0.25 and b < 2.9):
		_flip = -1.0 if w > 0.0 else 1.0
	_mat.set_shader_parameter("flip", _flip)

## tempo: 0 steht, 1 volles Lauftempo · strecke: in diesem Bild zurückgelegte Meter
func bewegen(delta: float, tempo: float, strecke: float, am_boden: bool) -> void:
	_ansicht_waehlen()
	_zeit += delta
	_gang = move_toward(_gang, clampf(tempo, 0.0, 1.0) if am_boden else 0.0, delta * 6.0)
	_luft = move_toward(_luft, 0.0 if am_boden else 1.0, delta * 7.0)
	if am_boden:
		_schritt += strecke * 1.75
	var vor := sin(_schritt)          # linkes Bein: 1 vorn, -1 hinten
	var hebt := cos(_schritt)
	var wippen := absf(vor) * -0.03 * _gang + sin(_zeit * 1.8) * 0.004 * (1.0 - _gang)
	var h := PackedVector4Array()
	h.resize(8)
	match ansicht:
		Ansicht.HINTEN: _von_hinten(h, vor, hebt, wippen)
		Ansicht.VORN: _von_vorn(h, vor, hebt, wippen)
		Ansicht.SEITE: _von_der_seite(h, vor, hebt, wippen)
	_mat.set_shader_parameter("haltung", h)
	_mat.set_shader_parameter("schwung", sin(_schritt - 0.7) * (0.05 if ansicht != Ansicht.SEITE else 0.07) * _gang)

## Es wechseln sich die beiden gezeichneten Beine ab: „hinten“ (Sohle sichtbar) und „vorn“ (aufgesetzt)
func _von_hinten(h: PackedVector4Array, vor: float, hebt: float, wippen: float) -> void:
	var geht := _gang > 0.08
	for seite in range(2):
		var v := vor if seite == 0 else -vor
		var hoch := maxf(0.0, hebt if seite == 0 else -hebt)
		# im Stand das Originalbild: links hinten, rechts vorn; im Sprung beide Sohlen
		var hinten := v < 0.0 if geht else seite == 0
		if _luft > 0.4:
			hinten = true
		var y := (hoch * 0.13 + v * 0.025) * _gang + _luft * (0.12 if seite == 0 else 0.05)
		var x := (0.02 if seite == 0 else -0.02) * _gang
		var ein := Vector4(x, y, (0.05 if seite == 0 else -0.05) * hoch * _gang, 1.0)
		var aus := Vector4(0, 0, 0, 0)
		h[BEIN_LH + seite * 2] = ein if hinten else aus
		h[BEIN_LV + seite * 2] = aus if hinten else ein
	var wiegen := vor * 0.022 * _gang
	h[RUMPF] = Vector4(0, wippen, wiegen, 1)
	# Schultern und Kopf gehen mit dem Rumpf mit
	var schulter := -wiegen * 0.75
	h[KOPF] = Vector4(schulter * 1.15, wippen, -wiegen * 0.6 + sin(_zeit * 0.7) * 0.012, 1)
	h[ARM_L] = Vector4(schulter, wippen, wiegen + vor * 0.03 * _gang - _luft * 0.06, 1.0 + vor * 0.05 * _gang)
	h[ARM_R] = Vector4(schulter, wippen, wiegen + vor * 0.09 * _gang + _luft * 0.13, 1.0 - vor * 0.07 * _gang)

## Von vorn: das vordere Bein kommt auf uns zu und steht deshalb tiefer im Bild
func _von_vorn(h: PackedVector4Array, vor: float, hebt: float, wippen: float) -> void:
	for seite in range(2):
		var v := vor if seite == 0 else -vor
		var hoch := maxf(0.0, hebt if seite == 0 else -hebt)
		var innen := 1.0 if seite == 0 else -1.0
		var y := (hoch * 0.12 + (1.0 - v) * 0.03) * _gang + _luft * (0.12 if seite == 0 else 0.05)
		h[VORN_L + seite] = Vector4(innen * 0.03 * _gang, y, innen * 0.07 * _gang * (0.6 + hoch), 1.0)
	h[RUMPF] = Vector4(0, wippen, vor * 0.025 * _gang + sin(_zeit * 0.7) * 0.004, 1)

## Von der Seite: Oberschenkel schwingt aus der Hüfte, Unterschenkel knickt im Knie
func _von_der_seite(h: PackedVector4Array, vor: float, hebt: float, wippen: float) -> void:
	var knie_ab := Vector2(0, (880.0 - 1290.0) * M)
	for bein in range(2):
		var v := vor if bein == 0 else -vor
		var hoch := maxf(0.0, hebt if bein == 0 else -hebt)
		# im Stand steht das ferne Bein ein Stück vor
		var steht := 0.05 if bein == 0 else -0.03
		var huefte := lerpf(steht, v * 0.33, _gang) + _luft * (0.3 if bein == 0 else -0.2)
		var knick := (hoch * 0.75 + maxf(0.0, -v) * 0.22) * _gang + _luft * 0.6
		h[FERN_OBEN + bein * 2] = Vector4(0, wippen, huefte, 1)
		var versatz := knie_ab.rotated(huefte) - knie_ab
		h[FERN_UNTEN + bein * 2] = Vector4(versatz.x, versatz.y + wippen, huefte - knick, 1)
	h[RUMPF] = Vector4(0, wippen, -0.01 * _gang + sin(_schritt * 2.0) * 0.008 * _gang, 1)

## Schrittnummer für das Geräusch
func schritt_nummer() -> int:
	return floori(_schritt / PI + 0.5)
