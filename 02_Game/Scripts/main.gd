extends Node3D
## Hauptszene: lädt einen Ortsteil aus den Kartendaten, baut die Welt und steuert den Spielablauf:
## Geschichten finden, Quizfrage beantworten, Federn sammeln, am Ende die Kehrwiederglocke läuten.

const AREA_FILE := "res://03_World/Geographic_Data/dorfmitte.json"
const HEIGHT_FILE := "res://03_World/Geographic_Data/hoehen.json"
const SAVE_FILE := "user://spielstand.json"
const PAPER := preload("res://02_Game/Shaders/paper.gdshader")
const SKY := preload("res://03_World/Textures/himmel.png")
const SOUNDS := {
	"schritt1": preload("res://02_Game/Audio/schritt1.wav"),
	"schritt2": preload("res://02_Game/Audio/schritt2.wav"),
	"feder": preload("res://02_Game/Audio/feder.wav"),
	"blatt": preload("res://02_Game/Audio/blatt.wav"),
	"richtig": preload("res://02_Game/Audio/richtig.wav"),
	"falsch": preload("res://02_Game/Audio/falsch.wav"),
	"glocke": preload("res://02_Game/Audio/glocke.wav"),
}

var data: Dictionary
var terrain: Terrain
var rand: Rect2                  # so weit darf man laufen
var builder: WorldBuilder
var player: Player
var ui: Oberflaeche
var playing := false
var sonne: DirectionalLight3D
var leistung := Leistung.new()
var solved := {}                 # Stations-ID -> true
var feathers := {}               # Nummer der Feder -> true
var finished := false
var near_station: Area3D = null
var joy_index := -1
var cam_index := -1
var step_no := 0
var voices: Array[AudioStreamPlayer] = []

# laufendes Gespräch
var talk: Array = []             # noch offene Seiten: {"text": …} oder {"quiz": …}
var talk_station: Dictionary = {}
var tried: Array = []
var persist := true
var lauf: Laufquiz
var persist_pause := false       # im Laufquiz bleibt der Spielstand unberührt

var _nachbau := true             # die Ortsränder entstehen erst, wenn das Titelblatt schon steht

func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(AREA_FILE))
	_fit_window()
	get_window().size_changed.connect(_fit_window)
	_environment()
	_build_world()
	player = Player.new()
	player.name = "Schreiberling"
	add_child(player)
	_place(Vector2(data["start"][0], data["start"][1]), data.get("start_yaw", 0.0))
	player.step_taken.connect(func():
		step_no += 1
		_sound("schritt%d" % (1 + step_no % 2), -8.0))
	player.input_locked = true
	_spawn_passanten(12)
	for i in range(6):
		var a := AudioStreamPlayer.new()
		add_child(a)
		voices.append(a)
	_ui()
	_fit_window()
	if Array(OS.get_cmdline_user_args()) not in [[], ["--testmodus"]]:
		persist = false
	add_child(leistung)
	leistung.setup(sonne, _handy())
	lauf = Laufquiz.new()
	add_child(lauf)
	lauf.setup(self)
	_load()
	_update_hud()
	ui.show_title(not solved.is_empty() or not feathers.is_empty())
	_debug_args()

func _build_world() -> void:
	terrain = Terrain.new(HEIGHT_FILE)
	rand = terrain.grenzen().grow(-12.0)
	builder = WorldBuilder.new(terrain, self)
	terrain.build(self, builder.tex("gras", 6.0, false, {"watercolor": 0.22, "hatch_strength": 0.12}))
	builder.build_roads(data["roads"], data["water"], data["belag"], _v2(data["start"]))
	builder.build_platforms(data.get("platforms", []))
	var free_spots: Array = [data["start"]]
	for st in data["stations"]:
		free_spots.append([st["pos"][0], st["pos"][1], 6.0])
	free_spots.append_array(data.get("frei", []))
	var fountain := _v2(data["brunnen"])
	var court := _v2(data["hof"])
	var court_size := _v2(data["hof_groesse"])
	free_spots.append([court.x, court.y, court_size.x])
	free_spots.append([fountain.x, fountain.y, 5.0])
	# Kirchhof innerhalb der Mauer bleibt Wiese mit einzelnen Bäumen am Rand
	for x in range(-74, -22, 8):
		free_spots.append([x, 3.6, 11.0])
	var houses: Array = data["buildings"]
	builder.court = court
	builder.build_buildings(houses, _v2(data["start"]))
	builder.remember_houses(houses)
	var marks := Batch.new()
	var wz := builder.marks(marks)
	var dp: Dictionary = data["dorfplatz"]
	var masts: Array[Vector2] = []
	var lamps: Array[Vector2] = []
	for m in dp["masten"]:
		masts.append(_v2(m))
	for m in dp["laternen"]:
		lamps.append(_v2(m))
	free_spots.append([dp["unterstand"][0], dp["unterstand"][1], 4.5])
	for a in dp["autos"]:
		free_spots.append([a[0], a[1], 2.5])
	for p in [dp["telefonzelle"], dp["wegweiser"], dp["bank"], dp["bergmann"], data["ehrenmal"], data["muehlrad"]] + data["schilder"]:
		free_spots.append([p[0], p[1], 1.8])
	var gast: Dictionary = data["gasthaus"]
	for p in gast["schirme"] + [gast["schild"]]:
		free_spots.append([p[0], p[1], 2.5])
	for a in data["parkplatz"]:
		free_spots.append([a[0], a[1], 2.5])
	for p in data["weiden"]:
		free_spots.append([p[0], p[1], 8.0])
	for s in data["ortsschilder"]:
		free_spots.append([s["pos"][0], s["pos"][1], 9.0])
	wz.dorfplatz(_v2(dp["unterstand"]), masts, _v2(dp["baum"]), lamps, self)
	wz.telefonzelle(_v2(dp["telefonzelle"]), self)
	wz.wegweiser(_v2(dp["wegweiser"]), Vector2(-83, -28), self)
	wz.bank(_v2(dp["bank"]), self)
	wz.bergmann(_v2(dp["bergmann"]), Vector2(-53, -46), self)
	wz.muehlrad(_v2(data["muehlrad"]), Vector2(-211.9, -70.9), self)
	wz.gasthaus(gast, self)
	wz.kapelle(_v2(data["kapelle"]["pos"]), _v2(data["kapelle"]["raus"]), self)
	for s in data["schilder"]:
		wz.schild(Vector2(s[0], s[1]), s[2], self)
	wz.ehrenmal(_v2(data["ehrenmal"]), Vector2(-86, 2), self)
	for l in data["loren"]:
		wz.loren(_v2(l["von"]), _v2(l["bis"]), self)
	for m in data["stuetzmauern"]:
		wz.stuetzmauer(m, self)
	wz.gelaender(data["water"], self)
	for p in data["weiden"]:
		wz.weide(_v2(p), self)
	for s in data["ortsschilder"]:
		wz.ortstafel(_v2(s["pos"]), _v2(s["von"]), self)
		if s.has("holz"):
			wz.ortsschild(_v2(s["holz"]), _v2(s["von"]), self)
	marks.flush(self, true, 0.0, 200.0)
	builder.build_trees(data["baeume"], free_spots, data["waelder"])
	var props := Node3D.new()
	props.name = "Bauteile"
	add_child(props)
	builder.domaene(court, court_size, props)
	builder.fountain(fountain, props)
	for i in range(dp["autos"].size()):
		var a: Array = dp["autos"][i]
		builder.car(Vector3(a[0], terrain.surface(a[0], a[1]), a[1]), a[2], Color(WorldBuilder.CAR_COLORS[(i * 3 + 1) % 7]), props)
	for i in range(data["parkplatz"].size()):
		var a: Array = data["parkplatz"][i]
		builder.car(Vector3(a[0], terrain.surface(a[0], a[1]), a[1]), 1.32 if a[2] == "quer" else 0.2, Color(WorldBuilder.CAR_COLORS[(i * 5 + 2) % 7]), props)
	builder.scatter_props(dorfstrassen(), free_spots, 110, props)
	Batch.merge(props, 200.0)
	builder.windmills([[110.0, -680.0], [240.0, -590.0]])
	builder.build_stations(data["stations"])
	for s in builder.stations:
		Batch.merge(s, 200.0)
		for c in s.get_children():
			if c is MeshInstance3D:
				c.visibility_range_begin = 2.4      # Tafel nicht vor der Kamera im Weg
	builder.build_feathers(data["roads"], Vector2(data["start"][0], data["start"][1]))
	for i in range(builder.feathers.size()):
		builder.feathers[i].body_entered.connect(_on_feather.bind(i))
	for s in builder.stations:
		s.body_entered.connect(_on_station_enter.bind(s))
		s.body_exited.connect(_on_station_exit.bind(s))

## Straßen im Ort, ohne die Wege draußen bis zur Grube
func dorfstrassen() -> Array:
	return data["roads"].filter(func(r: Dictionary) -> bool: return not r.get("aussen", false))

static func _v2(a: Array) -> Vector2:
	return Vector2(a[0], a[1])

func _place(p: Vector2, yaw_deg: float) -> void:
	player.global_position = Vector3(p.x, terrain.surface(p.x, p.y) + 0.6, p.y)
	player.velocity = Vector3.ZERO
	player.cam_yaw = deg_to_rad(yaw_deg)
	player.snap_camera()

static func _handy() -> bool:
	return DisplayServer.is_touchscreen_available() or "--handy" in OS.get_cmdline_user_args()

## Hochformat am Handy bekommt eine hohe Zeichenfläche und einen weiteren Blick
func _fit_window() -> void:
	var w := get_window()
	var portrait := w.size.y > w.size.x
	# auf Touchgeräten kleinere Zeichenfläche, damit Schrift und Knöpfe groß genug sind
	var small := _handy()
	var want := Vector2i(1280, 720)
	if portrait:
		want = Vector2i(540, 960) if small else Vector2i(720, 1280)
	elif small:
		want = Vector2i(960, 540)
	if w.content_scale_size != want:
		w.content_scale_size = want
	if player:
		player.camera.fov = 66.0 if portrait else 52.0

## Testhilfe: godot -- --at=kirche --read --shot=bild.png
## Mehrere Bilder in einem Lauf: --shots=ordner:name,x,z,drehung;name,x,z,drehung
func _debug_args() -> void:
	var args := OS.get_cmdline_user_args()
	if Array(args) in [[], ["--testmodus"]]:
		return
	while builder.nachbauen(1 << 30):       # Tests brauchen das ganze Dorf sofort
		pass
	for a in args:
		if a == "--titel":
			break
		if a.begins_with("--at=") or a.begins_with("--pos=") or a.begins_with("--shots=") or a == "--fertig":
			_start(false)
	for a in args:
		if a == "--karte":
			_start(false)
			_karte_zeigen()
		if a.begins_with("--sprung="):
			var sp := a.substr(9).split(",")
			_springen(Vector2(float(sp[0]), float(sp[1])))
			print("Sprung nach ", player.global_position)
		if a == "--fertig":
			for s in data["stations"]:
				solved[s["id"]] = true
			_update_hud()
		if a.begins_with("--at="):
			for s in builder.stations:
				if s.get_meta("station")["id"] == a.substr(5):
					_place(Vector2(s.position.x, s.position.z) + Vector2(0, 3), 0.0)
		if a.begins_with("--pos="):
			var xz := a.substr(6).split(",")
			_place(Vector2(float(xz[0]), float(xz[1])), rad_to_deg(player.cam_yaw))
		if a.begins_with("--stufe="):
			leistung.setze(int(a.substr(8)))
		if a.begins_with("--yaw="):
			player.cam_yaw = deg_to_rad(float(a.substr(6)))
			player.snap_camera()
		if a.begins_with("--geh="):
			var g := a.substr(6).split(",")
			player.touch_move = Vector2(float(g[0]), float(g[1]))
		if a == "--laufquiz" or a == "--leiter":
			lauf.beginnen(a == "--leiter")
		if a == "--quiztest":
			await _quiztest()
			get_tree().quit()
		if a == "--read":
			await get_tree().create_timer(0.5).timeout
			_interact()
		if a.begins_with("--shot="):
			await get_tree().create_timer(2.0).timeout
			get_viewport().get_texture().get_image().save_png(a.substr(7))
			get_tree().quit()
		if a == "--probelauf":
			await _selftest()
			get_tree().quit()
		if a.begins_with("--shots="):
			var parts := a.substr(8).split(":")
			for item in parts[1].split(";"):
				var f := item.split(",")
				_place(Vector2(float(f[1]), float(f[2])), float(f[3]))
				# Bilder dazwischen nicht zeichnen, das spart ohne Grafikkarte viel Zeit
				RenderingServer.render_loop_enabled = false
				for k in range(9):
					await get_tree().process_frame
				RenderingServer.render_loop_enabled = true
				for k in range(4):
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png("%s/%s.png" % [parts[0], f[0]])
			print("Zeichenaufrufe: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "  Dreiecke: ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			get_tree().quit()

## Laufquiz im Zeitraffer: als Spielleiter alle Runden durchspielen
func _quiztest() -> void:
	seed(1)
	lauf.beginnen(true)
	var ok := true
	while lauf.aktiv:
		var sicher := 0
		while lauf.phase != "tafel" and sicher < 20000:
			lauf._process(0.1)
			sicher += 1
		var da := lauf.teilnehmer.filter(func(t): return t["da"]).size()
		print("Runde ", lauf.runde, ": ", lauf.ziel["id"], "  Richtzeit ", roundi(lauf.richtzeit), " s, angekommen ", da, "/", lauf.teilnehmer.size(), "  ", lauf.teilnehmer.map(func(t): return "%s %d s %d P" % [t["name"], roundi(t["zeit"]), t["punkte"]]))
		ok = ok and da == lauf.teilnehmer.size()
		lauf.weiter()
	# jedes Ziel muss über das Wegenetz erreichbar sein
	for s in data["stations"]:
		var w: PackedVector2Array = lauf.netz.weg(Vector2(data["start"][0], data["start"][1]), Laufquiz._pos(s))
		print("  ", s["id"], " ", roundi(Strassennetz.laenge(w)), " m, Luftlinie ", roundi(w[0].distance_to(w[w.size() - 1])), " m")
	print("Laufquiz-Test: ", "bestanden" if ok else "NICHT bestanden")

## Spielt alle Geschichten einmal durch (erst falsch, dann richtig antworten) und prüft den Schluss.
func _selftest() -> void:
	_start(false)
	var ok := true
	for s in builder.stations:
		var st: Dictionary = s.get_meta("station")
		_place(Vector2(s.position.x, s.position.z + 2.0), 0.0)
		for k in range(12):
			await get_tree().physics_frame
		if near_station != s:
			print("FEHLER: Station nicht erreichbar: ", st["id"], " ", player.global_position)
			ok = false
			near_station = s
		_interact()
		for k in range(st["text"].size()):
			_next_page()
		if not player.input_locked or ui.d_buttons.get_child_count() != 3:
			print("FEHLER: keine Quizfrage bei ", st["id"])
			ok = false
		_answer((int(st["quiz"]["richtig"]) + 1) % 3)
		if solved.has(st["id"]):
			print("FEHLER: falsche Antwort zählt bei ", st["id"])
			ok = false
		_answer(int(st["quiz"]["richtig"]))
		_next_page()
		if not solved.has(st["id"]) or ui.dialog.visible or player.input_locked:
			print("FEHLER: Abschluss klemmt bei ", st["id"])
			ok = false
	for s in builder.stations:
		if s.get_meta("station")["id"] == "kirche":
			near_station = s
	_interact()
	for k in range(data["finale"]["text"].size()):
		_next_page()
	if not finished:
		ok = false
		print("FEHLER: Finale läutet nicht")
	_next_page()
	for i in range(builder.feathers.size()):
		_on_feather(player, i)
	print("Probelauf: ", "bestanden" if ok and feathers.size() == builder.feathers.size() else "NICHT bestanden", ", Geschichten ", solved.size(), ", Federn ", feathers.size())

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = SKY
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.background_energy_multiplier = 1.22
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#F3F1EA")
	env.ambient_light_energy = 0.43
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = Color("#DDE0D6")
	env.fog_density = 0.0014
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 128, 0)
	sun.light_color = Color("#FFF8EA")
	sun.light_energy = 0.4
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_bias = 0.06
	add_child(sun)
	sonne = sun

## Passanten auf den Gehwegen verteilen, dazu Leute, die auf den Plätzen ihre Runden drehen
func _spawn_passanten(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1120
	var roads: Array = data["roads"]
	for i in range(count):
		var r: Dictionary = roads[i % roads.size()]
		var p := Passant.new()
		p.name = "Passant_%d" % i
		add_child(p)
		p.setup(r, 1.0 if i % 2 == 0 else -1.0, builder, player, rng)
	for c: Vector3 in [Vector3(-26.0, -61.5, 5.5), Vector3(data["hof"][0], data["hof"][1], 15.0)]:   # Dorfplatz und Burghof
		for k in range(2):
			var loop := []
			for a in range(9):
				var ang := TAU * a / 8.0 + k
				var r2: float = c.z * (0.5 + 0.3 * k)
				loop.append([c.x + cos(ang) * r2, c.y + sin(ang) * r2])
			var walker := Passant.new()
			add_child(walker)
			walker.setup({"points": loop, "width": 0.0}, 0.0, builder, player, rng)

# ---------------------------------------------------------------- Oberfläche
func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var paper := ColorRect.new()
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = PAPER
	pm.set_shader_parameter("strength", 0.09)
	pm.set_shader_parameter("korn", preload("res://03_World/Textures/papier.png"))
	paper.material = pm
	layer.add_child(paper)
	ui = Oberflaeche.new()
	layer.add_child(ui)
	ui.start_pressed.connect(_start)
	ui.quiz_pressed.connect(func(leiter: bool): lauf.beginnen(leiter))
	ui.next_pressed.connect(func(): lauf.weiter() if lauf.aktiv else _next_page())
	ui.answer_pressed.connect(func(i: int): lauf.antworten(i) if lauf.aktiv else _answer(i))
	ui.read_pressed.connect(_interact)
	ui.jump_pressed.connect(func(): player.request_jump())
	ui.reread_pressed.connect(_reread)
	ui.karte.daten = data
	ui.karte.grenzen = rand
	ui.karte.testmodus = testmodus()
	ui.karte.gewaehlt.connect(_springen)
	ui.karte.geschlossen.connect(func(): player.input_locked = ui.dialog.visible or not playing)
	ui.karte_pressed.connect(_karte_zeigen)
	ui.sound_toggled.connect(func(on: bool): AudioServer.set_bus_mute(0, not on))

## Testmodus: nur in der Vorschau (Startwert --testmodus) oder mit ?testmodus in der Adresse, nie im normalen Spiel
static func testmodus() -> bool:
	if "--testmodus" in OS.get_cmdline_user_args():
		return true
	return OS.has_feature("web") and "testmodus" in str(JavaScriptBridge.eval("window.location.search", true))

func _karte_zeigen() -> void:
	if ui.karte.visible:
		ui.karte.schliessen()
	elif playing and not lauf.aktiv and not ui.dialog.visible:
		player.input_locked = true
		player.touch_move = Vector2.ZERO
		ui.book.visible = false
		var p := player.global_position
		ui.karte.oeffnen(Vector2(p.x, p.z), player.cam_yaw, solved)

## Testmodus: an die angetippte Stelle springen, bei Haus oder Bach an die nächste freie daneben
func _springen(ziel: Vector2) -> void:
	ziel = ziel.clamp(rand.position, rand.end)
	var frei := ziel
	var k := 0
	while (builder.in_house(frei, 1.0) or builder.in_water(frei, 2.4)) and k < 400:
		k += 1
		frei = ziel + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.2
	if k == 400:
		ui.flash("Hier geht es nicht. Bitte daneben tippen.")
		return
	builder.nachbauen_bei(frei, 260.0)
	leistung.setze(leistung.stufe)
	_place(frei, rad_to_deg(player.cam_yaw))
	ui.karte.schliessen()

func _update_hud() -> void:
	var n := builder.stations.size()
	ui.hud.text = "Geschichten %d / %d   ·   Federn %d / %d" % [solved.size(), n, feathers.size(), builder.feathers.size()]
	ui.inkwell.set_progress(float(solved.size()) / n)
	ui.fill_book(data["stations"], solved)

func _sound(key: String, db := -4.0) -> void:
	for v in voices:
		if not v.playing:
			v.stream = SOUNDS[key]
			v.volume_db = db
			v.play()
			return

# ---------------------------------------------------------------- Spielablauf
func _start(fresh: bool) -> void:
	if playing:
		return
	if fresh:
		ui.karte.visible = false
		solved.clear()
		feathers.clear()
		finished = false
		for f in builder.feathers:
			f.visible = true
		_place(Vector2(data["start"][0], data["start"][1]), data.get("start_yaw", 0.0))
		_save()
		_update_hud()
	playing = true
	leistung.aktiv = true
	player.input_locked = false
	ui.hide_title()
	_sound("blatt")
	_refresh_near()

func _on_feather(body: Node, i: int) -> void:
	if body != player or not playing or feathers.has(i) or lauf.aktiv:
		return
	feathers[i] = true
	builder.feathers[i].visible = false
	_sound("feder")
	_update_hud()
	_save()
	if feathers.size() == builder.feathers.size():
		ui.flash("Alle Federn gefunden!")

func _on_station_enter(body: Node, s: Area3D) -> void:
	if body == player:
		near_station = s
		_refresh_near()

func _on_station_exit(body: Node, s: Area3D) -> void:
	if body == player and near_station == s:
		near_station = null
		_refresh_near()

func _refresh_near() -> void:
	ui.read_btn.visible = playing and near_station != null and not ui.dialog.visible and not lauf.aktiv
	if near_station:
		ui.read_btn.text = "Läuten" if _finale_here() else "Lesen"

func _finale_here() -> bool:
	return near_station != null and near_station.get_meta("station")["id"] == "kirche" and solved.size() == builder.stations.size()

func _unhandled_input(event: InputEvent) -> void:
	if lauf.aktiv:
		_touch(event)
	elif event.is_action_pressed("interact"):
		if not playing:
			_start(false)
		else:
			_interact()
	elif event is InputEventKey and event.pressed and not event.echo and ui.dialog.visible and ui.d_buttons.get_child_count() > 0:
		var k: int = event.keycode - KEY_1
		if event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_3:
			k = event.keycode - KEY_KP_1
		if k >= 0 and k < ui.d_buttons.get_child_count() and not k in tried:
			_answer(k)
	if playing and not lauf.aktiv:
		_touch(event)

func _interact() -> void:
	if ui.dialog.visible:
		if ui.next_btn.visible:
			_next_page()
	elif near_station and playing:
		if _finale_here():
			_open_finale()
		else:
			_open_station(near_station.get_meta("station"))

func _open_station(st: Dictionary) -> void:
	talk_station = st
	tried = []
	talk = []
	for t in st["text"]:
		talk.append({"text": t})
	if not solved.has(st["id"]) and st.has("quiz"):
		talk.append({"quiz": true})
	else:
		talk[-1]["quelle"] = st.get("quelle", "")
	player.input_locked = true
	_sound("blatt")
	_next_page()

func _open_finale() -> void:
	var f: Dictionary = data["finale"]
	talk_station = f
	talk = []
	for t in f["text"]:
		talk.append({"text": t})
	talk[-1]["knopf"] = "Glocke läuten"
	talk.append({"text": f["danach"], "quelle": f["quelle"], "laeuten": true, "knopf": "Schön war’s"})
	player.input_locked = true
	_sound("blatt")
	_next_page()

func _next_page() -> void:
	if talk.is_empty():
		ui.close_dialog()
		player.input_locked = false
		_refresh_near()
		return
	var page: Dictionary = talk.pop_front()
	if page.has("quiz"):
		var q: Dictionary = talk_station["quiz"]
		ui.ask(talk_station["title"], q["frage"], q["antworten"], tried)
		return
	if page.has("laeuten"):
		_sound("glocke", 0.0)
		finished = true
		_save()
	ui.say(talk_station["title"], page["text"], page.get("quelle", ""), page.get("knopf", "Weiter" if not talk.is_empty() else "Gut"))

func _answer(i: int) -> void:
	var q: Dictionary = talk_station["quiz"]
	if i != int(q["richtig"]):
		tried.append(i)
		_sound("falsch")
		ui.ask(talk_station["title"], "Nicht ganz. Versuch es noch einmal!\n" + q["frage"], q["antworten"], tried)
		return
	solved[talk_station["id"]] = true
	_sound("richtig")
	_update_hud()
	_save()
	var rest := builder.stations.size() - solved.size()
	ui.flash("Geschichte notiert!" if rest > 0 else "Alle Geschichten gefunden! Auf zur Kirche.")
	ui.say(talk_station["title"], q["danach"], talk_station.get("quelle", ""), "Weiter geht’s")

func _reread(id: String) -> void:
	for s in data["stations"]:
		if s["id"] == id:
			_open_station(s)

func zurueck_zum_titel() -> void:
	playing = false
	persist_pause = false
	near_station = null
	for i in range(builder.feathers.size()):
		builder.feathers[i].visible = not feathers.has(i)
	ui.close_dialog()
	player.input_locked = true
	_place(Vector2(data["start"][0], data["start"][1]), data.get("start_yaw", 0.0))
	_update_hud()
	ui.show_title(not solved.is_empty() or not feathers.is_empty())

# ---------------------------------------------------------------- Spielstand
func _save() -> void:
	if not persist or persist_pause:
		return
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"geschichten": solved.keys(), "federn": feathers.keys(), "fertig": finished}))

func _load() -> void:
	if not persist or not FileAccess.file_exists(SAVE_FILE):
		return
	var s = JSON.parse_string(FileAccess.get_file_as_string(SAVE_FILE))
	if not s is Dictionary:
		return
	for st in data["stations"]:
		if st["id"] in s.get("geschichten", []):
			solved[st["id"]] = true
	for k in s.get("federn", []):
		if int(k) >= 0 and int(k) < builder.feathers.size():
			feathers[int(k)] = true
			builder.feathers[int(k)].visible = false
	finished = s.get("fertig", false)

# ---------------------------------------------------------------- Touch
## Joystick unten links, Wischen auf der übrigen Fläche dreht die Kamera
func _touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if ui.dialog.visible or ui.book.visible or ui.karte.visible:
				return
			if joy_index == -1 and ui.joystick.hit(event.position):
				joy_index = event.index
				_joy(event.position)
			elif cam_index == -1:
				cam_index = event.index
		else:
			if event.index == joy_index:
				joy_index = -1
				ui.joystick.set_knob(Vector2.ZERO)
				player.touch_move = Vector2.ZERO
			if event.index == cam_index:
				cam_index = -1
	elif event is InputEventScreenDrag:
		if event.index == joy_index:
			_joy(event.position)
		elif event.index == cam_index:
			player.turn_camera(-event.relative.x * 0.007)

func _joy(pos: Vector2) -> void:
	var v := ((pos - ui.joystick.center()) / ui.joystick.radius()).limit_length(1.0)
	ui.joystick.set_knob(v)
	player.touch_move = v

func _next_goal() -> Area3D:
	for s in builder.stations:
		if not solved.has(s.get_meta("station")["id"]):
			return s
	if not finished:
		for s in builder.stations:
			if s.get_meta("station")["id"] == "kirche":
				return s
	return null

func _process(delta: float) -> void:
	if _nachbau:
		_nachbau = builder.nachbauen(6000)
		if not _nachbau:
			leistung.setze(leistung.stufe)      # Sichtweiten auch für die neuen Häuser
	# am Rand der Karte ist Schluss
	player.position.x = clampf(player.position.x, rand.position.x, rand.end.x)
	player.position.z = clampf(player.position.z, rand.position.y, rand.end.y)
	var t := Time.get_ticks_msec() / 1000.0
	for f in builder.feathers:
		if f.visible:
			f.rotation.y += delta * 2.0
	for r in builder.rotors:
		r.rotation.z -= delta * 0.7
	if lauf.aktiv:
		return
	var goal := _next_goal()
	for s in builder.stations:
		var m: Label3D = s.get_node("Marker")
		var done: bool = solved.has(s.get_meta("station")["id"])
		m.visible = not done or s == goal
		m.position.y = 3.5 + sin(t * 2.0 + s.position.x) * 0.15
	if goal and playing:
		var to := goal.global_position - player.global_position
		var a := atan2(-to.x, -to.z) - player.cam_pivot.rotation.y
		ui.kompass.show_way("Zurück zur Kirche" if solved.size() == builder.stations.size() else goal.get_meta("station")["title"], Vector2(to.x, to.z).length(), -a)
	else:
		ui.kompass.text = ""
		ui.kompass.queue_redraw()
