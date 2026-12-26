class_name Laufquiz
extends Node
## Laufquiz (Übung mit Computer-Mitspielern): Alle starten am selben Ort, laufen zum Ziel, bekommen
## Punkte nach Tempo und beantworten dort eine Frage. Die Spielleiter-Karte zeigt, wo alle sind.
## Für das gemeinsame Spiel kommen die Positionen später aus der Datenbank statt aus dem Computer.

const RUNDEN := 5
const ANKUNFT := 4.5              # Meter bis „da“
const PUNKTE_FRAGE := 2
const MITSPIELER := [
	{"name": "Liesel", "farbe": "#7A2B30", "tempo": 0.9},
	{"name": "Henner", "farbe": "#2E6B3E", "tempo": 0.78},
	{"name": "Minchen", "farbe": "#B9572F", "tempo": 0.68},
]

var spiel: Node3D                 # main.gd
var netz: Strassennetz
var aktiv := false
var leiter := false               # nur zuschauen und leiten
var teilnehmer: Array = []
var runde := 0
var phase := "aus"                # start · lauf · frage · tafel · ende
var pause := false
var zeit := 0.0
var richtzeit := 0.0
var grenze := 0.0
var start := Vector2.ZERO
var ziel: Dictionary = {}
var schon: Array = []
var rng := RandomNumberGenerator.new()

var anzeige: Label
var knoepfe: HBoxContainer
var karte: Dorfkarte
var tafel: Label
var blatt: PanelContainer
var pause_btn: Button
var karte_btn: Button
var weiter_btn: Button

func setup(s: Node3D) -> void:
	spiel = s
	netz = Strassennetz.new(s.data["roads"])
	netz.im_haus = s.builder.in_house
	rng.randomize()
	_oberflaeche()

# ---------------------------------------------------------------- Ablauf
func beginnen(als_leiter: bool) -> void:
	aktiv = true
	leiter = als_leiter
	spiel.persist_pause = true
	spiel.playing = true
	spiel.ui.hide_title()
	for c in [spiel.ui.inkwell, spiel.ui.hud, spiel.ui.tools]:
		c.visible = false
	for f in spiel.builder.feathers:
		f.visible = false
	for s in spiel.builder.stations:
		s.get_node("Marker").visible = false
	start = Vector2(spiel.data["start"][0], spiel.data["start"][1])
	teilnehmer = []
	if not leiter:
		teilnehmer.append({"name": "Du", "farbe": Color("#1F3A7A"), "punkte": 0, "ich": true})
	for m in MITSPIELER:
		var f := SchreiberlingFigur.new(Color(m["farbe"]))
		spiel.add_child(f)
		var schild := Label3D.new()
		schild.text = m["name"]
		schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		schild.font = Oberflaeche.F_BOLD
		schild.font_size = 48
		schild.outline_size = 14
		schild.modulate = Color("#1E1E1C")
		schild.outline_modulate = Color("#FAF9F6")
		schild.position.y = 2.3 + 0.22 * teilnehmer.size()
		f.add_child(schild)
		teilnehmer.append({"name": m["name"], "farbe": Color(m["farbe"]), "punkte": 0, "ich": false, "figur": f, "tempo": m["tempo"]})
	runde = 0
	schon = []
	pause = false
	karte.visible = leiter
	knoepfe.visible = true
	anzeige.visible = true
	karte_btn.visible = not leiter
	_naechste_runde()

func _naechste_runde() -> void:
	runde += 1
	ziel = _neues_ziel()
	schon.append(ziel["id"])
	var zp := _pos(ziel)
	richtzeit = Strassennetz.laenge(netz.weg(start, zp)) / spiel.player.speed
	grenze = richtzeit * 2.5 + 10.0
	var i := 0
	for t in teilnehmer:
		var p := start + Vector2((i - 1.5) * 1.3, 0.0)
		i += 1
		t["pos"] = p
		t["da"] = false
		t["gelaufen"] = 0
		t["frage"] = 0
		t["zeit"] = 0.0
		if not t["ich"]:
			# jeder stellt sich am Ziel an seinen eigenen Fleck
			t["weg"] = netz.weg(p, zp + Vector2((i - 2.5) * 1.5, 1.2))
			t["ab"] = 1
			# jede Runde etwas anders schnell, mit kurzer Schrecksekunde
			t["v"] = spiel.player.speed * t["tempo"] * rng.randf_range(0.88, 1.12)
			t["warten"] = rng.randf_range(0.2, 1.6)
			t["kann"] = rng.randf() < 0.65
			_stelle(t, p, (t["weg"][1] - p))
	if not leiter:
		var blick: PackedVector2Array = netz.weg(start, zp)
		var d := blick[mini(3, blick.size() - 1)] - start
		spiel._place(start + Vector2(-1.95, 0.0), rad_to_deg(atan2(-d.x, -d.y)))
	karte.ziel = zp
	karte.ziel_name = ziel["title"]
	spiel.ui.close_dialog()
	spiel.player.input_locked = true
	blatt.visible = false
	phase = "start"
	zeit = 3.0
	# der Spielleiter läuft nicht mit
	spiel.player.visible = not leiter
	spiel.ui.joystick.visible = not leiter
	spiel.ui.jump_btn.visible = not leiter

func _neues_ziel() -> Dictionary:
	var passend := []
	var alle := []
	for s in spiel.data["stations"]:
		if s["id"] in schon:
			continue
		var l := Strassennetz.laenge(netz.weg(start, _pos(s)))
		if l > 30.0:
			alle.append([l, s])
		if l > 45.0 and l < 260.0:
			passend.append(s)
	if not passend.is_empty():
		return passend[rng.randi() % passend.size()]
	alle.sort_custom(func(a, b): return a[0] < b[0])
	return alle[0][1]

static func _pos(s: Dictionary) -> Vector2:
	return Vector2(s["pos"][0], s["pos"][1])

static func punkte_fuer(gebraucht: float, soll: float) -> int:
	var f := gebraucht / maxf(soll, 1.0)
	if f <= 1.1:
		return 5
	if f <= 1.3:
		return 4
	if f <= 1.55:
		return 3
	if f <= 1.9:
		return 2
	return 1

func _angekommen(t: Dictionary) -> void:
	t["da"] = true
	t["zeit"] = zeit
	t["gelaufen"] = punkte_fuer(zeit, richtzeit)
	t["punkte"] += t["gelaufen"]
	if t["ich"]:
		spiel._sound("feder")
		spiel.player.input_locked = true
		_frage([])
	elif t["kann"]:
		t["frage"] = PUNKTE_FRAGE
		t["punkte"] += PUNKTE_FRAGE

func _frage(falsch: Array) -> void:
	var q: Dictionary = ziel["quiz"]
	phase = "frage"
	karte.visible = false
	spiel.ui.kompass.visible = false
	spiel.ui.ask("%s  ·  +%d fürs Tempo" % [ziel["title"], _ich()["gelaufen"]], q["frage"], q["antworten"], falsch)

## Ein Versuch je Frage
func antworten(i: int) -> void:
	if phase != "frage":
		return
	var q: Dictionary = ziel["quiz"]
	var richtig: bool = i == int(q["richtig"])
	if richtig:
		_ich()["frage"] = PUNKTE_FRAGE
		_ich()["punkte"] += PUNKTE_FRAGE
	spiel._sound("richtig" if richtig else "falsch")
	phase = "gelesen"
	spiel.ui.say(ziel["title"], ("Richtig! +%d\n" % PUNKTE_FRAGE if richtig else "Leider nein. Richtig ist: %s\n" % q["antworten"][int(q["richtig"])]) + q["danach"], ziel.get("quelle", ""), "Zum Ergebnis")

func weiter() -> void:
	if phase == "gelesen":
		spiel.ui.close_dialog()
		spiel.player.input_locked = true
		phase = "lauf"
	elif phase == "tafel":
		if runde >= RUNDEN:
			beenden()
			return
		start = _pos(ziel)
		_naechste_runde()

func _ich() -> Dictionary:
	return teilnehmer[0]

func _rangliste() -> Array:
	var r := teilnehmer.duplicate()
	r.sort_custom(func(a, b): return a["punkte"] > b["punkte"])
	return r

func _ergebnis() -> void:
	phase = "tafel"
	spiel.ui.close_dialog()
	spiel.ui.joystick.visible = false
	spiel.ui.jump_btn.visible = false
	spiel.player.input_locked = true
	var text := "Runde %d von %d: %s\n\n" % [runde, RUNDEN, ziel["title"]]
	var platz := 1
	for t in _rangliste():
		var heute: String = "%d s, +%d Tempo, +%d Frage" % [roundi(t["zeit"]), t["gelaufen"], t["frage"]] if t["da"] else "nicht angekommen"
		text += "%d.  %s   %d Punkte\n      %s\n" % [platz, t["name"], t["punkte"], heute]
		platz += 1
	if runde >= RUNDEN:
		var erster: Dictionary = _rangliste()[0]
		var gleich: Array = teilnehmer.filter(func(t): return t["punkte"] == erster["punkte"])
		if gleich.size() > 1:
			text += "\nGleichstand an der Spitze!"
		else:
			text += "\nKönig von Adorf: %s!" % erster["name"]
		spiel._sound("glocke", 0.0)
	tafel.text = text
	weiter_btn.text = "Beenden" if runde >= RUNDEN else "Nächstes Ziel"
	blatt.visible = true
	blatt.reset_size()

func beenden() -> void:
	aktiv = false
	phase = "aus"
	for t in teilnehmer:
		if t.has("figur"):
			t["figur"].queue_free()
	teilnehmer = []
	karte.teilnehmer = []
	spiel.player.visible = true
	spiel.ui.layout()
	for c in [karte, knoepfe, anzeige, blatt]:
		c.visible = false
	spiel.zurueck_zum_titel()

# ---------------------------------------------------------------- Takt
func _process(delta: float) -> void:
	if not aktiv:
		return
	_anzeigen()
	if pause:
		spiel.player.input_locked = true
		return
	if phase == "start":
		zeit -= delta
		if zeit <= 0.0:
			phase = "lauf"
			zeit = 0.0
			spiel._sound("glocke", -6.0)
	elif phase in ["lauf", "frage", "gelesen"]:
		zeit += delta
		_laufen(delta)

func _laufen(delta: float) -> void:
	var zp := _pos(ziel)
	var alle_da := true
	for t in teilnehmer:
		if t["ich"]:
			var p: Vector3 = spiel.player.global_position
			t["pos"] = Vector2(p.x, p.z)
			if not t["da"]:
				spiel.player.input_locked = false
				if t["pos"].distance_to(zp) < ANKUNFT and zeit <= grenze:
					_angekommen(t)
		elif not t["da"]:
			if zeit >= t["warten"]:
				_weiterlaufen(t, delta)
			if t["pos"].distance_to(zp) < ANKUNFT:
				_angekommen(t)
		elif t.has("figur"):
			t["figur"].bewegen(delta, 0.0, 0.0, true)
		alle_da = alle_da and t["da"]
	# Runde vorbei: alle da oder Zeit um; eine offene Frage darf zu Ende beantwortet werden
	if phase == "lauf" and (alle_da or zeit > grenze):
		_ergebnis()

func _weiterlaufen(t: Dictionary, delta: float) -> void:
	var rest: float = t["v"] * delta
	var p: Vector2 = t["pos"]
	var richtung := Vector2.ZERO
	var weg: PackedVector2Array = t["weg"]
	while rest > 0.0 and t["ab"] < weg.size():
		var n := weg[t["ab"]]
		var d := p.distance_to(n)
		richtung = n - p
		if d <= rest:
			p = n
			rest -= d
			t["ab"] += 1
		else:
			p = p.move_toward(n, rest)
			rest = 0.0
	t["pos"] = p
	_stelle(t, p, richtung)
	t["figur"].bewegen(delta, t["v"] / spiel.player.speed, t["v"] * delta, true)

func _stelle(t: Dictionary, p: Vector2, richtung: Vector2) -> void:
	var f: SchreiberlingFigur = t["figur"]
	f.position = Vector3(p.x, spiel.terrain.surface(p.x, p.y) + 0.05, p.y)
	if richtung.length() > 0.01:
		f.wenden(Vector2(richtung).normalized().rotated(spiel.player.cam_pivot.rotation.y).x)

func _anzeigen() -> void:
	var zeile := ""
	if pause:
		zeile = "Pause"
	elif phase == "start":
		zeile = "Gleich geht’s zu: %s … %d" % [ziel["title"], ceili(zeit)]
	elif phase != "tafel":
		zeile = "Ziel: %s  ·  noch %d s" % [ziel["title"], maxi(0, ceili(grenze - zeit))]
	anzeige.text = "Runde %d/%d\n%s" % [runde, RUNDEN, zeile]
	pause_btn.text = "Weiter" if pause else "Pause"
	var k: Kompass = spiel.ui.kompass
	k.offset_top = 150.0
	k.visible = false
	if phase == "lauf" and not leiter and not _ich()["da"]:
		var p: Vector3 = spiel.player.global_position
		var to := _pos(ziel) - Vector2(p.x, p.z)
		var a: float = atan2(-to.x, -to.y) - spiel.player.cam_pivot.rotation.y
		k.visible = not karte.visible
		k.show_way(ziel["title"], to.length(), -a)
	if karte.visible:
		# quer liegt die Karte zwischen Joystick und Hopp-Knopf, hochkant darüber
		var quer: bool = spiel.ui.size.x > spiel.ui.size.y
		karte.offset_left = 320.0 if quer else 16.0
		karte.offset_right = (-170.0 if not leiter else -16.0) if quer else -16.0
		karte.offset_top = 90.0 if quer else 150.0
		karte.offset_bottom = -16.0 if quer else (-170.0 if not leiter else -16.0)
		karte.teilnehmer = teilnehmer
		karte.queue_redraw()

# ---------------------------------------------------------------- Oberfläche
func _oberflaeche() -> void:
	var ui: Oberflaeche = spiel.ui
	karte = Dorfkarte.new()
	karte.daten = spiel.data
	karte.font = Oberflaeche.F_BOLD
	karte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	karte.offset_left = 16
	karte.offset_right = -16
	karte.offset_top = 150
	karte.offset_bottom = -170
	karte.visible = false
	ui.add_child(karte)
	anzeige = ui._outlined(Vector2(16, 14), 22)
	anzeige.add_theme_font_override("font", Oberflaeche.F_BOLD)
	anzeige.visible = false
	knoepfe = HBoxContainer.new()
	knoepfe.position = Vector2(16, 88)
	knoepfe.add_theme_constant_override("separation", 10)
	knoepfe.visible = false
	ui.add_child(knoepfe)
	karte_btn = ui._flat("Karte", false)
	karte_btn.pressed.connect(func(): karte.visible = not karte.visible and phase in ["start", "lauf"])
	knoepfe.add_child(karte_btn)
	pause_btn = ui._flat("Pause", false)
	pause_btn.pressed.connect(func(): pause = not pause and phase != "tafel")
	knoepfe.add_child(pause_btn)
	var ende := ui._flat("Abbrechen", false)
	ende.pressed.connect(beenden)
	knoepfe.add_child(ende)
	blatt = ui._panel(false)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	blatt.add_child(v)
	tafel = ui._text(19)
	tafel.custom_minimum_size.x = 420
	v.add_child(tafel)
	weiter_btn = ui._flat("Nächstes Ziel", true)
	weiter_btn.pressed.connect(weiter)
	v.add_child(weiter_btn)
	blatt.offset_left = -240
	blatt.offset_right = 240
	blatt.visible = false
