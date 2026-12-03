class_name Partita
extends RefCounted
## Stato di una partita e motore dell'avventura: luoghi, azioni, indizi,
## orologi degli antagonisti, eventi e finali. Non contiene interfaccia.
##
## L'avventura e' un dizionario letto da un file JSON. Il suo testo non sta
## in questo repository: lo fornisce il Custode.

var avventura: Dictionary = {}
var ambientazione: Ambientazione
var dadi: Dadi
var gruppo: Array = []
var minuti: int = 0
var fatti: Dictionary = {}
var indizi: Dictionary = {}
var posizioni: Dictionary = {}
var orologi: Dictionary = {}
var azioni_fatte: Dictionary = {}
var eventi_scattati: Dictionary = {}
var visitati: Dictionary = {}
var diario: Array = []
var finale: String = ""
var scontro_richiesto: String = ""
var in_sospeso: Dictionary = {}
var munizioni: Dictionary = {}
## Creature gia' incontrate, per tipo: chi e' ferito resta ferito.
var branco: Dictionary = {}
var _resto_orologi: Dictionary = {}


static func nuova(dati_avventura: Dictionary, amb: Ambientazione, investigatori: Array, dadi_partita: Dadi = null) -> Partita:
	var p := Partita.new()
	p.avventura = dati_avventura
	p.ambientazione = amb
	p.dadi = dadi_partita if dadi_partita != null else Dadi.new()
	p.gruppo = investigatori
	var inizio: Dictionary = dati_avventura.get("inizio", {})
	for inv in investigatori:
		p.posizioni[inv.nome] = inizio.get("luogo", "")
	p.visitati[inizio.get("luogo", "")] = true
	for id in dati_avventura.get("orologi", {}):
		p.orologi[id] = int(dati_avventura["orologi"][id].get("valore", 0))
		p._resto_orologi[id] = 0
	if inizio.has("testo"):
		p._scrivi("narrazione", inizio["testo"])
	p._controlla_eventi(null)
	return p


# --- Lettura dello stato -------------------------------------------------

func ora() -> String:
	var parti: PackedStringArray = str(avventura.get("inizio", {}).get("ora", "00:00")).split(":")
	var totale: int = int(parti[0]) * 60 + int(parti[1]) + minuti
	return "%02d:%02d" % [(totale / 60) % 24, totale % 60]


func luogo_di(inv: Investigatore) -> String:
	return posizioni.get(inv.nome, "")


func presenti(luogo: String) -> Array:
	var elenco: Array = []
	for inv in gruppo:
		if posizioni.get(inv.nome, "") == luogo and not inv.morto:
			elenco.append(inv)
	return elenco


func luogo(id: String) -> Dictionary:
	return avventura.get("luoghi", {}).get(id, {})


## Uscite percorribili dal luogo dell'investigatore.
func uscite(inv: Investigatore) -> Array:
	var elenco: Array = []
	for u in luogo(luogo_di(inv)).get("uscite", []):
		if valuta(u.get("condizione", {}), inv):
			elenco.append(u)
	return elenco


## Azioni che il gioco puo' proporre come pulsanti in questo momento.
func azioni_disponibili(inv: Investigatore) -> Array:
	var elenco: Array = []
	if not finale.is_empty() or not in_sospeso.is_empty() or not scontro_richiesto.is_empty():
		return elenco
	for a in avventura.get("azioni", []):
		if a.get("luogo", "") != "" and a["luogo"] != luogo_di(inv):
			continue
		if a.get("una_volta", true) and azioni_fatte.has(a["id"]):
			continue
		if not valuta(a.get("condizione", {}), inv):
			continue
		elenco.append(a)
	return elenco


# --- Condizioni ----------------------------------------------------------

## Condizioni: {"fatto": id}, {"indizio": id}, {"luogo": id}, {"visitato": id},
## {"minuti_almeno": n}, {"orologio": [id, n]}, {"oggetto": nome},
## {"professione": nome}, {"abilita_almeno": [abilita, valore]},
## {"qualcuno_in": [luoghi]}, {"tutti_in": [luoghi]}, {"qualcuno_attivo": [luoghi]},
## {"non": c}, {"tutti": [c...]}, {"uno": [c...]}. Vuota = sempre vera.
func valuta(c: Dictionary, inv: Investigatore = null) -> bool:
	if c.is_empty():
		return true
	if c.has("tutti"):
		for sotto in c["tutti"]:
			if not valuta(sotto, inv):
				return false
		return true
	if c.has("uno"):
		for sotto in c["uno"]:
			if valuta(sotto, inv):
				return true
		return false
	if c.has("non"):
		return not valuta(c["non"], inv)
	if c.has("fatto"):
		return fatti.has(c["fatto"])
	if c.has("indizio"):
		return indizi.has(c["indizio"])
	if c.has("visitato"):
		return visitati.has(c["visitato"])
	if c.has("minuti_almeno"):
		return minuti >= int(c["minuti_almeno"])
	if c.has("orologio"):
		return orologi.get(c["orologio"][0], 0) >= int(c["orologio"][1])
	if c.has("luogo"):
		if inv != null:
			return luogo_di(inv) == c["luogo"]
		return not presenti(c["luogo"]).is_empty()
	if c.has("qualcuno_in"):
		for membro in gruppo:
			if not membro.morto and c["qualcuno_in"].has(posizioni.get(membro.nome, "")):
				return true
		return false
	if c.has("qualcuno_attivo"):
		for membro in gruppo:
			if membro.puo_agire() and c["qualcuno_attivo"].has(posizioni.get(membro.nome, "")):
				return true
		return false
	if c.has("tutti_in"):
		for membro in gruppo:
			if not membro.morto and not c["tutti_in"].has(posizioni.get(membro.nome, "")):
				return false
		return true
	if c.has("professione"):
		for membro in (presenti(luogo_di(inv)) if inv != null else gruppo):
			if membro.professione == c["professione"]:
				return true
		return false
	if c.has("abilita_almeno"):
		for membro in (presenti(luogo_di(inv)) if inv != null else gruppo):
			if membro.valore(c["abilita_almeno"][0]) >= int(c["abilita_almeno"][1]):
				return true
		return false
	if c.has("oggetto"):
		for membro in gruppo:
			if membro.oggetti.has(c["oggetto"]) and (inv == null or luogo_di(membro) == luogo_di(inv)):
				return true
		return false
	return false


# --- Movimento e tempo ---------------------------------------------------

## Sposta l'investigatore; chi e' nello stesso luogo lo segue, se richiesto.
func muovi(inv: Investigatore, verso: String, con_il_gruppo: bool = true) -> bool:
	if not finale.is_empty() or not in_sospeso.is_empty() or not scontro_richiesto.is_empty():
		return false
	var scelta: Dictionary = {}
	for u in uscite(inv):
		if u.get("verso", "") == verso:
			scelta = u
	if scelta.is_empty():
		return false
	var partenza: String = luogo_di(inv)
	var chi: Array = presenti(partenza) if con_il_gruppo else [inv]
	for membro in chi:
		if membro.puo_agire() or membro == inv:
			posizioni[membro.nome] = verso
	var primo_arrivo: bool = not visitati.has(verso)
	visitati[verso] = true
	_scrivi("spostamento", luogo(verso).get("nome", verso), {"luogo": verso})
	if primo_arrivo and luogo(verso).has("descrizione"):
		_scrivi("narrazione", luogo(verso)["descrizione"], {"luogo": verso})
	elif not primo_arrivo and luogo(verso).has("breve"):
		_scrivi("narrazione", luogo(verso)["breve"], {"luogo": verso})
	avanza_tempo(int(scelta.get("minuti", 1)), inv)
	return true


## Fa passare il tempo: avanzano gli orologi a cadenza e scattano gli eventi.
func avanza_tempo(quanti: int, inv: Investigatore = null) -> void:
	if quanti > 0:
		minuti += quanti
		for id in orologi:
			var ogni: int = int(avventura["orologi"][id].get("ogni_minuti", 0))
			if ogni <= 0 or not valuta(avventura["orologi"][id].get("attivo_se", {}), inv):
				continue
			_resto_orologi[id] += quanti
			while _resto_orologi[id] >= ogni:
				_resto_orologi[id] -= ogni
				_avanza_orologio(id, 1, inv)
	_controlla_eventi(inv)


func _avanza_orologio(id: String, passi: int, inv: Investigatore) -> void:
	var definizione: Dictionary = avventura["orologi"][id]
	var massimo: int = int(definizione.get("massimo", 6))
	for i in range(passi):
		if orologi[id] >= massimo:
			return
		orologi[id] += 1
		var effetti: Array = definizione.get("passi", {}).get(str(orologi[id]), [])
		applica(effetti, inv)


func _controlla_eventi(inv: Investigatore) -> void:
	var scattato: bool = true
	while scattato and finale.is_empty():
		scattato = false
		for e in avventura.get("eventi", []):
			if eventi_scattati.has(e["id"]) and e.get("una_volta", true):
				continue
			if valuta(e.get("quando", {}), inv):
				eventi_scattati[e["id"]] = true
				applica(e.get("effetti", []), inv)
				scattato = e.get("una_volta", true)
	if finale.is_empty():
		for f in avventura.get("finali", []):
			if f.has("condizione") and valuta(f["condizione"], inv):
				_chiudi(f["id"])
				return


# --- Azioni --------------------------------------------------------------

## Esegue un'azione. Se prevede una prova fallita che si puo' forzare o
## pagare con la Fortuna, la partita resta "in sospeso": l'interfaccia chiama
## poi forza_sospeso(), fortuna_sospeso() oppure accetta_sospeso().
func esegui(id_azione: String, inv: Investigatore, abilita_scelta: String = "") -> Dictionary:
	var azione: Dictionary = {}
	for a in azioni_disponibili(inv):
		if a["id"] == id_azione:
			azione = a
	if azione.is_empty():
		return {"valida": false}
	_scrivi("azione", azione.get("etichetta", id_azione), {"chi": inv.nome})
	if not azione.has("prova"):
		_concludi(azione, inv, {}, Prove.NORMALE)
		return {"valida": true, "prova": {}, "in_sospeso": false}
	var prova: Dictionary = azione["prova"]
	var nome_abilita: String = abilita_scelta
	if nome_abilita.is_empty() or not prova.get("abilita", []).has(nome_abilita):
		nome_abilita = migliore_abilita(inv, prova.get("abilita", []))
	var difficolta: int = _difficolta(prova.get("difficolta", "normale"))
	var bonus: int = int(prova.get("bonus", 0)) + int(prova.get("bonus_per", {}).get(inv.professione, 0))
	var r: Dictionary = Prove.tiro_abilita(dadi, inv.valore(nome_abilita), difficolta, bonus, int(prova.get("penalita", 0)))
	r["abilita"] = nome_abilita
	r["chi"] = inv.nome
	_scrivi("tiro", "%s: %d su %d, %s" % [nome_abilita, r["tiro"], r["soglia"], Prove.nome_livello(r["livello"])], {"chi": inv.nome, "prova": r})
	var forzabile: bool = prova.get("forzabile", true) and ambientazione.regola("tiro_forzato", true) and Prove.forzabile(r)
	var fortuna: bool = ambientazione.regola("spesa_fortuna", true) and r["fortuna_necessaria"] > 0 and inv.fortuna >= r["fortuna_necessaria"]
	if not r["riuscito"] and (forzabile or fortuna):
		in_sospeso = {"azione": azione, "chi": inv.nome, "prova": r, "forzabile": forzabile, "fortuna": fortuna}
		return {"valida": true, "prova": r, "in_sospeso": true, "forzabile": forzabile, "fortuna": fortuna}
	_concludi(azione, inv, r, r["livello"])
	return {"valida": true, "prova": r, "in_sospeso": false}


func forza_sospeso() -> Dictionary:
	if in_sospeso.is_empty() or not in_sospeso["forzabile"]:
		return {}
	var inv: Investigatore = _trova(in_sospeso["chi"])
	var azione: Dictionary = in_sospeso["azione"]
	var r: Dictionary = Prove.forza(dadi, in_sospeso["prova"])
	r["abilita"] = in_sospeso["prova"]["abilita"]
	in_sospeso = {}
	_scrivi("tiro", "Tiro forzato, %s: %d su %d, %s" % [r["abilita"], r["tiro"], r["soglia"], Prove.nome_livello(r["livello"])], {"chi": inv.nome, "prova": r})
	_concludi(azione, inv, r, r["livello"])
	return r


func fortuna_sospeso() -> Dictionary:
	if in_sospeso.is_empty() or not in_sospeso["fortuna"]:
		return {}
	var inv: Investigatore = _trova(in_sospeso["chi"])
	var azione: Dictionary = in_sospeso["azione"]
	var r: Dictionary = in_sospeso["prova"]
	if not Prove.spendi_fortuna(r, inv):
		return {}
	in_sospeso = {}
	_scrivi("tiro", "%s spende %d punti Fortuna" % [inv.nome, r["fortuna_spesa"]], {"chi": inv.nome, "prova": r})
	_concludi(azione, inv, r, r["livello"])
	return r


func accetta_sospeso() -> void:
	if in_sospeso.is_empty():
		return
	var inv: Investigatore = _trova(in_sospeso["chi"])
	var azione: Dictionary = in_sospeso["azione"]
	var r: Dictionary = in_sospeso["prova"]
	in_sospeso = {}
	_concludi(azione, inv, r, r["livello"])


## Tra piu' abilita' ammesse sceglie quella in cui l'investigatore e' migliore.
func migliore_abilita(inv: Investigatore, ammesse: Array) -> String:
	var scelta: String = ""
	for nome_abilita in ammesse:
		if scelta.is_empty() or inv.valore(nome_abilita) > inv.valore(scelta):
			scelta = nome_abilita
	return scelta


## Applica gli esiti dell'azione. I gradi sono cumulativi: un successo Estremo
## rivela anche cio' che rivelano il Normale e l'Arduo.
func _concludi(azione: Dictionary, inv: Investigatore, prova: Dictionary, grado: int) -> void:
	azioni_fatte[azione["id"]] = true
	var esiti: Dictionary = azione.get("esiti", {})
	var riuscito: bool = prova.is_empty() or prova["riuscito"]
	applica(esiti.get("sempre", []), inv)
	if riuscito:
		if not prova.is_empty():
			inv.spunta(prova["abilita"])
		applica(esiti.get("successo", []), inv)
		if grado >= Prove.ARDUO:
			applica(esiti.get("arduo", []), inv)
		if grado >= Prove.ESTREMO:
			applica(esiti.get("estremo", []), inv)
	else:
		applica(esiti.get("fallimento", []), inv)
		if grado == Prove.DISASTRO or prova.get("conseguenze", false):
			applica(esiti.get("disastro", []), inv)
		# Un'azione fallita si puo' ritentare solo se l'avventura lo dice.
		if azione.get("ritentabile", false):
			azioni_fatte.erase(azione["id"])
	avanza_tempo(int(azione.get("minuti", 5)), inv)


# --- Effetti -------------------------------------------------------------

## Effetti: {"testo"}, {"indizio"}, {"fatto"}, {"togli_fatto"}, {"oggetto"},
## {"sanita": "1/1D4", "chi": "presenti"|"attivo"|"tutti"}, {"orologio": [id, n]},
## {"tempo": minuti}, {"sposta": luogo}, {"danno": "1D6"}, {"scontro": id},
## {"fortuna_gruppo": {"successo": [...], "fallimento": [...]}}, {"finale": id}.
## Ogni effetto puo' avere "se": condizione.
func applica(effetti: Array, inv: Investigatore = null) -> void:
	for e in effetti:
		if not finale.is_empty():
			return
		if e.has("se") and not valuta(e["se"], inv):
			continue
		if e.has("testo"):
			_scrivi("narrazione", e["testo"], {"privato": e.get("solo_a", "")})
		if e.has("indizio"):
			_trova_indizio(e["indizio"], inv)
		if e.has("fatto"):
			fatti[e["fatto"]] = true
		if e.has("togli_fatto"):
			fatti.erase(e["togli_fatto"])
		if e.has("oggetto") and inv != null:
			inv.oggetti.append(e["oggetto"])
			_scrivi("oggetto", e["oggetto"], {"chi": inv.nome})
		if e.has("sanita"):
			for bersaglio in _bersagli(e.get("chi", "presenti"), inv):
				var formula: String = e["sanita"]
				# Perdita diversa per un investigatore specifico (per professione).
				var speciali: Dictionary = e.get("sanita_per", {})
				if speciali.has(bersaglio.professione):
					formula = speciali[bersaglio.professione]
				var s: Dictionary = Sanita.tiro(dadi, bersaglio, formula, ambientazione)
				_scrivi("sanita", "Tiro Sanità di %s: %d su %d, perde %d" % [bersaglio.nome, s["tiro"], s["san_prima"], s["perdita"]], {"chi": bersaglio.nome, "esito": s})
		if e.has("danno"):
			for bersaglio in _bersagli(e.get("chi", "attivo"), inv):
				var punti: int = dadi.tira(e["danno"])["totale"]
				var ferite: Dictionary = Combattimento.applica_danno(dadi, bersaglio, punti)
				_scrivi("danno", "%s subisce %d danni" % [bersaglio.nome, ferite["danno"]], {"chi": bersaglio.nome, "esito": ferite})
		if e.has("fortuna_gruppo"):
			var g: Dictionary = Prove.tiro_fortuna_gruppo(dadi, gruppo.filter(func(m): return not m.morto))
			_scrivi("tiro", "Tiro Fortuna di gruppo (%s): %d su %d" % [g["chi"], g["tiro"], g["valore"]], {"chi": g["chi"], "prova": g})
			applica(e["fortuna_gruppo"].get("successo" if g["riuscito"] else "fallimento", []), inv)
		if e.has("orologio"):
			_avanza_orologio(e["orologio"][0], int(e["orologio"][1]), inv)
		if e.has("sposta"):
			for bersaglio in _bersagli(e.get("chi", "presenti"), inv):
				posizioni[bersaglio.nome] = e["sposta"]
			_scrivi("spostamento", luogo(e["sposta"]).get("nome", e["sposta"]), {"luogo": e["sposta"]})
			if not visitati.has(e["sposta"]) and luogo(e["sposta"]).has("descrizione"):
				_scrivi("narrazione", luogo(e["sposta"])["descrizione"], {"luogo": e["sposta"]})
			visitati[e["sposta"]] = true
		if e.has("azzera_orologio"):
			orologi[e["azzera_orologio"]] = 0
			_resto_orologi[e["azzera_orologio"]] = 0
		if e.has("togli_oggetto"):
			for membro in gruppo:
				membro.oggetti.erase(e["togli_oggetto"])
		if e.has("tempo"):
			minuti += int(e["tempo"])
		if e.has("scontro"):
			scontro_richiesto = e["scontro"]
			_scrivi("scontro", e["scontro"])
		if e.has("finale"):
			_chiudi(e["finale"])


## Chiude lo scontro in corso e applica gli effetti del suo esito
## ("vittoria", "sconfitta" o "fuga").
func chiudi_scontro(esito: String) -> void:
	var definizione: Dictionary = avventura.get("scontri", {}).get(scontro_richiesto, {})
	_scrivi("scontro_fine", esito, {"scontro": scontro_richiesto})
	scontro_richiesto = ""
	var effetti: Variant = definizione.get(esito + "_esito", definizione.get(esito, []))
	applica(effetti if typeof(effetti) == TYPE_ARRAY else [], null)
	_controlla_eventi(null)


func _bersagli(chi: String, inv: Investigatore) -> Array:
	if chi == "tutti" or inv == null:
		return gruppo.filter(func(m): return not m.morto)
	if chi == "attivo":
		return [inv]
	return presenti(luogo_di(inv))


func _trova_indizio(id: String, inv: Investigatore) -> void:
	if indizi.has(id):
		return
	var chi: String = inv.nome if inv != null else ""
	indizi[id] = {"chi": chi, "minuti": minuti}
	var definizione: Dictionary = avventura.get("indizi", {}).get(id, {})
	_scrivi("indizio", definizione.get("titolo", id), {"indizio": id, "chi": chi, "testo": definizione.get("testo", "")})


func _chiudi(id: String) -> void:
	finale = id
	for f in avventura.get("finali", []):
		if f["id"] == id:
			_scrivi("finale", f.get("testo", ""), {"finale": id})


func _trova(nome_inv: String) -> Investigatore:
	for inv in gruppo:
		if inv.nome == nome_inv:
			return inv
	return null


func _difficolta(nome_difficolta: String) -> int:
	match nome_difficolta:
		"arduo":
			return Prove.ARDUO
		"estremo":
			return Prove.ESTREMO
	return Prove.NORMALE


func _scrivi(tipo: String, testo: String, extra: Dictionary = {}) -> void:
	var voce := {"tipo": tipo, "testo": testo, "minuti": minuti}
	voce.merge(extra)
	diario.append(voce)


# --- Controllo di un'avventura ------------------------------------------

## Cerca riferimenti rotti in un'avventura: luoghi, indizi, orologi e finali
## citati ma non definiti. Restituisce l'elenco dei problemi trovati.
static func controlla(a: Dictionary) -> Array:
	var problemi: Array = []
	var luoghi: Dictionary = a.get("luoghi", {})
	var id_finali: Array = []
	for f in a.get("finali", []):
		id_finali.append(f.get("id", ""))
	if not luoghi.has(a.get("inizio", {}).get("luogo", "")):
		problemi.append("Luogo iniziale non definito")
	for id in luoghi:
		for u in luoghi[id].get("uscite", []):
			if not luoghi.has(u.get("verso", "")):
				problemi.append("Uscita da %s verso un luogo che non esiste: %s" % [id, u.get("verso", "")])
	var visti: Dictionary = {}
	for az in a.get("azioni", []):
		var id_azione: String = az.get("id", "")
		if visti.has(id_azione):
			problemi.append("Azione doppia: %s" % id_azione)
		visti[id_azione] = true
		if az.get("luogo", "") != "" and not luoghi.has(az["luogo"]):
			problemi.append("Azione %s in un luogo che non esiste: %s" % [id_azione, az["luogo"]])
		for ramo in az.get("esiti", {}):
			_controlla_effetti(a, az["esiti"][ramo], "azione " + id_azione, problemi, luoghi, id_finali)
	for ev in a.get("eventi", []):
		_controlla_effetti(a, ev.get("effetti", []), "evento " + ev.get("id", ""), problemi, luoghi, id_finali)
	for id in a.get("orologi", {}):
		for passo in a["orologi"][id].get("passi", {}):
			_controlla_effetti(a, a["orologi"][id]["passi"][passo], "orologio " + id, problemi, luoghi, id_finali)
	return problemi


static func _controlla_effetti(a: Dictionary, effetti: Array, dove: String, problemi: Array, luoghi: Dictionary, id_finali: Array) -> void:
	for e in effetti:
		if e.has("indizio") and not a.get("indizi", {}).has(e["indizio"]):
			problemi.append("%s: indizio non definito: %s" % [dove, e["indizio"]])
		if e.has("orologio") and not a.get("orologi", {}).has(e["orologio"][0]):
			problemi.append("%s: orologio non definito: %s" % [dove, e["orologio"][0]])
		if e.has("sposta") and not luoghi.has(e["sposta"]):
			problemi.append("%s: luogo non definito: %s" % [dove, e["sposta"]])
		if e.has("finale") and not id_finali.has(e["finale"]):
			problemi.append("%s: finale non definito: %s" % [dove, e["finale"]])
		if e.has("scontro") and not a.get("scontri", {}).has(e["scontro"]):
			problemi.append("%s: scontro non definito: %s" % [dove, e["scontro"]])
		if e.has("fortuna_gruppo"):
			for ramo in e["fortuna_gruppo"]:
				_controlla_effetti(a, e["fortuna_gruppo"][ramo], dove, problemi, luoghi, id_finali)


# --- Salvataggio ---------------------------------------------------------

func in_dizionario() -> Dictionary:
	var schede: Array = []
	for inv in gruppo:
		schede.append(inv.in_dizionario())
	return {
		"avventura": avventura.get("id", ""), "minuti": minuti, "fatti": fatti,
		"indizi": indizi, "posizioni": posizioni, "orologi": orologi,
		"resto_orologi": _resto_orologi, "azioni_fatte": azioni_fatte,
		"eventi_scattati": eventi_scattati, "visitati": visitati,
		"diario": diario, "finale": finale, "gruppo": schede,
		"munizioni": munizioni, "scontro_richiesto": scontro_richiesto, "branco": branco,
	}


static func da_dizionario(d: Dictionary, dati_avventura: Dictionary, amb: Ambientazione, dadi_partita: Dadi = null) -> Partita:
	var p := Partita.new()
	p.avventura = dati_avventura
	p.ambientazione = amb
	p.dadi = dadi_partita if dadi_partita != null else Dadi.new()
	for scheda in d.get("gruppo", []):
		p.gruppo.append(Investigatore.da_dizionario(scheda, amb))
	p.minuti = int(d.get("minuti", 0))
	p.fatti = d.get("fatti", {})
	p.indizi = d.get("indizi", {})
	p.posizioni = d.get("posizioni", {})
	p.azioni_fatte = d.get("azioni_fatte", {})
	p.eventi_scattati = d.get("eventi_scattati", {})
	p.visitati = d.get("visitati", {})
	p.diario = d.get("diario", [])
	p.finale = d.get("finale", "")
	p.scontro_richiesto = d.get("scontro_richiesto", "")
	for chiave in d.get("munizioni", {}):
		p.munizioni[chiave] = int(d["munizioni"][chiave])
	p.branco = d.get("branco", {})
	for id in d.get("orologi", {}):
		p.orologi[id] = int(d["orologi"][id])
	for id in d.get("resto_orologi", {}):
		p._resto_orologi[id] = int(d["resto_orologi"][id])
	return p
