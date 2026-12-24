class_name Passant
extends Node3D
## Passant: spaziert auf dem Gehweg einer Straße hin und her und grüßt den Schreiberling.
## Figur aus einfachen Formen im Tusche-Stil, bis gezeichnete Figuren aus der Bildwerkstatt vorliegen.

const GRUESSE := ["Hallo Schreiberling!", "Moin!", "Schönen Tag noch!", "Na, wieder unterwegs?", "Grüß dich!", "Was schreibst du heute?", "Schönes Wetter, oder?"]
const JACKEN := ["#2E6B3E", "#7A2B30", "#1A2E61", "#6B6A65", "#B9572F", "#4F7D52", "#3E4A5C"]
const HOSEN := ["#3E4A5C", "#2B2B30", "#55606E", "#6B5A48"]
const HAUT := ["#EFC3A0", "#E3AE8A", "#C98F6A", "#8E5E3B"]
const HAARE := ["#3B2A20", "#6B4A32", "#B8B0A0", "#1E1E1C", "#A0703A"]

var terrain: Terrain
var builder: WorldBuilder
var player: Node3D
var path: Array[Vector2] = []
var seg := 0
var t := 0.0
var dir := 1
var speed := 1.3
var walk := 0.0
var cooldown := 0.0
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var bubble: Label3D
var pause := 0.0

func setup(road: Dictionary, side: float, b: WorldBuilder, p: Node3D, rng: RandomNumberGenerator) -> void:
	builder = b
	terrain = b.terrain
	player = p
	speed = rng.randf_range(1.0, 1.6)
	# Gehweg: Straßenlinie seitlich versetzt
	var pts: Array = road["points"]
	var ways := []
	var off: float = road["width"] * 0.5 + 1.0
	for i in range(pts.size()):
		var a := Vector2(pts[maxi(i - 1, 0)][0], pts[maxi(i - 1, 0)][1])
		var c := Vector2(pts[mini(i + 1, pts.size() - 1)][0], pts[mini(i + 1, pts.size() - 1)][1])
		var d := (c - a).normalized()
		ways.append([Vector2(pts[i][0], pts[i][1]), Vector2(-d.y, d.x) * off * side])
	# alle zwei Meter ein Punkt; wo ein Haus eng an der Straße steht, auf die Fahrbahn ausweichen
	for i in range(ways.size() - 1):
		var n := maxi(1, int(ways[i][0].distance_to(ways[i + 1][0]) / 2.0))
		for k in range(n + (1 if i == ways.size() - 2 else 0)):
			var m: Vector2 = ways[i][0].lerp(ways[i + 1][0], float(k) / n)
			var o: Vector2 = ways[i][1].lerp(ways[i + 1][1], float(k) / n)
			for f in [1.0, 0.7, 0.4, 0.0]:
				if f == 0.0 or not b.in_house(m + o * f, 0.6):
					path.append(m + o * f)
					break
	seg = rng.randi_range(0, path.size() - 2)
	t = rng.randf()
	dir = 1 if rng.randf() < 0.5 else -1
	_build_body(rng)

## Teile mit Farbe in ein gemeinsames Netz schreiben (spart Zeichenaufrufe)
func _part(st: SurfaceTool, mesh: Mesh, color: String, pos: Vector3) -> void:
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	st.set_color(Color(color))
	for i in arr[Mesh.ARRAY_INDEX]:
		st.set_normal(n[i])
		st.add_vertex(v[i] + pos)

func _finish(st: SurfaceTool, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = builder.mat(Color.WHITE, true)
	mi.visibility_range_end = 60.0
	parent.add_child(mi)

func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 9
	c.rings = 3
	return c

func _ball(radius: float, height: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = height
	s.radial_segments = 12
	s.rings = 6
	return s

func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _limb(color: String, pivot: Vector3, length: float, radius: float, tip: String) -> Node3D:
	var n := Node3D.new()
	n.position = pivot
	add_child(n)
	var st := _new_st()
	_part(st, _capsule(radius, length), color, Vector3(0, -length * 0.5, 0))
	if tip == "#33343A":
		_part(st, _ball(radius * 1.25, radius * 1.7), tip, Vector3(0, -length + radius * 0.4, 0.07))
	else:
		_part(st, _ball(radius * 0.95, radius * 2.2), tip, Vector3(0, -length, 0))
	_finish(st, n)
	return n

func _build_body(rng: RandomNumberGenerator) -> void:
	var jacke: String = JACKEN[rng.randi() % JACKEN.size()]
	var hose: String = HOSEN[rng.randi() % HOSEN.size()]
	var haut: String = HAUT[rng.randi() % HAUT.size()]
	var haar: String = HAARE[rng.randi() % HAARE.size()]
	var s := rng.randf_range(0.9, 1.05)
	scale = Vector3(s, s, s)
	leg_l = _limb(hose, Vector3(-0.12, 0.9, 0), 0.9, 0.095, "#33343A")
	leg_r = _limb(hose, Vector3(0.12, 0.9, 0), 0.9, 0.095, "#33343A")
	var st := _new_st()
	_part(st, _capsule(0.25, 0.86), jacke, Vector3(0, 1.22, 0))
	_part(st, _capsule(0.09, 0.3), haut, Vector3(0, 1.62, 0))
	arm_l = _limb(jacke, Vector3(-0.3, 1.52, 0), 0.62, 0.075, haut)
	arm_r = _limb(jacke, Vector3(0.3, 1.52, 0), 0.62, 0.075, haut)
	_part(st, _ball(0.19, 0.42), haut, Vector3(0, 1.82, 0))
	_part(st, _ball(0.205, 0.38), haar, Vector3(0, 1.89, -0.06))
	_part(st, _ball(0.035, 0.07), haut, Vector3(0, 1.8, 0.19))
	for x in [-0.07, 0.07]:
		_part(st, _ball(0.022, 0.05), "#1E1E1C", Vector3(x, 1.84, 0.172))
	if rng.randf() < 0.35:
		var brim := CylinderMesh.new()
		brim.top_radius = 0.23
		brim.bottom_radius = 0.24
		brim.height = 0.07
		brim.radial_segments = 12
		_part(st, brim, hose, Vector3(0, 1.98, 0.02))
	if rng.randf() < 0.3:
		var tasche := BoxMesh.new()
		tasche.size = Vector3(0.12, 0.3, 0.35)
		_part(st, tasche, "#6E4A33", Vector3(0.36, 0.98, 0))
	_finish(st, self)
	bubble = Label3D.new()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.font = preload("res://02_Game/UI/fonts/Inter-600.woff2")
	bubble.font_size = 44
	bubble.outline_size = 14
	bubble.modulate = Color("#1E1E1C")
	bubble.outline_modulate = Color("#FAF9F6")
	bubble.position = Vector3(0, 2.35, 0)
	bubble.visible = false
	add_child(bubble)

func _process(delta: float) -> void:
	if path.size() < 2:
		return
	cooldown = maxf(0.0, cooldown - delta)
	var near := player and global_position.distance_to(player.global_position) < 3.2
	if near and cooldown <= 0.0:
		bubble.text = GRUESSE[randi() % GRUESSE.size()]
		bubble.visible = true
		cooldown = 12.0
		pause = 2.5
	if bubble.visible and cooldown < 9.0:
		bubble.visible = false
	var moving := pause <= 0.0
	if not moving:
		pause -= delta
		if player:
			var to := player.global_position - global_position
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, delta * 6.0))
	else:
		var a := path[seg]
		var b := path[seg + 1]
		var len := maxf(a.distance_to(b), 0.01)
		t += dir * speed * delta / len
		if t > 1.0:
			if seg < path.size() - 2:
				seg += 1
				t = 0.0
			else:
				t = 1.0
				dir = -1
		elif t < 0.0:
			if seg > 0:
				seg -= 1
				t = 1.0
			else:
				t = 0.0
				dir = 1
		a = path[seg]
		b = path[seg + 1]
		var p := a.lerp(b, t)
		position = Vector3(p.x, terrain.surface(p.x, p.y) + 0.3, p.y)
		var d := (b - a) * dir
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.y), minf(1.0, delta * 5.0))
		walk += delta * speed * 4.0
	var sw := sin(walk) * 0.5 if moving else 0.0
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	arm_l.rotation.x = -sw * 0.8
	arm_r.rotation.x = sw * 0.8
