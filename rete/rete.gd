class_name Rete
extends Node
## Collegamento a Firebase via REST: accesso anonimo, ingresso in una stanza
## con il codice, lettura dell'avventura, salvataggio della partita.
##
## La configurazione sta in res://rete/firebase.json. Sono identificativi
## pubblici del progetto Firebase, non segreti: la protezione la fanno le
## regole del database.

const CONFIGURAZIONE := "res://rete/firebase.json"
const RICORDO := "user://rete.json"

var configurazione: Dictionary = {}
var uid: String = ""
var _gettone: String = ""
var _rinnovo: String = ""
var ultimo_errore: String = ""


func _init(config: Dictionary = {}) -> void:
	configurazione = config
	if configurazione.is_empty():
		var letto: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIGURAZIONE))
		if typeof(letto) == TYPE_DICTIONARY:
			configurazione = letto


func configurata() -> bool:
	return not str(configurazione.get("database_url", "")).is_empty() and not str(configurazione.get("api_key", "")).is_empty()


## Accesso anonimo. Lo stesso dispositivo ritrova la propria identita' anche
## nei giorni seguenti, cosi' rientra nelle stanze di cui e' gia' membro.
func accedi() -> bool:
	if not _gettone.is_empty():
		return true
	var ricordo: Variant = JSON.parse_string(FileAccess.get_file_as_string(RICORDO)) if FileAccess.file_exists(RICORDO) else null
	if typeof(ricordo) == TYPE_DICTIONARY and ricordo.get("database_url", "") == configurazione.get("database_url", ""):
		_rinnovo = ricordo.get("rinnovo", "")
		uid = ricordo.get("uid", "")
		if not _rinnovo.is_empty() and await _rinnova():
			return true
	var r: Dictionary = await _richiesta("%s/accounts:signUp?key=%s" % [configurazione["auth_url"], configurazione["api_key"]], HTTPClient.METHOD_POST, {"returnSecureToken": true})
	if not r["ok"] or typeof(r["dati"]) != TYPE_DICTIONARY:
		ultimo_errore = "Accesso non riuscito (risposta %d, esito %d). È attivo l'accesso anonimo?" % [r["codice"], r.get("esito", -1)]
		return false
	_gettone = r["dati"].get("idToken", "")
	_rinnovo = r["dati"].get("refreshToken", "")
	uid = r["dati"].get("localId", "")
	_ricorda()
	return not _gettone.is_empty()


func _rinnova() -> bool:
	var r: Dictionary = await _richiesta("%s/token?key=%s" % [configurazione["token_url"], configurazione["api_key"]], HTTPClient.METHOD_POST, {"grant_type": "refresh_token", "refresh_token": _rinnovo})
	if not r["ok"] or typeof(r["dati"]) != TYPE_DICTIONARY:
		_gettone = ""
		return false
	_gettone = r["dati"].get("id_token", "")
	_rinnovo = r["dati"].get("refresh_token", _rinnovo)
	uid = r["dati"].get("user_id", uid)
	_ricorda()
	return not _gettone.is_empty()


func _ricorda() -> void:
	var file := FileAccess.open(RICORDO, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"database_url": configurazione.get("database_url", ""), "uid": uid, "rinnovo": _rinnovo}))


## Entra in una stanza. Restituisce {"ok", "avventura", "mappe", "partita", "titolo"}.
func entra(codice: String, nome: String) -> Dictionary:
	ultimo_errore = ""
	codice = codice.strip_edges().to_upper()
	if codice.is_empty():
		ultimo_errore = "Scrivi il codice della stanza."
		return {"ok": false}
	if not await accedi():
		return {"ok": false}
	var base: String = "stanze/%s" % codice
	# Chi e' gia' membro legge subito; gli altri prima si iscrivono.
	var stanza: Dictionary = await leggi(base)
	if not stanza["ok"]:
		var iscrizione: Dictionary = await scrivi("%s/membri/%s" % [base, uid], {"nome": nome.left(40)})
		if not iscrizione["ok"]:
			ultimo_errore = "Codice sbagliato, oppure la stanza è chiusa ai nuovi ingressi."
			return {"ok": false}
		stanza = await leggi(base)
	if not stanza["ok"] or typeof(stanza["dati"]) != TYPE_DICTIONARY:
		ultimo_errore = "La stanza non risponde."
		return {"ok": false}
	var dati: Dictionary = stanza["dati"]
	if not dati.get("membri", {}).has(uid):
		await scrivi("%s/membri/%s" % [base, uid], {"nome": nome.left(40)})
	var avventura: Variant = JSON.parse_string(str(dati.get("avventura", "")))
	if typeof(avventura) != TYPE_DICTIONARY:
		ultimo_errore = "La stanza non contiene un'avventura."
		return {"ok": false}
	var partita: Variant = JSON.parse_string(str(dati["partita"])) if dati.has("partita") else null
	return {"ok": true, "codice": codice, "titolo": dati.get("titolo", ""), "avventura": avventura,
		"mappe": dati.get("mappe", {}), "documenti": dati.get("documenti", {}),
		"partita": partita if typeof(partita) == TYPE_DICTIONARY else {}}


# --- Custode: il dispositivo che apre le stanze ---------------------------

## "io" se questo dispositivo e' il Custode, "altro" se lo e' un altro,
## "nessuno" se il ruolo e' ancora libero, "errore" se il database non risponde.
func ruolo_custode() -> String:
	if not await accedi():
		return "errore"
	var r: Dictionary = await _dati("custode_principale", HTTPClient.METHOD_GET, null)
	if r["codice"] != 200:
		ultimo_errore = "Il database non risponde (%d). Regole e accesso anonimo sono attivi?" % r["codice"]
		return "errore"
	if r["dati"] == null:
		return "nessuno"
	if str(r["dati"]) == uid:
		return "io"
	var altro: Dictionary = await leggi("custodi/%s" % uid)
	return "io" if altro["ok"] and altro["dati"] != null else "altro"


## Il Custode crea un codice per collegare un altro suo dispositivo.
func invita_dispositivo() -> String:
	var codice: String = nuovo_codice() + nuovo_codice()
	var r: Dictionary = await scrivi("inviti_custode/%s" % codice, {"da": uid, "quando": Time.get_unix_time_from_system()})
	return codice if r["ok"] else ""


## Questo dispositivo diventa anche lui Custode, con il codice ricevuto.
func collega_dispositivo(codice: String) -> bool:
	codice = codice.strip_edges().to_upper().replace(" ", "")
	if not await accedi():
		return false
	var r: Dictionary = await scrivi("custodi/%s" % uid, codice)
	if not r["ok"]:
		ultimo_errore = "Codice non valido o già usato."
		return false
	await _dati("inviti_custode/%s" % codice, HTTPClient.METHOD_DELETE, null)
	return true


## Tutte le stanze aperte, da qualsiasi dispositivo del Custode.
func elenco_stanze() -> Array:
	var elenco: Array = []
	var r: Dictionary = await _dati("stanze", HTTPClient.METHOD_GET, null, "&shallow=true")
	if not r["ok"] or typeof(r["dati"]) != TYPE_DICTIONARY:
		return elenco
	for codice in r["dati"]:
		var t: Dictionary = await leggi("stanze/%s/titolo" % codice)
		elenco.append({"codice": codice, "titolo": str(t["dati"]) if t["ok"] and t["dati"] != null else ""})
	return elenco


## Il primo dispositivo che lo chiede diventa il Custode, una volta per tutte.
func diventa_custode() -> bool:
	if not await accedi():
		return false
	var r: Dictionary = await scrivi("custode_principale", uid)
	return r["ok"]


## Apre una stanza con l'avventura e le mappe (id della mappa -> PNG in
## base64) e restituisce il suo codice, oppure una stringa vuota.
func apri_stanza(avventura: Dictionary, mappe: Dictionary, documenti: Dictionary = {}) -> String:
	if not await accedi():
		return ""
	var codice: String = nuovo_codice()
	var r: Dictionary = await scrivi("stanze/%s" % codice, {
		"aperta": true, "creata": int(Time.get_unix_time_from_system()),
		"titolo": avventura.get("titolo", ""), "avventura": JSON.stringify(avventura), "mappe": mappe, "documenti": documenti,
		"membri": {uid: {"nome": "Custode"}},
	})
	if not r["ok"]:
		ultimo_errore = "La stanza non si è aperta (%d)." % r["codice"]
		return ""
	return codice


# --- Biblioteca dei moduli: solo il Custode la legge e la scrive ----------

## Schede dei moduli, per id. Piccole: niente file, solo la miniatura.
func elenco_biblioteca() -> Dictionary:
	if not await accedi():
		return {}
	var r: Dictionary = await _dati("biblioteca/indice", HTTPClient.METHOD_GET, null)
	if r["codice"] != 200:
		ultimo_errore = "La biblioteca non risponde (%d)." % r["codice"]
		return {}
	return r["dati"] if typeof(r["dati"]) == TYPE_DICTIONARY else {}


func carica_modulo(id: String) -> PackedByteArray:
	if not await accedi():
		return PackedByteArray()
	var r: Dictionary = await _dati("biblioteca/file/%s" % id, HTTPClient.METHOD_GET, null)
	if not r["ok"] or typeof(r["dati"]) != TYPE_STRING:
		ultimo_errore = "Modulo non trovato nella biblioteca."
		return PackedByteArray()
	return Marshalls.base64_to_raw(r["dati"])


## Salva lo zip e la sua scheda. L'id diventa una chiave valida per Firebase.
func salva_modulo(byte: PackedByteArray, scheda: Dictionary) -> String:
	if not await accedi():
		return ""
	var id: String = chiave_valida(str(scheda.get("id", "")))
	if id.is_empty():
		id = "modulo_%d" % Time.get_unix_time_from_system()
	var r: Dictionary = await scrivi("biblioteca/file/%s" % id, Marshalls.raw_to_base64(byte))
	if not r["ok"]:
		ultimo_errore = "Il modulo non si è salvato (%d)." % r["codice"]
		return ""
	var s: Dictionary = scheda.duplicate()
	s["id"] = id
	s["dimensione"] = byte.size()
	r = await scrivi("biblioteca/indice/%s" % id, s)
	return id if r["ok"] else ""


func elimina_modulo(id: String) -> bool:
	var a: Dictionary = await _dati("biblioteca/indice/%s" % id, HTTPClient.METHOD_DELETE, null)
	var b: Dictionary = await _dati("biblioteca/file/%s" % id, HTTPClient.METHOD_DELETE, null)
	return a["codice"] == 200 and b["codice"] == 200


# --- Custode IA: richieste e risposte attraverso la stanza ---------------

## Il giocatore lascia la richiesta nella stanza; la postazione del Custode
## risponde. Restituisce l'id della richiesta, o "".
func invia_richiesta_ia(codice: String, messaggi: Array) -> String:
	var id: String = "r%d_%s" % [Time.get_unix_time_from_system(), nuovo_codice().left(4)]
	var r: Dictionary = await scrivi("stanze/%s/ia/richieste/%s" % [codice, id], {"da": uid, "messaggi": JSON.stringify(messaggi)})
	return id if r["ok"] else ""


## Aspetta la risposta fino a "secondi"; {} se non arriva.
func attendi_risposta_ia(codice: String, id: String, secondi: float = 240.0) -> Dictionary:
	var inizio: float = Time.get_unix_time_from_system()
	while Time.get_unix_time_from_system() - inizio < secondi:
		var r: Dictionary = await leggi("stanze/%s/ia/risposte/%s" % [codice, id])
		if r["ok"]:
			var oggetto: Variant = JSON.parse_string(str(r["dati"]))
			return oggetto if typeof(oggetto) == TYPE_DICTIONARY else {}
		await get_tree().create_timer(1.5).timeout
	ultimo_errore = "Il Custode sul Mac non ha risposto. La postazione IA è accesa?"
	return {}


## Per la postazione: tutte le richieste in attesa nelle stanze.
func richieste_ia() -> Array:
	var elenco: Array = []
	var stanze_r: Dictionary = await _dati("stanze", HTTPClient.METHOD_GET, null, "&shallow=true")
	if not stanze_r["ok"] or typeof(stanze_r["dati"]) != TYPE_DICTIONARY:
		return elenco
	for codice in stanze_r["dati"]:
		var r: Dictionary = await leggi("stanze/%s/ia/richieste" % codice)
		if not r["ok"] or typeof(r["dati"]) != TYPE_DICTIONARY:
			continue
		for id in r["dati"]:
			var messaggi: Variant = JSON.parse_string(str(r["dati"][id].get("messaggi", "")))
			if typeof(messaggi) == TYPE_ARRAY:
				elenco.append({"stanza": codice, "id": id, "messaggi": messaggi})
	return elenco


func rispondi_ia(codice: String, id: String, risposta: Dictionary) -> void:
	await scrivi("stanze/%s/ia/risposte/%s" % [codice, id], JSON.stringify(risposta))
	await _dati("stanze/%s/ia/richieste/%s" % [codice, id], HTTPClient.METHOD_DELETE, null)


static func chiave_valida(testo: String) -> String:
	var esito: String = ""
	for c in testo.to_lower():
		esito += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-" else "_"
	return esito.left(60)


func chiudi_stanza(codice: String, aperta: bool = false) -> bool:
	var r: Dictionary = await scrivi("stanze/%s/aperta" % codice, aperta)
	return r["ok"]


func elimina_stanza(codice: String) -> bool:
	var r: Dictionary = await _dati("stanze/%s" % codice, HTTPClient.METHOD_DELETE, null)
	return r["codice"] == 200


## Codice di otto caratteri, senza lettere e cifre che si confondono.
static func nuovo_codice() -> String:
	var alfabeto: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var casuali: PackedByteArray = Crypto.new().generate_random_bytes(8)
	var codice: String = ""
	for b in casuali:
		codice += alfabeto[b % alfabeto.length()]
	return codice


## Salva la partita nella stanza, come testo.
func salva_partita(codice: String, stato: Dictionary) -> bool:
	var r: Dictionary = await scrivi("stanze/%s/partita" % codice, JSON.stringify(stato))
	return r["ok"]


func leggi(percorso: String) -> Dictionary:
	return await _dati(percorso, HTTPClient.METHOD_GET, null)


func scrivi(percorso: String, valore: Variant) -> Dictionary:
	return await _dati(percorso, HTTPClient.METHOD_PUT, valore)


func _dati(percorso: String, metodo: int, valore: Variant, parametri: String = "") -> Dictionary:
	var r: Dictionary = await _richiesta(_indirizzo(percorso) + parametri, metodo, valore)
	# Gettone scaduto: si rinnova e si riprova una volta.
	if r["codice"] == 401 and not _rinnovo.is_empty() and await _rinnova():
		r = await _richiesta(_indirizzo(percorso) + parametri, metodo, valore)
	return r


func _indirizzo(percorso: String) -> String:
	return "%s/%s.json?auth=%s" % [str(configurazione["database_url"]).trim_suffix("/"), percorso, _gettone.uri_encode()]


func _richiesta(url: String, metodo: int, corpo: Variant) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 30.0
	# Nel browser le risposte compresse arrivano gia' decompresse: se Godot
	# provasse a decomprimerle di nuovo fallirebbe anche con codice 200.
	http.accept_gzip = false
	add_child(http)
	var testo: String = "" if metodo == HTTPClient.METHOD_GET or metodo == HTTPClient.METHOD_DELETE else JSON.stringify(corpo)
	if http.request(url, ["Content-Type: application/json"], metodo, testo) != OK:
		http.queue_free()
		return {"ok": false, "codice": 0, "dati": null}
	var esito: Array = await http.request_completed
	http.queue_free()
	var codice: int = esito[1]
	var dati: Variant = JSON.parse_string(PackedByteArray(esito[3]).get_string_from_utf8())
	# Una lettura riuscita di un percorso vuoto o vietato non vale come dato.
	var ok: bool = esito[0] == HTTPRequest.RESULT_SUCCESS and codice >= 200 and codice < 300
	if ok and metodo == HTTPClient.METHOD_GET and dati == null:
		ok = false
	return {"ok": ok, "codice": codice, "dati": dati, "esito": esito[0]}
