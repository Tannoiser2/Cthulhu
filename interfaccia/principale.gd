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
var _bersaglio: String = ""
var _immagini: Dictionary = {}
var _ultimo_tiro: Dictionary = {}
var rete: Rete
var stanza: String = ""
var _mappe_remote: Dictionary = {}
var _salvataggio_in_corso: bool = false
var _da_salvare: bool = false

var _luogo: Label
var _ora: Label
var _mappa: MappaVista
var _uscite: VBoxContainer
var _titolo: Label
var _testo: Label
var _dado: PanelContainer
var _dado_numero: Label
var _dado_testo: Label
var _indietro: Button
var _avanti: Button
var _conta_pagine: Label
var _guida: Label
var _griglia: GridContainer
var _altre: Button
var _scheda: VBoxContainer
var _unito: Button
var _velo: Control


func _ready() -> void:
	amb = Ambientazione.carica("res://ambientazioni/cthulhu_7e.json")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var fondo := ColorRect.new()
	fondo.color = Stile.FONDO
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	var richiesta: String = ""
	var rete_di_prova: String = ""
	var stanza_di_prova: String = ""
	for argomento in OS.get_cmdline_user_args():
		if argomento.begins_with("--schermate="):
			richiesta = argomento.trim_prefix("--schermate=")
		elif argomento.begins_with("--rete="):
			rete_di_prova = argomento.trim_prefix("--rete=")
		elif argomento.begins_with("--stanza="):
			stanza_di_prova = argomento.trim_prefix("--stanza=")
	if rete_di_prova.is_empty() and OS.has_feature("web"):
		# Per le prove: ?rete=indirizzo punta il gioco a un finto Firebase.
		rete_di_prova = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('rete') || ''", true))
	if rete_di_prova.is_empty():
		rete = Rete.new()
	else:
		rete = Rete.new({"api_key": "prova", "database_url": rete_di_prova, "auth_url": rete_di_prova + "/v1", "token_url": rete_di_prova + "/v1"})
	add_child(rete)
	_mostra_menu()
	if not stanza_di_prova.is_empty():
		_schermate_stanza(richiesta, stanza_di_prova)
	elif not richiesta.is_empty():
		_schermate_di_prova(richiesta)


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
		if (figlio is ColorRect and figlio.get_index() == 0) or figlio == rete:
			continue
		remove_child(figlio)
		figlio.queue_free()
	_velo = null


func _mostra_menu() -> void:
	_pulisci()
	partita = null
	scontro = null
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var colonna := VBoxContainer.new()
	colonna.custom_minimum_size = Vector2(520, 0)
	colonna.add_theme_constant_override("separation", 12)
	centro.add_child(colonna)
	colonna.add_child(Stile.etichetta("GURPS", 44, Stile.ACCENTO, 300))
	colonna.add_child(Stile.a_capo(Stile.etichetta("Gioco di ruolo con Custode digitale. Scegli un'avventura.", 16, Stile.TENUE, 400)))
	if FileAccess.file_exists(SALVATAGGIO):
		var riprendi: Button = Stile.bottone("Riprendi la partita salvata", "primario", Vector2(520, 56))
		riprendi.pressed.connect(_riprendi)
		colonna.add_child(riprendi)
	var online: Button = Stile.bottone("Entra in una stanza online", "normale", Vector2(520, 56))
	online.pressed.connect(func(): _apri_ingresso(""))
	colonna.add_child(online)
	var custode: Button = Stile.bottone("Apri una stanza (Custode)", "normale", Vector2(520, 56))
	custode.pressed.connect(_apri_custode)
	colonna.add_child(custode)
	for percorso in _avventure_disponibili():
		var dati: Dictionary = _leggi_json(percorso)
		if dati.is_empty():
			continue
		var scelta: Button = Stile.bottone(dati.get("titolo", percorso), "normale", Vector2(520, 56))
		var da_avviare: String = percorso
		scelta.pressed.connect(func(): _nuova_partita(da_avviare, -1))
		colonna.add_child(scelta)


func _nuova_partita(percorso: String, seme: int) -> void:
	stanza = ""
	percorso_avventura = percorso
	_avvia(_leggi_json(percorso), seme)


func _avvia(dati: Dictionary, seme: int) -> void:
	_immagini = {}
	var dadi := Dadi.new(seme)
	var gruppo: Array = []
	for scheda in dati.get("investigatori", []):
		var copia: Dictionary = scheda.duplicate(true)
		# Fortuna: 3D6 per 5, tirata all'inizio.
		copia["fortuna"] = (dadi.d(6) + dadi.d(6) + dadi.d(6)) * 5
		gruppo.append(Investigatore.crea(copia, amb))
	if gruppo.is_empty():
		for nome in ["Ada", "Bruno"]:
			gruppo.append(Investigatore.crea({"nome": nome, "caratteristiche": {"FOR": 60, "COS": 55, "TAG": 60, "DES": 60, "FAS": 50, "INT": 65, "POT": 60, "IST": 70}, "fortuna": 50, "oggetti": ["Torcia", "Randello"],
				"abilita": {"Individuare": 55, "Combattere (Rissa)": 50, "Schivare": 40, "Primo Soccorso": 45, "Ascoltare": 40, "Seguire Tracce": 30}}, amb))
	partita = Partita.nuova(dati, amb, gruppo, dadi)
	attivo = 0
	pagine = [_testo_voci(0)]
	indice_pagina = 0
	_riga = 0
	_mostra_gioco()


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
	attivo = clampi(int(salvato.get("attivo", 0)), 0, partita.gruppo.size() - 1)
	pagine = salvato.get("pagine", [])
	if pagine.is_empty():
		pagine = [_testo_voci(0)]
	indice_pagina = pagine.size() - 1
	_riga = 0
	_mostra_gioco()


func _salva() -> void:
	if partita == null:
		return
	if not stanza.is_empty():
		_salva_in_stanza()
		return
	var file := FileAccess.open(SALVATAGGIO, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"percorso": percorso_avventura, "partita": partita.in_dizionario(), "attivo": attivo, "pagine": pagine}))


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
## Sul web un selettore di file si apre solo se il tocco arriva a un vero
## elemento della pagina. Percio' sopra il pulsante disegnato dal gioco si
## posa un campo file invisibile, della stessa misura.
const POSA_CAMPO := """
(function (x, y, w, h) {
	var tela = document.querySelector('canvas');
	var r = tela.getBoundingClientRect();
	var campo = document.getElementById('gurps-file');
	if (!campo) {
		campo = document.createElement('input');
		campo.id = 'gurps-file';
		campo.type = 'file';
		campo.multiple = true;
		campo.accept = '.json,.png';
		campo.style.position = 'fixed';
		campo.style.opacity = '0';
		campo.style.zIndex = '10';
		campo.style.cursor = 'pointer';
		window.gurpsFile = null;
		campo.onchange = async function () {
			var esito = [];
			for (const f of campo.files) {
				const u = new Uint8Array(await f.arrayBuffer());
				let testo = '';
				for (let k = 0; k < u.length; k += 0x8000) {
					testo += String.fromCharCode.apply(null, u.subarray(k, k + 0x8000));
				}
				esito.push({ nome: f.name, dati: btoa(testo) });
			}
			window.gurpsFile = JSON.stringify(esito);
		};
		document.body.appendChild(campo);
	}
	campo.style.left = (r.left + x * r.width) + 'px';
	campo.style.top = (r.top + y * r.height) + 'px';
	campo.style.width = (w * r.width) + 'px';
	campo.style.height = (h * r.height) + 'px';
})(%f, %f, %f, %f);
"""
const TOGLI_CAMPO := "var c = document.getElementById('gurps-file'); if (c) { c.remove(); } window.gurpsFile = null;"


func _mie_stanze() -> Array:
	var letto: Variant = JSON.parse_string(FileAccess.get_file_as_string(MIE_STANZE)) if FileAccess.file_exists(MIE_STANZE) else null
	return letto if typeof(letto) == TYPE_ARRAY else []


func _scrivi_mie_stanze(elenco: Array) -> void:
	var file := FileAccess.open(MIE_STANZE, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(elenco))


func _apri_custode() -> void:
	var colonna: VBoxContainer = _apri_velo("Apri una stanza")
	if not rete.configurata():
		colonna.add_child(Stile.a_capo(Stile.etichetta("Il collegamento online non è configurato in questa versione.", 16, Stile.TENUE, 600)))
		_tasto_chiudi(colonna)
		return
	colonna.add_child(Stile.etichetta("Collegamento in corso", 16, Stile.TENUE, 400))
	var questo: Control = _velo
	var ruolo: String = await rete.ruolo_custode()
	if _velo != questo:
		return
	colonna = _apri_velo("Apri una stanza")
	match ruolo:
		"errore":
			colonna.add_child(Stile.a_capo(Stile.etichetta(rete.ultimo_errore if not rete.ultimo_errore.is_empty() else "Collegamento non riuscito.", 16, Stile.ACCENTO, 600)))
		"altro":
			colonna.add_child(Stile.a_capo(Stile.etichetta("Il Custode è un altro dispositivo: le stanze si aprono da lì. Qui puoi entrare con il codice.", 16, Stile.TENUE, 600)))
		"nessuno":
			colonna.add_child(Stile.a_capo(Stile.etichetta("Nessun dispositivo è ancora il Custode. Il Custode è l'unico che può aprire stanze e caricare avventure. Si sceglie una volta sola: fallo dal dispositivo dove tieni i file delle avventure.", 16, Stile.TESTO, 600)))
			var divento: Button = Stile.bottone("Questo dispositivo diventa il Custode", "primario", Vector2(520, 56))
			divento.pressed.connect(func():
				divento.disabled = true
				await rete.diventa_custode()
				_apri_custode())
			colonna.add_child(divento)
		"io":
			_pannello_custode(colonna)
	_tasto_chiudi(colonna)


func _tasto_chiudi(colonna: VBoxContainer) -> void:
	var chiudi: Button = Stile.bottone("Chiudi", "piatto", Vector2(160, 48))
	chiudi.pressed.connect(_chiudi_velo)
	colonna.add_child(chiudi)


func _pannello_custode(colonna: VBoxContainer) -> void:
	colonna.add_child(Stile.a_capo(Stile.etichetta("Scegli l'avventura da caricare nella stanza. Riceverai un codice da dare ai giocatori.", 15, Stile.TENUE, 600)))
	if OS.has_feature("web"):
		var scegli: Button = Stile.bottone("Scegli i file: avventura.json e le mappe", "primario", Vector2(520, 52))
		colonna.add_child(scegli)
		_attendi_file(scegli)
	for percorso in _avventure_disponibili():
		var dati: Dictionary = _leggi_json(percorso)
		if dati.is_empty():
			continue
		var apri: Button = Stile.bottone("Apri con: %s" % dati.get("titolo", percorso), "normale", Vector2(520, 48))
		var scelto: String = percorso
		apri.pressed.connect(func(): _apri_stanza_locale(scelto))
		colonna.add_child(apri)
	var mie: Array = _mie_stanze()
	if not mie.is_empty():
		colonna.add_child(Stile.etichetta("LE TUE STANZE", 12, Stile.TENUE, 300))
	for i in range(maxi(0, mie.size() - 3), mie.size()):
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
			_apri_custode())
		riga.add_child(elimina)


## Apre una stanza con un'avventura che sta su questo computer.
func _apri_stanza_locale(percorso: String) -> void:
	var dati: Dictionary = _leggi_json(percorso)
	var mappe: Dictionary = {}
	for id in dati.get("mappe", {}):
		var file_mappa: String = percorso.get_base_dir().path_join(dati["mappe"][id].get("file", ""))
		if FileAccess.file_exists(file_mappa):
			mappe[id] = Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(file_mappa))
	_crea_stanza(dati, mappe)


## Sul web: tiene il campo file sopra il pulsante finche' la finestra e'
## aperta, e quando arrivano i file apre la stanza.
func _attendi_file(pulsante: Button) -> void:
	var questo: Control = _velo
	var scelti: String = ""
	JavaScriptBridge.eval(TOGLI_CAMPO, true)
	while _velo == questo and is_instance_valid(pulsante) and scelti.is_empty():
		var vista: Vector2 = get_viewport().get_visible_rect().size
		var r: Rect2 = pulsante.get_global_rect()
		JavaScriptBridge.eval(POSA_CAMPO % [r.position.x / vista.x, r.position.y / vista.y, r.size.x / vista.x, r.size.y / vista.y], true)
		await get_tree().create_timer(0.3).timeout
		var letto: Variant = JavaScriptBridge.eval("window.gurpsFile || ''", true)
		scelti = str(letto) if letto != null else ""
	JavaScriptBridge.eval(TOGLI_CAMPO, true)
	if _velo != questo or scelti.is_empty():
		return
	var elenco: Variant = JSON.parse_string(scelti)
	var dati: Dictionary = {}
	var immagini: Dictionary = {}
	for voce in (elenco if typeof(elenco) == TYPE_ARRAY else []):
		if str(voce["nome"]).to_lower().ends_with(".json"):
			var letto_json: Variant = JSON.parse_string(Marshalls.base64_to_raw(voce["dati"]).get_string_from_utf8())
			if typeof(letto_json) == TYPE_DICTIONARY and letto_json.has("luoghi"):
				dati = letto_json
		else:
			immagini[voce["nome"]] = voce["dati"]
	if dati.is_empty():
		_esito_stanza("", "Tra i file scelti non c'è un'avventura valida.")
		return
	var mappe: Dictionary = {}
	var mancanti: Array = []
	for id in dati.get("mappe", {}):
		var nome_file: String = dati["mappe"][id].get("file", "")
		if immagini.has(nome_file):
			mappe[id] = immagini[nome_file]
		else:
			mancanti.append(nome_file)
	_crea_stanza(dati, mappe, mancanti)


func _crea_stanza(dati: Dictionary, mappe: Dictionary, mancanti: Array = []) -> void:
	var colonna: VBoxContainer = _apri_velo("Apri una stanza")
	colonna.add_child(Stile.etichetta("Caricamento dell'avventura in corso", 16, Stile.TENUE, 400))
	var codice: String = await rete.apri_stanza(dati, mappe)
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
	var entra: Button = Stile.bottone("Entra", "primario", Vector2(200, 52))
	entra.disabled = not rete.configurata()
	entra.pressed.connect(func():
		entra.disabled = true
		avviso.text = "Collegamento in corso"
		_entra_in_stanza(codice.text, nome.text if not nome.text.strip_edges().is_empty() else "Giocatore"))
	tasti.add_child(entra)


func _entra_in_stanza(codice: String, nome: String) -> void:
	var r: Dictionary = await rete.entra(codice, nome)
	if not r["ok"]:
		_apri_ingresso(rete.ultimo_errore)
		return
	stanza = r["codice"]
	percorso_avventura = ""
	_mappe_remote = r["mappe"]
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
	riga.add_child(Stile.etichetta(partita.avventura.get("titolo", "GURPS"), 20, Stile.ACCENTO, 240))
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
	colonna.add_child(Stile.a_capo(Stile.etichetta("Tocca un luogo per andarci. Un dito sposta la mappa, due la ingrandiscono.", 13, Stile.TENUE, 360)))
	return colonna


func _colonna_centro() -> Control:
	var colonna := VBoxContainer.new()
	colonna.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	colonna.custom_minimum_size = Vector2(400, 0)
	colonna.add_theme_constant_override("separation", 10)
	var cornice: PanelContainer = Stile.pannello()
	cornice.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonna.add_child(cornice)
	var dentro := VBoxContainer.new()
	dentro.add_theme_constant_override("separation", 10)
	cornice.add_child(Stile.margine(dentro, 10))
	_titolo = Stile.etichetta("", 21, Stile.TESTO, 300)
	_titolo.clip_text = true
	dentro.add_child(_titolo)
	# Il testo sta in un contenitore che non cresce: quello che non entra si sfoglia.
	var finestra := Control.new()
	finestra.clip_contents = true
	finestra.size_flags_vertical = Control.SIZE_EXPAND_FILL
	finestra.custom_minimum_size = Vector2(300, 120)
	dentro.add_child(finestra)
	_testo = Stile.etichetta("", 17, Stile.TESTO, 300)
	_testo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_testo.add_theme_constant_override("line_spacing", 5)
	_testo.set_anchors_preset(Control.PRESET_FULL_RECT)
	finestra.add_child(_testo)
	finestra.resized.connect(_impagina)
	_dado = Stile.pannello(Color("0f171a"), Color("3a4b52"))
	dentro.add_child(_dado)
	var riga_dado := HBoxContainer.new()
	riga_dado.add_theme_constant_override("separation", 14)
	_dado.add_child(riga_dado)
	_dado_numero = Stile.etichetta("", 24, Stile.ACCENTO, 56)
	_dado_numero.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	riga_dado.add_child(_dado_numero)
	_dado_testo = Stile.a_capo(Stile.etichetta("", 14, Stile.TESTO, 240))
	riga_dado.add_child(_dado_testo)
	var sfoglia := HBoxContainer.new()
	dentro.add_child(sfoglia)
	_indietro = Stile.bottone("Indietro", "piatto", Vector2(110, 44))
	_indietro.pressed.connect(func(): _sfoglia(-1))
	sfoglia.add_child(_indietro)
	_conta_pagine = Stile.etichetta("", 13, Stile.TENUE, 160)
	_conta_pagine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_conta_pagine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfoglia.add_child(_conta_pagine)
	_avanti = Stile.bottone("Avanti", "piatto", Vector2(110, 44))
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
	var libero := LineEdit.new()
	libero.placeholder_text = "Testo libero: con il Custode"
	libero.editable = false
	libero.custom_minimum_size = Vector2(200, 44)
	libero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	libero.add_theme_stylebox_override("read_only", Stile.riquadro(Stile.SCURO, Stile.BORDO))
	libero.add_theme_color_override("font_placeholder_color", Color(Stile.TENUE, 0.7))
	fondo_riga.add_child(libero)
	_altre = Stile.bottone("Altre azioni", "piatto", Vector2(190, 44))
	_altre.pressed.connect(func(): _pagina_azioni += 1; _aggiorna())
	fondo_riga.add_child(_altre)
	return colonna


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
	if scontro != null and not scontro.attesa.is_empty():
		for i in range(partita.gruppo.size()):
			if partita.gruppo[i].nome == scontro.attesa["chi"]:
				attivo = i
	var inv: Investigatore = _inv()
	var qui: Dictionary = partita.luogo(partita.luogo_di(inv))
	_luogo.text = "Luogo: %s" % qui.get("nome", "")
	_ora.text = "Ore %s" % partita.ora()
	_titolo.text = "Scontro, round %d" % scontro.numero_round if scontro != null else qui.get("nome", "")
	_unito.text = "Il gruppo si muove insieme" if gruppo_unito else "Si muove solo chi agisce"
	_unito.visible = partita.gruppo.size() > 1
	_aggiorna_mappa()
	_aggiorna_azioni()
	_aggiorna_scheda()
	_mostra_pagina()
	_salva()


func _immagine(nome: String) -> Texture2D:
	if not _immagini.has(nome):
		var immagine := Image.new()
		_immagini[nome] = null
		if not stanza.is_empty():
			# In una stanza le mappe arrivano dal Custode, codificate in base64.
			for id in partita.avventura.get("mappe", {}):
				if partita.avventura["mappe"][id].get("file", "") == nome and _mappe_remote.has(id):
					if immagine.load_png_from_buffer(Marshalls.base64_to_raw(_mappe_remote[id])) == OK:
						_immagini[nome] = ImageTexture.create_from_image(immagine)
		else:
			var percorso: String = percorso_avventura.get_base_dir().path_join(nome)
			if FileAccess.file_exists(percorso) and immagine.load(ProjectSettings.globalize_path(percorso)) == OK:
				_immagini[nome] = ImageTexture.create_from_image(immagine)
	return _immagini[nome]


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
		_uscite.add_child(Stile.etichetta("USCITE", 12, Stile.TENUE, 200))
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
		if not (id == qui or raggiungibili.has(id) or partita.visitati.has(id)):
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
			pedine.append({"sigla": _sigla(membro.nome), "colore": Stile.PEDINE[i % Stile.PEDINE.size()], "luogo": partita.luogo_di(membro)})
	_mappa.mostra(immagine, segnaposti, pedine, scelta.get("etichette", "sotto"))


func _sigla(nome: String) -> String:
	var parole: PackedStringArray = nome.split(" ", false)
	if parole.size() >= 2:
		return (parole[0].left(1) + parole[parole.size() - 1].left(1)).to_upper()
	return nome.left(2).to_upper()


func _aggiorna_azioni() -> void:
	Stile.svuota(_griglia)
	var voci: Array = []
	_guida.text = ""
	var inv: Investigatore = _inv()
	if not partita.finale.is_empty():
		_guida.text = "La partita è finita."
		voci.append({"titolo": "Torna al menu", "sotto": "", "tipo": "primario", "fai": _fine_partita})
	elif scontro != null:
		voci = _voci_scontro()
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
	for o in opzioni:
		var scelta: Dictionary = o
		var titolo: String = ""
		var sotto: String = ""
		match o["azione"]:
			"attacca":
				if o["bersaglio"] != _bersaglio:
					continue
				var arma: Dictionary = scontro._arma(inv, o["arma"])
				var nome_arma: String = "a mani nude" if o["arma"] == "disarmato" else arma.get("nome", o["arma"])
				titolo = ("Colpo mirato: %s" if o.get("mirato", false) else "Colpisci: %s") % nome_arma
				sotto = "%s %d" % [arma.get("abilita", ""), inv.valore(arma.get("abilita", ""))]
				if o.get("mirato", false):
					sotto = "Dado penalità, ignora l'armatura"
			"spara":
				if o["bersaglio"] != _bersaglio:
					continue
				var arma_fuoco: Dictionary = scontro._arma(inv, o["arma"])
				titolo = "Spara %d %s%s" % [o["colpi"], "colpo" if o["colpi"] == 1 else "colpi", " mirati" if o.get("mirato", false) and o["colpi"] > 1 else (" mirato" if o.get("mirato", false) else "")]
				sotto = "%s, %d nel tamburo" % [arma_fuoco.get("nome", o["arma"]), scontro.colpi_rimasti(inv, o["arma"])]
			"libera":
				titolo = "Stacca %s" % o["creatura"]
				sotto = "FOR %d, successo Arduo" % inv.valore("FOR")
			"soccorri":
				titolo = "Soccorri %s" % o["bersaglio"]
				sotto = "Primo Soccorso %d" % inv.valore("Primo Soccorso")
			"fuggi":
				titolo = "Ritirati"
				sotto = "DES %d contro la loro" % inv.car("DES")
			_:
				titolo = "Aspetta"
		voci.append({"titolo": titolo, "sotto": sotto, "tipo": "normale", "fai": func(): _combatti(scelta)})
	return voci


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
	numeri.add_child(_casella("FERITE", "%d/%d" % [inv.pf, inv.pf_max], inv.pf * 2 <= inv.pf_max))
	numeri.add_child(_casella("SANITÀ", "%d/%d" % [inv.san, inv.san_iniziale], inv.san < inv.san_iniziale))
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
	if not stati.is_empty():
		_scheda.add_child(Stile.a_capo(Stile.etichetta(", ".join(stati), 14, Stile.ACCENTO, 240)))
	_scheda.add_child(Stile.etichetta("ABILITÀ MIGLIORI", 12, Stile.TENUE, 200))
	var nomi: Array = inv.abilita.keys()
	nomi.sort_custom(func(a, b): return inv.valore(a) > inv.valore(b) or (inv.valore(a) == inv.valore(b) and a < b))
	var elenco := VBoxContainer.new()
	elenco.add_theme_constant_override("separation", 3)
	elenco.size_flags_vertical = Control.SIZE_EXPAND_FILL
	elenco.clip_contents = true
	_scheda.add_child(elenco)
	for i in range(mini(9, nomi.size())):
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


func _casella(titolo: String, valore: String, in_evidenza: bool) -> Control:
	var p: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.ACCENTO if in_evidenza else Stile.BORDO)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	p.add_child(v)
	var t: Label = Stile.etichetta(titolo, 11, Stile.TENUE, 60)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var n: Label = Stile.etichetta(valore, 20, Stile.ACCENTO if in_evidenza else Stile.TESTO, 60)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	return p


# --- Gioco ---------------------------------------------------------------

func _vai(id: String) -> void:
	_gioca(func(): partita.muovi(_inv(), id, gruppo_unito))


## Esegue una mossa e trasforma le nuove voci del diario in una pagina.
func _gioca(mossa: Callable) -> void:
	var prima: int = partita.diario.size()
	mossa.call()
	_pagina_azioni = 0
	_nuova_pagina(prima)
	_aggiorna()


func _combatti(scelta: Dictionary) -> void:
	var prima: int = partita.diario.size()
	scontro.scegli(scelta)
	if scontro.finito:
		scontro = null
	_pagina_azioni = 0
	_nuova_pagina(prima)
	_aggiorna()


func _fine_partita() -> void:
	if stanza.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SALVATAGGIO))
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
		match v["tipo"]:
			"narrazione", "finale":
				righe.append(v["testo"])
			"spostamento":
				righe.append(str(v["testo"]).to_upper())
			"azione":
				righe.append("%s: %s" % [v.get("chi", ""), v["testo"]])
			"indizio":
				righe.append("Indizio. %s: %s" % [v["testo"], v.get("testo_indizio", partita.avventura.get("indizi", {}).get(v.get("indizio", ""), {}).get("testo", ""))])
			"oggetto":
				righe.append("%s prende: %s" % [v.get("chi", ""), v["testo"]])
			"tiro":
				righe.append("%s. %s" % [v.get("chi", ""), v["testo"]])
				_ultimo_tiro = {"numero": str(v.get("prova", {}).get("tiro", "")), "testo": "%s. %s" % [v.get("chi", ""), v["testo"]]}
			"sanita":
				righe.append(v["testo"])
				_ultimo_tiro = {"numero": str(v.get("esito", {}).get("tiro", "")), "testo": v["testo"]}
			"scontro_fine":
				righe.append("Lo scontro finisce: %s." % v["testo"])
			"scontro":
				if v.has("round"):
					righe.append(v["testo"])
			_:
				righe.append(v["testo"])
	return "\n".join(righe)


func _mostra_pagina() -> void:
	if pagine.is_empty():
		return
	indice_pagina = clampi(indice_pagina, 0, pagine.size() - 1)
	_testo.text = pagine[indice_pagina]
	var ultima: bool = indice_pagina == pagine.size() - 1
	_dado.visible = ultima and not _ultimo_tiro.is_empty()
	if _dado.visible:
		_dado_numero.text = _ultimo_tiro["numero"]
		_dado_testo.text = _ultimo_tiro["testo"]
	_impagina.call_deferred()


## Mostra solo le righe che entrano; il resto si raggiunge con "Continua".
func _impagina() -> void:
	if _testo == null or pagine.is_empty():
		return
	var altezza_riga: float = _testo.get_line_height() + _testo.get_theme_constant("line_spacing")
	var visibili: int = maxi(1, int(floor((_testo.get_parent().size.y + 5.0) / altezza_riga)))
	var totali: int = _testo.get_line_count()
	_riga = clampi(_riga, 0, maxi(0, totali - 1))
	_testo.max_lines_visible = visibili
	_testo.lines_skipped = _riga
	var altro_sotto: bool = _riga + visibili < totali
	_avanti.text = "Continua" if altro_sotto else "Avanti"
	_avanti.disabled = not altro_sotto and indice_pagina >= pagine.size() - 1
	_indietro.disabled = _riga == 0 and indice_pagina == 0
	_conta_pagine.text = "Pagina %d di %d" % [indice_pagina + 1, pagine.size()]
	_avanti.set_meta("visibili", visibili)
	_avanti.set_meta("totali", totali)


func _sfoglia(verso: int) -> void:
	var visibili: int = int(_avanti.get_meta("visibili", 1))
	var totali: int = int(_avanti.get_meta("totali", 1))
	if verso > 0:
		if _riga + visibili < totali:
			_riga += visibili
		elif indice_pagina < pagine.size() - 1:
			indice_pagina += 1
			_riga = 0
	else:
		if _riga > 0:
			_riga = maxi(0, _riga - visibili)
		elif indice_pagina > 0:
			indice_pagina -= 1
			_riga = 0
	_mostra_pagina()


# --- Finestre sovrapposte -------------------------------------------------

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
	var quadro: PanelContainer = Stile.pannello(Stile.PANNELLO, Stile.BORDO_CHIARO)
	quadro.custom_minimum_size = Vector2(760, 0)
	centro.add_child(quadro)
	var colonna := VBoxContainer.new()
	colonna.add_theme_constant_override("separation", 12)
	quadro.add_child(Stile.margine(colonna, 14))
	colonna.add_child(Stile.etichetta(titolo, 22, Stile.ACCENTO, 400))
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


func _scatta(cartella: String, nome: String) -> void:
	for i in range(4):
		await get_tree().process_frame
	var immagine: Image = get_viewport().get_texture().get_image()
	immagine.save_png(cartella.path_join(nome + ".png"))
