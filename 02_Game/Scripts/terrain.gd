class_name Terrain
extends RefCounted
## Gelände von Adorf aus dem amtlichen Geländemodell DGM1 (03_World/Geographic_Data/hoehen.json, siehe tools/amtliche_daten.py).
## Höhe 0 im Spiel entspricht null_ueber_meer (340 m ü. NHN), der Maßstab ist 1:1 ohne Überhöhung.
## Die ganze Welt (vom Ortsrand im Süden bis zur Grube Christiane im Norden) hat 6 m Maschen, der Ortskern 3 m. An der Naht liegen beide Gitter genau aufeinander.

const FELD := [Color.WHITE, Color("#FFE9A8"), Color("#EBCF95"), Color("#F6E08A")]   # Wiese und drei Ackerfarben
const STUECK := 32                  # Maschen je Geländestück

## Ein Höhengitter: Ursprung, Maschenweite, Anzahl der Punkte, Höhen in Metern
class Gitter:
	var x0: float
	var z0: float
	var step: float
	var nx: int
	var nz: int
	var h := PackedFloat32Array()

	func _init(x: float, z: float, s: float, columns: int, rows: int, cm: Array) -> void:
		x0 = x
		z0 = z
		step = s
		nx = columns
		nz = rows
		h.resize(cm.size())
		for i in range(cm.size()):
			h[i] = cm[i] * 0.01

	func has(x: float, z: float) -> bool:
		return x >= x0 and z >= z0 and x <= x0 + (nx - 1) * step and z <= z0 + (nz - 1) * step

	## Höhe auf den gebauten Dreiecken
	func at(x: float, z: float) -> float:
		var gx := clampf((x - x0) / step, 0.0, nx - 1.001)
		var gz := clampf((z - z0) / step, 0.0, nz - 1.001)
		var ix := int(gx)
		var iz := int(gz)
		var fx := gx - ix
		var fz := gz - iz
		var i := iz * nx + ix
		if fx >= fz:
			return h[i] + fx * (h[i + 1] - h[i]) + fz * (h[i + nx + 1] - h[i + 1])
		return h[i] + fz * (h[i + nx] - h[i]) + fx * (h[i + nx + 1] - h[i + nx])

var _welt: Gitter
var _kern: Gitter
var _soil: String
var _sn := 0
var _sstep := 12.0

func _init(file: String) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	_welt = Gitter.new(d["x"], d["z"], d["raster"], int(d["nx"]), int(d["nz"]), d["cm"])
	var k: Dictionary = d["kern"]
	_kern = Gitter.new(k["x"], k["z"], k["raster"], int(k["nx"]), int(k["nz"]), k["cm"])
	_soil = d["boden"]
	_sstep = d["boden_raster"]
	_sn = roundi((_welt.nx - 1) * _welt.step / _sstep) + 1

## Die ganze Welt von oben gesehen (x, z)
func grenzen() -> Rect2:
	return Rect2(_welt.x0, _welt.z0, (_welt.nx - 1) * _welt.step, (_welt.nz - 1) * _welt.step)

## Höhe genau auf der gebauten Geländeoberfläche, damit Straßen, Häuser und Figuren nicht einsinken oder schweben.
func surface(x: float, z: float) -> float:
	return _kern.at(x, z) if _kern.has(x, z) else _welt.at(x, z)

func _color(x: float, z: float) -> Color:
	var ix := clampi(roundi((x - _welt.x0) / _sstep), 0, _sn - 1)
	var iz := clampi(roundi((z - _welt.z0) / _sstep), 0, _soil.length() / _sn - 1)
	return FELD[_soil.unicode_at(iz * _sn + ix) - 48]

## Baut sichtbares Gelände in Stücken (nur was im Bild ist, wird gezeichnet) und die Kollision.
func build(parent: Node3D, material: Material) -> void:
	for g: Gitter in [_welt, _kern]:
		for cz in range(0, g.nz - 1, STUECK):
			for cx in range(0, g.nx - 1, STUECK):
				_patch(g, cx, cz, parent, material)
		_collision(g, parent)

## Punkt des groben Gitters liegt im Inneren des Ortskerns
func _covered(x: float, z: float) -> bool:
	var e := 0.5
	return _kern.has(x - e, z - e) and _kern.has(x + e, z + e)

func _collision(g: Gitter, parent: Node3D) -> void:
	# HeightMapShape3D hat 1 m Raster, daher Höhen durch step teilen und gleichmäßig skalieren.
	var shape := HeightMapShape3D.new()
	shape.map_width = g.nx
	shape.map_depth = g.nz
	var scaled := PackedFloat32Array()
	scaled.resize(g.h.size())
	for i in range(g.h.size()):
		scaled[i] = g.h[i] / g.step
		# unter dem Ortskern liegt das grobe Gitter tief, dort trägt das feine
		if g == _welt and _covered(g.x0 + (i % g.nx) * g.step, g.z0 + floorf(float(i) / g.nx) * g.step):
			scaled[i] -= 5.0
	shape.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3.ONE * g.step
	cs.position = Vector3(g.x0 + (g.nx - 1) * g.step * 0.5, 0.0, g.z0 + (g.nz - 1) * g.step * 0.5)
	var body := StaticBody3D.new()
	body.name = "GelaendeKollision"
	body.add_child(cs)
	parent.add_child(body, true)

func _patch(g: Gitter, cx: int, cz: int, parent: Node3D, material: Material) -> void:
	var w := mini(STUECK, g.nx - 1 - cx) + 1
	var h := mini(STUECK, g.nz - 1 - cz) + 1
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var o := roundi(6.0 / g.step)       # Neigung immer über 6 m, damit die Naht zum Ortskern nicht auffällt
	for j in range(h):
		for i in range(w):
			var x := g.x0 + (cx + i) * g.step
			var z := g.z0 + (cz + j) * g.step
			var gi := cx + i
			var gj := cz + j
			var at := gj * g.nx + gi
			v.append(Vector3(x, g.h[at], z))
			var allein := g == _kern or not (x > _kern.x0 - 7.0 and z > _kern.z0 - 7.0 and x < _kern.x0 + _kern.nx * _kern.step + 7.0 and z < _kern.z0 + _kern.nz * _kern.step + 7.0)
			if allein and gi >= o and gj >= o and gi < g.nx - o and gj < g.nz - o:
				nrm.append(Vector3(g.h[at - o] - g.h[at + o], 12.0, g.h[at - o * g.nx] - g.h[at + o * g.nx]).normalized())
			else:
				nrm.append(Vector3(surface(x - 6.0, z) - surface(x + 6.0, z), 12.0, surface(x, z - 6.0) - surface(x, z + 6.0)).normalized())
			uv.append(Vector2(x, z) / 8.0)
			col.append(_color(x, z))
	for j in range(h - 1):
		for i in range(w - 1):
			var a := j * w + i
			if g == _welt and _kern.has(v[a].x + 1.0, v[a].z + 1.0) and _kern.has(v[a + w + 1].x - 1.0, v[a + w + 1].z - 1.0):
				continue
			idx.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Gelaende_%d_%d_%d" % [int(g.step), cx, cz]
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
