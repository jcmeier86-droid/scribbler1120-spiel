class_name SchreiberlingFigur
extends MeshInstance3D
## Der Schreiberling, wie er im Charakterbogen gezeichnet ist: Die Rückansicht ist in Teile geschnitten
## (01_Character/Schreiberling/tools/teile.py) und geht als Legetrick-Figur. Ein Netz, ein Zeichenaufruf.
## Beim Gehen wechseln sich die beiden gezeichneten Beine ab: „hinten“ (Sohle sichtbar) und „vorn“ (aufgesetzt).

const BOGEN := preload("res://02_Game/UI/bilder/schreiberling_teile.png")
const FIGUR := preload("res://02_Game/Shaders/figur.gdshader")
const M := 1.95 / 1688.0          # Meter je Bildpunkt der Zeichnung
const MITTE := 310.0              # Bildspalte zwischen den Füßen
const LINKS := 215.0              # Bildspalten der Beine
const RECHTS := 398.0

enum {BEIN_LH, BEIN_LV, BEIN_RH, BEIN_RV, RUMPF, KOPF, ARM_L, ARM_R}
## Ort in der Zeichnung, Ort im Bogen, Gelenk in der Zeichnung, Ebene
const TEILE := {
	BEIN_LH: [Rect2(108, 1216, 196, 472), Vector2(620, 1015), Vector2(215, 1230), 0.0],
	BEIN_LV: [Rect2(304, 1228, 189, 412), Vector2(830, 1015), Vector2(215, 1230), 0.0],
	BEIN_RH: [Rect2(108, 1216, 196, 472), Vector2(620, 1015), Vector2(398, 1230), 0.0],
	BEIN_RV: [Rect2(304, 1228, 189, 412), Vector2(830, 1015), Vector2(398, 1230), 0.0],
	KOPF: [Rect2(170, 0, 293, 270), Vector2(620, 740), Vector2(320, 235), 1.0],
	RUMPF: [Rect2(8, 192, 566, 1057), Vector2(0, 0), Vector2(310, 1000), 2.0],
	ARM_L: [Rect2(1, 298, 133, 465), Vector2(850, 0), Vector2(98, 340), 3.0],
	ARM_R: [Rect2(458, 298, 196, 693), Vector2(620, 0), Vector2(510, 350), 3.0],
}

static var _gemeinsam: ArrayMesh

var _mat := ShaderMaterial.new()
var _schritt := 0.0
var _gang := 0.0
var _luft := 0.0
var _zeit := 0.0
var _flip := 1.0

func _init(rock := Color.TRANSPARENT) -> void:
	if _gemeinsam == null:
		_gemeinsam = _netz()
	mesh = _gemeinsam
	_mat.shader = FIGUR
	_mat.set_shader_parameter("figur", BOGEN)
	var g := PackedVector2Array()
	for i in range(8):
		g.append(_ort(TEILE[i][2]))
	_mat.set_shader_parameter("gelenk", g)
	if rock.a > 0.0:
		_mat.set_shader_parameter("jacke", rock)
		_mat.set_shader_parameter("umfaerben", 1.0)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2.2, 2))
	bewegen(0.0, 0.0, 0.0, true)

static func _ort(p: Vector2) -> Vector2:
	return Vector2((p.x - MITTE) * M, (1688.0 - p.y) * M)

static func _netz() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gross := Vector2(BOGEN.get_size())
	for teil in TEILE:
		var r: Rect2 = TEILE[teil][0]
		var im_bogen: Vector2 = TEILE[teil][1]
		# das jeweils andere Bein ist dieselbe Zeichnung, gespiegelt, damit die Schuhspitze nach außen zeigt
		var spiegel: bool = teil == BEIN_LV or teil == BEIN_RH
		var streifen := 8 if teil == RUMPF else 1
		for s in range(streifen):
			for e in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var o := Vector2(e[0], float(s + e[1]) / streifen) * r.size
				var x := r.position.x + o.x
				if spiegel:
					x = LINKS + RECHTS - x
				var ort := _ort(Vector2(x, r.position.y + o.y))
				st.set_uv((im_bogen + o) / gross)
				st.set_uv2(Vector2(teil, TEILE[teil][3]))
				st.add_vertex(Vector3(ort.x, ort.y, 0))
	return st.commit()

## tempo: 0 steht, 1 volles Lauftempo · strecke: in diesem Bild zurückgelegte Meter
func bewegen(delta: float, tempo: float, strecke: float, am_boden: bool) -> void:
	_zeit += delta
	_gang = move_toward(_gang, clampf(tempo, 0.0, 1.0) if am_boden else 0.0, delta * 6.0)
	_luft = move_toward(_luft, 0.0 if am_boden else 1.0, delta * 7.0)
	if am_boden:
		_schritt += strecke * 1.75
	var geht := _gang > 0.08
	var vor := sin(_schritt)          # linkes Bein: 1 vorn, -1 hinten
	var hebt := cos(_schritt)
	var atem := sin(_zeit * 1.8) * 0.004 * (1.0 - _gang)
	var wippen := absf(vor) * -0.03 * _gang + atem
	var h := PackedVector4Array()
	h.resize(8)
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
	_mat.set_shader_parameter("haltung", h)
	_mat.set_shader_parameter("schwung", sin(_schritt - 0.7) * 0.05 * _gang)

## Blick nach rechts (1, wie gezeichnet) oder links (-1)
func wenden(seite: float) -> void:
	if absf(seite) > 0.35 and signf(seite) != _flip:
		_flip = signf(seite)
		_mat.set_shader_parameter("flip", _flip)

## Schrittnummer für das Geräusch
func schritt_nummer() -> int:
	return floori(_schritt / PI + 0.5)
