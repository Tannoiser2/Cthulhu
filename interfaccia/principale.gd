extends Control
## Schermata di gioco: mappa a sinistra, narrazione e azioni al centro,
## scheda dell'investigatore a destra. Tutto in una pagina, senza scorrimento:
## i testi lunghi si sfogliano.

const SALVATAGGIO := "user://salvataggio.json"
const AZIONI_PER_PAGINA := 6
const VOCI_PER_PAGINA := 4

var amb: Ambientazione
var partita: Partita
var scontro: Scontro
var percorso_avventura: String = ""
var attivo: int = 0
var gruppo_unito: bool = true
var pagine: Array = []
var indice_pagina: int = 0
var _riga: int = 0
var _pagina_azioni: int = 0
var inseguimento: Inseguimento
var _bersaglio: String = ""
var _immagini: Dictionary = {}
var _ultimo_tiro: Dictionary = {}
var rete: Rete
var stanza: String = ""
var _mappe_remote: Dictionary = {}
var _documenti_remoti: Dictionary = {}
var ia: CustodeIA
var _libero: LineEdit
var _invia: Button
var _in_attesa_ia: bool = false
var _salvataggio_in_corso: bool = false
var _da_salvare: bool = false

var _luogo: Label
var _ora: Label
var _mappa: MappaVista
var _uscite: VBoxContainer
var _titolo: Label
var _testo: RichTextLabel
var _finestra: Control
var _inizi_pagina: Array = [0]
var _dado: PanelContainer
var _dado_decine: Label
var _dado_unita: Label
var _dado_esito: Label
var _dado_testo: Label
var _campo: VBoxContainer
var _cornice_mappa: PanelContainer
var _indietro: Button
var _avanti: Button
var _conta_pagine: Label
var _guida: Label
var _griglia: GridContainer
var _altre: Button
var _scheda: VBoxContainer
var _unito: Button
var _velo: Control
## Campi di testo veri sopra quelli di Godot, per la tastiera dell'iPad.
var _tastiera: TastieraWeb
## Archivio online del giocatore (investigatori e partita in solitaria).
var _archivio: String = ""
var _sincronizzato: bool = false
var _veterani_a: int = -1
var _invio_archivio: bool = false
var _da_inviare: Dictionary = {}


func _ready() -> void:
	amb = Ambientazione.carica("res://ambientazioni/cthulhu_7e.json")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Stile.tema()
	# Fondo: legno scuro e un ventaglio art deco appena accennato.
	add_child(SfondoDeco.new())
	_tastiera = TastieraWeb.new()
	add_child(_tastiera)
	var richiesta: String = ""
	var rete_di_prova: String = ""
	var stanza_di_prova: String = ""
	var zip_di_prova: String = ""
	var creazione_di_prova: bool = false
	var sviluppo_di_prova: String = ""
	var londra_di_prova: String = ""
	for argomento in OS.get_cmdline_user_args():
		if argomento.begins_with("--schermate="):
			richiesta = argomento.trim_prefix("--schermate=")
		elif argomento.begins_with("--rete="):
			rete_di_prova = argomento.trim_prefix("--rete=")
		elif argomento.begins_with("--stanza="):
			stanza_di_prova = argomento.trim_prefix("--stanza=")
		elif argomento.begins_with("--biblioteca="):
			zip_di_prova = argomento.trim_prefix("--biblioteca=")
		elif argomento == "--creazione":
			creazione_di_prova = true
		elif argomento.begins_with("--londra="):
			londra_di_prova = argomento.trim_prefix("--londra=")
		elif argomento.begins_with("--sviluppo="):
			sviluppo_di_prova = argomento.trim_prefix("--sviluppo=")
	if rete_di_prova.is_empty() and OS.has_feature("web"):
		# Per le prove: ?rete=indirizzo punta il gioco a un finto Firebase.
		rete_di_prova = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('rete') || ''", true))
	if rete_di_prova.is_empty():
		rete = Rete.new()
	else:
		rete = Rete.new({"api_key": "prova", "database_url": rete_di_prova, "auth_url": rete_di_prova + "/v1", "token_url": rete_di_prova + "/v1"})
	add_child(rete)
	ia = CustodeIA.new()
	add_child(ia)
	_mostra_menu()
	_avvia_postazione()
	_sincronizza(false)
	if creazione_di_prova:
		_schermate_creazione(richiesta)
	elif not londra_di_prova.is_empty():
		_schermate_londra(richiesta, londra_di_prova)
	elif not sviluppo_di_prova.is_empty():
		_schermate_sviluppo(richiesta, sviluppo_di_prova)
	elif not zip_di_prova.is_empty():
		_schermate_biblioteca(richiesta, zip_di_prova, rete_di_prova)
	elif not stanza_di_prova.is_empty():
		_schermate_stanza(richiesta, stanza_di_prova)
	elif not richiesta.is_empty():
		_schermate_di_prova(richiesta)
	elif OS.has_feature("web"):
		# Per le prove sul browser: ?modulo=file.zip apre un modulo in solitaria.
		var modulo: String = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('modulo') ? new URL(new URLSearchParams(location.search).get('modulo'), location.href).href : ''", true))
		if not modulo.is_empty():
			_modulo_da_indirizzo(modulo)


# --- Menu iniziale -------------------------------------------------------

func _avventure_disponibili() -> Array:
	var elenco: Array = []
	var cartella := DirAccess.open("res://avventure_private")
	if cartella != null:
		for nome in cartella.get_directories():
			var percorso: String = "res://avventure_private/%s/avventura.json" % nome
			if FileAccess.file_exists(percorso):
				elenco.append(percorso)
	elenco.append("res://prove/dati/avventura_di_prova.json")
	return elenco


func _leggi_json(percorso: String) -> Dictionary:
	var letto: Variant = JSON.parse_string(FileAccess.get_file_as_string(percorso))
	return letto if typeof(letto) == TYPE_DICTIONARY else {}


func _pulisci() -> void:
	for figlio in get_children():
		if (figlio is ColorRect and figlio.get_index() == 0) or figlio == rete or figlio == ia or figlio == _tastiera:
			continue
		remove_child(figlio)
		figlio.queue_free()
	_velo = null


func _mostra_menu() -> void:
	_pacchetto_locale = null
	_pulisci()
	partita = null
	scontro = null
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var quadro: PanelContainer = Stile.pannello_deco(Color(Stile.PANNELLO, 0.92))
	centro.add_child(quadro)
	var colonna := VBoxContainer.new()
	colonna.custom_minimum_size = Vector2(560, 0)
	colonna.add_theme_constant_override("separation", 12)
	quadro.add_child(Stile.margine(colonna, 20))
	var testa: Label = Stile.titolo("Il Richiamo di Cthulhu", 40, Stile.ACCENTO, 300)
	testa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonna.add_child(testa)
	var sotto: Label = Stile.intestazione("Il Custode digitale - GURPS", 16, Stile.TENUE, 300)
	sotto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonna.add_child(sotto)
	var spazio := Control.new()
	spazio.custom_minimum_size = Vector2(0, 8)
	colonna.add_child(spazio)
	if FileAccess.file_exists(SALVATAGGIO):
		var riprendi: Button = Stile.bottone("Riprendi la partita salvata", "primario", Vector2(520, 56))
		riprendi.pressed.connect(_riprendi)
		colonna.add_child(riprendi)
	var online: Button = Stile.bottone("Entra in una stanza online", "normale", Vector2(520, 56))
	online.pressed.connect(func(): _apri_ingresso(""))
	colonna.add_child(online)
	var custode: Button = Stile.bottone("Biblioteca (Custode)", "normale", Vector2(520, 56))
	custode.pressed.connect(_apri_custode)
	colonna.add_child(custode)
	for percorso in _avventure_disponibili():
		var dati: Dictionary = _leggi_json(percorso)
		if dati.is_empty():
			continue
		var scelta: Button = Stile.bottone(dati.get("titolo", percorso), "normale", Vector2(520, 56))
		var da_avviare: String = percorso
		scelta.pressed.connect(func(): _scegli_gruppo(_leggi_json(da_avviare), func(d): _nuova_partita(da_avviare, -1, d)))
		colonna.add_child(scelta)
	var squadra: Button = Stile.bottone("Investigatori", "normale", Vector2(520, 56))
	squadra.pressed.connect(func(): _mostra_investigatori(0))
	colonna.add_child(squadra)


func _nuova_partita(percorso: String, seme: int, dati: Dictionary = {}) -> void:
	stanza = ""
	percorso_avventura = percorso
	_avvia(dati if not dati.is_empty() else _leggi_json(percorso), seme)


func _avvia(dati: Dictionary, seme: int) -> void:
	_immagini = {}
	var dadi := Dadi.new(seme)
	var gruppo: Array = []
	for scheda in dati.get("investigatori", []):
		var copia: Dictionary = scheda.duplicate(true)
		# Fortuna: 3D6 per 5, tirata all'inizio (chi e' stato creato ha gia' la sua).
		if not copia.get("creato", false) or int(copia.get("fortuna", 0)) <= 0:
			copia["fortuna"] = (dadi.d(6) + dadi.d(6) + dadi.d(6)) * 5
		gruppo.append(Investigatore.da_dizionario(copia, amb))
	if gruppo.is_empty():
		for nome in ["Ada", "Bruno"]:
			gruppo.append(Investigatore.crea({"nome": nome, "caratteristiche": {"FOR": 60, "COS": 55, "TAG": 60, "DES": 60, "FAS": 50, "INT": 65, "POT": 60, "IST": 70}, "fortuna": 50, "oggetti": ["Torcia", "Randello"],
				"abilita": {"Individuare": 55, "Combattere (Rissa)": 50, "Schivare": 40, "Primo Soccorso": 45, "Ascoltare": 40, "Seguire Tracce": 30}}, amb))
	partita = Partita.nuova(dati, amb, gruppo, dadi)
	_veterani_a = -1
	attivo = 0
	pagine = [_testo_voci(0)]
	indice_pagina = 0
	_riga = 0
	_mostra_gioco()


## Un modulo zip giocato in solitaria, senza stanza: mappe e documenti
## vengono direttamente dal pacchetto.
var _pacchetto_locale: Pacchetto


func gioca_pacchetto(pacchetto: Pacchetto) -> void:
	stanza = ""
	percorso_avventura = ""
	_pacchetto_locale = pacchetto
	_avvia(pacchetto.avventura.duplicate(true), randi())


func _modulo_da_indirizzo(indirizzo: String) -> void:
	var richiesta := HTTPRequest.new()
	add_child(richiesta)
	richiesta.request(indirizzo)
	var r: Array = await richiesta.request_completed
	richiesta.queue_free()
	if r[1] == 200:
		gioca_pacchetto(Pacchetto.leggi(r[3]))


func _riprendi() -> void:
	var salvato: Dictionary = _leggi_json(SALVATAGGIO)
	var dati: Dictionary = _leggi_json(salvato.get("percorso", ""))
	if dati.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SALVATAGGIO))
		_mostra_menu()
		return
	stanza = ""
	_immagini = {}
	percorso_avventura = salvato["percorso"]
	_riprendi_da(salvato, dati)


func _riprendi_da(salvato: Dictionary, dati: Dictionary) -> void:
	partita = Partita.da_dizionario(salvato["partita"], dati, amb)
	_veterani_a = -1
	attivo = clampi(int(salvato.get("attivo", 0)), 0, partita.gruppo.size() - 1)
	pagine = salvato.get("pagine", [])
	if pagine.is_empty():
		pagine = [_testo_voci(0)]
	indice_pagina = pagine.size() - 1
	_riga = 0
	_mostra_gioco()
	_mostra_riassunto()


## Riprendendo una partita: dove eravamo rimasti.
func _mostra_riassunto() -> void:
	var testo: String = Riassunto.di(partita)
	if testo.is_empty():
		return
	var colonna: VBoxContainer = _apri_velo("La volta scorsa")
	var corpo: Label = Stile.a_capo(Stile.etichetta(testo, 17, Stile.TESTO, 640))
	corpo.add_theme_font_override("font", Stile.NARRAZIONE)
	corpo.max_lines_visible = 14
	corpo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	colonna.add_child(corpo)
	var continua: Button = Stile.bottone("Continua", "primario", Vector2(200, 52))
	continua.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	continua.pressed.connect(_chiudi_velo)
	colonna.add_child(continua)


func _salva() -> void:
	if partita == null:
		return
	_salva_veterani()
	if not stanza.is_empty():
		_salva_in_stanza()
		return
	var stato: Dictionary = {"percorso": percorso_avventura, "partita": partita.in_dizionario(), "attivo": attivo, "pagine": pagine,
		"titolo": partita.avventura.get("titolo", ""), "aggiornato": Time.get_unix_time_from_system()}
	var file := FileAccess.open(SALVATAGGIO, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(stato))
	_invia_archivio(Archivio.per_archivio(stato))


## La copia online della partita in solitaria: una alla volta, l'ultima vince.
func _invia_archivio(stato: Dictionary) -> void:
	if not rete.configurata() or _archivio.is_empty():
		return
	_da_inviare = stato
	if _invio_archivio:
		return
	_invio_archivio = true
	while not _da_inviare.is_empty():
		var questo: Dictionary = _da_inviare
		_da_inviare = {}
		await rete.salva_partita_archivio(questo)
	_invio_archivio = false


## Investigatori e partita salvata, d'accordo con gli altri dispositivi.
func _sincronizza(aggiorna_vista: bool) -> void:
	if not rete.configurata():
		return
	var prima: bool = FileAccess.file_exists(SALVATAGGIO)
	_archivio = await rete.archivio()
	if _archivio.is_empty():
		return
	if not await Archivio.sincronizza(rete, SALVATAGGIO):
		return
	_sincronizzato = true
	# Se e' comparsa (o sparita) una partita da riprendere, il menu lo mostra.
	if partita == null and _velo == null and FileAccess.file_exists(SALVATAGGIO) != prima:
		_mostra_menu()
	elif aggiorna_vista and _velo != null and _velo.has_meta("investigatori"):
		_mostra_investigatori(int(_velo.get_meta("investigatori")))


## Alla fine dell'avventura gli investigatori creati tornano nello schedario.
func _salva_veterani() -> void:
	if partita == null or partita.finale.is_empty() or _veterani_a == partita.diario.size():
		return
	_veterani_a = partita.diario.size()
	for scheda in Archivio.riporta(partita, _archivio):
		if rete.configurata() and not _archivio.is_empty():
			rete.salva_investigatore_archivio(scheda)


## In una stanza la partita si salva online. Un salvataggio alla volta: se
## nel frattempo si gioca ancora, alla fine parte quello piu' recente.
func _salva_in_stanza() -> void:
	if _salvataggio_in_corso:
		_da_salvare = true
		return
	_salvataggio_in_corso = true
	_da_salvare = true
	while _da_salvare and partita != null and not stanza.is_empty():
		_da_salvare = false
		await rete.salva_partita(stanza, {"partita": partita.in_dizionario(), "attivo": attivo, "pagine": pagine.slice(maxi(0, pagine.size() - 40))})
	_salvataggio_in_corso = false


# --- Custode: aprire le stanze dal gioco ---------------------------------

const MIE_STANZE := "user://stanze.json"
func _mie_stanze() -> Array:
	var letto: Variant = JSON.parse_string(FileAccess.get_file_as_string(MIE_STANZE)) if FileAccess.file_exists(MIE_STANZE) else null
	return letto if typeof(letto) == TYPE_ARRAY else []


func _scrivi_mie_stanze(elenco: Array) -> void:
	var file := FileAccess.open(MIE_STANZE, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(elenco))


func _apri_custode() -> void:
	var colonna: VBoxContainer = _apri_velo("Biblioteca del Custode")
	if not rete.configurata():
		colonna.add_child(Stile.a_capo(Stile.etichetta("Il collegamento online non è configurato in questa versione.", 16, Stile.TENUE, 600)))
		_tasto_chiudi(colonna)
		return
	colonna.add_child(Stile.etichetta("Collegamento in corso", 16, Stile.TENUE, 400))
	var questo: Control = _velo
	var ruolo: String = await rete.ruolo_custode()
	if _velo != questo:
		return
	colonna = _apri_velo("Biblioteca del Custode")
	match ruolo:
		"errore":
			colonna.add_child(Stile.a_capo(Stile.etichetta(rete.ultimo_errore if not rete.ultimo_errore.is_empty() else "Collegamento non riuscito.", 16, Stile.ACCENTO, 600)))
		"altro":
			colonna.add_child(Stile.a_capo(Stile.etichetta("Il Custode è un altro dispositivo. Per usare la biblioteca anche da qui, sull'altro dispositivo apri Biblioteca, tocca Altri dispositivi e scrivi qui il codice che ti mostra.", 16, Stile.TESTO, 600)))
			var campo := LineEdit.new()
			campo.placeholder_text = "Codice del dispositivo"
			campo.custom_minimum_size = Vector2(520, 52)
			campo.alignment = HORIZONTAL_ALIGNMENT_CENTER
			campo.add_theme_font_size_override("font_size", 22)
			colonna.add_child(campo)
			var errore: Label = Stile.a_capo(Stile.etichetta("", 15, Stile.ACCENTO, 520))
			colonna.add_child(errore)
			var collega: Button = Stile.bottone("Collega questo dispositivo", "primario", Vector2(520, 56))
			collega.pressed.connect(func():
				collega.disabled = true
				if await rete.collega_dispositivo(campo.text):
					_apri_custode()
				else:
					errore.text = rete.ultimo_errore
					collega.disabled = false)
			colonna.add_child(collega)
		"nessuno":
			colonna.add_child(Stile.a_capo(Stile.etichetta("Nessun dispositivo è ancora il Custode. Il Custode è l'unico che può aprire stanze e caricare avventure. Si sceglie una volta sola: fallo dal dispositivo dove tieni i file delle avventure.", 16, Stile.TESTO, 600)))
			var divento: Button = Stile.bottone("Questo dispositivo diventa il Custode", "primario", Vector2(520, 56))
			divento.pressed.connect(func():
				divento.disabled = true
				await rete.diventa_custode()
				_apri_custode())
			colonna.add_child(divento)
		"io":
			_chiudi_velo()
			_mostra_biblioteca()
			return
	_tasto_chiudi(colonna)


func _tasto_chiudi(colonna: VBoxContainer) -> void:
	var chiudi: Button = Stile.bottone("Chiudi", "piatto", Vector2(160, 48))
	chiudi.pressed.connect(_chiudi_velo)
	colonna.add_child(chiudi)


func _pannello_dispositivi() -> void:
	var colonna: VBoxContainer = _apri_velo("Altri dispositivi")
	colonna.add_child(Stile.etichetta("Creazione del codice", 16, Stile.TENUE, 400))
	var questo: Control = _velo
	var codice: String = await rete.invita_dispositivo()
	if _velo != questo:
		return
	colonna = _apri_velo("Altri dispositivi")
	if codice.is_empty():
		colonna.add_child(Stile.a_capo(Stile.etichetta("Non riesco a creare il codice. Hai incollato le regole nuove in Firebase?", 16, Stile.ACCENTO, 600)))
	else:
		colonna.add_child(Stile.a_capo(Stile.etichetta("Sull'altro dispositivo (per esempio il Mac) apri il gioco, tocca Biblioteca (Custode) e scrivi questo codice. Vale una volta sola.", 16, Stile.TESTO, 600)))
		var grande: Label = Stile.titolo("%s %s" % [codice.left(8), codice.right(8)], 40, Stile.ACCENTO, 520)
		colonna.add_child(grande)
		colonna.add_child(Stile.a_capo(Stile.etichetta("Poi anche quel dispositivo vede la biblioteca, apre stanze e può fare da postazione per l'IA.", 15, Stile.TENUE, 600)))
	_tasto_chiudi(colonna)


func _pannello_stanze() -> void:
	var colonna: VBoxContainer = _apri_velo("Le tue stanze")
	colonna.add_child(Stile.etichetta("Lettura delle stanze", 16, Stile.TENUE, 400))
	var questo: Control = _velo
	var mie: Array = await rete.elenco_stanze()
	if _velo != questo:
		return
	colonna = _apri_velo("Le tue stanze")
	if mie.is_empty():
		colonna.add_child(Stile.etichetta("Non hai ancora aperto stanze.", 16, Stile.TENUE, 400))
	for i in range(maxi(0, mie.size() - 5), mie.size()):
		var riga := HBoxContainer.new()
		riga.add_theme_constant_override("separation", 8)
		colonna.add_child(riga)
		var nome: Label = Stile.etichetta("%s   %s" % [mie[i]["codice"], mie[i]["titolo"]], 16, Stile.TESTO, 300)
		nome.clip_text = true
		nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		riga.add_child(nome)
		var codice: String = mie[i]["codice"]
		var entra: Button = Stile.bottone("Entra", "normale", Vector2(110, 44))
		entra.pressed.connect(func(): _entra_in_stanza(codice, "Custode"))
		riga.add_child(entra)
		var elimina: Button = Stile.bottone("Elimina", "piatto", Vector2(110, 44))
		elimina.pressed.connect(func():
			elimina.disabled = true
			await rete.elimina_stanza(codice)
			_scrivi_mie_stanze(_mie_stanze().filter(func(v): return v["codice"] != codice))
			_pannello_stanze())
		riga.add_child(elimina)
	_tasto_chiudi(colonna)


func _mostra_editor(p: Pacchetto) -> void:
	_pulisci()
	var editor := EditorAvventura.new(p, rete, amb)
	editor.chiudi.connect(_mostra_biblioteca)
	add_child(editor)


func _mostra_biblioteca() -> void:
	_pulisci()
	var vista := BibliotecaVista.new(rete)
	vista.gioca.connect(func(p: Pacchetto): _scegli_gruppo(p.avventura, func(d): _crea_stanza(d, p.mappe_base64(), [], p.documenti_base64())))
	vista.modifica.connect(_mostra_editor)
	vista.indietro.connect(_mostra_menu)
	vista.stanze.connect(_pannello_stanze)
	vista.impostazioni_ia.connect(_pannello_ia)
	vista.dispositivi.connect(_pannello_dispositivi)
	add_child(vista)


func _crea_stanza(dati: Dictionary, mappe: Dictionary, mancanti: Array = [], documenti: Dictionary = {}) -> void:
	var colonna: VBoxContainer = _apri_velo("Apri una stanza")
	colonna.add_child(Stile.etichetta("Caricamento dell'avventura in corso", 16, Stile.TENUE, 400))
	var codice: String = await rete.apri_stanza(dati, mappe, documenti)
	if codice.is_empty():
		_esito_stanza("", rete.ultimo_errore)
		return
	var mie: Array = _mie_stanze()
	mie.append({"codice": codice, "titolo": dati.get("titolo", "")})
	_scrivi_mie_stanze(mie)
	_esito_stanza(codice, "Mappe non trovate tra i file: %s. Il gioco userà l'elenco delle uscite." % ", ".join(mancanti) if not mancanti.is_empty() else "")


func _esito_stanza(codice: String, avviso: String) -> void:
	var colonna: VBoxContainer = _apri_velo("Stanza aperta" if not codice.is_empty() else "Stanza non aperta")
	if not codice.is_empty():
		colonna.add_child(Stile.etichetta("Codice da dare ai giocatori:", 15, Stile.TENUE, 400))
		colonna.add_child(Stile.etichetta(codice, 52, Stile.ACCENTO, 400))
		var entra: Button = Stile.bottone("Entra nella stanza", "primario", Vector2(400, 56))
		entra.pressed.connect(func(): _entra_in_stanza(codice, "Custode"))
		colonna.add_child(entra)
	if not avviso.is_empty():
		colonna.add_child(Stile.a_capo(Stile.etichetta(avviso, 15, Stile.ACCENTO, 600)))
	_tasto_chiudi(colonna)


func _apri_ingresso(messaggio: String) -> void:
	var colonna: VBoxContainer = _apri_velo("Entra in una stanza")
	if not rete.configurata():
		colonna.add_child(Stile.a_capo(Stile.etichetta("Il collegamento online non è ancora configurato in questa versione.", 16, Stile.TENUE, 600)))
	else:
		colonna.add_child(Stile.a_capo(Stile.etichetta("Scrivi il codice di otto caratteri che il Custode ha mostrato sul Mac.", 15, Stile.TENUE, 600)))
	var codice := LineEdit.new()
	codice.placeholder_text = "Codice della stanza"
	codice.max_length = 8
	codice.custom_minimum_size = Vector2(400, 52)
	codice.add_theme_font_size_override("font_size", 22)
	codice.editable = rete.configurata()
	colonna.add_child(codice)
	var nome := LineEdit.new()
	nome.placeholder_text = "Il tuo nome"
	nome.max_length = 40
	nome.custom_minimum_size = Vector2(400, 52)
	nome.add_theme_font_size_override("font_size", 18)
	nome.editable = rete.configurata()
	colonna.add_child(nome)
	var avviso: Label = Stile.a_capo(Stile.etichetta(messaggio, 15, Stile.ACCENTO, 600))
	colonna.add_child(avviso)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	var annulla: Button = Stile.bottone("Annulla", "piatto", Vector2(160, 52))
	annulla.pressed.connect(_chiudi_velo)
	tasti.add_child(annulla)
	if rete.configurata():
		_partite_online(colonna, nome)
	var entra: Button = Stile.bottone("Entra", "primario", Vector2(200, 52))
	entra.disabled = not rete.configurata()
	entra.pressed.connect(func():
		entra.disabled = true
		avviso.text = "Collegamento in corso"
		_entra_in_stanza(codice.text, nome.text if not nome.text.strip_edges().is_empty() else "Giocatore"))
	tasti.add_child(entra)


## Le stanze in cui hai gia' giocato, da qualsiasi tuo dispositivo.
func _partite_online(colonna: VBoxContainer, nome: LineEdit) -> void:
	var questo: Control = _velo
	var elenco: Array = await rete.stanze_archivio()
	if _velo != questo or elenco.is_empty():
		return
	colonna.add_child(Stile.intestazione("LE TUE PARTITE ONLINE", 13, Stile.TENUE, 300))
	for i in range(mini(3, elenco.size())):
		var riga := HBoxContainer.new()
		riga.add_theme_constant_override("separation", 8)
		colonna.add_child(riga)
		var titolo: Label = Stile.etichetta("%s   %s" % [elenco[i]["codice"], elenco[i]["titolo"]], 16, Stile.TESTO, 300)
		titolo.clip_text = true
		titolo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		riga.add_child(titolo)
		var codice: String = elenco[i]["codice"]
		var torna: Button = Stile.bottone("Rientra", "normale", Vector2(110, 44))
		torna.pressed.connect(func(): _entra_in_stanza(codice, nome.text if not nome.text.strip_edges().is_empty() else "Giocatore"))
		riga.add_child(torna)
		var togli: Button = Stile.bottone("Togli", "piatto", Vector2(90, 44))
		togli.pressed.connect(func():
			togli.disabled = true
			await rete.dimentica_stanza(codice)
			_apri_ingresso(""))
		riga.add_child(togli)


func _entra_in_stanza(codice: String, nome: String) -> void:
	var r: Dictionary = await rete.entra(codice, nome)
	if not r["ok"]:
		_apri_ingresso(rete.ultimo_errore)
		return
	stanza = r["codice"]
	if rete.configurata():
		rete.ricorda_stanza(stanza, str(r.get("titolo", r["avventura"].get("titolo", ""))))
	percorso_avventura = ""
	_mappe_remote = r["mappe"]
	_documenti_remoti = r.get("documenti", {})
	_immagini = {}
	if r["partita"].has("partita"):
		_riprendi_da(r["partita"], r["avventura"])
	else:
		_avvia(r["avventura"], -1)


# --- Costruzione della schermata ----------------------------------------

func _mostra_gioco() -> void:
	_pulisci()
	var tutto := VBoxContainer.new()
	tutto.set_anchors_preset(Control.PRESET_FULL_RECT)
	tutto.add_theme_constant_override("separation", 0)
	add_child(tutto)
	# Barra in alto.
	var barra: PanelContainer = Stile.pannello(Stile.BARRA, Stile.BORDO)
	barra.custom_minimum_size = Vector2(0, 56)
	tutto.add_child(barra)
	var riga := HBoxContainer.new()
	riga.add_theme_constant_override("separation", 24)
	barra.add_child(riga)
	riga.add_child(Stile.titolo(partita.avventura.get("titolo", "GURPS"), 22, Stile.ACCENTO, 240))
	_luogo = Stile.etichetta("", 14, Stile.TENUE, 260)
	riga.add_child(_luogo)
	_ora = Stile.etichetta("", 14, Stile.TENUE, 120)
	riga.add_child(_ora)
	var spazio := Control.new()
	spazio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	riga.add_child(spazio)
	var menu: Button = Stile.bottone("Menu", "piatto", Vector2(96, 40))
	menu.pressed.connect(_apri_menu)
	riga.add_child(menu)
	# Corpo a tre colonne.
	var corpo := HBoxContainer.new()
	corpo.add_theme_constant_override("separation", 16)
	corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bordo: MarginContainer = Stile.margine(corpo, 16)
	bordo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tutto.add_child(bordo)
	corpo.add_child(_colonna_mappa())
	corpo.add_child(_colonna_centro())
	_scheda = VBoxContainer.new()
	_scheda.custom_minimum_size = Vector2(272, 0)
	_scheda.add_theme_constant_override("separation", 10)
	corpo.add_child(_scheda)
	_aggiorna()


func _colonna_mappa() -> Control:
	var colonna := VBoxContainer.new()
	colonna.custom_minimum_size = Vector2(384, 0)
	colonna.add_theme_constant_override("separation", 8)
	var cornice: PanelContainer = Stile.pannello(Stile.SCURO, Stile.BORDO)
	cornice.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonna.add_child(cornice)
	_cornice_mappa = cornice
	_campo = VBoxContainer.new()
	_campo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_campo.add_theme_constant_override("separation", 8)
	_campo.visible = false
	colonna.add_child(_campo)
	var pila := VBoxContainer.new()
	cornice.add_child(pila)
	_mappa = MappaVista.new()
	_mappa.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mappa.luogo_scelto.connect(_vai)
	pila.add_child(_mappa)
	_uscite = VBoxContainer.new()
	_uscite.add_theme_constant_override("separation", 8)
	pila.add_child(_uscite)
	_unito = Stile.bottone("", "piatto", Vector2(384, 44))
	_unito.pressed.connect(func(): gruppo_unito = not gruppo_unito; _aggiorna())
	colonna.add_child(_unito)
	var aiuto: Label = Stile.a_capo(Stile.etichetta("Tocca un luogo per andarci. Un dito sposta la mappa, due la ingrandiscono.", 13, Stile.TENUE, 360))
	aiuto.set_meta("aiuto_mappa", true)
	colonna.add_child(aiuto)
	return colonna


func _colonna_centro() -> Control:
	var colonna := VBoxContainer.new()
	colonna.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	colonna.custom_minimum_size = Vector2(400, 0)
	colonna.add_theme_constant_override("separation", 10)
	var cornice := PanelContainer.new()
	var carta: StyleBoxFlat = Stile.riquadro(Stile.PERGAMENA, Stile.PERGAMENA_BORDO, 6, 2)
	carta.shadow_color = Color(0, 0, 0, 0.45)
	carta.shadow_size = 10
	carta.shadow_offset = Vector2(0, 4)
	carta.set_content_margin_all(14)
	cornice.add_theme_stylebox_override("panel", carta)
	cornice.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cornice.add_child(CorniceDeco.new(Color(Stile.INCHIOSTRO_TENUE, 0.7), 4.0, 12.0))
	colonna.add_child(cornice)
	var dentro := VBoxContainer.new()
	dentro.add_theme_constant_override("separation", 10)
	cornice.add_child(Stile.margine(dentro, 16))
	_titolo = Stile.dattilo("", 24, Stile.INCHIOSTRO, 300)
	_titolo.clip_text = true
	dentro.add_child(_titolo)
	var filetto := ColorRect.new()
	filetto.color = Color(Stile.PERGAMENA_BORDO, 0.8)
	filetto.custom_minimum_size = Vector2(0, 1)
	dentro.add_child(filetto)
	# Il testo sta in una finestra che non cresce: quello che non entra si sfoglia.
	_finestra = Control.new()
	_finestra.clip_contents = true
	_finestra.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_finestra.custom_minimum_size = Vector2(300, 120)
	dentro.add_child(_finestra)
	_testo = RichTextLabel.new()
	_testo.bbcode_enabled = true
	_testo.scroll_active = false
	_testo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_testo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_testo.add_theme_font_override("normal_font", Stile.NARRAZIONE)
	_testo.add_theme_font_override("italics_font", Stile.NARRAZIONE_CORSIVO)
	_testo.add_theme_font_override("bold_font", Stile.NARRAZIONE_GRASSETTO)
	for chiave in ["normal_font_size", "italics_font_size", "bold_font_size"]:
		_testo.add_theme_font_size_override(chiave, 19)
	_testo.add_theme_color_override("default_color", Stile.INCHIOSTRO)
	_testo.add_theme_constant_override("line_separation", 4)
	_testo.add_theme_constant_override("paragraph_separation", 10)
	_finestra.add_child(_testo)
	_finestra.resized.connect(func(): _impagina.call_deferred())
	# Il dado: decine e unita' disegnate come due dadi a dieci facce.
	_dado = PanelContainer.new()
	_dado.add_theme_stylebox_override("panel", Stile.riquadro(Color("2b2118", 0.07), Stile.PERGAMENA_BORDO, 6, 1))
	dentro.add_child(_dado)
	var riga_dado := HBoxContainer.new()
	riga_dado.add_theme_constant_override("separation", 8)
	_dado.add_child(riga_dado)
	_dado_decine = _faccia_dado()
	riga_dado.add_child(_dado_decine)
	_dado_unita = _faccia_dado()
	riga_dado.add_child(_dado_unita)
	var parole := VBoxContainer.new()
	parole.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parole.add_theme_constant_override("separation", 0)
	riga_dado.add_child(parole)
	_dado_esito = Stile.titolo("", 18, Stile.INCHIOSTRO, 200)
	parole.add_child(_dado_esito)
	_dado_testo = Stile.a_capo(Stile.etichetta("", 13, Stile.INCHIOSTRO_TENUE, 200))
	parole.add_child(_dado_testo)
	var sfoglia := HBoxContainer.new()
	dentro.add_child(sfoglia)
	_indietro = _bottone_carta("Indietro")
	_indietro.pressed.connect(func(): _sfoglia(-1))
	sfoglia.add_child(_indietro)
	_conta_pagine = Stile.etichetta("", 13, Stile.INCHIOSTRO_TENUE, 160)
	_conta_pagine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_conta_pagine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfoglia.add_child(_conta_pagine)
	_avanti = _bottone_carta("Avanti")
	_avanti.pressed.connect(func(): _sfoglia(1))
	sfoglia.add_child(_avanti)
	_guida = Stile.etichetta("", 13, Stile.TENUE, 300)
	_guida.clip_text = true
	colonna.add_child(_guida)
	_griglia = GridContainer.new()
	_griglia.columns = 2
	_griglia.add_theme_constant_override("h_separation", 8)
	_griglia.add_theme_constant_override("v_separation", 8)
	_griglia.custom_minimum_size = Vector2(0, 58 * 3 + 16)
	colonna.add_child(_griglia)
	var fondo_riga := HBoxContainer.new()
	fondo_riga.add_theme_constant_override("separation", 8)
	colonna.add_child(fondo_riga)
	_libero = LineEdit.new()
	_libero.custom_minimum_size = Vector2(140, 44)
	_libero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_libero.max_length = 300
	_libero.add_theme_stylebox_override("normal", Stile.riquadro(Stile.SCURO, Stile.BORDO_CHIARO))
	_libero.add_theme_stylebox_override("read_only", Stile.riquadro(Stile.SCURO, Stile.BORDO))
	_libero.add_theme_color_override("font_placeholder_color", Color(Stile.TENUE, 0.7))
	_libero.text_submitted.connect(func(_t): _testo_libero())
	fondo_riga.add_child(_libero)
	_invia = Stile.bottone("Fai", "primario", Vector2(70, 44))
	_invia.pressed.connect(_testo_libero)
	fondo_riga.add_child(_invia)
	_altre = Stile.bottone("Altre azioni", "piatto", Vector2(190, 44))
	_altre.pressed.connect(func(): _pagina_azioni += 1; _aggiorna())
	fondo_riga.add_child(_altre)
	return colonna


func _faccia_dado() -> Label:
	var l: Label = Stile.dattilo("", 26, Stile.PERGAMENA, 50)
	l.custom_minimum_size = Vector2(50, 50)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var faccia: StyleBoxFlat = Stile.riquadro(Color("3b2a1c"), Color("1e140c"), 9, 2)
	faccia.set_content_margin_all(0)
	l.add_theme_stylebox_override("normal", faccia)
	return l


func _bottone_carta(testo: String) -> Button:
	var b := Button.new()
	b.text = testo
	b.custom_minimum_size = Vector2(110, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Stile.TITOLI)
	b.add_theme_font_size_override("font_size", 16)
	var vuoto: StyleBoxFlat = Stile.riquadro(Color(0, 0, 0, 0), Stile.PERGAMENA_BORDO, 6, 1)
	b.add_theme_stylebox_override("normal", vuoto)
	b.add_theme_stylebox_override("hover", Stile.riquadro(Color("2b2118", 0.08), Stile.INCHIOSTRO_TENUE, 6, 1))
	b.add_theme_stylebox_override("pressed", Stile.riquadro(Color("2b2118", 0.15), Stile.INCHIOSTRO_TENUE, 6, 1))
	b.add_theme_stylebox_override("disabled", Stile.riquadro(Color(0, 0, 0, 0), Color(Stile.PERGAMENA_BORDO, 0.4), 6, 1))
	for stato in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(stato, Stile.INCHIOSTRO)
	b.add_theme_color_override("font_disabled_color", Color(Stile.INCHIOSTRO, 0.3))
	return b


# --- Aggiornamento -------------------------------------------------------

func _inv() -> Investigatore:
	return partita.gruppo[attivo]


func _aggiorna() -> void:
	if partita == null:
		return
	# Uno scontro richiesto dall'avventura parte da solo.
	while scontro == null and not partita.scontro_richiesto.is_empty() and partita.finale.is_empty():
		var prima: int = partita.diario.size()
		scontro = Scontro.avvia(partita, partita.scontro_richiesto)
		_bersaglio = ""
		_nuova_pagina(prima)
		if scontro.finito:
			scontro = null
	while scontro == null and inseguimento == null and not partita.inseguimento_richiesto.is_empty() and partita.finale.is_empty():
		var prima_corsa: int = partita.diario.size()
		inseguimento = Inseguimento.avvia(partita, partita.inseguimento_richiesto)
		_nuova_pagina(prima_corsa)
		if inseguimento.finito:
			inseguimento = null
		# Un inseguimento perso puo' far partire uno scontro.
		while scontro == null and not partita.scontro_richiesto.is_empty() and partita.finale.is_empty():
			var prima_s: int = partita.diario.size()
			scontro = Scontro.avvia(partita, partita.scontro_richiesto)
			_bersaglio = ""
			_nuova_pagina(prima_s)
			if scontro.finito:
				scontro = null
	if inseguimento != null and not inseguimento.attesa.is_empty():
		for i in range(partita.gruppo.size()):
			if partita.gruppo[i].nome == inseguimento.attesa["chi"]:
				attivo = i
	if scontro != null and not scontro.attesa.is_empty():
		for i in range(partita.gruppo.size()):
			if partita.gruppo[i].nome == scontro.attesa["chi"]:
				attivo = i
	var inv: Investigatore = _inv()
	var qui: Dictionary = partita.luogo(partita.luogo_di(inv))
	_luogo.text = "Luogo: %s" % qui.get("nome", "")
	var data: String = partita.data_testo()
	_ora.text = "%s, ore %s" % [data.left(1).to_upper() + data.substr(1), partita.ora()] if not data.is_empty() else "Ore %s" % partita.ora()
	_titolo.text = "Scontro, round %d" % scontro.numero_round if scontro != null else qui.get("nome", "")
	_unito.text = "Il gruppo si muove insieme" if gruppo_unito else "Si muove solo chi agisce"
	_unito.visible = partita.gruppo.size() > 1
	_aggiorna_mappa()
	_aggiorna_campo()
	_aggiorna_azioni()
	_aggiorna_libero()
	_aggiorna_scheda()
	_mostra_pagina()
	_salva()


func _immagine(nome: String) -> Texture2D:
	if not _immagini.has(nome):
		var immagine := Image.new()
		_immagini[nome] = null
		if stanza.is_empty() and _pacchetto_locale != null:
			var tex: Texture2D = _pacchetto_locale.immagine(nome)
			_immagini[nome] = tex
		elif not stanza.is_empty():
			# In una stanza le mappe arrivano dal Custode, codificate in base64.
			for id in partita.avventura.get("mappe", {}):
				if partita.avventura["mappe"][id].get("file", "") == nome and _mappe_remote.has(id):
					if _carica_buffer(immagine, Marshalls.base64_to_raw(_mappe_remote[id])):
						_immagini[nome] = ImageTexture.create_from_image(immagine)
			for id in partita.avventura.get("documenti", {}):
				if str(partita.avventura["documenti"][id].get("file", "")) == nome and _documenti_remoti.has(id):
					if _carica_buffer(immagine, Marshalls.base64_to_raw(_documenti_remoti[id])):
						_immagini[nome] = ImageTexture.create_from_image(immagine)
			var volto: String = Pacchetto.chiave_volto(nome)
			if _immagini[nome] == null and _documenti_remoti.has(volto):
				if _carica_buffer(immagine, Marshalls.base64_to_raw(_documenti_remoti[volto])):
					_immagini[nome] = ImageTexture.create_from_image(immagine)
		else:
			var percorso: String = percorso_avventura.get_base_dir().path_join(nome)
			if FileAccess.file_exists(percorso) and immagine.load(ProjectSettings.globalize_path(percorso)) == OK:
				_immagini[nome] = ImageTexture.create_from_image(immagine)
	return _immagini[nome]


## PNG, JPG o WEBP: si prova finche' uno funziona.
static func _carica_buffer(immagine: Image, byte: PackedByteArray) -> bool:
	if byte.size() > 3 and byte[0] == 0x89:
		return immagine.load_png_from_buffer(byte) == OK
	if byte.size() > 3 and byte[0] == 0xFF:
		return immagine.load_jpg_from_buffer(byte) == OK
	return immagine.load_webp_from_buffer(byte) == OK or immagine.load_png_from_buffer(byte) == OK


## I documenti trovati, con la loro immagine (se il modulo ce l'ha).
func _documenti_trovati() -> Array:
	var elenco: Array = []
	for id in partita.documenti:
		var d: Dictionary = partita.avventura.get("documenti", {}).get(id, {})
		var t: Texture2D = _immagine(str(d.get("file", ""))) if d.has("file") else null
		if t != null:
			elenco.append({"id": id, "titolo": str(d.get("titolo", id)), "texture": t})
	return elenco


func _apri_documento(id: String = "") -> void:
	var elenco: Array = _documenti_trovati()
	if elenco.is_empty():
		return
	var da: int = elenco.size() - 1
	for i in range(elenco.size()):
		if elenco[i]["id"] == id:
			da = i
	var visore := VisoreDocumento.new(elenco, da)
	add_child(visore)


func _chiudi_visore() -> void:
	for figlio in get_children():
		if figlio is VisoreDocumento:
			figlio.queue_free()


func _aggiorna_mappa() -> void:
	var inv: Investigatore = _inv()
	var qui: String = partita.luogo_di(inv)
	var zona: String = partita.luogo(qui).get("zona", "")
	var libero: bool = scontro == null and partita.finale.is_empty() and partita.in_sospeso.is_empty() and inv.puo_agire()
	var raggiungibili: Dictionary = {}
	if libero:
		for u in partita.uscite(inv):
			raggiungibili[u["verso"]] = true
	var scelta: Dictionary = {}
	var id_mappa: String = ""
	for id in partita.avventura.get("mappe", {}):
		if partita.avventura["mappe"][id].get("zone", []).has(zona):
			scelta = partita.avventura["mappe"][id]
			id_mappa = id
	var immagine: Texture2D = _immagine(scelta.get("file", "")) if not scelta.is_empty() else null
	_mappa.visible = immagine != null
	_uscite.visible = immagine == null
	_uscite.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if immagine == null:
		# Senza mappa disegnata, le uscite sono un elenco di pulsanti.
		Stile.svuota(_uscite)
		_uscite.add_child(Stile.intestazione("USCITE", 13, Stile.TENUE, 200))
		for id in raggiungibili:
			var va: Button = Stile.bottone(partita.luogo(id).get("nome", id), "normale", Vector2(340, 48))
			var meta: String = id
			va.pressed.connect(func(): _vai(meta))
			_uscite.add_child(va)
		return
	var segnaposti: Array = []
	for id in partita.avventura.get("luoghi", {}):
		var dove: Dictionary = partita.luogo(id).get("mappa", {})
		if not dove.has(id_mappa):
			continue
		if not (id == qui or raggiungibili.has(id) or partita.visitati.has(id)) or not partita.appare(id):
			continue
		# Certi luoghi, come la scialuppa di partenza, si vedono solo finche' ci si e'.
		if partita.luogo(id).get("solo_se_presenti", false) and id != qui:
			continue
		var stato: String = "qui" if id == qui else ("uscita" if raggiungibili.has(id) else "visto")
		segnaposti.append({"id": id, "nome": partita.luogo(id).get("nome", id), "pos": Vector2(dove[id_mappa][0], dove[id_mappa][1]), "stato": stato})
	var pedine: Array = []
	for i in range(partita.gruppo.size()):
		var membro: Investigatore = partita.gruppo[i]
		if not membro.morto:
			pedine.append({"sigla": _sigla(membro.nome), "colore": Stile.PEDINE[i % Stile.PEDINE.size()], "luogo": partita.luogo_di(membro), "volto": _volto_di(membro)})
	_mappa.riempi = bool(scelta.get("riempi", false))
	_mappa.mostra(immagine, segnaposti, pedine, scelta.get("etichette", "sotto"), partita.nebbie(id_mappa))


func _sigla(nome: String) -> String:
	var parole: PackedStringArray = nome.split(" ", false)
	if parole.size() >= 2:
		return (parole[0].left(1) + parole[parole.size() - 1].left(1)).to_upper()
	return nome.left(2).to_upper()


func _aggiorna_azioni() -> void:
	Stile.svuota(_griglia)
	var voci: Array = []
	_avviso("")
	_guida.text = ""
	var inv: Investigatore = _inv()
	if not partita.finale.is_empty():
		# Fase di sviluppo: il tempo libero si puo' passare con un trascorso.
		var conforti: Array = partita.azioni_sviluppo(inv)
		_guida.text = "Fase di sviluppo: %s può cercare conforto in un trascorso." % inv.nome if not conforti.is_empty() else "La partita è finita."
		for c in conforti:
			var voce: String = c["voce"]
			var chi: Investigatore = inv
			voci.append({"titolo": c["titolo"], "sotto": "Tiro Sanità: +1D6 o -1. " + c["sotto"], "tipo": "normale", "fai": func(): _gioca(func(): partita.sostieni(chi, voce))})
		voci.append({"titolo": "Torna al menu", "sotto": "Gli investigatori creati da te tornano nello schedario", "tipo": "primario", "fai": _fine_partita})
	elif scontro != null:
		voci = _voci_scontro()
	elif inseguimento != null:
		voci = _voci_inseguimento()
	elif not partita.in_sospeso.is_empty():
		var sospeso: Dictionary = partita.in_sospeso
		_guida.text = "Tiro fallito. Che cosa fai?"
		if sospeso["forzabile"]:
			voci.append({"titolo": "Forza il tiro", "sotto": "Secondo tentativo: se fallisce, conseguenze", "tipo": "normale", "fai": func(): _gioca(func(): partita.forza_sospeso())})
		if sospeso["fortuna"]:
			voci.append({"titolo": "Spendi %d %s Fortuna" % [sospeso["prova"]["fortuna_necessaria"], "punto" if sospeso["prova"]["fortuna_necessaria"] == 1 else "punti"], "sotto": "Ne hai %d" % partita._trova(sospeso["chi"]).fortuna, "tipo": "normale", "fai": func(): _gioca(func(): partita.fortuna_sospeso())})
		voci.append({"titolo": "Accetta il fallimento", "sotto": "", "tipo": "normale", "fai": func(): _gioca(func(): partita.accetta_sospeso())})
	elif not inv.puo_agire():
		_guida.text = "%s non può agire. Scegli un altro investigatore." % inv.nome
	else:
		_guida.text = "Agisce %s" % inv.nome
		for a in partita.azioni_disponibili(inv):
			var sotto: String = "Nessun tiro"
			if a.has("prova"):
				var abilita: String = partita.migliore_abilita(inv, a["prova"].get("abilita", []))
				sotto = "%s %d" % [abilita, inv.valore(abilita)]
				var difficolta: String = a["prova"].get("difficolta", "normale")
				if difficolta == "arduo":
					sotto += ", successo Arduo"
				elif difficolta == "estremo":
					sotto += ", successo Estremo"
			var id_azione: String = a["id"]
			voci.append({"titolo": a.get("etichetta", id_azione), "sotto": sotto, "tipo": "normale", "fai": func(): _gioca(func(): partita.esegui(id_azione, _inv()))})
	var pagine_azioni: int = maxi(1, ceili(float(voci.size()) / AZIONI_PER_PAGINA))
	_pagina_azioni = _pagina_azioni % pagine_azioni
	for i in range(_pagina_azioni * AZIONI_PER_PAGINA, mini(voci.size(), (_pagina_azioni + 1) * AZIONI_PER_PAGINA)):
		var voce: Dictionary = voci[i]
		var b: Button = Stile.bottone_azione(voce["titolo"], voce["sotto"], voce["tipo"])
		b.pressed.connect(voce["fai"])
		_griglia.add_child(b)
	_altre.visible = pagine_azioni > 1
	_altre.text = "Altre azioni (%d di %d)" % [_pagina_azioni + 1, pagine_azioni]


func _voci_scontro() -> Array:
	var voci: Array = []
	if scontro.attesa.is_empty():
		return voci
	var inv: Investigatore = _inv()
	var opzioni: Array = scontro.opzioni()
	if scontro.attesa["tipo"] == "risposta":
		_guida.text = "%s attacca %s. Come risponde?" % [scontro.attesa["attaccante"], inv.nome]
		for o in opzioni:
			var scelta: Dictionary = o
			if o["risposta"] == Combattimento.SCHIVATA:
				voci.append({"titolo": "Schiva", "sotto": "Schivare %d" % inv.valore("Schivare"), "tipo": "normale", "fai": func(): _combatti(scelta)})
			else:
				var arma: Dictionary = scontro._arma(inv, o["arma"])
				voci.append({"titolo": "Contrattacca: %s" % ("a mani nude" if o["arma"] == "disarmato" else arma.get("nome", o["arma"])), "sotto": "%s %d" % [arma.get("abilita", ""), inv.valore(arma.get("abilita", ""))], "tipo": "normale", "fai": func(): _combatti(scelta)})
		return voci
	var in_piedi: Array = scontro.creature_in_piedi()
	if scontro._creatura(_bersaglio) == null or not scontro._creatura(_bersaglio).puo_agire():
		_bersaglio = in_piedi[0].nome if not in_piedi.is_empty() else ""
	_guida.text = "Tocca a %s. Avversari in piedi: %d" % [inv.nome, in_piedi.size()]
	if in_piedi.size() > 1:
		var bersaglio: Investigatore = scontro._creatura(_bersaglio)
		var stato: String = "ferito" if bersaglio.pf < bersaglio.pf_max else "illeso"
		voci.append({"titolo": "Bersaglio: %s" % _bersaglio, "sotto": "%s. Tocca per cambiare" % stato, "tipo": "piatto", "fai": _cambia_bersaglio})
	# Prima le scelte che servono, poi quelle che non possono far danno.
	# Ogni scelta ha un peso: piu' e' basso, piu' sta in alto.
	var pesate: Array = []
	var bersaglio_ora: Investigatore = scontro._creatura(_bersaglio)
	for o in opzioni:
		var scelta: Dictionary = o
		var titolo: String = ""
		var sotto: String = ""
		var peso: int = 4
		var tipo: String = "normale"
		match o["azione"]:
			"attacca":
				if o["bersaglio"] != _bersaglio:
					continue
				var arma: Dictionary = scontro._arma(inv, o["arma"])
				var nome_arma: String = "a mani nude" if o["arma"] == "disarmato" else arma.get("nome", o["arma"])
				titolo = ("Colpo mirato: %s" if o.get("mirato", false) else "Colpisci: %s") % nome_arma
				var massimo: int = Dadi.massimo(arma.get("danno", "1D3")) + Dadi.massimo(inv.bonus_danno)
				sotto = "%s %d, danno %s" % [arma.get("abilita", ""), inv.valore(arma.get("abilita", "")), _formula(arma.get("danno", "1D3"), inv.bonus_danno)]
				if o.get("mirato", false):
					sotto = "Dado penalità, passa la corazza"
					peso = 5
				elif bersaglio_ora != null and massimo <= bersaglio_ora.armatura:
					sotto = "Non può superare la corazza (%d)" % bersaglio_ora.armatura
					peso = 10
					tipo = "piatto"
			"spara":
				if o["bersaglio"] != _bersaglio:
					continue
				var arma_fuoco: Dictionary = scontro._arma(inv, o["arma"])
				titolo = "Spara %d %s%s" % [o["colpi"], "colpo" if o["colpi"] == 1 else "colpi", " mirati" if o.get("mirato", false) and o["colpi"] > 1 else (" mirato" if o.get("mirato", false) else "")]
				sotto = "%s, %s, %d nel tamburo" % [arma_fuoco.get("nome", o["arma"]), arma_fuoco.get("danno", ""), scontro.colpi_rimasti(inv, o["arma"])]
				if o["colpi"] > 1:
					sotto = "Dado penalità a ogni colpo, %d nel tamburo" % scontro.colpi_rimasti(inv, o["arma"])
				peso = 2 if o["colpi"] == 1 else 7 + o["colpi"]
				if o.get("mirato", false):
					peso += 1
			"libera":
				titolo = "Stacca %s" % o["creatura"]
				sotto = "FOR %d, successo Arduo" % inv.valore("FOR")
				peso = 0
			"esca":
				var esca: Dictionary = scontro.definizione.get("esca", {})
				titolo = "Getta: %s" % esca.get("oggetto", "esca")
				sotto = "Forse è quello che cercano"
				peso = 1
				tipo = "primario"
			"soccorri":
				titolo = "Soccorri %s" % o["bersaglio"]
				sotto = "Primo Soccorso %d" % inv.valore("Primo Soccorso")
				peso = 6
			"incantesimo":
				if o["bersaglio"] != _bersaglio:
					continue
				var inc: Dictionary = partita.incantesimo(o["incantesimo"])
				titolo = "Incantesimo: %s" % o["incantesimo"]
				sotto = "%d PM%s%s" % [int(inc.get("costo_pm", 0)), ", %s SAN" % inc["costo_san"] if inc.has("costo_san") else "", ", POT contro POT" if inc.get("contrastato_pot", false) else ""]
				peso = 3
			"fuggi":
				titolo = "Ritirati: %s" % partita.luogo(scontro.definizione["ritirata"].get("verso", "")).get("nome", "")
				sotto = "DES %d contro la loro" % inv.car("DES")
				peso = 6
			_:
				titolo = "Aspetta"
				peso = 11
				tipo = "piatto"
		pesate.append({"peso": peso, "ritirata": o["azione"] == "fuggi", "voce": {"titolo": titolo, "sotto": sotto, "tipo": tipo, "fai": func(): _combatti(scelta)}})
	pesate.sort_custom(func(x, y): return x["peso"] < y["peso"])
	# La ritirata resta sempre nella prima pagina di scelte.
	var ultimo_posto: int = AZIONI_PER_PAGINA - voci.size() - 1
	for i in range(pesate.size()):
		if pesate[i]["ritirata"] and i > ultimo_posto:
			var ritirata: Dictionary = pesate[i]
			pesate.remove_at(i)
			pesate.insert(maxi(ultimo_posto, 0), ritirata)
			break
	for p in pesate:
		voci.append(p["voce"])
	return voci


func _formula(arma: String, bonus: String) -> String:
	return arma if bonus.is_empty() or bonus == "0" else "%s%s%s" % [arma, "" if bonus.begins_with("-") else "+", bonus]


## L'inseguimento: il percorso dal fondo (in alto) al punto di partenza,
## con i pericoli e chi si trova in ciascun luogo.
func _disegna_inseguimento() -> void:
	_campo.add_child(Stile.titolo(str(inseguimento.definizione.get("nome", "Inseguimento")), 22, Stile.ACCENTO, 300))
	var nota: String = "Arrivare in fondo significa seminarli." if inseguimento.fuga else "Raggiungilo prima che arrivi in fondo."
	_campo.add_child(Stile.a_capo(Stile.etichetta(nota, 13, Stile.TENUE, 240)))
	var fine: int = inseguimento.fine()
	var minimo: int = fine
	for v in inseguimento.partecipanti:
		if not v["fuori"]:
			minimo = mini(minimo, int(v["pos"]))
	# Si vedono al massimo 11 luoghi, a partire da chi e' piu' indietro.
	var cima: int = mini(fine, minimo + 10)
	if cima < fine:
		_campo.add_child(Stile.etichetta("Ancora %d %s fino alla fine" % [fine - cima, "luogo" if fine - cima == 1 else "luoghi"], 13, Stile.TENUE, 220))
	for i in range(cima, minimo - 1, -1):
		var chi: Array = []
		for v in inseguimento.partecipanti:
			if int(v["pos"]) == i and not (v["fuori"] and inseguimento.scappano(v)):
				chi.append(v["chi"].nome + (" (fuori)" if v["fuori"] else ""))
		var luogo: Dictionary = inseguimento.luoghi[i]
		var descr: String = "Fine del percorso" if i == fine else (("%s (%s)" % [luogo["testo"], luogo.get("difficolta", "normale")]) if not luogo.is_empty() else "Libero")
		var riga: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.ACCENTO if not chi.is_empty() else Stile.BORDO)
		var testo: Label = Stile.etichetta("%s%s" % [descr, ("   " + ", ".join(chi)) if not chi.is_empty() else ""], 13, Stile.TESTO if not chi.is_empty() else Stile.TENUE, 220)
		testo.clip_text = true
		riga.add_child(testo)
		_campo.add_child(riga)


## Durante uno scontro la mappa lascia il posto agli avversari e al gruppo.
func _aggiorna_campo() -> void:
	var attivo_scontro: bool = scontro != null or inseguimento != null
	_campo.visible = attivo_scontro
	_cornice_mappa.visible = not attivo_scontro
	for fratello in _cornice_mappa.get_parent().get_children():
		if fratello.has_meta("aiuto_mappa"):
			fratello.visible = not attivo_scontro
	_unito.visible = not attivo_scontro and partita.gruppo.size() > 1
	Stile.svuota(_campo)
	if not attivo_scontro:
		return
	if scontro == null:
		_disegna_inseguimento()
		return
	_campo.add_child(Stile.titolo(scontro.definizione.get("nome", "Scontro"), 22, Stile.ACCENTO, 300))
	_campo.add_child(Stile.intestazione("AVVERSARI", 13, Stile.TENUE, 200))
	for c in scontro.creature:
		_campo.add_child(_scheda_combattente(c, true))
	_campo.add_child(Stile.intestazione("INVESTIGATORI", 13, Stile.TENUE, 200))
	for inv in scontro.investigatori:
		_campo.add_child(_scheda_combattente(inv, false))
	for alleato in scontro.alleati:
		_campo.add_child(_scheda_combattente(alleato, false))
	var riempi := Control.new()
	riempi.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_campo.add_child(riempi)
	var penalita: int = scontro.penalita_di(_inv(), false)
	if penalita > 0:
		_campo.add_child(Stile.a_capo(Stile.etichetta("Le condizioni danno a %s %d %s." % [_inv().nome, mini(penalita, 2), "dado penalità" if penalita == 1 else "dadi penalità"], 13, Stile.ACCENTO, 300)))


func _scheda_combattente(chi: Investigatore, avversario: bool) -> Control:
	var evidenza: bool = (avversario and chi.nome == _bersaglio) or (not avversario and chi == _inv())
	var p: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.ACCENTO if evidenza else Stile.BORDO)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var riga := HBoxContainer.new()
	v.add_child(riga)
	var nome: Label = Stile.etichetta(chi.nome, 15, Stile.TESTO if chi.puo_agire() else Stile.TENUE, 150)
	nome.clip_text = true
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	riga.add_child(nome)
	var stato: String = ""
	if chi.morto:
		stato = "Morto"
	elif chi.morente:
		stato = "Morente"
	elif chi.svenuto or chi.pf <= 0:
		stato = "A terra"
	elif scontro.fuggiti.has(chi.nome):
		stato = "Fuggito"
	elif scontro.avvinghiati.has(chi.nome) or scontro.avvinghiati.values().has(chi.nome):
		stato = "Avvinghiato"
	elif scontro.veleno.get(chi.nome, 0) > 0:
		stato = "Avvelenato"
	elif avversario:
		stato = "Illeso" if chi.pf >= chi.pf_max else "Ferito"
	if not stato.is_empty():
		riga.add_child(Stile.etichetta(stato, 13, Stile.ACCENTO if stato in ["Ferito", "Avvelenato", "Avvinghiato", "Morente"] else Stile.TENUE, 90))
	var barra: ProgressBar = Stile.barra(chi.pf, chi.pf_max, 200)
	barra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(barra)
	var dati: String = "Ferite %d/%d" % [chi.pf, chi.pf_max]
	if avversario and chi.armatura > 0:
		dati += ", corazza %d" % chi.armatura
	v.add_child(Stile.etichetta(dati, 12, Stile.TENUE, 150))
	return p


func _cambia_bersaglio() -> void:
	var in_piedi: Array = scontro.creature_in_piedi()
	for i in range(in_piedi.size()):
		if in_piedi[i].nome == _bersaglio:
			_bersaglio = in_piedi[(i + 1) % in_piedi.size()].nome
			break
	_pagina_azioni = 0
	_aggiorna()


func _aggiorna_scheda() -> void:
	Stile.svuota(_scheda)
	var inv: Investigatore = _inv()
	var schede := GridContainer.new()
	schede.columns = 2
	schede.add_theme_constant_override("h_separation", 6)
	schede.add_theme_constant_override("v_separation", 6)
	_scheda.add_child(schede)
	for i in range(partita.gruppo.size()):
		var linguetta: Button = Stile.bottone(partita.gruppo[i].nome, "primario" if i == attivo else "piatto", Vector2(130, 48))
		linguetta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		linguetta.clip_text = false
		linguetta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		linguetta.add_theme_font_size_override("font_size", 13)
		linguetta.disabled = scontro != null
		var quale: int = i
		linguetta.pressed.connect(func(): attivo = quale; _pagina_azioni = 0; _aggiorna())
		schede.add_child(linguetta)
	var numeri := HBoxContainer.new()
	numeri.add_theme_constant_override("separation", 6)
	_scheda.add_child(numeri)
	var faccia := Volto.new(_volto_di(inv), inv.nome, Stile.PEDINE[attivo % Stile.PEDINE.size()])
	faccia.custom_minimum_size = Vector2(40, 54)
	numeri.add_child(faccia)
	numeri.add_child(_casella("FERITE", "%d/%d" % [inv.pf, inv.pf_max], inv.pf * 2 <= inv.pf_max))
	numeri.add_child(_casella("SANITÀ", "%d/%d" % [inv.san, maxi(inv.san, inv.san_iniziale)], inv.san < inv.san_iniziale))
	numeri.add_child(_casella("FORTUNA", str(inv.fortuna), false))
	var stati: Array = []
	if inv.morto:
		stati.append("Morto")
	elif inv.morente:
		stati.append("Morente")
	elif inv.svenuto:
		stati.append("Svenuto")
	if inv.ferita_grave and not inv.morto:
		stati.append("Ferita Grave")
	if inv.follia_permanente:
		stati.append("Follia permanente")
	elif inv.follia_indefinita:
		stati.append("Follia indefinita")
	elif inv.follia_temporanea:
		stati.append("Follia temporanea")
	if scontro != null and scontro.veleno.get(inv.nome, 0) > 0:
		stati.append("Avvelenato")
	if int(inv.episodio.get("turni", 0)) > 0:
		stati.append("Episodio: %s" % str(inv.episodio.get("nome", "")).to_lower())
	if inv.penalita_follia(partita.minuti) > 0 and int(inv.episodio.get("turni", 0)) == 0:
		stati.append("dado penalità per fobie e manie")
	if not stati.is_empty():
		_scheda.add_child(Stile.a_capo(Stile.etichetta(", ".join(stati), 14, Stile.ACCENTO, 240)))
	_scheda.add_child(Stile.intestazione("ABILITÀ MIGLIORI", 13, Stile.TENUE, 200))
	var nomi: Array = inv.abilita.keys()
	nomi.sort_custom(func(a, b): return inv.valore(a) > inv.valore(b) or (inv.valore(a) == inv.valore(b) and a < b))
	var elenco := VBoxContainer.new()
	elenco.add_theme_constant_override("separation", 3)
	elenco.size_flags_vertical = Control.SIZE_EXPAND_FILL
	elenco.clip_contents = true
	_scheda.add_child(elenco)
	for i in range(mini(8, nomi.size())):
		var rigo: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.BORDO)
		var coppia := HBoxContainer.new()
		rigo.add_child(coppia)
		var nome_abilita: Label = Stile.etichetta(nomi[i], 14, Stile.TESTO, 150)
		nome_abilita.clip_text = true
		nome_abilita.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		coppia.add_child(nome_abilita)
		var valore: Label = Stile.etichetta(str(inv.valore(nomi[i])), 16, Stile.TESTO, 34)
		valore.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		coppia.add_child(valore)
		elenco.add_child(rigo)
	var sopra := HBoxContainer.new()
	sopra.add_theme_constant_override("separation", 6)
	_scheda.add_child(sopra)
	var scheda: Button = Stile.bottone("Scheda", "normale", Vector2(80, 44))
	scheda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scheda.pressed.connect(func(): _mostra_scheda(_inv()))
	sopra.add_child(scheda)
	var gente: Button = Stile.bottone("Personaggi (%d)" % partita.incontrati.size(), "normale", Vector2(100, 44))
	gente.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gente.add_theme_font_size_override("font_size", 14)
	scheda.add_theme_font_size_override("font_size", 14)
	gente.pressed.connect(func(): _mostra_personaggi(0))
	sopra.add_child(gente)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 6)
	_scheda.add_child(tasti)
	var indizi: Button = Stile.bottone("Indizi (%d)" % partita.indizi.size(), "normale", Vector2(120, 48))
	indizi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	indizi.pressed.connect(func(): _apri_elenco("Indizi", _voci_indizi(), 0))
	tasti.add_child(indizi)
	var oggetti: Button = Stile.bottone("Oggetti (%d)" % inv.oggetti.size(), "normale", Vector2(120, 48))
	oggetti.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oggetti.pressed.connect(func(): _apri_elenco("Oggetti di %s" % _inv().nome, _voci_oggetti(), 0))
	tasti.add_child(oggetti)


## Il volto di un investigatore: la sua foto, il ritratto del modulo, o niente.
func _volto_di(inv: Investigatore) -> Texture2D:
	var t: Texture2D = Volto.da_foto(inv.foto)
	if t == null and not inv.ritratto.is_empty():
		t = _immagine(inv.ritratto)
	return t


## I personaggi incontrati, con il volto quando il modulo ce l'ha: sei per pagina.
func _mostra_personaggi(pagina: int) -> void:
	var colonna: VBoxContainer = _apri_velo("Personaggi incontrati")
	var tutti: Array = partita.personaggi()
	var per_pagina: int = 6
	var quante: int = maxi(1, ceili(float(tutti.size()) / per_pagina))
	pagina = clampi(pagina, 0, quante - 1)
	if tutti.is_empty():
		colonna.add_child(Stile.etichetta("Non avete ancora incontrato nessuno di importante.", 16, Stile.TENUE, 400))
	var griglia := GridContainer.new()
	griglia.columns = 2
	griglia.add_theme_constant_override("h_separation", 10)
	griglia.add_theme_constant_override("v_separation", 10)
	colonna.add_child(griglia)
	for i in range(pagina * per_pagina, mini(tutti.size(), (pagina + 1) * per_pagina)):
		var p: Dictionary = tutti[i]
		var riquadro: PanelContainer = Stile.pannello(Stile.SCURO, Stile.BORDO)
		riquadro.custom_minimum_size = Vector2(430, 0)
		var riga := HBoxContainer.new()
		riga.add_theme_constant_override("separation", 12)
		riquadro.add_child(riga)
		var faccia := Volto.new(_immagine(str(p["ritratto"])) if not str(p["ritratto"]).is_empty() else null, p["nome"])
		faccia.custom_minimum_size = Vector2(78, 98)
		faccia.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		riga.add_child(faccia)
		var testi := VBoxContainer.new()
		testi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		testi.add_theme_constant_override("separation", 2)
		riga.add_child(testi)
		testi.add_child(Stile.etichetta(p["nome"], 18, Stile.ACCENTO, 300))
		if not str(p["ruolo"]).is_empty():
			testi.add_child(Stile.etichetta(str(p["ruolo"]), 13, Stile.TENUE, 300))
		var descrizione: Label = Stile.a_capo(Stile.etichetta(str(p["testo"]), 14, Stile.TESTO, 300))
		descrizione.max_lines_visible = 4
		descrizione.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		testi.add_child(descrizione)
		griglia.add_child(riquadro)
		# Toccando il riquadro si legge tutto, con il ritratto grande.
		riquadro.mouse_filter = Control.MOUSE_FILTER_STOP
		riquadro.gui_input.connect(func(e):
			if (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed) or (e is InputEventScreenTouch and not e.pressed):
				_mostra_personaggio(p, pagina))
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	if quante > 1:
		var prima: Button = Stile.bottone("Indietro", "piatto", Vector2(120, 48))
		prima.disabled = pagina == 0
		prima.pressed.connect(func(): _mostra_personaggi(pagina - 1))
		tasti.add_child(prima)
		tasti.add_child(Stile.etichetta("Pagina %d di %d" % [pagina + 1, quante], 13, Stile.TENUE, 120))
		var dopo: Button = Stile.bottone("Avanti", "piatto", Vector2(120, 48))
		dopo.disabled = pagina >= quante - 1
		dopo.pressed.connect(func(): _mostra_personaggi(pagina + 1))
		tasti.add_child(dopo)
	var spazio := Control.new()
	spazio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tasti.add_child(spazio)
	var chiudi: Button = Stile.bottone("Chiudi", "primario", Vector2(140, 48))
	chiudi.pressed.connect(_chiudi_velo)
	tasti.add_child(chiudi)


func _mostra_personaggio(p: Dictionary, pagina: int) -> void:
	var colonna: VBoxContainer = _apri_velo(p["nome"])
	var riga := HBoxContainer.new()
	riga.add_theme_constant_override("separation", 18)
	colonna.add_child(riga)
	var faccia := Volto.new(_immagine(str(p["ritratto"])) if not str(p["ritratto"]).is_empty() else null, p["nome"])
	faccia.custom_minimum_size = Vector2(190, 240)
	faccia.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	riga.add_child(faccia)
	var testi := VBoxContainer.new()
	testi.add_theme_constant_override("separation", 8)
	riga.add_child(testi)
	if not str(p["ruolo"]).is_empty():
		testi.add_child(Stile.etichetta(str(p["ruolo"]), 16, Stile.TENUE, 420))
	var corpo: Label = Stile.a_capo(Stile.etichetta(str(p["testo"]), 17, Stile.TESTO, 460))
	corpo.add_theme_font_override("font", Stile.NARRAZIONE)
	testi.add_child(corpo)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	var indietro: Button = Stile.bottone("Tutti i personaggi", "normale", Vector2(200, 48))
	indietro.pressed.connect(func(): _mostra_personaggi(pagina))
	tasti.add_child(indietro)
	var chiudi: Button = Stile.bottone("Chiudi", "primario", Vector2(140, 48))
	chiudi.pressed.connect(_chiudi_velo)
	tasti.add_child(chiudi)


func _casella(titolo: String, valore: String, in_evidenza: bool) -> Control:
	var p: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.ACCENTO if in_evidenza else Stile.BORDO)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	p.add_child(v)
	var t: Label = Stile.etichetta(titolo, 11, Stile.TENUE, 36)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var n: Label = Stile.etichetta(valore, 20, Stile.ACCENTO if in_evidenza else Stile.TESTO, 36)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	return p


# --- Testo libero con il Custode IA ---------------------------------------

## Il campo libero funziona in una stanza (risponde la postazione del Mac)
## oppure in locale se su questo dispositivo l'IA e' configurata.
func _ia_disponibile() -> bool:
	return not stanza.is_empty() or ia.pronta()


func _aggiorna_libero() -> void:
	var libero_ora: bool = scontro == null and partita.finale.is_empty() and partita.in_sospeso.is_empty() and _inv().puo_agire() and not _in_attesa_ia
	_libero.editable = libero_ora and _ia_disponibile()
	_invia.disabled = not _libero.editable
	if _in_attesa_ia:
		_libero.placeholder_text = "Il Custode sta pensando"
	elif not _ia_disponibile():
		_libero.placeholder_text = "Testo libero: serve il Custode IA (Biblioteca, Custode IA)"
	else:
		_libero.placeholder_text = "Scrivi che cosa fa %s" % _inv().nome


func _testo_libero() -> void:
	var testo: String = _libero.text.strip_edges()
	if testo.is_empty() or not _libero.editable:
		return
	_tastiera.chiudi()
	_in_attesa_ia = true
	_aggiorna_libero()
	var inv: Investigatore = _inv()
	var messaggi: Array = CustodeIA.messaggi(partita, inv, testo)
	var risposta: Dictionary = {}
	var errore: String = ""
	_avviso("Il Custode sta pensando, attendi qualche secondo")
	if ia.pronta():
		# Questo dispositivo ha il modello: risponde da solo, anche in stanza.
		risposta = await ia.chiedi(messaggi)
		errore = ia.ultimo_errore
	elif not stanza.is_empty():
		_avviso("Domanda inviata alla postazione del Custode, attendi la risposta")
		var id: String = await rete.invia_richiesta_ia(stanza, messaggi)
		if id.is_empty():
			errore = "Non riesco a mandare la domanda al Custode (%s)." % rete.ultimo_errore
		else:
			risposta = await rete.attendi_risposta_ia(stanza, id, 90.0)
			errore = "Il Custode IA non ha risposto. Configura un servizio in Biblioteca, Custode IA (anche online, senza Mac), oppure accendi la postazione sul Mac."
	_in_attesa_ia = false
	if partita == null:
		return
	if risposta.is_empty() or risposta.get("tipo", "") == "errore":
		_avviso(str(risposta.get("testo", errore)), true)
		_aggiorna_libero()
		return
	_avviso("")
	_libero.text = ""
	_gioca(func(): TestoLibero.applica(partita, inv, testo, risposta, gruppo_unito))


## Messaggio ben visibile sopra le azioni (attesa o errore dell'IA);
## con testo vuoto la guida torna normale.
func _avviso(testo: String, _errore: bool = false) -> void:
	var acceso: bool = not testo.is_empty()
	_guida.clip_text = not acceso
	_guida.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if acceso else TextServer.AUTOWRAP_OFF
	_guida.add_theme_color_override("font_color", Stile.ACCENTO if acceso else Stile.TENUE)
	_guida.add_theme_font_size_override("font_size", 15 if acceso else 13)
	if acceso:
		_guida.text = testo


func _avvia_postazione() -> void:
	if not ia.postazione or not rete.configurata():
		return
	if await rete.ruolo_custode() == "io":
		ia.servi(rete)


func _pannello_ia(messaggio: String = "") -> void:
	var colonna: VBoxContainer = _apri_velo("Custode IA")
	colonna.add_child(Stile.a_capo(Stile.etichetta("Il Custode IA interpreta il testo libero dei giocatori; dadi, indizi ed esiti restano al gioco. Può girare con Ollama su questo computer oppure con un servizio online e la tua chiave API, salvata solo su questo dispositivo.", 15, Stile.TENUE, 700)))
	var servizio := OptionButton.new()
	servizio.custom_minimum_size = Vector2(400, 44)
	var chiavi: Array = CustodeIA.SERVIZI.keys()
	for k in chiavi:
		servizio.add_item(CustodeIA.SERVIZI[k]["nome"])
	servizio.select(chiavi.find(ia.servizio))
	colonna.add_child(servizio)
	var riga := HBoxContainer.new()
	riga.add_theme_constant_override("separation", 8)
	colonna.add_child(riga)
	riga.add_child(Stile.etichetta("Indirizzo", 14, Stile.TENUE, 90))
	var indirizzo := LineEdit.new()
	indirizzo.text = ia.url
	indirizzo.custom_minimum_size = Vector2(320, 44)
	indirizzo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	riga.add_child(indirizzo)
	var riga_chiave := HBoxContainer.new()
	riga_chiave.add_theme_constant_override("separation", 8)
	colonna.add_child(riga_chiave)
	riga_chiave.add_child(Stile.etichetta("Chiave API", 14, Stile.TENUE, 90))
	var chiave := LineEdit.new()
	chiave.text = ia.chiave
	chiave.secret = true
	chiave.placeholder_text = "Incolla qui la chiave"
	chiave.custom_minimum_size = Vector2(320, 44)
	chiave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	riga_chiave.add_child(chiave)
	var cerca: Button = Stile.bottone("Cerca i modelli", "normale", Vector2(170, 44))
	riga_chiave.add_child(cerca)
	var scelta := OptionButton.new()
	scelta.custom_minimum_size = Vector2(400, 44)
	scelta.add_item(ia.modello if not ia.modello.is_empty() else "Nessun modello scelto")
	if not ia.modello.is_empty():
		scelta.set_item_metadata(0, ia.modello)
	colonna.add_child(scelta)
	var stato: Label = Stile.a_capo(Stile.etichetta(messaggio, 15, Stile.ACCENTO, 700))
	colonna.add_child(stato)
	var postazione := CheckButton.new()
	postazione.text = "Questo dispositivo risponde anche ai giocatori delle stanze (tieni la pagina aperta)"
	postazione.button_pressed = ia.postazione
	postazione.add_theme_font_size_override("font_size", 15)
	colonna.add_child(postazione)
	var aiuto: Label = Stile.a_capo(Stile.etichetta("", 13, Stile.TENUE, 700))
	colonna.add_child(aiuto)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	var prova: Button = Stile.bottone("Prova", "normale", Vector2(140, 48))
	tasti.add_child(prova)
	var salva: Button = Stile.bottone("Salva", "primario", Vector2(140, 48))
	tasti.add_child(salva)
	var chiudi: Button = Stile.bottone("Chiudi", "piatto", Vector2(140, 48))
	chiudi.pressed.connect(_chiudi_velo)
	tasti.add_child(chiudi)
	var mostra := func():
		var k: String = chiavi[servizio.selected]
		riga_chiave.get_child(0).visible = k != "ollama"
		chiave.visible = k != "ollama"
		match k:
			"ollama":
				aiuto.text = "Usa Chrome: Safari non lascia parlare la pagina con Ollama. Avvia Ollama col permesso per questa pagina (file Avvia Ollama per GURPS, oppure nel Terminale  OLLAMA_ORIGINS=\"https://tannoiser2.github.io\" ollama serve)."
			"gemini":
				aiuto.text = "Crea la chiave gratuita su aistudio.google.com (Get API key). Modello consigliato: uno Flash. Funziona da qualsiasi browser, anche su iPad."
			"openai":
				aiuto.text = "OpenRouter: chiave su openrouter.ai, indirizzo https://openrouter.ai/api/v1. OpenAI: indirizzo https://api.openai.com/v1. Con un modello economico costa pochi centesimi a serata."
	# Il modello si legge dalla tendina: le funzioni anonime di GDScript
	# copiano le variabili locali, quindi una lista riassegnata non sarebbe
	# vista dagli altri pulsanti.
	var prendi := func():
		var k: String = chiavi[servizio.selected]
		if k != ia.servizio:
			ia.modello = ""
		ia.servizio = k
		ia.url = indirizzo.text.strip_edges()
		ia.chiave = chiave.text.strip_edges()
		if scelta.selected >= 0 and scelta.get_item_metadata(scelta.selected) != null:
			ia.modello = str(scelta.get_item_metadata(scelta.selected))
	servizio.item_selected.connect(func(_i):
		indirizzo.text = CustodeIA.SERVIZI[chiavi[servizio.selected]]["url"]
		scelta.clear()
		scelta.add_item("Tocca Cerca i modelli")
		stato.text = ""
		mostra.call())
	mostra.call()
	cerca.pressed.connect(func():
		var k: String = chiavi[servizio.selected]
		ia.servizio = k
		ia.url = indirizzo.text.strip_edges()
		ia.chiave = chiave.text.strip_edges()
		stato.text = "Ricerca dei modelli"
		var modelli: Array = await ia.modelli()
		scelta.clear()
		var preferito: int = -1
		for m in modelli:
			scelta.add_item(m)
			scelta.set_item_metadata(scelta.item_count - 1, m)
			if m == ia.modello:
				preferito = scelta.item_count - 1
			elif preferito < 0 and k == "gemini" and m.contains("flash") and not m.contains("lite") and not m.contains("preview") and not m.contains("image") and not m.contains("tts"):
				preferito = scelta.item_count - 1
		if preferito >= 0:
			scelta.select(preferito)
		stato.text = "%d modelli trovati. Scegline uno e tocca Salva." % modelli.size() if not modelli.is_empty() else ia.ultimo_errore)
	salva.pressed.connect(func():
		prendi.call()
		var accendi: bool = postazione.button_pressed and not ia.postazione
		ia.postazione = postazione.button_pressed
		ia.salva()
		if accendi:
			_avvia_postazione()
		stato.text = "Salvato. Modello: %s." % (ia.modello if not ia.modello.is_empty() else "nessuno"))
	prova.pressed.connect(func():
		prendi.call()
		if ia.modello.is_empty():
			stato.text = "Prima tocca Cerca i modelli e scegline uno."
			return
		stato.text = "Domanda di prova al modello, può volerci un minuto"
		var r: Dictionary = await ia.chiedi([{"role": "system", "content": CustodeIA.ISTRUZIONI}, {"role": "user", "content": "LUOGO: Una stanza vuota.\nAZIONI DISPONIBILI:\n- nessuna\nLUOGHI RAGGIUNGIBILI:\n- nessuno\nRICHIESTA DEL GIOCATORE: Mi guardo intorno."}])
		stato.text = ("Risposta: " + str(r.get("testo", JSON.stringify(r)))) if not r.is_empty() else ia.ultimo_errore)


# --- Gioco ---------------------------------------------------------------

func _vai(id: String) -> void:
	_gioca(func(): partita.muovi(_inv(), id, gruppo_unito))


## Esegue una mossa e trasforma le nuove voci del diario in una pagina.
func _voci_inseguimento() -> Array:
	var voci: Array = []
	if inseguimento.attesa.is_empty():
		return voci
	var inv: Investigatore = _inv()
	var v: Dictionary = inseguimento._voce(inv.nome)
	_guida.text = "Inseguimento, round %d: %s ha %d %s di movimento." % [inseguimento.numero_round, inv.nome, int(v.get("azioni", 1)), "azione" if int(v.get("azioni", 1)) == 1 else "azioni"]
	for o in inseguimento.opzioni():
		var scelta: Dictionary = o
		match o["azione"]:
			"corri":
				voci.append({"titolo": "Corri" if inseguimento.fuga else "Insegui", "sotto": "Tutte le azioni per avanzare", "tipo": "primario", "fai": func(): _corri(scelta)})
			"prudenza":
				voci.append({"titolo": "Avanza con prudenza", "sotto": "Un'azione in più per un dado bonus sul pericolo", "tipo": "normale", "fai": func(): _corri(scelta)})
			"affronta":
				voci.append({"titolo": "Fermati e affrontali", "sotto": "Finisce la fuga, comincia lo scontro", "tipo": "normale", "fai": func(): _corri(scelta)})
	return voci


func _corri(scelta: Dictionary) -> void:
	var prima: int = partita.diario.size()
	inseguimento.scegli(scelta)
	if inseguimento.finito:
		inseguimento = null
	_pagina_azioni = 0
	_nuova_pagina(prima)
	_aggiorna()


func _gioca(mossa: Callable) -> void:
	var prima: int = partita.diario.size()
	mossa.call()
	_pagina_azioni = 0
	_nuova_pagina(prima)
	_aggiorna()
	# Un documento appena trovato si apre subito, come un foglio messo in mano.
	# Se ne arrivano piu' d'uno insieme, si apre il primo: gli altri si sfogliano.
	for i in range(prima, partita.diario.size()):
		if partita.diario[i]["tipo"] == "documento":
			_apri_documento(str(partita.diario[i].get("documento", "")))
			break


func _combatti(scelta: Dictionary) -> void:
	var prima: int = partita.diario.size()
	scontro.scegli(scelta)
	if scontro.finito:
		scontro = null
	_pagina_azioni = 0
	_nuova_pagina(prima)
	_aggiorna()


func _fine_partita() -> void:
	_salva_veterani()
	if stanza.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SALVATAGGIO))
		_invia_archivio({"finita": true, "aggiornato": Time.get_unix_time_from_system()})
	stanza = ""
	_mostra_menu()


func _nuova_pagina(da: int) -> void:
	var testo: String = _testo_voci(da)
	if testo.is_empty():
		return
	pagine.append(testo)
	if pagine.size() > 200:
		pagine.pop_front()
	indice_pagina = pagine.size() - 1
	_riga = 0


func _testo_voci(da: int) -> String:
	var righe: Array = []
	_ultimo_tiro = {}
	for i in range(da, partita.diario.size()):
		var v: Dictionary = partita.diario[i]
		var testo: String = _sicuro(str(v["testo"]))
		match v["tipo"]:
			"narrazione", "finale":
				righe.append(testo)
			"spostamento":
				righe.append("[font_size=15][color=#6e5b45]%s[/color][/font_size]" % testo.to_upper())
			"azione":
				righe.append("[i][color=#6e5b45]%s: %s[/color][/i]" % [_sicuro(v.get("chi", "")), testo])
			"indizio":
				var spiegazione: String = _sicuro(partita.avventura.get("indizi", {}).get(v.get("indizio", ""), {}).get("testo", ""))
				righe.append("[b]%s.[/b] %s" % [testo, spiegazione])
			"oggetto":
				righe.append("[i][color=#6e5b45]%s prende: %s[/color][/i]" % [_sicuro(v.get("chi", "")), testo])
			"tiro":
				righe.append(_riga_tecnica("%s. %s" % [_sicuro(v.get("chi", "")), testo]))
				_ultimo_tiro = {"prova": v.get("prova", {}), "testo": "%s. %s" % [v.get("chi", ""), v["testo"]]}
			"sanita":
				righe.append(_riga_tecnica(testo))
				_ultimo_tiro = {"prova": {"tiro": v.get("esito", {}).get("tiro", 0), "riuscito": v.get("esito", {}).get("riuscito", false)}, "testo": v["testo"]}
			"scontro_fine":
				righe.append(_riga_tecnica("Lo scontro finisce: %s." % testo))
			"inseguimento":
				righe.append(testo if not testo.begins_with("Tiro Velocità") else _riga_tecnica(testo))
			"inseguimento_fine":
				righe.append(_riga_tecnica("L'inseguimento finisce: %s." % testo))
			"documento":
				righe.append("[b]Documento: %s.[/b] [i][color=#6e5b45]Si apre per leggerlo; lo ritrovi in Indizi.[/color][/i]" % testo)
			"follia":
				righe.append("[color=#8a2c1c][b]%s[/b][/color]" % testo)
			"cura", "danno":
				righe.append(_riga_tecnica(testo))
			"sviluppo", "incontro":
				righe.append(_riga_tecnica(testo))
			"scontro":
				if v.has("round"):
					# La frase narrativa, poi i fatti di gioco fra parentesi, in piccolo.
					var parentesi: int = testo.rfind(" (")
					if parentesi > 0 and testo.ends_with(")"):
						righe.append("%s %s" % [testo.left(parentesi), _riga_tecnica(testo.substr(parentesi + 1))])
					else:
						righe.append(testo)
			_:
				righe.append(testo)
	return "\n".join(righe)


func _sicuro(testo: String) -> String:
	return testo.replace("[", "[lb]")


func _riga_tecnica(testo: String) -> String:
	return "[font_size=15][color=#6e5b45]%s[/color][/font_size]" % testo


func _mostra_pagina() -> void:
	if pagine.is_empty():
		return
	indice_pagina = clampi(indice_pagina, 0, pagine.size() - 1)
	_testo.text = pagine[indice_pagina]
	var ultima: bool = indice_pagina == pagine.size() - 1
	_dado.visible = ultima and not _ultimo_tiro.is_empty() and _ultimo_tiro.get("prova", {}).has("tiro")
	if _dado.visible:
		var prova: Dictionary = _ultimo_tiro["prova"]
		var numero: int = int(prova["tiro"])
		_dado_decine.text = "%02d" % ((numero / 10) * 10 % 100)
		_dado_unita.text = str(numero % 10)
		var livello: int = int(prova.get("livello", Prove.NORMALE if prova.get("riuscito", false) else Prove.FALLIMENTO))
		_dado_esito.text = Prove.nome_livello(livello) if prova.has("livello") else ("Riuscito" if prova.get("riuscito", false) else "Fallito")
		_dado_esito.add_theme_color_override("font_color", Color("4b7a43") if prova.get("riuscito", false) else Color("a63d2a"))
		_dado_testo.text = _ultimo_tiro["testo"]
	_impagina.call_deferred()


## Divide il testo in pagine che entrano nella finestra, senza tagliare righe.
func _impagina() -> void:
	if _testo == null or pagine.is_empty() or _finestra.size.x <= 0:
		return
	var altezza: float = _finestra.size.y
	# Una pagina che lascerebbe sola una riga o due nella successiva si
	# stringe un poco (fino a 16 punti) invece di far girare pagina per niente.
	for corpo in [19, 18, 17, 16]:
		for chiave in ["normal_font_size", "italics_font_size", "bold_font_size"]:
			_testo.add_theme_font_size_override(chiave, corpo)
		_testo.size = Vector2(_finestra.size.x, 100000)
		_dividi_righe(altezza)
		if _inizi_pagina.size() == 1 or _testo.get_line_count() - _inizi_pagina.back() > 2:
			break
	_riga = clampi(_riga, 0, _inizi_pagina.size() - 1)
	var inizio: float = _testo.get_line_offset(_inizi_pagina[_riga])
	var fine_pagina: float = _testo.get_line_offset(_inizi_pagina[_riga + 1]) if _riga + 1 < _inizi_pagina.size() else _testo.get_content_height()
	_testo.position = Vector2(0, -inizio)
	# Si vede solo la pagina: le righe successive restano fuori dalla finestra.
	_testo.size = Vector2(_finestra.size.x, fine_pagina)
	var altro_sotto: bool = _riga + 1 < _inizi_pagina.size()
	_avanti.text = "Continua" if altro_sotto else "Avanti"
	_avanti.disabled = not altro_sotto and indice_pagina >= pagine.size() - 1
	_indietro.disabled = _riga == 0 and indice_pagina == 0
	_conta_pagine.text = "Pagina %d di %d" % [indice_pagina + 1, pagine.size()]


## Dove comincia ogni pagina. La fine di una riga si misura senza lo spazio
## tra i paragrafi che la segue: quello puo' restare fuori dalla finestra.
func _dividi_righe(altezza: float) -> void:
	var totali: int = _testo.get_line_count()
	var tra_righe: float = float(_testo.get_theme_constant("line_separation"))
	var tra_paragrafi: float = float(_testo.get_theme_constant("paragraph_separation"))
	var testo: String = _testo.get_parsed_text()
	_inizi_pagina = [0]
	for i in range(1, totali):
		var fine: float = _testo.get_content_height()
		if i + 1 < totali:
			# La riga i finisce un paragrafo se la successiva comincia dopo un a capo.
			var inizio_dopo: int = _testo.get_line_range(i + 1).x
			var a_capo: bool = inizio_dopo > 0 and inizio_dopo <= testo.length() and testo[inizio_dopo - 1] == "\n"
			fine = _testo.get_line_offset(i + 1) - tra_righe - (tra_paragrafi if a_capo else 0.0)
		if fine - _testo.get_line_offset(_inizi_pagina.back()) > altezza:
			_inizi_pagina.append(i)


func _sfoglia(verso: int) -> void:
	if verso > 0:
		if _riga + 1 < _inizi_pagina.size():
			_riga += 1
		elif indice_pagina < pagine.size() - 1:
			indice_pagina += 1
			_riga = 0
	else:
		if _riga > 0:
			_riga -= 1
		elif indice_pagina > 0:
			indice_pagina -= 1
			_riga = 0
	_mostra_pagina()


# --- Finestre sovrapposte -------------------------------------------------

# --- Investigatori: schede, creazione, scelta del gruppo -----------------------

## La scheda completa a tutto schermo, sopra la partita.
func _mostra_scheda(inv: Investigatore) -> void:
	_chiudi_velo()
	_velo = Control.new()
	_velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_velo)
	var scuro := ColorRect.new()
	scuro.color = Color(0, 0, 0, 0.8)
	scuro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_velo.add_child(scuro)
	var quadro: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.BORDO_CHIARO)
	var bordo: MarginContainer = Stile.margine(quadro, 12)
	bordo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_velo.add_child(bordo)
	var vista := SchedaVista.new(inv, amb, _volto_di(inv))
	vista.con_chiudi = true
	vista.con_foto = true
	vista.chiudi.connect(func():
		_chiudi_velo()
		if partita != null and _velo == null and is_instance_valid(_scheda):
			_aggiorna())
	vista.foto_cambiata.connect(func(foto): _salva_foto(inv, foto))
	quadro.add_child(Stile.margine(vista, 10))


## La foto nuova resta all'investigatore: nella partita e nello schedario.
func _salva_foto(inv: Investigatore, foto: String) -> void:
	if not inv.id.is_empty():
		var scheda: Dictionary = Schedario.cerca(inv.id)
		if not scheda.is_empty() and not scheda.get("eliminato", false):
			scheda["foto"] = foto
			var salvata: Dictionary = Schedario.salva(scheda)
			if rete.configurata() and not _archivio.is_empty():
				rete.salva_investigatore_archivio(salvata)
	if partita != null and partita.gruppo.has(inv):
		_salva()


func _mostra_creazione(poi: Callable) -> void:
	_chiudi_velo()
	var vista := CreazioneVista.new(amb)
	add_child(vista)
	vista.annulla.connect(func(): vista.queue_free(); poi.call())
	vista.finito.connect(func(scheda):
		vista.queue_free()
		if rete.configurata() and not _archivio.is_empty():
			rete.salva_investigatore_archivio(scheda)
		poi.call())


## Gli investigatori del giocatore, a pagine. Con il collegamento sono gli
## stessi su tutti i suoi dispositivi.
func _mostra_investigatori(pagina: int) -> void:
	var colonna: VBoxContainer = _apri_velo("Investigatori")
	_velo.set_meta("investigatori", pagina)
	var tutti: Array = Schedario.elenco()
	if tutti.is_empty():
		colonna.add_child(Stile.a_capo(Stile.etichetta("Non hai ancora creato investigatori. Crea il primo: caratteristiche, età, professione, abilità e trascorsi, come sul manuale.", 15, Stile.TENUE, 600)))
	var per_pagina: int = 6
	var pagine: int = maxi(1, ceili(float(tutti.size()) / per_pagina))
	pagina = clampi(pagina, 0, pagine - 1)
	for i in range(pagina * per_pagina, mini(tutti.size(), (pagina + 1) * per_pagina)):
		var dati: Dictionary = tutti[i]
		var riga := HBoxContainer.new()
		riga.add_theme_constant_override("separation", 8)
		colonna.add_child(riga)
		var testo: Label = Stile.etichetta(_descrivi_investigatore(dati), 16, Stile.TENUE if dati.get("morto", false) or dati.get("follia_permanente", false) else Stile.TESTO, 300)
		testo.clip_text = true
		testo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		riga.add_child(testo)
		var vedi: Button = Stile.bottone("Scheda", "normale", Vector2(100, 44))
		vedi.pressed.connect(func(): _mostra_scheda(Investigatore.da_dizionario(dati, amb)))
		riga.add_child(vedi)
		var via: Button = Stile.bottone("Elimina", "piatto", Vector2(100, 44))
		var id: String = dati.get("id", "")
		via.pressed.connect(func():
			if via.text == "Conferma":
				var segno: Dictionary = Schedario.elimina(id)
				if rete.configurata() and not _archivio.is_empty():
					rete.salva_investigatore_archivio(segno)
				_mostra_investigatori(pagina)
			else:
				via.text = "Conferma")
		riga.add_child(via)
	var stato: Label = Stile.a_capo(Stile.etichetta("", 14, Stile.TENUE, 600))
	if rete.configurata():
		stato.text = "Gli stessi investigatori su tutti i tuoi dispositivi collegati." if _sincronizzato else "Allineamento con gli altri dispositivi in corso."
	colonna.add_child(stato)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	var nuovo: Button = Stile.bottone("Nuovo investigatore", "primario", Vector2(200, 48))
	nuovo.pressed.connect(func(): _mostra_creazione(func(): _mostra_investigatori(0)))
	tasti.add_child(nuovo)
	if pagine > 1:
		var prima: Button = Stile.bottone("Pagina prima", "piatto", Vector2(130, 48))
		prima.disabled = pagina == 0
		prima.pressed.connect(func(): _mostra_investigatori(pagina - 1))
		tasti.add_child(prima)
		var dopo: Button = Stile.bottone("Pagina dopo", "piatto", Vector2(130, 48))
		dopo.disabled = pagina >= pagine - 1
		dopo.pressed.connect(func(): _mostra_investigatori(pagina + 1))
		tasti.add_child(dopo)
	if rete.configurata():
		var altri: Button = Stile.bottone("Altri dispositivi", "normale", Vector2(170, 48))
		altri.pressed.connect(_collega_archivio)
		tasti.add_child(altri)
	var chiudi: Button = Stile.bottone("Chiudi", "piatto", Vector2(110, 48))
	chiudi.pressed.connect(_chiudi_velo)
	tasti.add_child(chiudi)
	if not _sincronizzato:
		_sincronizza(true)


func _descrivi_investigatore(dati: Dictionary) -> String:
	var testo: String = "%s, %s, %d anni" % [dati.get("nome", ""), dati.get("professione", ""), int(dati.get("eta", 0))]
	var vissute: int = dati.get("avventure", []).size()
	if dati.get("morto", false):
		testo += ", morto"
	elif dati.get("follia_permanente", false):
		testo += ", ricoverato in manicomio"
	elif dati.get("follia_indefinita", false):
		testo += ", follia indefinita"
	if vissute > 0:
		testo += ", %d %s" % [vissute, "avventura" if vissute == 1 else "avventure"]
	return testo


## Collegare iPad e Mac allo stesso archivio: uno mostra il codice,
## l'altro lo scrive.
func _collega_archivio() -> void:
	var colonna: VBoxContainer = _apri_velo("Altri dispositivi")
	colonna.add_child(Stile.etichetta("Creazione del codice", 16, Stile.TENUE, 400))
	var questo: Control = _velo
	var codice: String = await rete.invita_archivio()
	if _velo != questo:
		return
	colonna = _apri_velo("Altri dispositivi")
	if codice.is_empty():
		colonna.add_child(Stile.a_capo(Stile.etichetta("Non riesco a creare il codice. Hai incollato in Firebase le regole nuove?", 16, Stile.ACCENTO, 600)))
	else:
		colonna.add_child(Stile.a_capo(Stile.etichetta("Per avere gli stessi investigatori e la stessa partita su un altro dispositivo, aprilo, vai in Investigatori, tocca Altri dispositivi e scrivi lì questo codice. Vale una volta sola.", 16, Stile.TESTO, 600)))
		colonna.add_child(Stile.titolo("%s %s" % [codice.left(8), codice.right(8)], 40, Stile.ACCENTO, 520))
	colonna.add_child(Stile.a_capo(Stile.etichetta("Oppure, se il codice l'ha mostrato l'altro dispositivo, scrivilo qui: questo dispositivo userà il suo archivio, e gli investigatori creati qui vi si aggiungono.", 15, Stile.TENUE, 600)))
	var campo := LineEdit.new()
	campo.placeholder_text = "Codice dell'altro dispositivo"
	campo.custom_minimum_size = Vector2(520, 52)
	campo.alignment = HORIZONTAL_ALIGNMENT_CENTER
	campo.add_theme_font_size_override("font_size", 22)
	colonna.add_child(campo)
	var errore: Label = Stile.a_capo(Stile.etichetta("", 15, Stile.ACCENTO, 520))
	colonna.add_child(errore)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	var collega: Button = Stile.bottone("Collega questo dispositivo", "primario", Vector2(300, 52))
	collega.pressed.connect(func():
		collega.disabled = true
		if await rete.collega_archivio(campo.text):
			_archivio = await rete.archivio()
			_sincronizzato = false
			_mostra_investigatori(0)
		else:
			errore.text = rete.ultimo_errore
			collega.disabled = false)
	tasti.add_child(collega)
	var indietro: Button = Stile.bottone("Indietro", "piatto", Vector2(140, 52))
	indietro.pressed.connect(func(): _mostra_investigatori(0))
	tasti.add_child(indietro)


## Prima di giocare: chi forma il gruppo? Pregenerati del modulo e
## investigatori creati, da uno a sei.
func _scegli_gruppo(avventura: Dictionary, avvia: Callable, scelti: Array = []) -> void:
	var candidati: Array = []
	for s in avventura.get("investigatori", []):
		candidati.append({"dati": s, "nota": "pregenerato"})
	for s in Schedario.disponibili():
		var vissute: int = s.get("avventure", []).size()
		candidati.append({"dati": s, "nota": "creato da te" if vissute == 0 else "%d %s" % [vissute, "avventura" if vissute == 1 else "avventure"]})
	if scelti.is_empty():
		for k in range(mini(2, avventura.get("investigatori", []).size())):
			scelti.append(k)
	var colonna: VBoxContainer = _apri_velo("Chi gioca? %s" % avventura.get("titolo", ""))
	colonna.add_child(Stile.a_capo(Stile.etichetta("Scegli da uno a sei investigatori: quelli pronti del modulo o quelli che hai creato tu.", 15, Stile.TENUE, 600)))
	var griglia := GridContainer.new()
	griglia.columns = 2
	griglia.add_theme_constant_override("h_separation", 8)
	griglia.add_theme_constant_override("v_separation", 6)
	colonna.add_child(griglia)
	for k in range(mini(candidati.size(), 12)):
		var dati: Dictionary = candidati[k]["dati"]
		var dentro: bool = scelti.has(k)
		var b: Button = Stile.bottone_azione(str(dati.get("nome", "")), "%s, %s" % [dati.get("professione", ""), candidati[k]["nota"]], "primario" if dentro else "normale")
		b.custom_minimum_size = Vector2(340, 58)
		var indice: int = k
		b.pressed.connect(func():
			var nuovi: Array = scelti.duplicate()
			if nuovi.has(indice):
				nuovi.erase(indice)
			elif nuovi.size() < 6:
				nuovi.append(indice)
			_scegli_gruppo(avventura, avvia, nuovi))
		griglia.add_child(b)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	var gioca: Button = Stile.bottone("Gioca con %d" % scelti.size(), "primario", Vector2(180, 52))
	gioca.disabled = scelti.is_empty()
	gioca.pressed.connect(func():
		var dati: Dictionary = avventura.duplicate(true)
		var gruppo: Array = []
		for k in scelti:
			var scelto: Dictionary = candidati[k]["dati"].duplicate(true)
			# Chi e' stato creato porta con se' l'archivio: a fine avventura ci torna.
			if scelto.get("creato", false) and not _archivio.is_empty():
				scelto["archivio"] = _archivio
			gruppo.append(scelto)
		dati["investigatori"] = gruppo
		_chiudi_velo()
		avvia.call(dati))
	tasti.add_child(gioca)
	var crea: Button = Stile.bottone("Crea un investigatore", "normale", Vector2(220, 52))
	crea.pressed.connect(func(): _mostra_creazione(func(): _scegli_gruppo(avventura, avvia, scelti)))
	tasti.add_child(crea)
	var chiudi: Button = Stile.bottone("Annulla", "piatto", Vector2(120, 52))
	chiudi.pressed.connect(_chiudi_velo)
	tasti.add_child(chiudi)


func _chiudi_velo() -> void:
	if _velo != null:
		remove_child(_velo)
		_velo.queue_free()
		_velo = null


func _apri_velo(titolo: String) -> VBoxContainer:
	_chiudi_velo()
	_velo = Control.new()
	_velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_velo)
	var scuro := ColorRect.new()
	scuro.color = Color(0, 0, 0, 0.72)
	scuro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_velo.add_child(scuro)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_velo.add_child(centro)
	var quadro: PanelContainer = Stile.pannello_deco(Stile.PANNELLO)
	quadro.custom_minimum_size = Vector2(760, 0)
	centro.add_child(quadro)
	var colonna := VBoxContainer.new()
	colonna.add_theme_constant_override("separation", 12)
	quadro.add_child(Stile.margine(colonna, 18))
	colonna.add_child(Stile.titolo(titolo, 24, Stile.ACCENTO, 400))
	return colonna


func _voci_indizi() -> Array:
	var voci: Array = []
	for id in partita.indizi:
		var definizione: Dictionary = partita.avventura.get("indizi", {}).get(id, {})
		var chi: String = partita.indizi[id].get("chi", "")
		voci.append({"titolo": definizione.get("titolo", id), "testo": definizione.get("testo", ""), "nota": "Trovato da %s" % chi if not chi.is_empty() else ""})
	voci.reverse()
	return voci


func _voci_oggetti() -> Array:
	var voci: Array = []
	for oggetto in _inv().oggetti:
		var arma: Dictionary = partita.avventura.get("armi", {}).get(oggetto, {})
		voci.append({"titolo": oggetto, "testo": "Arma, danno %s" % arma["danno"] if arma.has("danno") else "", "nota": ""})
	return voci


func _apri_elenco(titolo: String, voci: Array, pagina: int) -> void:
	var colonna: VBoxContainer = _apri_velo(titolo)
	var quante: int = maxi(1, ceili(float(voci.size()) / VOCI_PER_PAGINA))
	pagina = clampi(pagina, 0, quante - 1)
	if voci.is_empty():
		colonna.add_child(Stile.etichetta("Ancora niente.", 16, Stile.TENUE, 300))
	for i in range(pagina * VOCI_PER_PAGINA, mini(voci.size(), (pagina + 1) * VOCI_PER_PAGINA)):
		var riquadro: PanelContainer = Stile.pannello(Stile.SCURO, Stile.BORDO)
		var dentro := VBoxContainer.new()
		riquadro.add_child(dentro)
		dentro.add_child(Stile.a_capo(Stile.etichetta(voci[i]["titolo"], 17, Stile.TESTO, 600)))
		if not str(voci[i]["testo"]).is_empty():
			dentro.add_child(Stile.a_capo(Stile.etichetta(voci[i]["testo"], 15, Stile.TENUE, 600)))
		if not str(voci[i]["nota"]).is_empty():
			dentro.add_child(Stile.etichetta(voci[i]["nota"], 12, Stile.ACCENTO, 300))
		colonna.add_child(riquadro)
	var tasti := HBoxContainer.new()
	tasti.add_theme_constant_override("separation", 8)
	colonna.add_child(tasti)
	if titolo == "Indizi" and partita != null and not _documenti_trovati().is_empty():
		var leggi: Button = Stile.bottone("Documenti (%d)" % _documenti_trovati().size(), "primario", Vector2(160, 48))
		leggi.pressed.connect(func(): _chiudi_velo(); _apri_documento())
		tasti.add_child(leggi)
	if quante > 1:
		var prima: Button = Stile.bottone("Indietro", "piatto", Vector2(120, 48))
		prima.disabled = pagina == 0
		prima.pressed.connect(func(): _apri_elenco(titolo, voci, pagina - 1))
		tasti.add_child(prima)
		var conta: Label = Stile.etichetta("Pagina %d di %d" % [pagina + 1, quante], 13, Stile.TENUE, 140)
		conta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tasti.add_child(conta)
		var dopo: Button = Stile.bottone("Avanti", "piatto", Vector2(120, 48))
		dopo.disabled = pagina >= quante - 1
		dopo.pressed.connect(func(): _apri_elenco(titolo, voci, pagina + 1))
		tasti.add_child(dopo)
	var spazio := Control.new()
	spazio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tasti.add_child(spazio)
	var chiudi: Button = Stile.bottone("Chiudi", "primario", Vector2(140, 48))
	chiudi.pressed.connect(_chiudi_velo)
	tasti.add_child(chiudi)


func _apri_menu() -> void:
	var colonna: VBoxContainer = _apri_velo("Menu")
	var dove: String = "nella stanza %s, online" % stanza if not stanza.is_empty() else "su questo dispositivo"
	colonna.add_child(Stile.a_capo(Stile.etichetta("La partita si salva da sola a ogni mossa, %s." % dove, 15, Stile.TENUE, 500)))
	var esci: Button = Stile.bottone("Torna al menu iniziale", "normale", Vector2(400, 52))
	esci.pressed.connect(func(): stanza = ""; _mostra_menu())
	colonna.add_child(esci)
	var chiudi: Button = Stile.bottone("Continua a giocare", "primario", Vector2(400, 52))
	chiudi.pressed.connect(_chiudi_velo)
	colonna.add_child(chiudi)


# --- Schermate di prova ---------------------------------------------------

## Gioca una sequenza fissa e salva immagini della schermata, per controllare
## l'impaginazione a varie risoluzioni:
##   godot --path . --resolution 1180x820 -- --schermate=/cartella
func _schermate_di_prova(cartella: String) -> void:
	DirAccess.make_dir_recursive_absolute(cartella)
	await _scatta(cartella, "01_menu")
	var percorsi: Array = _avventure_disponibili()
	_nuova_partita(percorsi[0], 7)
	await _scatta(cartella, "02_inizio")
	var passi: Array = ["governa_barca", ">ingresso", "esamina_impronte", ">corridoio", "accendi_luce", ">studio", "guarda_tavolo", "apri_scrittoio"]
	for passo in passi:
		if passo.begins_with(">"):
			_vai(passo.trim_prefix(">"))
		else:
			_gioca(func(): partita.esegui(passo, _inv()))
		if not partita.in_sospeso.is_empty():
			await _scatta(cartella, "03_tiro_fallito_%s" % passo)
			_gioca(func(): partita.accetta_sospeso())
	await _scatta(cartella, "04_esterno" if partita.luogo(partita.luogo_di(_inv())).get("zona", "") == "esterno" else "04_studio")
	_apri_elenco("Indizi", _voci_indizi(), 0)
	await _scatta(cartella, "05_indizi")
	_chiudi_velo()
	attivo = partita.gruppo.size() - 1
	_aggiorna()
	await _scatta(cartella, "06_secondo_investigatore")
	_vai("corridoio")
	_vai("ingresso")
	await _scatta(cartella, "07_isola")
	partita.indizi["punti_deboli"] = {"chi": "", "minuti": 0}
	partita.fatti["attacco"] = true
	_gioca(func(): partita.avanza_tempo(1, _inv()))
	await _scatta(cartella, "08_scontro")
	for giro in range(3):
		if scontro == null:
			break
		var opzioni: Array = scontro.opzioni()
		_combatti(opzioni[0])
	await _scatta(cartella, "09_scontro_avanti")
	get_tree().quit()


## Entra in una stanza del finto Firebase e salva due schermate:
##   godot --path . -- --rete=http://127.0.0.1:9099 --stanza=CODICE --schermate=/cartella
func _schermate_stanza(cartella: String, codice: String) -> void:
	DirAccess.make_dir_recursive_absolute(cartella)
	await rete.diventa_custode()
	_apri_custode()
	for i in range(40):
		await get_tree().process_frame
	await _scatta(cartella, "09b_custode")
	_esito_stanza("K7MPQ2XD", "")
	await _scatta(cartella, "09c_codice")
	_apri_ingresso("")
	await _scatta(cartella, "10_ingresso")
	await _entra_in_stanza(codice, "Stefano")
	await _scatta(cartella, "11_stanza")
	_gioca(func(): partita.esegui("relitto_individuare", _inv()))
	for i in range(30):
		await get_tree().process_frame
	await _scatta(cartella, "12_stanza_dopo_una_mossa")
	get_tree().quit()


## Biblioteca, editor e IA contro il finto Firebase (che fa anche da finto Ollama):
##   godot --path . -- --rete=URL --biblioteca=/percorso/modulo.zip --schermate=/cartella
func _schermate_biblioteca(cartella: String, percorso_zip: String, base: String) -> void:
	DirAccess.make_dir_recursive_absolute(cartella)
	await rete.diventa_custode()
	var byte: PackedByteArray = FileAccess.get_file_as_bytes(percorso_zip)
	var faro: Pacchetto = Pacchetto.leggi(byte)
	await rete.salva_modulo(byte, faro.scheda())
	var cantina: Pacchetto = Pacchetto.da_avventura(_leggi_json("res://prove/dati/avventura_di_prova.json"), {}, {"id": "la_cantina", "titolo": "La cantina", "descrizione": "Una piccola avventura di prova, scritta per provare il motore.", "giocatori": "1-2", "durata": "15 minuti"})
	var zip_cantina: PackedByteArray = cantina.scrivi()
	await rete.salva_modulo(zip_cantina, Pacchetto.leggi(zip_cantina).scheda())
	_mostra_biblioteca()
	for i in range(60):
		await get_tree().process_frame
	await _scatta(cartella, "20_biblioteca")
	_mostra_editor(faro)
	var editor: EditorAvventura = get_children().filter(func(n): return n is EditorAvventura)[0]
	await _scatta(cartella, "21_editor_panoramica")
	for passo in [["luoghi", "studio", "22_editor_luogo"], ["indizi", "spine_sul_corpo", "23_editor_indizio"], ["azioni", "esamina_corpo", "24_editor_azione"], ["collegamenti", "", "25_editor_collegamenti"], ["immagini", "immagini/mappa_isola.png", "26_editor_immagini"], ["controllo", "", "27_editor_controllo"]]:
		editor._sezione = passo[0]
		editor._scelto = passo[1]
		editor._disegna()
		await _scatta(cartella, passo[2])
	_mostra_biblioteca()
	ia.url = base
	_pannello_ia("")
	await _scatta(cartella, "28_ia")
	ia.servizio = "gemini"
	ia.chiave = "finta"
	ia.modello = "gemini-finto-flash"
	_pannello_ia("")
	await _scatta(cartella, "28b_ia_gemini")
	ia.servizio = "ollama"
	ia.chiave = ""
	_chiudi_velo()
	ia.modello = "gemma-finto:latest"
	ia.postazione = true
	ia.servi(rete)
	await _crea_stanza(faro.avventura, faro.mappe_base64(), [], faro.documenti_base64())
	var codice: String = _mie_stanze().back()["codice"]
	await _entra_in_stanza(codice, "Custode")
	_libero.text = "telefono alla guardia costiera"
	await _testo_libero()
	await _scatta(cartella, "29_testo_libero")
	_libero.text = "guardo bene il fondo della barca"
	await _testo_libero()
	await _scatta(cartella, "30_testo_libero_prova")
	_gioca(func(): partita.applica([{"documento": "senza_luce_2"}], _inv()))
	await _scatta(cartella, "31_documento")
	get_tree().quit()


## Nebbia sulla mappa della villa, ripresa con riassunto, fase di sviluppo,
## investigatori condivisi:
##   godot --path . -- --rete=http://127.0.0.1:9099 --sviluppo=casa.zip --schermate=/cartella
func _schermate_sviluppo(cartella: String, percorso_zip: String) -> void:
	DirAccess.make_dir_recursive_absolute(cartella)
	await rete.diventa_custode()
	var casa: Pacchetto = Pacchetto.leggi(FileAccess.get_file_as_bytes(percorso_zip))
	_mostra_editor(casa)
	var editor: EditorAvventura = get_children().filter(func(n): return n is EditorAvventura)[0]
	editor._sezione = "mappe"
	editor._scelto = "villa"
	editor._disegna()
	await _scatta(cartella, "60_editor_nebbia")
	editor._zona = "nascondiglio"
	editor._disegna()
	await _scatta(cartella, "61_editor_zona")
	# Un investigatore creato, con la sua connessione chiave.
	var c := Creazione.new(amb, Dadi.new(11))
	c.tira_caratteristiche()
	c.imposta_eta(31)
	c.scegli_professione("Giornalista")
	c.nome = "Vera Lindqvist"
	c.assegna("Biblioteconomia", 50, false)
	c.assegna("Fotografia", 40, false)
	c.assegna("Psicologia", 30, false)
	c.assegna("Valore di Credito", 20, false)
	c.trascorsi = {"persone": "Il fratello Nils, marinaio", "ideologia": "La verità va stampata", "luoghi": "La redazione del Globe", "chiave": "persone"}
	var vera: Dictionary = Schedario.salva(c.scheda())
	_archivio = await rete.archivio()
	await Archivio.sincronizza(rete, SALVATAGGIO)
	var dati: Dictionary = casa.avventura.duplicate(true)
	vera["archivio"] = _archivio
	dati["investigatori"] = [vera, casa.avventura["investigatori"][0]]
	await _crea_stanza(dati, casa.mappe_base64(), [], casa.documenti_base64())
	var codice: String = _mie_stanze().back()["codice"]
	_chiudi_velo()
	await _entra_in_stanza(codice, "Stefano")
	_chiudi_velo()
	for inv in partita.gruppo:
		partita.posizioni[inv.nome] = "corridoio"
	partita.visitati["corridoio"] = true
	_gioca(func(): partita.applica([{"testo": "La porta si chiude alle vostre spalle. Dalla cantina sale un odore di terra bagnata."}, {"indizio": partita.avventura["indizi"].keys()[3]}]))
	partita.gruppo[0].pf = partita.gruppo[0].pf_max - 4
	_aggiorna()
	await _scatta(cartella, "62_villa_nebbia")
	for inv in partita.gruppo:
		partita.posizioni[inv.nome] = "cantina"
	partita.visitati["cantina"] = true
	_aggiorna()
	for i in range(80):
		await get_tree().process_frame
	await _scatta(cartella, "63_cantina_scoperta")
	# Si riprende la partita: prima "la volta scorsa".
	await _salva_in_stanza()
	await _entra_in_stanza(codice, "Stefano")
	await _scatta(cartella, "64_riassunto")
	_chiudi_velo()
	partita.gruppo[0].spunte = {"Biblioteconomia": true, "Psicologia": true, "Fotografia": true, "Ascoltare": true}
	partita.fatti["corbitt_distrutto"] = true
	_gioca(func(): partita.applica([{"finale": "casa_liberata"}]))
	attivo = 0
	_aggiorna()
	await _scatta(cartella, "65_sviluppo")
	indice_pagina = pagine.size() - 1
	_riga = 999
	_mostra_pagina()
	await _scatta(cartella, "65b_sviluppo_testo")
	_gioca(func(): partita.sostieni(partita.gruppo[0], "persone"))
	await _scatta(cartella, "66_conforto")
	_fine_partita()
	_mostra_investigatori(0)
	for i in range(30):
		await get_tree().process_frame
	await _scatta(cartella, "67_investigatori")
	await _collega_archivio()
	await _scatta(cartella, "68_altri_dispositivi")
	_apri_ingresso("")
	for i in range(30):
		await get_tree().process_frame
	await _scatta(cartella, "69_partite_online")
	get_tree().quit()


## Il primo capitolo dell'Orient Express, a salti nel calendario.
func _schermate_londra(cartella: String, percorso_zip: String) -> void:
	DirAccess.make_dir_recursive_absolute(cartella)
	await rete.diventa_custode()
	var oe: Pacchetto = Pacchetto.leggi(FileAccess.get_file_as_bytes(percorso_zip))
	await _crea_stanza(oe.avventura, oe.mappe_base64(), [], oe.documenti_base64())
	var codice: String = _mie_stanze().back()["codice"]
	_chiudi_velo()
	await _entra_in_stanza(codice, "Stefano")
	await _scatta(cartella, "70_londra_inizio")
	_gioca(func(): partita.esegui("parla_smith", _inv()))
	await _scatta(cartella, "71_londra_documento")
	_chiudi_visore()
	_gioca(func(): partita.esegui("vai_conferenza", _inv()))
	await _scatta(cartella, "72_conferenza")
	_gioca(func(): partita.esegui("aspetta_sabato", _inv()))
	_chiudi_visore()
	await _scatta(cartella, "73_sabato")
	_gioca(func(): partita.esegui("aspetta_sera", _inv()))
	_chiudi_visore()
	for inv in partita.gruppo:
		partita.posizioni[inv.nome] = "cheapside"
	partita.visitati["cheapside"] = true
	_gioca(func(): partita.applica([{"testo": partita.luogo("cheapside")["descrizione"]}]))
	await _scatta(cartella, "74_cheapside")
	_gioca(func(): partita.esegui("ascolta_smith", _inv()))
	await _scatta(cartella, "75_appunti_beddows")
	_chiudi_visore()
	# Una foto per il primo investigatore, il ritratto del modulo per il secondo.
	var prova := Image.create(400, 500, false, Image.FORMAT_RGB8)
	prova.fill(Color("6b4f3a"))
	prova.fill_rect(Rect2i(120, 90, 160, 200), Color("d8b48c"))
	prova.fill_rect(Rect2i(80, 320, 240, 180), Color("2c3a4a"))
	partita.gruppo[0].foto = Volto.prepara_foto(prova.save_png_to_buffer())
	partita.gruppo[1].ritratto = "immagini/png/beddows.jpg"
	_aggiorna()
	await _scatta(cartella, "76_volti")
	_mostra_personaggi(0)
	await _scatta(cartella, "77_personaggi")
	_mostra_personaggio(partita.personaggi()[0], 0)
	await _scatta(cartella, "77b_personaggio")
	_mostra_scheda(partita.gruppo[0])
	await _scatta(cartella, "78_scheda")
	_chiudi_velo()
	# Una pagina che prima lasciava una riga sola nella successiva.
	_gioca(func(): partita.esegui("beddows_attacco", _inv()))
	indice_pagina = pagine.size() - 1
	_riga = 0
	_mostra_pagina()
	await _scatta(cartella, "79_pagina")
	get_tree().quit()


## La creazione guidata, passo per passo:
##   godot --path . -- --creazione --schermate=/cartella
func _schermate_creazione(cartella: String) -> void:
	DirAccess.make_dir_recursive_absolute(cartella)
	var vista := CreazioneVista.new(amb, Dadi.new(11))
	add_child(vista)
	await _scatta(cartella, "40_caratteristiche")
	vista._scelta = "INT"
	vista.c.imposta_eta(47)
	vista._disegna()
	await _scatta(cartella, "41_eta_e_scambio")
	vista.c.a_punti()
	vista._scelta = ""
	vista._disegna()
	await _scatta(cartella, "42_a_punti")
	vista.c.tira_caratteristiche()
	vista.c.imposta_eta(31)
	vista._vai(1)
	vista.c.scegli_professione("Giornalista")
	vista._disegna()
	await _scatta(cartella, "43_professione")
	vista._vai(2)
	vista.c.imposta_scelta(6, 0, "Occultismo")
	vista.c.imposta_scelta(6, 1, "Ascoltare")
	vista.c.assegna("Biblioteconomia", 50, false)
	vista.c.assegna("Psicologia", 40, false)
	vista.c.assegna("Valore di Credito", 15, false)
	vista._disegna()
	await _scatta(cartella, "44_abilita_professione")
	vista._vai(3)
	vista.c.assegna("Schivare", 20, true)
	vista.c.assegna("Lingua (Latino)", 30, true)
	vista._disegna()
	await _scatta(cartella, "45_interessi")
	vista.c.nome = "Livia Serra"
	vista.c.trascorsi = {"descrizione": "Minuta, occhiali tondi, sempre una matita dietro l'orecchio", "ideologia": "La verità va stampata, sempre", "persone": "Il fratello Enzo, tipografo", "luoghi": "La redazione del Corriere", "beni": "La macchina da scrivere di suo padre", "tratti": "Testarda, curiosa"}
	vista.c.oggetti = ["Taccuino", "Macchina fotografica", "Torcia elettrica"]
	vista._vai(4)
	await _scatta(cartella, "46_trascorsi")
	vista._vai(5)
	await _scatta(cartella, "47_riepilogo")
	vista.c.assegna("Storia", 200, false)
	for a in ["Individuare", "Ascoltare", "Persuadere", "Storia", "Occultismo", "Fotografia", "Ammaliare", "Psicologia"]:
		vista.c.assegna(a, 200, false)
	for a in ["Furtività", "Primo Soccorso", "Nuotare", "Guidare Auto", "Saltare", "Scalare", "Armi da Fuoco (Pistola)"]:
		vista.c.assegna(a, 200, true)
	vista._vai(5)
	await _scatta(cartella, "48_riepilogo_pronto")
	vista._prossimo()
	await get_tree().process_frame
	_mostra_investigatori(0)
	await _scatta(cartella, "49_investigatori")
	_scegli_gruppo(_leggi_json("res://prove/dati/avventura_di_prova.json"), func(d): _nuova_partita("res://prove/dati/avventura_di_prova.json", 3, d), [0])
	await _scatta(cartella, "50_chi_gioca")
	var dati: Dictionary = _leggi_json("res://prove/dati/avventura_di_prova.json")
	dati["investigatori"] = [Schedario.elenco().back()]
	_nuova_partita("res://prove/dati/avventura_di_prova.json", 3, dati)
	await _scatta(cartella, "51_in_gioco")
	_mostra_scheda(_inv())
	await _scatta(cartella, "52_scheda")
	_chiudi_velo()
	partita.avventura["creature"]["cane"] = {"nome": "Cane nero", "caratteristiche": {"FOR": 40, "COS": 60, "TAG": 30, "DES": 70, "POT": 30}, "movimento": 9, "pf_max": 6, "abilita": {"Combattere (Rissa)": 40}, "danno": "1D6"}
	partita.avventura["inseguimenti"] = {"cani": {"nome": "I cani del guardiano", "inseguitori": [{"tipo": "cane", "numero": 2}], "lunghezza": 8, "raggiunti": [{"scontro": "branco"}]}}
	partita.avventura["png"] = {"guardia": {"nome": "Il guardiano", "caratteristiche": {"FOR": 60, "COS": 60, "TAG": 60, "DES": 50, "POT": 50}, "abilita": {"Combattere (Rissa)": 50}, "arma": {"nome": "Bastone", "danno": "1D6", "mischia": true}}}
	partita.avventura["scontri"]["branco"] = {"nome": "Cani e ombre", "creature": [{"tipo": "cane", "numero": 2}, {"tipo": "cosa", "numero": 1}], "alleati": ["guardia"]}
	_inv().incantesimi = ["Dominare"]
	partita.applica([{"inseguimento": "cani"}], _inv())
	_aggiorna()
	await _scatta(cartella, "53_inseguimento")
	if inseguimento != null:
		_corri({"azione": "corri"})
	await _scatta(cartella, "54_inseguimento_dopo")
	if inseguimento != null:
		inseguimento.finito = true
		inseguimento = null
	partita.inseguimento_richiesto = ""
	partita.scontro_richiesto = "branco"
	_aggiorna()
	await _scatta(cartella, "55_scontro_misto")
	get_tree().quit()


func _scatta(cartella: String, nome: String) -> void:
	for i in range(4):
		await get_tree().process_frame
	var immagine: Image = get_viewport().get_texture().get_image()
	immagine.save_png(cartella.path_join(nome + ".png"))
