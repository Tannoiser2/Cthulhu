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
		ultimo_errore = "Accesso non riuscito (%d)" % r["codice"]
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
		"mappe": dati.get("mappe", {}), "partita": partita if typeof(partita) == TYPE_DICTIONARY else {}}


## Salva la partita nella stanza, come testo.
func salva_partita(codice: String, stato: Dictionary) -> bool:
	var r: Dictionary = await scrivi("stanze/%s/partita" % codice, JSON.stringify(stato))
	return r["ok"]


func leggi(percorso: String) -> Dictionary:
	return await _dati(percorso, HTTPClient.METHOD_GET, null)


func scrivi(percorso: String, valore: Variant) -> Dictionary:
	return await _dati(percorso, HTTPClient.METHOD_PUT, valore)


func _dati(percorso: String, metodo: int, valore: Variant) -> Dictionary:
	var r: Dictionary = await _richiesta(_indirizzo(percorso), metodo, valore)
	# Gettone scaduto: si rinnova e si riprova una volta.
	if r["codice"] == 401 and not _rinnovo.is_empty() and await _rinnova():
		r = await _richiesta(_indirizzo(percorso), metodo, valore)
	return r


func _indirizzo(percorso: String) -> String:
	return "%s/%s.json?auth=%s" % [str(configurazione["database_url"]).trim_suffix("/"), percorso, _gettone.uri_encode()]


func _richiesta(url: String, metodo: int, corpo: Variant) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 30.0
	add_child(http)
	var testo: String = "" if metodo == HTTPClient.METHOD_GET else JSON.stringify(corpo)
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
	return {"ok": ok, "codice": codice, "dati": dati}
