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
	uguale(await rete.chiudi_stanza(nuovo), true, "stanza chiusa")
	uguale(await rete.elimina_stanza(nuovo), true, "stanza eliminata")
	uguale((await rete.leggi("stanze/" + nuovo))["ok"], false, "la stanza eliminata non c'e' piu'")
	var codici: Dictionary = {}
	for i in range(200):
		codici[Rete.nuovo_codice()] = true
	uguale(codici.size(), 200, "codici tutti diversi")
	print("\nProve di rete eseguite: %d, fallite: %d" % [_fatte, _fallite])
	quit(1 if _fallite > 0 else 0)
