class_name NebbiaMappa
extends Control
## Le parti di una mappa che i giocatori non hanno ancora scoperto. Sta
## sopra l'immagine e sotto i segnaposti, e si ingrandisce con la mappa.
##
## "buio": la zona e' scurita, si intuisce appena che c'e' qualcosa.
## "ritaglio": la zona e' tagliata via dalla carta, si vede il tavolo sotto.
## Quando una zona si scopre, svanisce piano invece di sparire di colpo.

const SFUMATURA := 4

var _zone: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Una mappa nuova: niente dissolvenze per le zone di quella vecchia.
func azzera() -> void:
	_zone = {}
	queue_redraw()


func imposta(nebbie: Array, dimensione: Vector2) -> void:
	size = dimensione
	var ora: Dictionary = {}
	for n in nebbie:
		var id: String = str(n.get("id", ""))
		ora[id] = true
		var punti: PackedVector2Array = punti_di(n, dimensione)
		if _zone.has(id):
			_zone[id]["punti"] = punti
			if _zone[id]["via"]:
				_zone[id]["via"] = false
				_zone[id]["alfa"] = 1.0
		else:
			_zone[id] = {"punti": punti, "modo": str(n.get("modo", "buio")), "alfa": 1.0, "via": false}
	for id in _zone.keys():
		if not ora.has(id) and not _zone[id]["via"]:
			_zone[id]["via"] = true
			_svanisci(id)
	queue_redraw()


## Quante zone sono ancora coperte (per le prove).
func coperte() -> Array:
	return _zone.keys().filter(func(id): return not _zone[id]["via"])


static func punti_di(n: Dictionary, dimensione: Vector2) -> PackedVector2Array:
	var punti := PackedVector2Array()
	if n.has("punti"):
		for p in n["punti"]:
			punti.append(Vector2(float(p[0]), float(p[1])) * dimensione)
	else:
		var a: Array = n.get("area", [0, 0, 0, 0])
		for p in [[a[0], a[1]], [a[2], a[1]], [a[2], a[3]], [a[0], a[3]]]:
			punti.append(Vector2(float(p[0]), float(p[1])) * dimensione)
	return punti


func _svanisci(id: String) -> void:
	if not is_inside_tree():
		_zone.erase(id)
		return
	var t: Tween = create_tween()
	t.tween_method(func(v: float):
		if _zone.has(id):
			_zone[id]["alfa"] = v
			queue_redraw(), 1.0, 0.0, 0.9)
	t.finished.connect(func():
		if _zone.has(id) and _zone[id]["via"]:
			_zone.erase(id)
			queue_redraw())


func _draw() -> void:
	for id in _zone:
		var z: Dictionary = _zone[id]
		var alfa: float = z["alfa"]
		if alfa <= 0.0 or z["punti"].size() < 3:
			continue
		if z["modo"] == "ritaglio":
			# Il foglio tagliato: si vede il legno del tavolo, con l'ombra del bordo.
			for k in range(SFUMATURA, 0, -1):
				for allargato in Geometry2D.offset_polygon(z["punti"], k * 2.0):
					draw_colored_polygon(allargato, Color(0, 0, 0, 0.12 * alfa))
			draw_colored_polygon(z["punti"], Color(Stile.FONDO, alfa))
			var bordo: PackedVector2Array = z["punti"].duplicate()
			bordo.append(z["punti"][0])
			draw_polyline(bordo, Color(Stile.OTTONE, 0.35 * alfa), 2.0)
		else:
			# Il buio: bordi sfumati, cuore quasi nero.
			for k in range(SFUMATURA, 0, -1):
				for allargato in Geometry2D.offset_polygon(z["punti"], k * 5.0):
					draw_colored_polygon(allargato, Color(0.03, 0.025, 0.02, 0.18 * alfa))
			draw_colored_polygon(z["punti"], Color(0.03, 0.025, 0.02, 0.86 * alfa))
