class_name VoceIA
extends Node
## La voce narrante di Gemini: il testo diventa parlato (PCM a 24 kHz) con la
## chiave Gemini del Custode IA, salvata solo su questo dispositivo.
## Ogni pagina letta resta in memoria sul dispositivo: rileggerla non costa.
## Se il servizio non risponde (tetto del piano gratuito, niente rete) si
## torna per un po' alla voce del dispositivo.

const BASE := "https://generativelanguage.googleapis.com/v1beta"
const CACHE := "user://voce_cache"
## Il modello piu' economico prima; se non risponde si prova l'altro.
const MODELLI := ["gemini-3.8-flash-lite-tts", "gemini-3.8-flash-tts"]
const VOCI := {"Charon": "Grave e pacata", "Algenib": "Roca", "Gacrux": "Matura", "Sulafat": "Calda", "Kore": "Femminile, ferma"}
## I pezzi in cui si divide una pagina: il primo corto, gli altri piu' lunghi.
const PRIMO := 160
const PEZZO := 420

signal pronto(percorso: String)

var chiave: String = ""
var voce: String = "Charon"
var ultimo_errore: String = ""
## Fino a quando (in secondi di gioco) non riprovare dopo un errore.
var _pausa_fino: float = 0.0
var _modello: int = 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE)


func pronta() -> bool:
	return not chiave.strip_edges().is_empty() and Time.get_ticks_msec() / 1000.0 >= _pausa_fino


func _file(testo: String) -> String:
	return "%s/%s_v2_%s.pcm" % [CACHE, voce, testo.sha256_text().substr(0, 24)]


## Divide il testo in pezzi a fine frase: il primo corto perche' la voce
## parta presto, gli altri piu' lunghi.
static func pezzi(testo: String) -> PackedStringArray:
	var frasi: PackedStringArray = []
	var corrente: String = ""
	for i in testo.length():
		var c: String = testo[i]
		corrente += c
		if c in [".", "!", "?", "\n"] and (i + 1 >= testo.length() or testo[i + 1] in [" ", "\n", "'", "\""]):
			if not corrente.strip_edges().is_empty():
				frasi.append(corrente.strip_edges())
			corrente = ""
	if not corrente.strip_edges().is_empty():
		frasi.append(corrente.strip_edges())
	var fuori: PackedStringArray = []
	var pezzo: String = ""
	for f in frasi:
		var limite: int = PRIMO if fuori.is_empty() else PEZZO
		if not pezzo.is_empty() and pezzo.length() + f.length() + 1 > limite:
			fuori.append(pezzo)
			pezzo = ""
		pezzo = f if pezzo.is_empty() else pezzo + " " + f
	if not pezzo.is_empty():
		fuori.append(pezzo)
	return fuori


var _in_corso: Dictionary = {}


## Comincia a preparare un pezzo senza aspettarlo (mentre suona il precedente).
func prepara(testo: String) -> void:
	var percorso: String = _file(testo)
	if FileAccess.file_exists(percorso) or _in_corso.has(percorso) or not pronta():
		return
	_genera(testo)


## Lo stream da suonare per questo testo, o null se Gemini non l'ha dato.
func parla(testo: String) -> AudioStreamWAV:
	var percorso: String = _file(testo)
	while _in_corso.has(percorso):
		await pronto
	if FileAccess.file_exists(percorso):
		return _stream(FileAccess.get_file_as_bytes(percorso))
	if not pronta():
		return null
	var pcm: PackedByteArray = await _genera(testo)
	return _stream(pcm) if not pcm.is_empty() else null


## Chiede l'audio a Gemini e lo salva sul dispositivo. Solo il testo da
## leggere: niente istruzioni, che la voce leggerebbe ad alta voce.
func _genera(testo: String) -> PackedByteArray:
	var percorso: String = _file(testo)
	_in_corso[percorso] = true
	var pcm: PackedByteArray = await _chiedi(testo)
	if not pcm.is_empty():
		var f := FileAccess.open(percorso, FileAccess.WRITE)
		if f != null:
			f.store_buffer(pcm)
			f.close()
	_in_corso.erase(percorso)
	pronto.emit(percorso)
	return pcm


func _chiedi(testo: String) -> PackedByteArray:
	var corpo := {
		"contents": [{"parts": [{"text": testo}]}],
		"generationConfig": {"responseModalities": ["AUDIO"],
			"speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voce}}}},
	}
	for tentativo in MODELLI.size():
		var modello: String = MODELLI[(_modello + tentativo) % MODELLI.size()]
		var r: Dictionary = await _richiesta("%s/models/%s:generateContent" % [BASE, modello], corpo)
		if r["ok"]:
			_modello = (_modello + tentativo) % MODELLI.size()
			var dati: String = _audio(r["dati"])
			if dati.is_empty():
				ultimo_errore = "Gemini non ha restituito l'audio."
				return PackedByteArray()
			ultimo_errore = ""
			return Marshalls.base64_to_raw(dati)
		if r["codice"] == 429:
			ultimo_errore = "Il piano gratuito di Gemini per oggi è esaurito: legge la voce del dispositivo."
			_pausa_fino = Time.get_ticks_msec() / 1000.0 + 600.0
			return PackedByteArray()
		if r["codice"] in [401, 403]:
			ultimo_errore = "La chiave Gemini non è valida per la voce."
			_pausa_fino = Time.get_ticks_msec() / 1000.0 + 600.0
			return PackedByteArray()
		# 404 o altro: si prova l'altro modello.
	ultimo_errore = "La voce Gemini non risponde: legge la voce del dispositivo."
	_pausa_fino = Time.get_ticks_msec() / 1000.0 + 120.0
	return PackedByteArray()


static func _audio(dati: Variant) -> String:
	if typeof(dati) != TYPE_DICTIONARY:
		return ""
	for c in dati.get("candidates", []):
		for p in c.get("content", {}).get("parts", []):
			if p.has("inlineData"):
				return str(p["inlineData"].get("data", ""))
	return ""


## PCM 16 bit mono a 24 kHz, come lo manda Gemini.
static func _stream(pcm: PackedByteArray) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 24000
	s.stereo = false
	s.data = pcm
	return s


func _richiesta(indirizzo: String, corpo: Dictionary) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 60.0
	http.accept_gzip = false
	add_child(http)
	var h := PackedStringArray(["Content-Type: application/json", "x-goog-api-key: " + chiave.strip_edges()])
	if http.request(indirizzo, h, HTTPClient.METHOD_POST, JSON.stringify(corpo)) != OK:
		http.queue_free()
		return {"ok": false, "codice": 0, "dati": null}
	var esito: Array = await http.request_completed
	http.queue_free()
	var dati: Variant = JSON.parse_string(PackedByteArray(esito[3]).get_string_from_utf8())
	return {"ok": esito[0] == HTTPRequest.RESULT_SUCCESS and esito[1] == 200, "codice": esito[1], "dati": dati}
