class_name Terrain
extends RefCounted
## Gelände von Adorf aus echten Höhendaten (03_World/Geographic_Data/hoehen.json, siehe tools/dorf_und_hoehen.py).
## Höhe 0 im Spiel entspricht null_ueber_meer (340 m ü. NHN), der Maßstab ist 1:1 ohne Überhöhung.

const FELD := [Color.WHITE, Color("#FFE9A8"), Color("#EBCF95"), Color("#F6E08A")]   # Wiese und drei Ackerfarben
const STUECK := 32                  # Maschen je Geländestück

var _raw: Array
var _soil: String
var _rn := 0
var _rstep := 12.0
var _half := 960.0
var _grid := PackedFloat32Array()
var _n := 0
var _step := 6.0

func _init(file: String) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	_raw = d["dm"]
	_soil = d["boden"]
	_rn = int(d["n"])
	_rstep = d["raster"]
	_half = d["halb"]

func half() -> float:
	return _half

## Höhe aus dem Datenraster, dazwischen gemittelt
func height(x: float, z: float) -> float:
	var gx := clampf((x + _half) / _rstep, 0.0, _rn - 1.001)
	var gz := clampf((z + _half) / _rstep, 0.0, _rn - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var i := iz * _rn + ix
	return lerpf(lerpf(_raw[i], _raw[i + 1], fx), lerpf(_raw[i + _rn], _raw[i + _rn + 1], fx), fz) * 0.1

## Höhe genau auf der gebauten Geländeoberfläche (gleiche Dreiecke wie das Gitter),
## damit Straßen, Häuser und Figuren nicht einsinken oder schweben.
func surface(x: float, z: float) -> float:
	var gx := (x + _half) / _step
	var gz := (z + _half) / _step
	var ix := int(floor(gx))
	var iz := int(floor(gz))
	if ix < 0 or iz < 0 or ix >= _n - 1 or iz >= _n - 1:
		return height(x, z)
	var fx := gx - ix
	var fz := gz - iz
	var h00 := _grid[iz * _n + ix]
	var h10 := _grid[iz * _n + ix + 1]
	var h01 := _grid[(iz + 1) * _n + ix]
	var h11 := _grid[(iz + 1) * _n + ix + 1]
	if fx >= fz:
		return h00 + fx * (h10 - h00) + fz * (h11 - h10)
	return h00 + fz * (h01 - h00) + fx * (h11 - h01)

func _color(x: float, z: float) -> Color:
	var ix := clampi(roundi((x + _half) / _rstep), 0, _rn - 1)
	var iz := clampi(roundi((z + _half) / _rstep), 0, _rn - 1)
	return FELD[_soil.unicode_at(iz * _rn + ix) - 48]

## Baut sichtbares Gelände in Stücken (nur was im Bild ist, wird gezeichnet) und die Kollision.
func build(parent: Node3D, material: Material) -> void:
	_n = int(_half * 2.0 / _step) + 1
	_grid.resize(_n * _n)
	for iz in range(_n):
		for ix in range(_n):
			_grid[iz * _n + ix] = height(-_half + ix * _step, -_half + iz * _step)
	for cz in range(0, _n - 1, STUECK):
		for cx in range(0, _n - 1, STUECK):
			_patch(cx, cz, parent, material)
	# Kollision: HeightMapShape3D hat 1 m Raster, daher Höhen durch step teilen und gleichmäßig skalieren.
	var body := StaticBody3D.new()
	body.name = "GelaendeKollision"
	var shape := HeightMapShape3D.new()
	shape.map_width = _n
	shape.map_depth = _n
	var scaled := PackedFloat32Array()
	scaled.resize(_n * _n)
	for i in range(_n * _n):
		scaled[i] = _grid[i] / _step
	shape.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3.ONE * _step
	body.add_child(cs)
	parent.add_child(body)

func _patch(cx: int, cz: int, parent: Node3D, material: Material) -> void:
	var w := mini(STUECK, _n - 1 - cx) + 1
	var h := mini(STUECK, _n - 1 - cz) + 1
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for j in range(h):
		for i in range(w):
			var ix := cx + i
			var iz := cz + j
			var x := -_half + ix * _step
			var z := -_half + iz * _step
			v.append(Vector3(x, _grid[iz * _n + ix], z))
			var l := _grid[iz * _n + maxi(ix - 1, 0)]
			var r := _grid[iz * _n + mini(ix + 1, _n - 1)]
			var u := _grid[maxi(iz - 1, 0) * _n + ix]
			var d := _grid[mini(iz + 1, _n - 1) * _n + ix]
			nrm.append(Vector3(l - r, _step * 2.0, u - d).normalized())
			uv.append(Vector2(x, z) / 8.0)
			col.append(_color(x, z))
	for j in range(h - 1):
		for i in range(w - 1):
			var a := j * w + i
			idx.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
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
	mi.name = "Gelaende_%d_%d" % [cx, cz]
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
