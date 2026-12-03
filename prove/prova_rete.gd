extends SceneTree
## Prova del collegamento contro il finto Firebase del Custode:
##   godot --headless --path . -s prove/prova_rete.gd -- http://127.0.0.1:9099 CODICE

var _fallite: int = 0
var _fatte: int = 0


func _init() -> void:
	_esegui.call_deferred()


func uguale(ottenuto: Variant, atteso: Variant, cosa: String) -> void:
	_fatte += 1
	if ottenuto != atteso:
		_fallite += 1
		print("FALLITA  %s: atteso %s, ottenuto %s" % [cosa, str(atteso), str(ottenuto)])


func _esegui() -> void:
	var argomenti: PackedStringArray = OS.get_cmdline_user_args()
	var base: String = argomenti[0]
	var codice: String = argomenti[1]
	if FileAccess.file_exists(Rete.RICORDO):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Rete.RICORDO))
	var config := {"api_key": "prova", "database_url": base, "auth_url": base + "/v1", "token_url": base + "/v1"}
	var rete := Rete.new(config)
	root.add_child(rete)
	uguale(rete.configurata(), true, "configurazione completa")
	var sbagliata: Dictionary = await rete.entra("", "Stefano")
	uguale(sbagliata["ok"], false, "codice vuoto rifiutato")
	var stanza: Dictionary = await rete.entra(codice.to_lower() + " ", "Stefano")
	uguale(stanza["ok"], true, "ingresso riuscito, anche con minuscole e spazi")
	uguale(stanza.get("avventura", {}).get("id", ""), "il_faro_senza_luce", "avventura ricevuta")
	uguale(stanza.get("avventura", {}).get("armi", {}).has("Revolver .38"), true, "chiavi con il punto intatte")
	uguale(stanza.get("mappe", {}).has("isola"), true, "mappa dell'isola ricevuta")
	var immagine := Image.new()
	uguale(immagine.load_png_from_buffer(Marshalls.base64_to_raw(stanza["mappe"]["isola"])), OK, "la mappa e' un'immagine valida")
	uguale(stanza["partita"].is_empty(), true, "nessuna partita salvata all'inizio")
	# Gioca due mosse e salva nella stanza.
	var amb: Ambientazione = Ambientazione.carica("res://ambientazioni/cthulhu_7e.json")
	var gruppo: Array = []
	for scheda in stanza["avventura"]["investigatori"]:
		var copia: Dictionary = scheda.duplicate(true)
		copia["fortuna"] = 50
		gruppo.append(Investigatore.crea(copia, amb))
	var partita: Partita = Partita.nuova(stanza["avventura"], amb, gruppo, Dadi.new(3))
	partita.esegui("governa_barca", gruppo[0])
	if not partita.in_sospeso.is_empty():
		partita.accetta_sospeso()
	uguale(await rete.salva_partita(stanza["codice"], {"partita": partita.in_dizionario(), "attivo": 0, "pagine": []}), true, "partita salvata nella stanza")
	# Un secondo ingresso dallo stesso dispositivo ritrova identita' e partita.
	var uid_prima: String = rete.uid
	var seconda := Rete.new(config)
	root.add_child(seconda)
	var di_nuovo: Dictionary = await seconda.entra(codice, "Stefano")
	uguale(seconda.uid, uid_prima, "stessa identita' al rientro")
	uguale(di_nuovo["partita"].get("partita", {}).get("minuti", -1), partita.minuti, "partita ritrovata al rientro")
	var ripresa: Partita = Partita.da_dizionario(di_nuovo["partita"]["partita"], di_nuovo["avventura"], amb)
	uguale(ripresa.luogo_di(ripresa.gruppo[0]), "molo_nord", "posizione ritrovata")
	var assente: Dictionary = await seconda.leggi("stanze/NONESISTE")
	uguale(assente["ok"], false, "una stanza che non esiste non si legge")
	# Custode: il primo che lo chiede prende il ruolo e apre una stanza.
	uguale(await rete.ruolo_custode(), "nessuno", "all'inizio il ruolo di Custode e' libero")
	uguale(await rete.diventa_custode(), true, "il dispositivo diventa Custode")
	uguale(await rete.ruolo_custode(), "io", "ora il Custode sono io")
	var prova: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prove/dati/avventura_di_prova.json"))
	var nuovo: String = await rete.apri_stanza(prova, {"isola": stanza["mappe"]["isola"]})
	uguale(nuovo.length(), 8, "stanza aperta dal gioco: codice di otto caratteri")
	var ospite := Rete.new(config)
	root.add_child(ospite)
	ospite._rinnovo = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rete.RICORDO))
	var entrato: Dictionary = await ospite.entra(nuovo, "Ospite")
	uguale(entrato["ok"], true, "un altro dispositivo entra con il codice")
	uguale(entrato.get("avventura", {}).get("id", ""), "prova", "riceve l'avventura caricata dal gioco")
	uguale(ospite.uid != rete.uid, true, "l'ospite ha un'identita' diversa")
	uguale(await ospite.ruolo_custode(), "altro", "per l'ospite il Custode e' un altro")
	var nuovo2: String = await rete.apri_stanza(prova, {})
	await ospite.entra(nuovo2, "Ospite")
	uguale(await rete.chiudi_stanza(nuovo), true, "stanza chiusa")
	uguale(await rete.elimina_stanza(nuovo), true, "stanza eliminata")
	uguale((await rete.leggi("stanze/" + nuovo))["ok"], false, "la stanza eliminata non c'e' piu'")
	# Biblioteca: salva uno zip, lo elenca senza scaricarlo, lo ricarica.
	var zip_prova: PackedByteArray = Pacchetto.da_avventura(prova, {}, {"id": "La Cantina!", "titolo": "La cantina", "descrizione": "Prova"}).scrivi()
	var id_modulo: String = await rete.salva_modulo(zip_prova, Pacchetto.leggi(zip_prova).scheda())
	uguale(id_modulo, "la_cantina_", "l'id diventa una chiave valida")
	var indice: Dictionary = await rete.elenco_biblioteca()
	uguale(indice.has(id_modulo), true, "il modulo e' nell'elenco")
	uguale(indice.get(id_modulo, {}).get("luoghi", 0), 3, "l'elenco ha la scheda, non lo zip")
	uguale(indice.get(id_modulo, {}).has("avventura"), false, "l'elenco non contiene l'avventura")
	var ricaricato: Pacchetto = Pacchetto.leggi(await rete.carica_modulo(id_modulo))
	uguale(ricaricato.titolo(), "La cantina (avventura di prova, originale)", "il modulo si ricarica intero")
	# IA attraverso la stanza: il giocatore chiede, la postazione risponde.
	var ia := CustodeIA.new()
	ia.url = base
	ia.modello = "gemma-finto:latest"
	root.add_child(ia)
	uguale(await ia.modelli(), ["gemma-finto:latest"], "elenco dei modelli di Ollama")
	var id_r: String = await ospite.invia_richiesta_ia(nuovo2, [{"role": "user", "content": "RICHIESTA DEL GIOCATORE: telefono alla polizia"}])
	uguale(id_r.is_empty(), false, "richiesta lasciata nella stanza")
	var coda: Array = await rete.richieste_ia()
	uguale(coda.size(), 1, "la postazione vede la richiesta")
	var risposta: Dictionary = await ia.chiedi(coda[0]["messaggi"])
	await rete.rispondi_ia(coda[0]["stanza"], coda[0]["id"], risposta)
	var arrivata: Dictionary = await ospite.attendi_risposta_ia(nuovo2, id_r, 10.0)
	uguale(arrivata.get("tipo", ""), "impossibile", "il giocatore riceve la risposta")
	uguale((await rete.richieste_ia()).size(), 0, "la richiesta servita sparisce dalla coda")
	# Servizi online finti: Gemini e compatibile OpenAI.
	var online := CustodeIA.new()
	online.url = base
	online.servizio = "gemini"
	root.add_child(online)
	uguale(await online.modelli(), [], "senza chiave non si cercano i modelli")
	online.chiave = "finta"
	uguale(await online.modelli(), ["gemini-finto-flash"], "Gemini: solo i modelli che generano testo")
	online.modello = "gemini-finto-flash"
	uguale((await online.chiedi([{"role": "system", "content": "x"}, {"role": "user", "content": "RICHIESTA DEL GIOCATORE: telefono"}])).get("tipo", ""), "impossibile", "Gemini risponde col JSON del Custode")
	online.servizio = "openai"
	uguale(await online.modelli(), ["finto/modello-economico"], "OpenAI compatibile: elenco dei modelli")
	online.modello = "finto/modello-economico"
	uguale((await online.chiedi([{"role": "user", "content": "RICHIESTA DEL GIOCATORE: telefono"}])).get("tipo", ""), "impossibile", "OpenAI compatibile risponde")
	uguale(await rete.elimina_modulo(id_modulo), true, "modulo eliminato")
	# Archivio del giocatore: due dispositivi, stessi investigatori e stessa partita.
	var ipad := Rete.new(config)
	root.add_child(ipad)
	var mio: String = await ipad.archivio()
	uguale(mio, ipad.uid, "un dispositivo nuovo ha il suo archivio")
	uguale((await ipad.investigatori_archivio())["ok"], true, "archivio vuoto ma raggiungibile")
	uguale(await ipad.salva_investigatore_archivio({"id": "ADA00001", "nome": "Ada", "aggiornato": 5.0}), true, "investigatore salvato online")
	uguale(await ipad.salva_partita_archivio({"percorso": "x", "aggiornato": 7.0}), true, "partita salvata online")
	await ipad.ricorda_stanza(codice, "Il Faro")
	var invito: String = await ipad.invita_archivio()
	uguale(invito.length(), 16, "codice per l'altro dispositivo")
	# Il Mac ha un'identita' sua: qui si toglie il ricordo dell'iPad, che sta
	# nella stessa cartella perche' la prova gira su una sola macchina.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rete.RICORDO))
	var mac := Rete.new(config)
	root.add_child(mac)
	await mac.accedi()
	uguale(mac.uid != ipad.uid, true, "il Mac e' un altro dispositivo")
	uguale(await mac.collega_archivio("sbagliato"), false, "codice sbagliato rifiutato")
	uguale(await mac.collega_archivio(invito.to_lower().left(8) + " " + invito.to_lower().right(8)), true, "Mac collegato con il codice")
	uguale(await mac.archivio(), mio, "il Mac usa l'archivio dell'iPad")
	uguale(await mac.collega_archivio(invito), false, "il codice vale una volta sola")
	var schede: Dictionary = await mac.investigatori_archivio()
	uguale(schede["schede"].map(func(x): return x["nome"]), ["Ada"], "il Mac vede gli investigatori dell'iPad")
	uguale((await mac.partita_archivio()).get("percorso", ""), "x", "e la partita in solitaria")
	uguale((await mac.stanze_archivio()).map(func(x): return x["codice"]), [codice], "e le stanze in cui si e' giocato")
	await mac.dimentica_stanza(codice)
	uguale((await ipad.stanze_archivio()).size(), 0, "stanza tolta dall'elenco")
	var codici: Dictionary = {}
	for i in range(200):
		codici[Rete.nuovo_codice()] = true
	uguale(codici.size(), 200, "codici tutti diversi")
	print("\nProve di rete eseguite: %d, fallite: %d" % [_fatte, _fallite])
	quit(1 if _fallite > 0 else 0)
