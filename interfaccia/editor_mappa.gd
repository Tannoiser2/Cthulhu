class_name EditorMappa
extends Control
## Una mappa del modulo nell'editor, con i luoghi e la nebbia. Trascinando
## con il dito o col mouse si copre una nuova zona; toccando una zona la si
## sceglie per modificarla.

signal zona_disegnata(area: Array)
signal zona_scelta(id: String)

var immagine: Texture2D
## [{id, nome, pos: Vector2 in frazioni}]
var luoghi: Array = []
## Le zone di nebbia della mappa, come nel file dell'avventura.
var nebbia: Array = []
var scelta: String = ""
var _inizio: Vector2 = Vector2(-1, -1)
var _ora: Vector2 = Vector2(-1, -1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)


## Il rettangolo in cui l'immagine sta intera, senza deformarsi.
func _quadro() -> Rect2:
	if immagine == null:
		return Rect2(Vector2.ZERO, size)
	var dim: Vector2 = immagine.get_size()
	var scala: float = minf(size.x / dim.x, size.y / dim.y)
	var esteso: Vector2 = dim * scala
	return Rect2((size - esteso) * 0.5, esteso)


func _in_frazioni(p: Vector2) -> Vector2:
	var q: Rect2 = _quadro()
	return ((p - q.position) / q.size).clamp(Vector2.ZERO, Vector2.ONE)


func _draw() -> void:
	var q: Rect2 = _quadro()
	draw_rect(Rect2(Vector2.ZERO, size), Stile.SCURO)
	if immagine != null:
		draw_texture_rect(immagine, q, false)
	var carattere: Font = Stile.INTERFACCIA
	for n in nebbia:
		var punti: PackedVector2Array = NebbiaMappa.punti_di(n, q.size)
		for k in range(punti.size()):
			punti[k] += q.position
		var ritaglio: bool = str(n.get("modo", "buio")) == "ritaglio"
		var colore: Color = Color(0.45, 0.2, 0.12, 0.55) if ritaglio else Color(0.03, 0.03, 0.05, 0.6)
		draw_colored_polygon(punti, colore)
		var bordo: PackedVector2Array = punti.duplicate()
		bordo.append(punti[0])
		draw_polyline(bordo, Stile.ACCENTO if n.get("id", "") == scelta else Stile.OTTONE, 3.0 if n.get("id", "") == scelta else 1.5)
		# Il nome della zona nell'angolo in alto a sinistra, su un cartellino.
		var angolo: Vector2 = punti[0]
		for p in punti:
			angolo = angolo.min(p)
		var scritta: String = "%s, %s" % [n.get("id", ""), "ritaglio" if ritaglio else "buio"]
		var misura: Vector2 = carattere.get_string_size(scritta, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_rect(Rect2(angolo + Vector2(3, 3), misura + Vector2(8, 6)), Color(Stile.SU_ACCENTO, 0.85))
		draw_string(carattere, angolo + Vector2(7, 6 + misura.y * 0.8), scritta, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Stile.TESTO)
	for l in luoghi:
		var p: Vector2 = q.position + Vector2(l["pos"]) * q.size
		draw_circle(p, 7, Stile.ACCENTO)
		draw_circle(p, 7, Stile.SU_ACCENTO, false, 2.0)
		var misura: Vector2 = carattere.get_string_size(str(l["nome"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		draw_rect(Rect2(p + Vector2(9, -misura.y * 0.5 - 1), misura + Vector2(6, 2)), Color(Stile.SU_ACCENTO, 0.8))
		draw_string(carattere, p + Vector2(12, misura.y * 0.3), str(l["nome"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Stile.TESTO)
	if _inizio.x >= 0 and _ora.x >= 0:
		var r := Rect2(_inizio, _ora - _inizio).abs()
		draw_rect(r, Color(Stile.ACCENTO, 0.25))
		draw_rect(r, Stile.ACCENTO, false, 2.0)


func _gui_input(evento: InputEvent) -> void:
	var premuto: bool = false
	var rilasciato: bool = false
	var dove: Vector2 = Vector2.ZERO
	if evento is InputEventMouseButton and evento.button_index == MOUSE_BUTTON_LEFT:
		premuto = evento.pressed
		rilasciato = not evento.pressed
		dove = evento.position
	elif evento is InputEventScreenTouch and evento.index == 0:
		premuto = evento.pressed
		rilasciato = not evento.pressed
		dove = evento.position
	elif (evento is InputEventMouseMotion and evento.button_mask & MOUSE_BUTTON_MASK_LEFT) or (evento is InputEventScreenDrag and evento.index == 0):
		if _inizio.x >= 0:
			_ora = evento.position
			queue_redraw()
		return
	else:
		return
	if premuto:
		_inizio = dove
		_ora = dove
	elif rilasciato and _inizio.x >= 0:
		var a: Vector2 = _in_frazioni(_inizio)
		var b: Vector2 = _in_frazioni(dove)
		_inizio = Vector2(-1, -1)
		_ora = Vector2(-1, -1)
		queue_redraw()
		if absf(a.x - b.x) > 0.02 and absf(a.y - b.y) > 0.02:
			zona_disegnata.emit([snappedf(minf(a.x, b.x), 0.001), snappedf(minf(a.y, b.y), 0.001), snappedf(maxf(a.x, b.x), 0.001), snappedf(maxf(a.y, b.y), 0.001)])
		else:
			# Un tocco: si sceglie la zona sotto il dito (l'ultima disegnata sta sopra).
			var q: Rect2 = _quadro()
			for i in range(nebbia.size() - 1, -1, -1):
				var punti: PackedVector2Array = NebbiaMappa.punti_di(nebbia[i], q.size)
				if Geometry2D.is_point_in_polygon(dove - q.position, punti):
					zona_scelta.emit(str(nebbia[i].get("id", "")))
					return
			zona_scelta.emit("")
