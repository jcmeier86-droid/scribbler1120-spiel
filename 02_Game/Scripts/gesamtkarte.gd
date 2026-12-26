class_name Gesamtkarte
extends Control
## Übersicht über das ganze Dorf bis zur Grube: verschieben, vergrößern, eigene Position, Geschichten und Orte.
## Im Testmodus (nur Vorschau, siehe main.gd) springt ein Tippen an die Stelle.

signal gewaehlt(ort: Vector2)
signal geschlossen

const INK := Color("#1E1E1C")
const ROT := Color("#7A2B30")
const GRUEN := Color("#2E6B3E")

var daten: Dictionary
var grenzen: Rect2
var font: Font
var testmodus := false
var _massstab := 1.0             # Bildpunkte je Meter
var _mitte := Vector2.ZERO
var _ich := Vector2.ZERO
var _blick := 0.0
var _geloest := {}
var _netz: ArrayMesh
var _finger := {}                # Nummer -> Stelle
var _weg := 0.0                  # so weit wurde gewischt, damit Wischen kein Tippen ist
var _leiste := HBoxContainer.new()
var _strassen := []              # [Name, Mitte des längsten Stücks]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_leiste.anchor_left = 1.0
	_leiste.anchor_right = 1.0
	_leiste.anchor_top = 1.0
	_leiste.anchor_bottom = 1.0
	_leiste.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_leiste.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_leiste.offset_right = -18
	_leiste.offset_bottom = -18
	_leiste.add_theme_constant_override("separation", 10)
	add_child(_leiste)

## faktor 0 schließt die Karte, sonst wird vergrößert oder verkleinert
func knopf(b: Button, faktor: float) -> void:
	b.pressed.connect(func():
		if faktor == 0.0:
			schliessen()
		else:
			_zoom(faktor, size * 0.5))
	_leiste.add_child(b)

func oeffnen(ich: Vector2, blick: float, geloest: Dictionary) -> void:
	_ich = ich
	_blick = blick
	_geloest = geloest
	if _netz == null:
		_zeichne_netz()
	visible = true
	_finger.clear()
	_mitte = ich
	_massstab = maxf(minf(size.x, size.y) / 620.0, _kleinster())
	_begrenzen()
	queue_redraw()

func schliessen() -> void:
	visible = false
	geschlossen.emit()

func _kleinster() -> float:
	return minf(size.x / grenzen.size.x, size.y / grenzen.size.y)

func _begrenzen() -> void:
	_massstab = clampf(_massstab, _kleinster(), 8.0)
	_mitte = _mitte.clamp(grenzen.position, grenzen.end)

func _bild(p: Vector2) -> Vector2:
	return size * 0.5 + (p - _mitte) * _massstab

func _welt(b: Vector2) -> Vector2:
	return _mitte + (b - size * 0.5) / _massstab

func _zoom(faktor: float, um: Vector2) -> void:
	var fest := _welt(um)
	_massstab *= faktor
	_begrenzen()
	_mitte = fest - (um - size * 0.5) / _massstab
	_begrenzen()
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom(1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, e.position)
	elif e is InputEventScreenTouch:
		if e.pressed:
			if _finger.is_empty():
				_weg = 0.0
			_finger[e.index] = e.position
		elif _finger.has(e.index):
			_finger.erase(e.index)
			if _finger.is_empty() and _weg < 12.0 and testmodus:
				gewaehlt.emit(_welt(e.position))
	elif e is InputEventScreenDrag and _finger.has(e.index):
		_weg += e.relative.length()
		if _finger.size() == 1:
			_mitte -= e.relative / _massstab
			_begrenzen()
		elif _finger.size() == 2:
			var andere: Vector2 = _finger[_finger.keys().filter(func(k): return k != e.index)[0]]
			var alt: float = maxf(andere.distance_to(_finger[e.index]), 10.0)
			_zoom(maxf(andere.distance_to(e.position), 10.0) / alt, (andere + e.position) * 0.5)
		_finger[e.index] = e.position
		queue_redraw()
	accept_event()

# ---------------------------------------------------------------- Zeichnen
## Wald, Straßen, Bäche und Häuser einmal als Netz in Metern, danach nur noch verschoben und vergrößert
func _zeichne_netz() -> void:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var flaeche := func(punkte: Array, farbe: Color) -> void:
		var p := PackedVector2Array()
		for q in punkte:
			p.append(Vector2(q[0], q[1]))
		for i in Geometry2D.triangulate_polygon(p):
			v.append(p[i])
			c.append(farbe)
	var linie := func(punkte: Array, breit: float, farbe: Color) -> void:
		for i in range(punkte.size() - 1):
			var a := Vector2(punkte[i][0], punkte[i][1])
			var b := Vector2(punkte[i + 1][0], punkte[i + 1][1])
			var u := (b - a).normalized() * breit * 0.5
			var n := Vector2(-u.y, u.x)
			a -= u * 0.5
			b += u * 0.5
			v.append_array([a + n, b + n, b - n, a + n, b - n, a - n])
			for k in range(6):
				c.append(farbe)
	for f in daten["waelder"]:
		flaeche.call(f["points"], Color("#B9CDA2") if f["art"] == "wald" else Color("#CBD8B4"))
	for w in daten["water"]:
		linie.call(w["points"], 4.0, Color("#7FA8C4"))
	for f in daten["plaetze"]:
		flaeche.call(f["points"], Color("#DDD3BF"))
	for stufe in [true, false]:                 # Feldwege unter den Straßen
		for r in daten["roads"]:
			if r.get("feldweg", false) == stufe:
				linie.call(r["points"], maxf(float(r["width"]) + (0.0 if stufe else 1.5), 3.0), Color("#D9C7A2") if stufe else Color("#FAF9F6"))
	for h in daten["buildings"]:
		flaeche.call(h["footprint"], INK if h["id"] == "kirche" else (Color("#B9857B") if h["art"] == "wohnhaus" else Color("#C9ABA0")))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	_netz = ArrayMesh.new()
	_netz.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var lang := {}
	for r in daten["roads"]:
		if r["name"] == "":
			continue
		for i in range(r["points"].size() - 1):
			var a := Vector2(r["points"][i][0], r["points"][i][1])
			var b := Vector2(r["points"][i + 1][0], r["points"][i + 1][1])
			if not lang.has(r["name"]) or a.distance_to(b) > lang[r["name"]][0]:
				lang[r["name"]] = [a.distance_to(b), (a + b) * 0.5]
	for n in lang:
		_strassen.append([n, lang[n][1]])

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#E4EAD6"))
	if _netz == null:
		return
	draw_mesh(_netz, null, Transform2D(0.0, Vector2.ONE * _massstab, 0.0, _bild(Vector2.ZERO)))
	var belegt: Array[Rect2] = []
	for s in daten["stations"]:
		var o := _bild(Vector2(s["pos"][0], s["pos"][1]))
		var da: bool = _geloest.has(s["id"])
		draw_circle(o, 9.0, INK)
		draw_circle(o, 7.0, GRUEN if da else ROT)
		belegt.append(Rect2(o - Vector2(10, 10), Vector2(20, 20)))
	var ich := _bild(_ich)
	belegt.append(Rect2(ich - Vector2(14, 14), Vector2(28, 28)))
	for s in daten.get("orte", []):
		var o := _bild(Vector2(s["pos"][0], s["pos"][1]))
		draw_circle(o, 5.0, INK)
		_name(s["name"], o, INK, 15, belegt)
	for s in daten["stations"]:
		if _geloest.has(s["id"]) or testmodus:
			_name(s["title"], _bild(Vector2(s["pos"][0], s["pos"][1])), GRUEN if _geloest.has(s["id"]) else ROT, 15, belegt)
	if _massstab > 0.75:
		for s in _strassen:
			_name(s[0], _bild(s[1]), Color("#6B6A65"), 13, belegt, false)
	var vor := Vector2(-sin(_blick), -cos(_blick))
	var quer := Vector2(-vor.y, vor.x)
	draw_colored_polygon(PackedVector2Array([ich + vor * 17.0, ich + quer * 11.0 - vor * 11.0, ich - vor * 5.0, ich - quer * 11.0 - vor * 11.0]), Color("#1A2E61"))
	var kopf := "Adorf · Testmodus: Antippen und hinspringen" if testmodus else "Adorf · Rot: noch zu entdecken · Grün: gefunden"
	draw_rect(Rect2(0, 0, size.x, 40), Color("#FAF9F6", 0.92))
	draw_string(font, Vector2(18, 27), kopf, HORIZONTAL_ALIGNMENT_LEFT, size.x - 36.0, 17 if size.x > 700.0 else 15, INK)

## Beschriftung unter (oder über) dem Punkt, nur wenn sie keine andere überdeckt
func _name(text: String, o: Vector2, farbe: Color, gross: int, belegt: Array[Rect2], kasten := true) -> void:
	if not Rect2(Vector2.ZERO, size).grow(20).has_point(o):
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, gross).x + 8.0
	for ab: Vector2 in [Vector2(-w * 0.5, 10), Vector2(-w * 0.5, -30), Vector2(12, -10), Vector2(-w - 12, -10)]:
		var r := Rect2(o + ab, Vector2(w, gross + 5.0))
		if belegt.any(func(b: Rect2) -> bool: return b.intersects(r)):
			continue
		belegt.append(r)
		if kasten:
			draw_rect(r, Color("#FAF9F6", 0.88))
		draw_string(font, r.position + Vector2(4, gross), text, HORIZONTAL_ALIGNMENT_LEFT, -1, gross, farbe)
		return
