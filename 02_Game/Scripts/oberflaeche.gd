class_name Oberflaeche
extends Control
## Alles, was über der Welt liegt: Titelblatt, Tintenfass, Wegweiser, Erzählkasten mit Quizfragen,
## Notizbuch zum Nachlesen und die Knöpfe fürs Handy.

signal start_pressed(fresh: bool)
signal next_pressed
signal answer_pressed(index: int)
signal read_pressed
signal jump_pressed
signal reread_pressed(id: String)
signal sound_toggled(on: bool)
signal quiz_pressed(leiter: bool)
signal karte_pressed

const F_HEAD := preload("res://02_Game/UI/fonts/Fraunces-600.woff2")
const F_TEXT := preload("res://02_Game/UI/fonts/Inter-400.woff2")
const F_BOLD := preload("res://02_Game/UI/fonts/Inter-600.woff2")
const KOPF := preload("res://02_Game/UI/bilder/schreiberling_kopf.png")
const INK := Color("#1E1E1C")
const PAPER := Color("#FAF9F6")
const RED := Color("#7A2B30")
const GREEN := Color("#2E6B3E")

var inkwell: Inkwell
var hud: Label
var kompass: Kompass
var joystick: Joystick
var jump_btn: Button
var read_btn: Button
var tools: HBoxContainer
var dialog: PanelContainer
var d_title: Label
var d_text: Label
var d_source: Label
var d_buttons: VBoxContainer
var next_btn: Button
var title_card: PanelContainer
var book: PanelContainer
var karte: Gesamtkarte
var book_list: VBoxContainer
var toast: Label
var sound_on := true
var _toast_t := 0.0
var _fit := 0                     # so viele Bilder lang die Höhe der Blätter nachziehen

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = F_TEXT
	theme = th
	inkwell = Inkwell.new()
	add_child(inkwell)
	hud = _outlined(Vector2(92, 74), 18)
	kompass = Kompass.new()
	kompass.font = F_BOLD
	add_child(kompass)
	toast = _outlined(Vector2.ZERO, 30)
	toast.add_theme_font_override("font", F_HEAD)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.offset_top = 170
	joystick = Joystick.new()
	add_child(joystick)
	jump_btn = _round("Hopp!", RED, PAPER, 124)
	_corner(jump_btn, 24, 24, 124)
	jump_btn.button_down.connect(func(): jump_pressed.emit())
	read_btn = _round("Lesen", PAPER, INK, 108)
	_corner(read_btn, 166, 32, 108)
	read_btn.pressed.connect(func(): read_pressed.emit())
	read_btn.visible = false
	tools = HBoxContainer.new()
	tools.anchor_left = 1.0
	tools.anchor_right = 1.0
	tools.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tools.offset_right = -18
	tools.offset_top = 16
	tools.add_theme_constant_override("separation", 10)
	add_child(tools)
	var kt := _flat("Karte", false)
	kt.pressed.connect(func(): karte_pressed.emit())
	tools.add_child(kt)
	var bk := _flat("Notizbuch", false)
	bk.pressed.connect(func():
		book.visible = not book.visible and not dialog.visible and not karte.visible
		_fit = 6)
	tools.add_child(bk)
	var snd := _flat("Ton an", false)
	snd.pressed.connect(func():
		sound_on = not sound_on
		snd.text = "Ton an" if sound_on else "Ton aus"
		sound_toggled.emit(sound_on))
	tools.add_child(snd)
	_build_dialog()
	_build_book()
	karte = Gesamtkarte.new()
	karte.font = F_BOLD
	add_child(karte)
	for k in [["+", 1.6], ["–", 1.0 / 1.6], ["Schließen", 0.0]]:
		var b := _flat(k[0], k[1] == 0.0)
		b.custom_minimum_size = Vector2(54, 54)
		karte.knopf(b, k[1])
	_build_title()
	get_viewport().size_changed.connect(layout)
	layout()

## Hochformat und Querformat: Breiten und Wegweiser anpassen
func layout() -> void:
	var s := get_viewport_rect().size
	var portrait := s.y > s.x
	var w := minf(s.x - 32.0, 760.0)
	for p in [dialog, title_card, book]:
		p.custom_minimum_size.x = w
		p.offset_left = -w * 0.5
		p.offset_right = w * 0.5
	# Titelblatt im Querformat links, damit der Blick auf Kirche und Schreiberling frei bleibt
	if not portrait:
		title_card.custom_minimum_size.x = 440.0
		title_card.offset_left = -s.x * 0.5 + 28.0
		title_card.offset_right = title_card.offset_left + 440.0
	# wenig Höhe: Tastenhilfe weglassen, damit alles aufs Blatt passt
	title_card.find_child("Hilfe", true, false).visible = portrait or s.y > 760.0
	_fit = 6
	kompass.offset_top = 128.0 if portrait else 18.0
	inkwell.scale = Vector2.ONE * (0.8 if portrait else 1.0)
	inkwell.breite = 180.0 if portrait else 230.0
	hud.position = Vector2(78, 60) if portrait else Vector2(92, 74)
	toast.offset_top = 200.0 if portrait else 90.0

# ---------------------------------------------------------------- Bausteine
func _outlined(pos: Vector2, fs: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", PAPER)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _sheet(margin := 22) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0.12, 0.12, 0.11, 0.3)
	sb.shadow_offset = Vector2(0, 6)
	sb.shadow_size = 3
	return sb

func _style(b: Button, bg: Color, fg: Color, radius: int, border: int, pad: int) -> void:
	b.focus_mode = Control.FOCUS_NONE
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.45))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.darkened(0.12) if state == "pressed" else (bg.darkened(0.04) if state == "hover" else bg)
		sb.border_color = INK
		sb.set_border_width_all(border)
		sb.set_corner_radius_all(radius)
		sb.set_content_margin_all(pad)
		b.add_theme_stylebox_override(state, sb)

func _flat(text: String, strong: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", F_BOLD)
	b.add_theme_font_size_override("font_size", 22 if strong else 18)
	b.custom_minimum_size.y = 54 if strong else 46
	_style(b, RED if strong else PAPER, PAPER if strong else INK, 4, 2, 12)
	return b

func _round(text: String, bg: Color, fg: Color, size_px: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", F_HEAD)
	b.add_theme_font_size_override("font_size", 27 if size_px > 110 else 23)
	_style(b, bg, fg, size_px, 4, 4)
	add_child(b)
	return b

func _corner(b: Button, right: float, bottom: float, px: float) -> void:
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = -right - px
	b.offset_top = -bottom - px
	b.offset_right = -right
	b.offset_bottom = -bottom

func _panel(bottom: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sheet())
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	var y := 1.0 if bottom else 0.5
	p.anchor_top = y
	p.anchor_bottom = y
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_BOTH
	if bottom:
		p.offset_bottom = -20
		p.offset_top = -20
	add_child(p)
	return p

func _text(fs: int, col := INK, font: Font = F_TEXT) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

# ---------------------------------------------------------------- Titelblatt
func _build_title() -> void:
	title_card = _panel(true)
	title_card.offset_bottom = -28
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	title_card.add_child(v)
	var h := _text(46, INK, F_HEAD)
	h.text = "Adorf entdecken"
	v.add_child(h)
	var t := _text(21)
	t.text = "Der Schreiberling hat ein leeres Notizbuch und ein Dorf voller Geschichten. Finde sie alle, beantworte seine Fragen und läute am Ende die Glocke."
	v.add_child(t)
	var k := _text(17, Color("#6B6A65"))
	k.text = "Laufen: Joystick oder Pfeiltasten  ·  Umsehen: wischen oder Q und E  ·  Springen: Hopp! oder Leertaste"
	k.name = "Hilfe"
	v.add_child(k)
	var row := HBoxContainer.new()
	row.name = "Knoepfe"
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var go := _flat("Los geht’s", true)
	go.name = "Los"
	go.custom_minimum_size.x = 210
	go.pressed.connect(func(): start_pressed.emit(false))
	row.add_child(go)
	var again := _flat("Von vorn beginnen", false)
	again.name = "Neu"
	again.custom_minimum_size.y = 54
	again.visible = false
	again.pressed.connect(func(): start_pressed.emit(true))
	row.add_child(again)
	var quiz := HBoxContainer.new()
	quiz.add_theme_constant_override("separation", 12)
	v.add_child(quiz)
	var lauf := _flat("Laufquiz üben", false)
	lauf.pressed.connect(func(): quiz_pressed.emit(false))
	quiz.add_child(lauf)
	var leiten := _flat("Als Spielleiter zuschauen", false)
	leiten.pressed.connect(func(): quiz_pressed.emit(true))
	quiz.add_child(leiten)
	var c := _text(12, Color("#6B6A65"))
	c.text = "Gelände, Häuser und Bäume: Geobasisdaten HVBG, Open Data  ·  Straßen, Bäche, Wald: © OpenStreetMap-Mitwirkende, Overture Maps"
	v.add_child(c)

func show_title(has_save: bool) -> void:
	karte.visible = false
	title_card.visible = true
	_fit = 6
	title_card.find_child("Neu", true, false).visible = has_save
	title_card.find_child("Los", true, false).text = "Weiterspielen" if has_save else "Los geht’s"
	_play_ui(false)
	tools.visible = false

func hide_title() -> void:
	title_card.visible = false
	tools.visible = true
	_play_ui(true)

func _play_ui(on: bool) -> void:
	for c in [joystick, jump_btn, inkwell, hud, kompass]:
		c.visible = on

# ---------------------------------------------------------------- Erzählkasten
func _build_dialog() -> void:
	dialog = _panel(true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	dialog.add_child(row)
	var pic := TextureRect.new()
	pic.texture = KOPF
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(104, 104)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	row.add_child(v)
	d_title = _text(27, RED, F_HEAD)
	v.add_child(d_title)
	d_text = _text(21)
	v.add_child(d_text)
	d_buttons = VBoxContainer.new()
	d_buttons.add_theme_constant_override("separation", 8)
	v.add_child(d_buttons)
	d_source = _text(14, Color("#6B6A65"))
	v.add_child(d_source)
	next_btn = _flat("Weiter", true)
	next_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	next_btn.custom_minimum_size.x = 170
	next_btn.pressed.connect(func(): next_pressed.emit())
	v.add_child(next_btn)
	dialog.visible = false

func say(title: String, text: String, source := "", button := "Weiter") -> void:
	_clear(d_buttons)
	d_title.text = title
	d_text.text = text
	d_source.text = "Quelle: " + source if source != "" else ""
	d_source.visible = source != ""
	next_btn.text = button
	next_btn.visible = true
	_open()

func ask(title: String, question: String, answers: Array, tried: Array) -> void:
	_clear(d_buttons)
	d_title.text = title
	d_text.text = question
	d_source.visible = false
	next_btn.visible = false
	for i in range(answers.size()):
		var b := _flat("%d   %s" % [i + 1, answers[i]], false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		b.custom_minimum_size.y = 52
		b.disabled = i in tried
		b.pressed.connect(func(): answer_pressed.emit(i))
		d_buttons.add_child(b)
	_open()

func _open() -> void:
	dialog.visible = true
	_fit = 6
	joystick.visible = false
	jump_btn.visible = false
	read_btn.visible = false
	book.visible = false

func close_dialog() -> void:
	dialog.visible = false
	joystick.visible = true
	jump_btn.visible = true

func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

# ---------------------------------------------------------------- Notizbuch
func _build_book() -> void:
	book = _panel(false)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	book.add_child(v)
	var h := _text(32, INK, F_HEAD)
	h.text = "Notizbuch"
	v.add_child(h)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 400
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	book_list = VBoxContainer.new()
	book_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	book_list.add_theme_constant_override("separation", 6)
	scroll.add_child(book_list)
	var c := _flat("Zuklappen", true)
	c.size_flags_horizontal = Control.SIZE_SHRINK_END
	c.pressed.connect(func(): book.visible = false)
	v.add_child(c)
	book.visible = false

func fill_book(stations: Array, solved: Dictionary) -> void:
	_clear(book_list)
	for s in stations:
		var done: bool = solved.has(s["id"])
		var b := _flat(("✓  " if done else "·   ") + (s["title"] if done else "Noch nicht gefunden"), false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not done
		if done:
			b.add_theme_color_override("font_color", GREEN)
		b.pressed.connect(func(): reread_pressed.emit(s["id"]))
		book_list.add_child(b)

# ---------------------------------------------------------------- Kurzmeldung
func flash(text: String) -> void:
	toast.text = text
	_toast_t = 2.2
	toast.visible = true

func _process(delta: float) -> void:
	# Umbrochener Text kennt seine Höhe erst nach dem Auslegen, daher kurz nachziehen
	if _fit > 0:
		_fit -= 1
		for p in [dialog, title_card]:
			p.offset_top = p.offset_bottom
		book.offset_top = 0.0
		book.offset_bottom = 0.0
	if _toast_t > 0.0:
		_toast_t -= delta
		toast.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
		if _toast_t <= 0.0:
			toast.visible = false
