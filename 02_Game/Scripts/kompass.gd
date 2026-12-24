class_name Kompass
extends Control
## Wegweiser oben in der Mitte: Papierschild mit Pfeil zur nächsten Geschichte und Entfernung.

var angle := 0.0
var text := ""
var font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5

func show_way(to: String, metres: float, a: float) -> void:
	text = "%s · %d m" % [to, roundi(metres / 5.0) * 5]
	angle = a
	queue_redraw()

func _draw() -> void:
	if text == "":
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 78.0
	var r := Rect2(-w * 0.5, 0, w, 46)
	draw_rect(Rect2(r.position + Vector2(0, 4), r.size), Color(0.12, 0.12, 0.11, 0.25))
	draw_rect(r, Color("#FAF9F6"))
	draw_rect(r, Color("#1E1E1C"), false, 2.5)
	draw_string(font, Vector2(r.position.x + 58, 31), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#1E1E1C"))
	draw_set_transform(Vector2(r.position.x + 29, 23), angle, Vector2.ONE)
	var p := PackedVector2Array([Vector2(0, -16), Vector2(11, 12), Vector2(0, 6), Vector2(-11, 12)])
	draw_colored_polygon(p, Color("#7A2B30"))
	p.append(p[0])
	draw_polyline(p, Color("#1E1E1C"), 2.0, true)
