class_name BibliotecaVista
extends Control
## La biblioteca del Custode: i moduli caricati una volta su Firebase, in
## elenco con copertina e descrizione, senza scaricarli. Al tocco: gioca,
## modifica, scarica lo zip, elimina.

signal gioca(pacchetto: Pacchetto)
signal modifica(pacchetto: Pacchetto)
signal indietro
signal stanze
signal impostazioni_ia
signal dispositivi

const PER_PAGINA := 6

var rete: Rete
var _schede: Array = []
var _pagina: int = 0
var _griglia: GridContainer
var _messaggio: Label
var _conta: Label
var _prima: Button
var _dopo: Button
var _aggiungi: Button
var _da_confermare: String = ""
var _occupato: bool = false


func _init(collegamento: Rete) -> void:
	rete = collegamento
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var colonna := VBoxContainer.new()
	colonna.add_theme_constant_override("separation", 12)
	var bordo: MarginContainer = Stile.margine(colonna, 20)
	bordo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bordo)
	var testa := HBoxContainer.new()
	testa.add_theme_constant_override("separation", 10)
	colonna.add_child(testa)
	var titolo: Label = Stile.titolo("Biblioteca del Custode", 30, Stile.ACCENTO, 300)
	titolo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	testa.add_child(titolo)
	_aggiungi = Stile.bottone("Aggiungi moduli (zip)", "primario", Vector2(220, 48))
	testa.add_child(_aggiungi)
	var torna: Button = Stile.bottone("Indietro", "piatto", Vector2(120, 48))
	torna.pressed.connect(func(): indietro.emit())
	testa.add_child(torna)
	_messaggio = Stile.a_capo(Stile.etichetta("", 15, Stile.TENUE, 400))
	colonna.add_child(_messaggio)
	_griglia = GridContainer.new()
	_griglia.columns = 3
	_griglia.add_theme_constant_override("h_separation", 14)
	_griglia.add_theme_constant_override("v_separation", 14)
	_griglia.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonna.add_child(_griglia)
	var piede := HBoxContainer.new()
	piede.add_theme_constant_override("separation", 10)
	colonna.add_child(piede)
	var mie: Button = Stile.bottone("Le tue stanze", "normale", Vector2(180, 48))
	mie.pressed.connect(func(): stanze.emit())
	piede.add_child(mie)
	var ia: Button = Stile.bottone("Custode IA", "normale", Vector2(160, 48))
	ia.pressed.connect(func(): impostazioni_ia.emit())
	piede.add_child(ia)
	var altri: Button = Stile.bottone("Il tuo account", "normale", Vector2(190, 48))
	altri.pressed.connect(func(): dispositivi.emit())
	piede.add_child(altri)
	var spazio := Control.new()
	spazio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	piede.add_child(spazio)
	_prima = Stile.bottone("Indietro", "piatto", Vector2(110, 48))
	_prima.pressed.connect(func(): _pagina -= 1; _disegna())
	piede.add_child(_prima)
	_conta = Stile.etichetta("", 13, Stile.TENUE, 120)
	_conta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	piede.add_child(_conta)
	_dopo = Stile.bottone("Avanti", "piatto", Vector2(110, 48))
	_dopo.pressed.connect(func(): _pagina += 1; _disegna())
	piede.add_child(_dopo)
	_ascolta_file()
	ricarica()


func ricarica() -> void:
	_messaggio.text = "Lettura della biblioteca"
	var indice: Dictionary = await rete.elenco_biblioteca()
	_schede = indice.values()
	_schede.sort_custom(func(a, b): return str(a.get("titolo", "")) < str(b.get("titolo", "")))
	if _schede.is_empty():
		_messaggio.text = rete.ultimo_errore if not rete.ultimo_errore.is_empty() else "La biblioteca è vuota. Aggiungi gli zip dei moduli: puoi sceglierli tutti insieme."
	else:
		_messaggio.text = "%d %s. Tocca un modulo per giocarlo o modificarlo." % [_schede.size(), "modulo" if _schede.size() == 1 else "moduli"]
		var bestie: int = (await rete.indice_bestiario()).size()
		if bestie > 0:
			_messaggio.text += " Bestiario: %d %s." % [bestie, "illustrazione di mostro" if bestie == 1 else "illustrazioni di mostri"]
	_disegna()


func _disegna() -> void:
	Stile.svuota(_griglia)
	var pagine: int = maxi(1, ceili(float(_schede.size()) / PER_PAGINA))
	_pagina = clampi(_pagina, 0, pagine - 1)
	for i in range(_pagina * PER_PAGINA, mini(_schede.size(), (_pagina + 1) * PER_PAGINA)):
		_griglia.add_child(_carta(_schede[i]))
	_conta.text = "Pagina %d di %d" % [_pagina + 1, pagine]
	_prima.disabled = _pagina == 0
	_dopo.disabled = _pagina >= pagine - 1


func _carta(s: Dictionary) -> Control:
	var p: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.BORDO)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(300, 0)
	var riga := HBoxContainer.new()
	riga.add_theme_constant_override("separation", 12)
	p.add_child(riga)
	var copertina := TextureRect.new()
	copertina.custom_minimum_size = Vector2(86, 122)
	copertina.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	copertina.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var im := Image.new()
	if not str(s.get("miniatura", "")).is_empty() and im.load_jpg_from_buffer(Marshalls.base64_to_raw(s["miniatura"])) == OK:
		copertina.texture = ImageTexture.create_from_image(im)
	riga.add_child(copertina)
	var testi := VBoxContainer.new()
	testi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	testi.add_theme_constant_override("separation", 4)
	riga.add_child(testi)
	var titolo: Label = Stile.a_capo(Stile.titolo(str(s.get("titolo", s.get("id", ""))), 19, Stile.TESTO, 180))
	titolo.max_lines_visible = 2
	testi.add_child(titolo)
	var dettagli: Array = []
	if s.has("giocatori"):
		dettagli.append("%s giocatori" % s["giocatori"])
	if s.has("durata"):
		dettagli.append(str(s["durata"]))
	dettagli.append("%d luoghi, %d indizi" % [int(s.get("luoghi", 0)), int(s.get("indizi", 0))])
	testi.add_child(Stile.a_capo(Stile.etichetta(", ".join(dettagli), 12, Stile.ACCENTO, 180)))
	var aggiornato: String = BibliotecaVista.testo_aggiornamento(s)
	if not aggiornato.is_empty():
		var data: Label = Stile.a_capo(Stile.etichetta(aggiornato, 12, Stile.TESTO, 180))
		testi.add_child(data)
	var descrizione: Label = Stile.a_capo(Stile.etichetta(str(s.get("descrizione", "")), 13, Stile.TENUE, 180))
	descrizione.max_lines_visible = 2 if not aggiornato.is_empty() else 3
	descrizione.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	testi.add_child(descrizione)
	var tasti := GridContainer.new()
	tasti.columns = 2
	tasti.add_theme_constant_override("h_separation", 6)
	tasti.add_theme_constant_override("v_separation", 6)
	testi.add_child(tasti)
	var id: String = str(s.get("id", ""))
	var gioca_b: Button = Stile.bottone("Gioca", "primario", Vector2(90, 40))
	gioca_b.pressed.connect(func(): _apri(id, "gioca"))
	tasti.add_child(gioca_b)
	var modifica_b: Button = Stile.bottone("Modifica", "normale", Vector2(90, 40))
	modifica_b.pressed.connect(func(): _apri(id, "modifica"))
	tasti.add_child(modifica_b)
	var scarica_b: Button = Stile.bottone("Scarica zip", "piatto", Vector2(90, 40))
	scarica_b.pressed.connect(func(): _apri(id, "scarica"))
	tasti.add_child(scarica_b)
	var elimina_b: Button = Stile.bottone("Conferma" if _da_confermare == id else "Elimina", "primario" if _da_confermare == id else "piatto", Vector2(90, 40))
	elimina_b.pressed.connect(func(): _elimina(id))
	tasti.add_child(elimina_b)
	for b in [gioca_b, modifica_b, scarica_b, elimina_b]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = _occupato
	return p


func _apri(id: String, cosa: String) -> void:
	if _occupato:
		return
	_occupato = true
	_da_confermare = ""
	_messaggio.text = "Caricamento del modulo"
	_disegna()
	var byte: PackedByteArray = await rete.carica_modulo(id)
	_occupato = false
	if byte.is_empty():
		_messaggio.text = rete.ultimo_errore
		_disegna()
		return
	if cosa == "scarica":
		var dove: String = SceltaFile.scarica(byte, id + ".zip")
		_messaggio.text = "Zip scaricato: %s" % dove
		_disegna()
		return
	var p: Pacchetto = Pacchetto.leggi(byte)
	if not p.valido():
		_messaggio.text = p.errore
		_disegna()
		return
	if cosa == "gioca":
		gioca.emit(p)
	else:
		modifica.emit(p)


func _elimina(id: String) -> void:
	if _da_confermare != id:
		_da_confermare = id
		_messaggio.text = "Tocca Conferma per eliminare il modulo dalla biblioteca. Lo zip sul tuo computer non viene toccato."
		_disegna()
		return
	_da_confermare = ""
	_occupato = true
	await rete.elimina_modulo(id)
	_occupato = false
	ricarica()


## Ascolta il pulsante "Aggiungi" per tutto il tempo che la biblioteca e'
## aperta: ogni gruppo di zip scelti viene controllato e salvato.
func _ascolta_file() -> void:
	while is_inside_tree():
		var scelti: Array = await SceltaFile.attendi(_aggiungi, ".zip", func(): return is_inside_tree() and visible)
		if not is_inside_tree():
			return
		if scelti.is_empty():
			await get_tree().create_timer(0.3).timeout
			continue
		var aggiunti: Array = []
		var scartati: Array = []
		for f in scelti:
			_messaggio.text = "Controllo di %s" % f["nome"]
			var p: Pacchetto = Pacchetto.leggi(f["dati"])
			var bestie: Dictionary = Bestiario.da_file(p.file)
			if not bestie.is_empty():
				_messaggio.text = "Caricamento del bestiario: %d illustrazioni" % bestie["indice"].size()
				var salvate: int = await rete.salva_bestiario(bestie)
				if salvate > 0:
					aggiunti.append("il bestiario (%d illustrazioni di mostri)" % salvate)
				else:
					scartati.append("%s (%s)" % [f["nome"], rete.ultimo_errore])
				continue
			if not p.valido():
				scartati.append("%s (%s)" % [f["nome"], p.errore])
				continue
			var problemi: Array = Partita.controlla(p.avventura)
			_messaggio.text = "Caricamento di %s" % p.titolo()
			var id: String = await rete.salva_modulo(f["dati"], p.scheda())
			if id.is_empty():
				scartati.append("%s (%s)" % [f["nome"], rete.ultimo_errore])
			else:
				aggiunti.append(p.titolo() + (" (con %d avvisi: aprilo nell'editor)" % problemi.size() if not problemi.is_empty() else ""))
		await ricarica()
		var righe: Array = []
		if not aggiunti.is_empty():
			righe.append("Aggiunti: " + ", ".join(aggiunti) + ".")
		if not scartati.is_empty():
			righe.append("Non aggiunti: " + ", ".join(scartati) + ".")
		_messaggio.text = " ".join(righe)


const MESI: Array = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"]


## "Aggiornato il 4 dicembre 2026 alle 12:03": l'ultima modifica del modulo
## (dalla sua scheda) oppure, per gli zip vecchi, il giorno del caricamento.
static func testo_aggiornamento(s: Dictionary) -> String:
	var quando: String = str(s.get("modificato", "")).strip_edges().replace("T", " ")
	if quando.is_empty() and int(s.get("caricato", 0)) > 0:
		quando = Time.get_datetime_string_from_unix_time(int(s["caricato"]) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60, true).left(16)
	if quando.length() < 10:
		return ""
	var parti: PackedStringArray = quando.left(10).split("-")
	if parti.size() != 3:
		return ""
	var mese: int = clampi(parti[1].to_int(), 1, 12)
	var testo: String = "Aggiornato il %d %s %s" % [parti[2].to_int(), MESI[mese - 1], parti[0]]
	if quando.length() >= 16:
		testo += " alle " + quando.substr(11, 5)
	return testo
