class_name Dorfkarte
extends Control
## Spielleiter-Karte: Straßen, Wirme und Häuser von oben, dazu ein Punkt mit Namen je Teilnehmer.

var daten: Dictionary
var teilnehmer: Array = []       # {"name", "farbe", "pos": Vector2 (x, z), "da": bool}
var ziel := Vector2.INF
var ziel_name := ""
var font: Font
var _massstab := 1.0
var _mitte := Vector2.ZERO

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ort(p: Vector2) -> Vector2:
	return size * 0.5 + (p - _mitte) * _massstab

## Ausschnitt: alle Teilnehmer und das Ziel, mindestens 160 m breit
func _ausschnitt() -> void:
	var r := Rect2(ziel if ziel != Vector2.INF else Vector2.ZERO, Vector2.ZERO)
	for t in teilnehmer:
		r = r.expand(t["pos"])
	r = r.grow(35.0)
	_mitte = r.get_center()
	_massstab = minf(size.x / maxf(r.size.x, 160.0), size.y / maxf(r.size.y, 160.0))

func _linie(punkte: Array, farbe: Color, breite: float) -> void:
	var p := PackedVector2Array()
	for q in punkte:
		p.append(_ort(Vector2(q[0], q[1])))
	draw_polyline(p, farbe, maxf(1.5, breite * _massstab), true)

func _draw() -> void:
	_ausschnitt()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#EFEDE4"))
	for r in daten["roads"]:
		_linie(r["points"], Color("#C9C5B8"), r["width"])
	for w in daten["water"]:
		_linie(w["points"], Color("#7FA8C4"), 3.0)
	for h in daten["buildings"]:
		var p := PackedVector2Array()
		for q in h["footprint"]:
			p.append(_ort(Vector2(q[0], q[1])))
		if p.size() > 2 and Rect2(Vector2.ZERO, size).grow(40).has_point(p[0]):
			draw_colored_polygon(p, Color("#3A3B40") if h.get("landmark", false) else Color("#A8776F"))
	if ziel != Vector2.INF:
		var z := _ort(ziel)
		draw_circle(z, 14.0, Color("#7A2B30", 0.25))
		draw_arc(z, 14.0, 0.0, TAU, 24, Color("#7A2B30"), 3.0, true)
		_schild(z + Vector2(0, -22), "Ziel: " + ziel_name, Color("#7A2B30"))
	var belegt: Array[Vector2] = []
	for t in teilnehmer:
		var o := _ort(t["pos"])
		draw_circle(o, 9.0, Color("#1E1E1C"))
		draw_circle(o, 7.0, t["farbe"])
		# Namen nicht übereinander schreiben
		var n := o + Vector2(0, 26)
		while belegt.any(func(b): return absf(b.x - n.x) < 60.0 and absf(b.y - n.y) < 20.0):
			n.y += 20.0
		belegt.append(n)
		_schild(n, t["name"] + (" ✓" if t["da"] else ""), Color("#1E1E1C"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1E1E1C"), false, 3.0)

func _schild(mitte: Vector2, text: String, farbe: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 10.0
	draw_rect(Rect2(mitte + Vector2(-w * 0.5, -14), Vector2(w, 19)), Color("#FAF9F6", 0.9))
	draw_string(font, mitte + Vector2(-w * 0.5 + 5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, farbe)
