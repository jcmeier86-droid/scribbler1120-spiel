class_name Batch
extends RefCounted
## Sammelt Flächen je Material und Gebiet und gibt sie als wenige große Netze aus.
## Ein Haus besteht aus vielen Teilen – ohne Bündelung wären das auf dem Handy zu viele Zeichenaufrufe.

const CELL := 120.0

var _tools := {}   # "material|x|z" -> [SurfaceTool, Material]

func _st(m: Material, at: Vector3) -> SurfaceTool:
	var key := "%d|%d|%d" % [m.get_instance_id(), floori(at.x / CELL), floori(at.z / CELL)]
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = [st, m]
	return _tools[key][0]

## Dreieck, Vorderseite zeigt nach out.
func tri(m: Material, a: Vector3, b: Vector3, c: Vector3, out: Vector3, uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], col := Color.WHITE) -> void:
	var st := _st(m, a)
	var n := (b - a).cross(c - a).normalized()
	var order := [0, 1, 2]
	if n.dot(out) > 0.0:
		order = [0, 2, 1]
	else:
		n = -n
	var v := [a, b, c]
	for k in order:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uv[k])
		st.add_vertex(v[k])

## Viereck a-b-c-d (a unten links, b unten rechts, c oben rechts, d oben links); uv = Rechteck auf der Kachel.
func quad(m: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, uv := Rect2(0, 0, 1, 1), col := Color.WHITE) -> void:
	var u0 := uv.position
	var u1 := uv.end
	tri(m, a, b, c, out, [Vector2(u0.x, u1.y), u1, Vector2(u1.x, u0.y)], col)
	tri(m, a, c, d, out, [Vector2(u0.x, u1.y), Vector2(u1.x, u0.y), u0], col)

## Dachfläche: Kachel läuft waagerecht und den Hang hinauf, size = Kachelgröße in Metern.
func slope(m: Material, pts: Array, out: Vector3, size: float, col := Color.WHITE) -> void:
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
	if n.dot(out) < 0.0:
		n = -n
	var u := Vector3.UP.cross(n)
	u = u.normalized() if u.length() > 0.01 else Vector3.RIGHT
	var v := n.cross(u)
	var uv := []
	for p in pts:
		uv.append(Vector2(p.dot(u), -p.dot(v)) / size)
	for i in range(1, pts.size() - 1):
		tri(m, pts[0], pts[i], pts[i + 1], out, [uv[0], uv[i], uv[i + 1]], col)

## Quader, unten auf y0, um die Hochachse gedreht.
func box(m: Material, center: Vector3, size: Vector3, rot := 0.0, col := Color.WHITE) -> void:
	var b := Basis(Vector3.UP, rot)
	var h := size * 0.5
	for ax in [[Vector3.RIGHT, Vector3.BACK, h.x, h.z], [Vector3.LEFT, Vector3.FORWARD, h.x, h.z], [Vector3.BACK, Vector3.LEFT, h.z, h.x], [Vector3.FORWARD, Vector3.RIGHT, h.z, h.x]]:
		var n: Vector3 = b * ax[0]
		var t: Vector3 = b * ax[1]
		var o: Vector3 = center + n * ax[2]
		var s: Vector3 = t * ax[3]
		var up := Vector3.UP * h.y
		quad(m, o - s - up, o + s - up, o + s + up, o - s + up, n, Rect2(0, 0, 1, 1), col)
	var x := b * Vector3.RIGHT * h.x
	var z := b * Vector3.BACK * h.z
	for sy in [1.0, -1.0]:
		var o2: Vector3 = center + Vector3.UP * h.y * sy
		quad(m, o2 - x + z, o2 + x + z, o2 + x - z, o2 - x - z, Vector3.UP * sy, Rect2(0, 0, 1, 1), col)

## from/to: Sichtweite in Metern (0 = unbegrenzt)
func flush(parent: Node3D, shadows := true, from := 0.0, to := 0.0) -> void:
	for key in _tools:
		var mi := MeshInstance3D.new()
		mi.mesh = _tools[key][0].commit()
		mi.material_override = _tools[key][1]
		mi.visibility_range_begin = from
		mi.visibility_range_end = to
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	_tools.clear()

## Fasst alle fertigen, unbewegten Einzelteile unter node nach Material zusammen (Requisiten, Brunnen, Hof).
static func merge(node: Node3D, to := 0.0) -> void:
	var groups := {}
	var old: Array[MeshInstance3D] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override == null or mi.get_child_count() > 0:
			continue
		var at := mi.global_position
		var key := "%d|%d|%d" % [mi.material_override.get_instance_id(), floori(at.x / CELL), floori(at.z / CELL)]
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = [st, mi.material_override]
		groups[key][0].append_from(mi.mesh, 0, mi.global_transform)
		old.append(mi)
	for mi in old:
		mi.queue_free()
	for key in groups:
		var out := MeshInstance3D.new()
		out.mesh = groups[key][0].commit()
		out.material_override = groups[key][1]
		out.top_level = true
		out.visibility_range_end = to
		node.add_child(out)
