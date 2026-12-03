class_name CustodeIA
extends Node
## Il Custode IA: un modello locale servito da Ollama sul Mac.
## Riceve lo stato della scena e la frase del giocatore, risponde con un
## oggetto JSON che TestoLibero applica alla partita.

const IMPOSTAZIONI := "user://ia.json"
const ISTRUZIONI := """Sei il Custode di una partita di Il Richiamo di Cthulhu, settima edizione. Il giocatore scrive con parole sue che cosa fa il suo investigatore. Devi capire l'intenzione e rispondere SOLO con un oggetto JSON, senza altro testo.

1. Se l'intenzione corrisponde a una delle AZIONI DISPONIBILI, anche detta con parole diverse, rispondi {"tipo": "azione", "id": "<id dell'azione>"}.
2. Se vuole andare in uno dei LUOGHI RAGGIUNGIBILI, rispondi {"tipo": "movimento", "verso": "<id del luogo>"}.
3. Se e' un'azione sensata ma non prevista, rispondi {"tipo": "libera", "testo": "<che cosa accade mentre lo fa>", "prova": null oppure {"abilita": "<nome esatto tra le ABILITA'>", "difficolta": "normale" oppure "arduo" oppure "estremo"}, "successo": "<esito se riesce>", "fallimento": "<esito se fallisce>", "minuti": <durata in minuti>}. Chiedi una prova solo quando l'esito e' davvero incerto.
4. Se e' impossibile, o fuori dal mondo del 1926, rispondi {"tipo": "impossibile", "testo": "<spiegazione dentro la storia>"}.

Regole ferree:
- Non inventare indizi, rivelazioni, persone, creature o oggetti importanti: quelli arrivano solo dalle azioni disponibili. Puoi aggiungere solo atmosfera, sensazioni, dettagli senza conseguenze.
- Non rivelare nulla che l'investigatore non sappia gia'. Non nominare le azioni disponibili che il giocatore non ha chiesto.
- Scrivi in italiano, frasi brevi e atmosferiche, al massimo tre frasi per campo, al presente."""

var url: String = "http://localhost:11434"
var modello: String = ""
var postazione: bool = false
var ultimo_errore: String = ""
var servite: int = 0


func _init() -> void:
	carica()


func carica() -> void:
	var letto: Variant = JSON.parse_string(FileAccess.get_file_as_string(IMPOSTAZIONI)) if FileAccess.file_exists(IMPOSTAZIONI) else null
	if typeof(letto) == TYPE_DICTIONARY:
		url = str(letto.get("url", url))
		modello = str(letto.get("modello", modello))
		postazione = bool(letto.get("postazione", postazione))


func salva() -> void:
	var f := FileAccess.open(IMPOSTAZIONI, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"url": url, "modello": modello, "postazione": postazione}))


func pronta() -> bool:
	return not modello.is_empty()


## Modelli installati in Ollama, o [] se Ollama non risponde.
func modelli() -> Array:
	var r: Dictionary = await _richiesta(url.trim_suffix("/") + "/api/tags", HTTPClient.METHOD_GET, null, 10.0)
	if not r["ok"] or typeof(r["dati"]) != TYPE_DICTIONARY:
		ultimo_errore = "Ollama non risponde su %s. È aperto? È consentito questo sito (OLLAMA_ORIGINS)?" % url
		return []
	var nomi: Array = []
	for m in r["dati"].get("models", []):
		nomi.append(str(m.get("name", "")))
	nomi.sort()
	return nomi


## Prepara i messaggi per il modello dalla scena corrente.
static func messaggi(partita: Partita, inv: Investigatore, testo: String) -> Array:
	var qui: String = partita.luogo_di(inv)
	var luogo: Dictionary = partita.luogo(qui)
	var righe: Array = []
	righe.append("LUOGO: %s. %s" % [luogo.get("nome", qui), luogo.get("descrizione", "")])
	righe.append("ORA: %s" % partita.ora())
	var presenti: Array = []
	for m in partita.presenti(qui):
		presenti.append(m.nome)
	righe.append("INVESTIGATORE CHE AGISCE: %s (%s). Presenti: %s." % [inv.nome, inv.professione, ", ".join(presenti)])
	var nomi_abilita: Array = inv.abilita.keys()
	nomi_abilita.sort_custom(func(a, b): return inv.valore(a) > inv.valore(b))
	var abilita: Array = []
	for n in nomi_abilita:
		abilita.append("%s %d" % [n, inv.valore(n)])
	for c in ["FOR", "COS", "DES", "INT", "POT", "FAS", "IST"]:
		abilita.append("%s %d" % [c, inv.car(c)])
	righe.append("ABILITA': " + ", ".join(abilita))
	righe.append("OGGETTI: " + (", ".join(inv.oggetti) if not inv.oggetti.is_empty() else "nessuno"))
	var indizi: Array = []
	for id in partita.indizi:
		indizi.append(str(partita.avventura.get("indizi", {}).get(id, {}).get("titolo", id)))
	righe.append("INDIZI GIA' SCOPERTI: " + (", ".join(indizi) if not indizi.is_empty() else "nessuno"))
	var recenti: Array = []
	for i in range(maxi(0, partita.diario.size() - 10), partita.diario.size()):
		var v: Dictionary = partita.diario[i]
		if v["tipo"] in ["narrazione", "azione", "tiro", "indizio"]:
			recenti.append("- " + str(v["testo"]).left(300))
	righe.append("ULTIMI EVENTI:\n" + "\n".join(recenti))
	var azioni: Array = []
	for a in partita.azioni_disponibili(inv):
		azioni.append("- %s: %s" % [a["id"], a.get("etichetta", "")])
	righe.append("AZIONI DISPONIBILI:\n" + ("\n".join(azioni) if not azioni.is_empty() else "- nessuna"))
	var uscite: Array = []
	for u in partita.uscite(inv):
		uscite.append("- %s: %s" % [u["verso"], partita.luogo(u["verso"]).get("nome", u["verso"])])
	righe.append("LUOGHI RAGGIUNGIBILI:\n" + ("\n".join(uscite) if not uscite.is_empty() else "- nessuno"))
	righe.append("RICHIESTA DEL GIOCATORE: " + testo)
	return [{"role": "system", "content": ISTRUZIONI}, {"role": "user", "content": "\n".join(righe)}]


## Chiede al modello e restituisce l'oggetto JSON della risposta, o {}.
func chiedi(msg: Array) -> Dictionary:
	if not pronta():
		ultimo_errore = "Nessun modello scelto per l'IA."
		return {}
	var corpo := {"model": modello, "messages": msg, "stream": false, "format": "json",
		"options": {"temperature": 0.5, "num_ctx": 8192}}
	var r: Dictionary = await _richiesta(url.trim_suffix("/") + "/api/chat", HTTPClient.METHOD_POST, corpo, 240.0)
	if not r["ok"] or typeof(r["dati"]) != TYPE_DICTIONARY:
		ultimo_errore = "Il modello non ha risposto (%d)." % r["codice"]
		return {}
	var contenuto: String = str(r["dati"].get("message", {}).get("content", ""))
	var oggetto: Variant = JSON.parse_string(contenuto)
	if typeof(oggetto) != TYPE_DICTIONARY:
		# Alcuni modelli circondano il JSON di altro testo: si prende la parte tra graffe.
		var inizio: int = contenuto.find("{")
		var fine: int = contenuto.rfind("}")
		if inizio >= 0 and fine > inizio:
			oggetto = JSON.parse_string(contenuto.substr(inizio, fine - inizio + 1))
	if typeof(oggetto) != TYPE_DICTIONARY:
		ultimo_errore = "Il modello ha risposto in un formato inatteso."
		return {}
	return oggetto


## Postazione: risponde alle richieste che arrivano nelle stanze del Custode.
## Gira finche' "postazione" e' vera e il nodo e' nell'albero.
func servi(rete: Rete) -> void:
	while is_inside_tree() and postazione:
		var richieste: Array = await rete.richieste_ia()
		for r in richieste:
			if not postazione:
				break
			var risposta: Dictionary = await chiedi(r["messaggi"])
			if risposta.is_empty():
				risposta = {"tipo": "errore", "testo": ultimo_errore}
			await rete.rispondi_ia(r["stanza"], r["id"], risposta)
			servite += 1
		await get_tree().create_timer(2.0).timeout


func _richiesta(indirizzo: String, metodo: int, corpo: Variant, attesa: float) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = attesa
	http.accept_gzip = false
	add_child(http)
	var testo: String = "" if metodo == HTTPClient.METHOD_GET else JSON.stringify(corpo)
	if http.request(indirizzo, ["Content-Type: application/json"], metodo, testo) != OK:
		http.queue_free()
		return {"ok": false, "codice": 0, "dati": null}
	var esito: Array = await http.request_completed
	http.queue_free()
	var dati: Variant = JSON.parse_string(PackedByteArray(esito[3]).get_string_from_utf8())
	return {"ok": esito[0] == HTTPRequest.RESULT_SUCCESS and esito[1] == 200, "codice": esito[1], "dati": dati}
