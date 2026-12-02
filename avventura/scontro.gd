class_name Scontro
extends RefCounted
## Uno scontro dentro un'avventura. Procede da solo finche' serve una scelta
## del giocatore: allora "attesa" dice chi deve scegliere e opzioni() che cosa.
##
## Uso: var s := Scontro.avvia(partita, id); poi, finche' non e' finito,
## leggere s.attesa e s.opzioni() e chiamare s.scegli(opzione).

var partita: Partita
var id: String = ""
var definizione: Dictionary = {}
var investigatori: Array = []
var creature: Array = []
var numero_round: int = 0
var finito: bool = false
var esito: String = ""
var attesa: Dictionary = {}
var avvinghiati: Dictionary = {}
var veleno: Dictionary = {}
var fuggiti: Array = []
var _spina_usata: Dictionary = {}
var _ordine: Array = []
var _indice: int = 0
var _tipo: Dictionary = {}


static func avvia(p: Partita, id_scontro: String) -> Scontro:
	var s := Scontro.new()
	s.partita = p
	s.id = id_scontro
	s.definizione = p.avventura.get("scontri", {}).get(id_scontro, {})
	var zona: String = s.definizione.get("zona", "")
	for inv in p.gruppo:
		if inv.morto:
			continue
		if zona.is_empty() or p.luogo(p.luogo_di(inv)).get("zona", "") == zona:
			s.investigatori.append(inv)
	s._tipo = p.avventura.get("creature", {}).get(s.definizione.get("creatura", ""), {})
	var quante: int = int(s.definizione.get("numero_fisso", s.investigatori.size()))
	for i in range(quante):
		var dati: Dictionary = s._tipo.duplicate(true)
		dati["nome"] = "%s %d" % [s._tipo.get("nome", "Creatura"), i + 1]
		s.creature.append(Investigatore.crea(dati, p.ambientazione))
	s._nuovo_round()
	s.avanza()
	return s


# --- Stato ---------------------------------------------------------------

func attivi() -> Array:
	return investigatori.filter(func(m): return m.puo_agire() and not fuggiti.has(m.nome))


func creature_in_piedi() -> Array:
	return creature.filter(func(c): return c.puo_agire())


## Armi utilizzabili adesso: sempre a mani nude, piu' gli oggetti che
## l'avventura definisce come armi (le armi da fuoco solo se cariche).
func armi_di(inv: Investigatore) -> Array:
	var elenco: Array = [{"id": "disarmato", "arma": partita.ambientazione.arma("disarmato")}]
	var tabella: Dictionary = partita.avventura.get("armi", {})
	for oggetto in inv.oggetti:
		if not tabella.has(oggetto):
			continue
		var arma: Dictionary = tabella[oggetto]
		if not arma.get("mischia", true) and colpi_rimasti(inv, oggetto) <= 0:
			continue
		elenco.append({"id": oggetto, "arma": arma})
	return elenco


func colpi_rimasti(inv: Investigatore, oggetto: String) -> int:
	var chiave: String = inv.nome + "|" + oggetto
	if not partita.munizioni.has(chiave):
		partita.munizioni[chiave] = int(partita.avventura.get("armi", {}).get(oggetto, {}).get("munizioni", 0))
	return partita.munizioni[chiave]


func conosce_punti_deboli() -> bool:
	var speciale: Dictionary = _tipo.get("speciali", {}).get("tiro_mirato", {})
	return not speciale.is_empty() and partita.indizi.has(speciale.get("richiede_indizio", ""))


## Dadi penalita' dovuti al luogo e alle condizioni (buio, pavimento, veleno).
func penalita_di(chi: Investigatore, e_creatura: bool) -> int:
	var totale: int = 0
	for voce in definizione.get("penalita", []):
		if e_creatura and not voce.get("anche_creature", false):
			continue
		if partita.valuta(voce.get("se", {}), null):
			totale += int(voce.get("valore", 1))
	if veleno.get(chi.nome, 0) > 0:
		totale += 1
	return totale


func _limita(penalita: int) -> int:
	return mini(penalita, int(definizione.get("penalita_massima", 2)))


## Scelte possibili per chi e' in attesa.
func opzioni() -> Array:
	var elenco: Array = []
	if attesa.is_empty():
		return elenco
	var inv: Investigatore = _investigatore(attesa["chi"])
	if attesa["tipo"] == "risposta":
		elenco.append({"risposta": Combattimento.SCHIVATA})
		for voce in armi_di(inv):
			if voce["arma"].get("mischia", true):
				elenco.append({"risposta": Combattimento.CONTRATTACCO, "arma": voce["id"]})
		return elenco
	var mirato: bool = conosce_punti_deboli()
	for c in creature_in_piedi():
		for voce in armi_di(inv):
			var base := {"bersaglio": c.nome, "arma": voce["id"]}
			if voce["arma"].get("mischia", true):
				elenco.append(base.merged({"azione": "attacca"}))
				if mirato:
					elenco.append(base.merged({"azione": "attacca", "mirato": true}))
			else:
				var massimo: int = mini(int(voce["arma"].get("colpi_round", 1)), colpi_rimasti(inv, voce["id"]))
				for n in range(1, massimo + 1):
					elenco.append(base.merged({"azione": "spara", "colpi": n}))
					if mirato:
						elenco.append(base.merged({"azione": "spara", "colpi": n, "mirato": true}))
	for nome_creatura in avvinghiati:
		elenco.append({"azione": "libera", "creatura": nome_creatura})
	for compagno in investigatori:
		if compagno != inv and not compagno.morto and (compagno.svenuto or compagno.morente) and not fuggiti.has(compagno.nome):
			elenco.append({"azione": "soccorri", "bersaglio": compagno.nome})
	if definizione.has("ritirata") and not avvinghiati.values().has(inv.nome):
		elenco.append({"azione": "fuggi"})
	elenco.append({"azione": "passa"})
	return elenco


# --- Avanzamento ---------------------------------------------------------

## Fa procedere lo scontro finche' non serve una scelta o non finisce.
func avanza() -> void:
	while not finito and attesa.is_empty():
		if _controlla_fine():
			return
		if _indice >= _ordine.size():
			_fine_round()
			continue
		var attore: Investigatore = _ordine[_indice]
		_indice += 1
		if not attore.puo_agire() or fuggiti.has(attore.nome):
			continue
		if creature.has(attore):
			_turno_creatura(attore)
		elif attore.salta_prossimo_attacco:
			attore.salta_prossimo_attacco = false
		else:
			attesa = {"tipo": "turno", "chi": attore.nome}


func scegli(opzione: Dictionary) -> void:
	if finito or attesa.is_empty():
		return
	var inv: Investigatore = _investigatore(attesa["chi"])
	if attesa["tipo"] == "risposta":
		var attaccante: Investigatore = _creatura(attesa["attaccante"])
		attesa = {}
		_morso(attaccante, inv, opzione)
	else:
		attesa = {}
		match opzione.get("azione", "passa"):
			"attacca":
				_attacca(inv, opzione)
			"spara":
				_spara(inv, opzione)
			"libera":
				_libera(inv, opzione["creatura"])
			"soccorri":
				var r: Dictionary = Combattimento.primo_soccorso(partita.dadi, inv, _investigatore(opzione["bersaglio"]))
				_nota("%s soccorre %s: %s" % [inv.nome, opzione["bersaglio"], "riuscito" if r["riuscito"] else "fallito"])
			"fuggi":
				_fuggi(inv)
			_:
				_nota("%s aspetta" % inv.nome)
	avanza()


func _nuovo_round() -> void:
	numero_round += 1
	var partecipanti: Array = []
	for inv in investigatori:
		inv.nuovo_round()
		var pronta: bool = false
		for voce in armi_di(inv):
			if not voce["arma"].get("mischia", true):
				pronta = true
		partecipanti.append({"chi": inv, "arma_pronta": pronta})
	for c in creature:
		c.nuovo_round()
		partecipanti.append({"chi": c})
	_ordine = []
	for voce in Combattimento.ordine(partecipanti):
		_ordine.append(voce["chi"])
	_indice = 0


func _fine_round() -> void:
	for inv in investigatori:
		if inv.morente:
			Combattimento.tiro_morente(partita.dadi, inv)
			if inv.morto:
				_nota("%s muore" % inv.nome)
		if veleno.get(inv.nome, 0) > 0:
			veleno[inv.nome] -= 1
	if not _controlla_fine():
		_nuovo_round()


func _controlla_fine() -> bool:
	if finito:
		return true
	if creature_in_piedi().is_empty():
		_chiudi("vittoria")
	elif attivi().is_empty():
		_chiudi("fuga" if not fuggiti.is_empty() else "sconfitta")
	return finito


func _chiudi(come: String) -> void:
	finito = true
	esito = come
	attesa = {}
	for inv in investigatori:
		inv.in_copertura = false
		inv.salta_prossimo_attacco = false
	partita.chiudi_scontro(come)


# --- Turno delle creature ------------------------------------------------

func _turno_creatura(c: Investigatore) -> void:
	var speciali: Dictionary = _tipo.get("speciali", {})
	if avvinghiati.has(c.nome):
		var vittima: Investigatore = _investigatore(avvinghiati[c.nome])
		var punti: int = partita.dadi.tira(speciali["avvinghiare"].get("danno_round", "1D3"))["totale"]
		Combattimento.applica_danno(partita.dadi, vittima, punti)
		_nota("%s, avvinghiato a %s, infligge %d danni" % [c.nome, vittima.nome, punti])
		if not vittima.puo_agire():
			avvinghiati.erase(c.nome)
		return
	var bersagli: Array = attivi()
	if bersagli.is_empty():
		return
	var bersaglio: Investigatore = bersagli[creature.find(c) % bersagli.size()]
	if speciali.has("spina") and not _spina_usata.has(c.nome):
		_spina_usata[c.nome] = true
		_spina(c, bersaglio, speciali["spina"])
		return
	attesa = {"tipo": "risposta", "chi": bersaglio.nome, "attaccante": c.nome}


## Spina avvelenata: si evita solo con Schivare, con un dado penalita' se
## non si sa che cosa significa quando la creatura mostra la schiena.
func _spina(c: Investigatore, bersaglio: Investigatore, regola: Dictionary) -> void:
	var ignari: bool = true
	for indizio in regola.get("conosciuta_con", []):
		if partita.indizi.has(indizio):
			ignari = false
	var pen_difesa: int = penalita_di(bersaglio, false) + (int(regola.get("penalita_difesa_se_ignari", 1)) if ignari else 0)
	var att: Dictionary = Prove.tiro_abilita(partita.dadi, c.valore("Spina Proiettile"), Prove.NORMALE, 0, _limita(penalita_di(c, true)))
	var dif: Dictionary = Prove.tiro_abilita(partita.dadi, bersaglio.valore("Schivare"), Prove.NORMALE, 0, _limita(pen_difesa))
	bersaglio.risposte_round += 1
	var grado_att: int = att["livello"] if att["riuscito"] else Prove.FALLIMENTO
	var grado_dif: int = dif["livello"] if dif["riuscito"] else Prove.FALLIMENTO
	if grado_att <= Prove.FALLIMENTO or grado_att <= grado_dif:
		_nota("%s lancia una spina contro %s: mancato" % [c.nome, bersaglio.nome])
		return
	var resistenza: Dictionary = Prove.tiro_abilita(partita.dadi, bersaglio.car("COS"), Prove.ESTREMO)
	if resistenza["riuscito"]:
		_nota("%s colpisce %s con una spina, ma il veleno non fa effetto" % [c.nome, bersaglio.nome])
		return
	var durata: int = partita.dadi.tira(regola.get("effetto", {}).get("round", "1D6+1"))["totale"]
	veleno[bersaglio.nome] = durata
	_nota("%s colpisce %s con una spina: vista annebbiata per %d round" % [c.nome, bersaglio.nome, durata])


func _morso(c: Investigatore, bersaglio: Investigatore, scelta: Dictionary) -> void:
	var arma := {"nome": "Morso", "danno": _tipo.get("danno", "1D3"), "abilita": "Combattere (Rissa)", "trafigge": false}
	var arma_difesa: Dictionary = _arma(bersaglio, scelta.get("arma", "disarmato"))
	var r: Dictionary = Combattimento.attacco_mischia(partita.dadi, c, bersaglio, arma, scelta.get("risposta", Combattimento.SCHIVATA), {
		"penalita": _limita(penalita_di(c, true)), "penalita_difensore": _limita(penalita_di(bersaglio, false)),
		"arma_difensore": arma_difesa, "danno_estremo": not _tipo.get("speciali", {}).has("avvinghiare"),
	})
	match r["esito"]:
		"colpito":
			_nota("%s morde %s: %d danni" % [c.nome, bersaglio.nome, r["danno"]], r)
			if r["estremo"] and _tipo.get("speciali", {}).has("avvinghiare") and bersaglio.puo_agire():
				avvinghiati[c.nome] = bersaglio.nome
				_nota("%s si avvinghia a %s" % [c.nome, bersaglio.nome])
		"contrattacco":
			_nota("%s respinge %s e gli infligge %d danni" % [bersaglio.nome, c.nome, r["danno_al_attaccante"]], r)
		_:
			_nota("%s attacca %s: mancato" % [c.nome, bersaglio.nome], r)


# --- Azioni degli investigatori -----------------------------------------

func _attacca(inv: Investigatore, o: Dictionary) -> void:
	var c: Investigatore = _creatura(o["bersaglio"])
	var mirato: bool = o.get("mirato", false)
	# Le creature contrattaccano sempre, tranne quando sono avvinghiate.
	var risposta: String = Combattimento.NESSUNA if avvinghiati.has(c.nome) else _tipo.get("risposta", Combattimento.CONTRATTACCO)
	var r: Dictionary = Combattimento.attacco_mischia(partita.dadi, inv, c, _arma(inv, o["arma"]), risposta, {
		"penalita": _limita(penalita_di(inv, false) + (1 if mirato else 0)),
		"penalita_difensore": _limita(penalita_di(c, true)), "ignora_armatura": mirato,
		"arma_difensore": {"danno": _tipo.get("danno", "1D3"), "abilita": "Combattere (Rissa)"},
	})
	match r["esito"]:
		"colpito":
			_nota("%s colpisce %s: %d danni" % [inv.nome, c.nome, r["danno"]], r)
			_caduta(c)
		"contrattacco":
			_nota("%s manca e %s lo ferisce: %d danni" % [inv.nome, c.nome, r["danno_al_attaccante"]], r)
		_:
			_nota("%s attacca %s: mancato" % [inv.nome, c.nome], r)


func _spara(inv: Investigatore, o: Dictionary) -> void:
	var c: Investigatore = _creatura(o["bersaglio"])
	var mirato: bool = o.get("mirato", false)
	var colpi: int = mini(int(o.get("colpi", 1)), colpi_rimasti(inv, o["arma"]))
	var r: Dictionary = Combattimento.spara(partita.dadi, inv, c, _arma(inv, o["arma"]), {
		"colpi": colpi, "ignora_armatura": mirato,
		"penalita": maxi(_limita(penalita_di(inv, false) + (1 if mirato else 0) + (1 if colpi > 1 else 0)) - (1 if colpi > 1 else 0), 0),
	})
	partita.munizioni[inv.nome + "|" + o["arma"]] = colpi_rimasti(inv, o["arma"]) - r["colpi"].size()
	_nota("%s spara %d colpi a %s: %d danni" % [inv.nome, r["colpi"].size(), c.nome, r["danno_totale"]], r)
	_caduta(c)


func _libera(inv: Investigatore, nome_creatura: String) -> void:
	var regola: Dictionary = _tipo.get("speciali", {}).get("avvinghiare", {}).get("liberarsi", {})
	var r: Dictionary = Prove.tiro_abilita(partita.dadi, inv.valore(regola.get("abilita", "FOR")), Prove.ARDUO, 0, _limita(penalita_di(inv, false)))
	if r["riuscito"]:
		avvinghiati.erase(nome_creatura)
	_nota("%s cerca di staccare %s: %s" % [inv.nome, nome_creatura, "riuscito" if r["riuscito"] else "fallito"], r)


func _fuggi(inv: Investigatore) -> void:
	var inseguitore: Investigatore = creature_in_piedi()[0]
	var r: Dictionary = Prove.contrastato(partita.dadi, inv.car("DES"), inseguitore.car("DES"), {"penalita": _limita(penalita_di(inv, false))})
	if r["vincitore"] == "a":
		fuggiti.append(inv.nome)
		partita.posizioni[inv.nome] = definizione["ritirata"].get("verso", partita.luogo_di(inv))
		_nota("%s riesce a fuggire" % inv.nome, r)
	else:
		_nota("%s non riesce a fuggire" % inv.nome, r)


func _caduta(c: Investigatore) -> void:
	if not c.puo_agire():
		avvinghiati.erase(c.nome)
		_nota("%s e' a terra" % c.nome)


func _arma(inv: Investigatore, id_arma: String) -> Dictionary:
	for voce in armi_di(inv):
		if voce["id"] == id_arma:
			return voce["arma"]
	return partita.ambientazione.arma("disarmato")


func _investigatore(nome_inv: String) -> Investigatore:
	for inv in investigatori:
		if inv.nome == nome_inv:
			return inv
	return null


func _creatura(nome_creatura: String) -> Investigatore:
	for c in creature:
		if c.nome == nome_creatura:
			return c
	return null


func _nota(testo: String, dettagli: Dictionary = {}) -> void:
	partita._scrivi("scontro", testo, {"round": numero_round, "dettagli": dettagli})
