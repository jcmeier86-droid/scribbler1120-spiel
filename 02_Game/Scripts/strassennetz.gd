class_name Strassennetz
extends RefCounted
## Wegenetz aus den Straßen der Karte: kürzester Weg zwischen zwei Punkten.
## Damit laufen die Computer-Mitspieler um die Häuser herum, und die Richtzeit ist fair.

const RASTER := 6.0

var stern := AStar2D.new()
var im_haus: Callable            # (Punkt, Abstand) -> bool: zum Abkürzen über freie Flächen

func _init(strassen: Array) -> void:
	var zellen := {}
	for r in strassen:
		var vorher := -1
		var pts: Array = r["points"]
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var n := maxi(1, int(a.distance_to(b) / RASTER))
			for k in range(n + 1):
				var p := a.lerp(b, float(k) / n)
				# Punkte, die fast aufeinander liegen, werden zu einem Knoten (Kreuzungen)
				var zelle := Vector2i((p / 4.0).round())
				if not zellen.has(zelle):
					zellen[zelle] = stern.get_point_count()
					stern.add_point(zellen[zelle], p)
				var id: int = zellen[zelle]
				if vorher >= 0 and vorher != id:
					stern.connect_points(vorher, id)
				vorher = id
	_nachbarn_verbinden()
	_inseln_verbinden()

## Kreuzungen und Einmündungen: was keine acht Meter auseinanderliegt, gehört zusammen
func _nachbarn_verbinden() -> void:
	var ids := stern.get_point_ids()
	for i in range(ids.size()):
		var p := stern.get_point_position(ids[i])
		for k in range(i + 1, ids.size()):
			if p.distance_squared_to(stern.get_point_position(ids[k])) < 64.0:
				stern.connect_points(ids[i], ids[k])

## Straßenstücke ohne gemeinsame Kreuzung an der engsten Stelle anschließen
func _inseln_verbinden() -> void:
	while true:
		var erreicht := {0: true}
		var offen := [0]
		while not offen.is_empty():
			for nachbar in stern.get_point_connections(offen.pop_back()):
				if not erreicht.has(nachbar):
					erreicht[nachbar] = true
					offen.append(nachbar)
		if erreicht.size() == stern.get_point_count():
			return
		var best := INF
		var von := -1
		var nach := -1
		for id in stern.get_point_ids():
			if erreicht.has(id):
				continue
			var p := stern.get_point_position(id)
			for e in erreicht:
				var d := p.distance_squared_to(stern.get_point_position(e))
				if d < best:
					best = d
					von = e
					nach = id
		stern.connect_points(von, nach)

func weg(von: Vector2, nach: Vector2) -> PackedVector2Array:
	var p := stern.get_point_path(stern.get_closest_point(von), stern.get_closest_point(nach))
	p.insert(0, von)
	p.append(nach)
	if not im_haus.is_valid():
		return p
	# abkürzen: immer zum weitesten Punkt, der ohne Haus im Weg zu sehen ist
	var kurz := PackedVector2Array([p[0]])
	var i := 0
	while i < p.size() - 1:
		var k := p.size() - 1
		while k > i + 1 and not _frei(p[i], p[k]):
			k -= 1
		kurz.append(p[k])
		i = k
	return kurz

func _frei(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 1.5)
	if n > 60:
		return false
	for k in range(1, n):
		if im_haus.call(a.lerp(b, float(k) / n), 0.6):
			return false
	return true

static func laenge(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(p.size() - 1):
		l += p[i].distance_to(p[i + 1])
	return l
