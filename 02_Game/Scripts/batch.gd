class_name Batch
extends RefCounted
## Sammelt Flächen je Material und Gebiet und gibt sie als wenige große Netze aus.
## Ein Haus besteht aus vielen Teilen – ohne Bündelung wären das auf dem Handy zu viele Zeichenaufrufe.

const CELL := 120.0

const KACHELN := ["fachwerk_a", "fachwerk_b", "fachwerk_scheune", "fachwerk_tuer", "scheunentor", "putz_a", "putz_tuer", "giebel", "giebel_schiefer",
	"schiefer", "dachziegel", "holz", "bruchstein", "pflaster", "wasser", "gras", "giebel_bretter", "giebel_dunkel", "fachwerk_gut", "stein_fenster", "stein_tuer",
	"backstein", "backstein_tuer", "giebel_backstein", "giebel_hell", "glastor", "putz_glatt",
	"schaufenster", "holzfront", "putz_rotziegel", "rolltor", "schiefer_fenster", "bretter_fenster", "putz_modern"]

var _tools := {}   # "material|x|z" -> [SurfaceTool, Material]

## Materialien aus WorldBuilder.tex() und .mat() tragen ein Merkmal "kachel" (Nummer, Weltmeter, Farbe).
## Alles mit diesem Merkmal teilt sich ein Material und damit einen Zeichenaufruf je Gebiet.
static func shared(m: Material) -> Material:
	return m.get_meta("stapel") if m.has_meta("stapel") else m

func _st(m: Material, at: Vector3) -> SurfaceTool:
	var key := "%d|%d|%d" % [m.get_instance_id(), floori(at.x / CELL), floori(at.z / CELL)]
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = [st, m]
	return _tools[key][0]

## Dreieck, Vorderseite zeigt nach out.
func tri(m: Material, a: Vector3, b: Vector3, c: Vector3, out: Vector3, uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], col := Color.WHITE) -> void:
	var st := _st(shared(m), a)
	var tile := Vector2.ZERO
	if m.has_meta("stapel"):
		tile = m.get_meta("kachel")
		col *= m.get_meta("farbe")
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
		st.set_uv2(tile)
		st.add_vertex(v[k])

## Viele Bodendreiecke auf einmal (Straßen, Bäche), deutlich schneller als einzeln. Alle Dreiecke laufen gleich herum.
func flaechen(m: Material, v: PackedVector3Array, idx: PackedInt32Array, col: Color) -> void:
	var tile := Vector2.ZERO
	if m.has_meta("stapel"):
		tile = m.get_meta("kachel")
		col *= m.get_meta("farbe")
	var cells := {}
	for i in range(0, idx.size(), 3):
		var a := v[idx[i]]
		var key := Vector2i(floori(a.x / CELL), floori(a.z / CELL))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		cells[key].append_array(idx.slice(i, i + 3))
	for key in cells:
		var part: PackedInt32Array = cells[key]
		var pts := PackedVector3Array()
		var nrm := PackedVector3Array()
		pts.resize(part.size())
		nrm.resize(part.size())
		for i in range(0, part.size(), 3):
			var a := v[part[i]]
			var b := v[part[i + 1]]
			var c := v[part[i + 2]]
			var n := (b - a).cross(c - a).normalized()
			if n.y > 0.0:                # Vorderseite im Uhrzeigersinn, von oben gesehen
				var t := b
				b = c
				c = t
			else:
				n = -n
			pts[i] = a
			pts[i + 1] = b
			pts[i + 2] = c
			nrm[i] = n
			nrm[i + 1] = n
			nrm[i + 2] = n
		var cols := PackedColorArray()
		cols.resize(pts.size())
		cols.fill(col)
		var uv := PackedVector2Array()
		uv.resize(pts.size())
		var uv2 := PackedVector2Array()
		uv2.resize(pts.size())
		uv2.fill(tile)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pts
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_st(shared(m), pts[0]).append_from(mesh, 0, Transform3D.IDENTITY)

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
		if from + to > 0.0:
			mi.add_to_group("sichtweite")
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
		if mi == null or mi.mesh == null or mi.material_override == null:
			continue
		var at := mi.global_position
		var m := shared(mi.material_override)
		var key := "%d|%d|%d" % [m.get_instance_id(), floori(at.x / CELL), floori(at.z / CELL)]
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = [st, m]
		if m == mi.material_override:
			groups[key][0].append_from(mi.mesh, 0, mi.global_transform)
		else:
			_append(groups[key][0], mi)
		old.append(mi)
	for mi in old:
		if mi.get_child_count() > 0:
			mi.mesh = null              # Lauffläche bleibt, gezeichnet wird das gemeinsame Netz
		else:
			mi.queue_free()
	for key in groups:
		var out := MeshInstance3D.new()
		out.mesh = groups[key][0].commit()
		out.material_override = groups[key][1]
		out.top_level = true
		out.visibility_range_end = to
		if to > 0.0:
			out.add_to_group("sichtweite")
		node.add_child(out)

## Einzelteil mit Farbe und Kachelnummer in ein gemeinsames Netz übernehmen
static func _append(st: SurfaceTool, mi: MeshInstance3D) -> void:
	var m := mi.material_override
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv = arr[Mesh.ARRAY_TEX_UV]
	var idx = arr[Mesh.ARRAY_INDEX]
	var t := mi.global_transform
	var nb := t.basis.inverse().transposed()
	st.set_color(m.get_meta("farbe"))
	st.set_uv2(m.get_meta("kachel"))
	for i in (idx if idx else range(v.size())):
		st.set_normal((nb * n[i]).normalized())
		st.set_uv(uv[i] if uv else Vector2.ZERO)
		st.add_vertex(t * v[i])
