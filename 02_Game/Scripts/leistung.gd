class_name Leistung
extends Node
## Hält das Spiel flüssig: Handys starten in einer leichteren Stufe, und wenn das Bild trotzdem ruckelt,
## schaltet das Spiel von selbst weiter herunter. Schrift und Knöpfe bleiben dabei immer scharf.

## breite: Bildpunkte der 3D-Welt an der kurzen Seite, sicht: Anteil der Sichtweite für feine Häuser, Bäume und Requisiten
const STUFEN := [
	{"breite": 1440, "schatten": true, "msaa": Viewport.MSAA_2X, "sicht": 1.0},
	{"breite": 800, "schatten": false, "msaa": Viewport.MSAA_2X, "sicht": 0.85},
	{"breite": 640, "schatten": false, "msaa": Viewport.MSAA_DISABLED, "sicht": 0.7},
	{"breite": 480, "schatten": false, "msaa": Viewport.MSAA_DISABLED, "sicht": 0.55},
]
const ZIEL := 42.0            # darunter wird heruntergeschaltet
const FENSTER := 2.5          # Sekunden je Messung

var stufe := 0
var aktiv := false            # misst nur, während gespielt wird
var _sonne: DirectionalLight3D
var _zeit := 0.0
var _bilder := 0
var _langsam := 0

func setup(sonne: DirectionalLight3D, handy: bool) -> void:
	_sonne = sonne
	if handy:
		Engine.max_fps = 60   # schont Akku und hält das Handy kühl
	get_window().size_changed.connect(_aufloesung)
	setze(1 if handy else 0)

func setze(neu: int) -> void:
	stufe = clampi(neu, 0, STUFEN.size() - 1)
	var s: Dictionary = STUFEN[stufe]
	_sonne.shadow_enabled = s["schatten"]
	get_viewport().msaa_3d = s["msaa"]
	for n in get_tree().get_nodes_in_group("sichtweite"):
		if not n.has_meta("ab"):
			n.set_meta("ab", n.visibility_range_begin)
			n.set_meta("bis", n.visibility_range_end)
		n.visibility_range_begin = n.get_meta("ab") * s["sicht"]
		n.visibility_range_end = n.get_meta("bis") * s["sicht"]
	_aufloesung()

func _aufloesung() -> void:
	var g := get_window().size
	get_viewport().scaling_3d_scale = clampf(float(STUFEN[stufe]["breite"]) / maxf(mini(g.x, g.y), 1.0), 0.25, 1.0)

func _process(delta: float) -> void:
	if not aktiv or delta > 0.5:       # Pausen (Tab im Hintergrund) zählen nicht
		_zeit = 0.0
		_bilder = 0
		return
	_zeit += delta
	_bilder += 1
	if _zeit < FENSTER:
		return
	_langsam = _langsam + 1 if _bilder / _zeit < ZIEL else 0
	_zeit = 0.0
	_bilder = 0
	if _langsam >= 2 and stufe < STUFEN.size() - 1:
		_langsam = 0
		setze(stufe + 1)
