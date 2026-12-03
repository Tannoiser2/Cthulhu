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
var _caso := RandomNumberGenerator.new()

## Frasi di riserva, per le creature che non ne hanno di proprie.
const FRASI := {
	"colpisce": ["{c} colpisce {i}.", "{c} raggiunge {i} con violenza."],
	"manca": ["{c} attacca {i}, ma manca il bersaglio."],
	"schivato": ["{i} schiva l'attacco di {c}."],
	"ferito": ["{i} ferisce {c}.", "Il colpo di {i} va a segno su {c}."],
	"assorbito": ["Il colpo di {i} non riesce a ferire {c}."],
	"abbattuto": ["{c} crolla a terra."],
	"distrutto": ["Il colpo di {i} raggiunge {c}, che si sgretola e svanisce."],
	"mancato": ["{i} attacca {c}, ma manca."],
	"spina": ["{c} lancia qualcosa contro {i}."],
	"avvinghia": ["{c} afferra {i} e non lo lascia."],
}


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
	var id_tipo: String = s.definizione.get("creatura", "")
	s._tipo = p.avventura.get("creature", {}).get(id_tipo, {})
	if p.branco.has(id_tipo):
		# Lo stesso branco di prima: tornano solo i sopravvissuti, con le loro ferite.
		for superstite in p.branco[id_tipo]:
			if superstite.get("fuori", false):
				continue
			var dati_s: Dictionary = s._tipo.duplicate(true)
			dati_s["nome"] = superstite["nome"]
			var c: Investigatore = Investigatore.crea(dati_s, p.ambientazione)
			c.pf = int(superstite["pf"])
			s.creature.append(c)
	else:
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
	var esca: Dictionary = definizione.get("esca", {})
	if not esca.is_empty() and inv.oggetti.has(esca.get("oggetto", "")):
		elenco.append({"azione": "esca"})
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
			"esca":
				inv.oggetti.erase(definizione["esca"]["oggetto"])
				_nota(definizione["esca"].get("testo", "%s getta l'esca." % inv.nome))
				_chiudi("esca")
				return
			"fuggi":
				_fuggi(inv)
			_:
				_nota("%s aspetta" % inv.nome)
	avanza()


func _nuovo_round() -> void:
	partita.scorri_episodi()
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
	# Il branco ricorda chi e' ferito e chi e' fuori combattimento.
	var stato: Array = []
	for c in creature:
		stato.append({"nome": c.nome, "pf": c.pf, "fuori": not c.puo_agire() or come == "esca"})
	partita.branco[definizione.get("creatura", "")] = stato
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
	_racconta("spina", c, bersaglio)
	var att: Dictionary = Prove.tiro_abilita(partita.dadi, c.valore("Spina Proiettile"), Prove.NORMALE, 0, _limita(penalita_di(c, true)))
	var dif: Dictionary = Prove.tiro_abilita(partita.dadi, bersaglio.valore("Schivare"), Prove.NORMALE, 0, _limita(pen_difesa))
	bersaglio.risposte_round += 1
	var grado_att: int = att["livello"] if att["riuscito"] else Prove.FALLIMENTO
	var grado_dif: int = dif["livello"] if dif["riuscito"] else Prove.FALLIMENTO
	if grado_att <= Prove.FALLIMENTO or grado_att <= grado_dif:
		_nota("Le spine si piantano nel legno e nel muro: %s le ha evitate." % bersaglio.nome)
		return
	var resistenza: Dictionary = Prove.tiro_abilita(partita.dadi, bersaglio.car("COS"), Prove.ESTREMO)
	if resistenza["riuscito"]:
		_nota("Una spina si pianta nel collo di %s, che la strappa via. Per un attimo la vista trema, poi torna nitida: il veleno non ha fatto presa." % bersaglio.nome)
		return
	var durata: int = partita.dadi.tira(regola.get("effetto", {}).get("round", "1D6+1"))["totale"]
	veleno[bersaglio.nome] = durata
	_nota("Una spina si pianta nella pelle di %s. Il mondo si sdoppia e si annebbia: per %d round ogni gesto sarà più difficile." % [bersaglio.nome, durata])


func _morso(c: Investigatore, bersaglio: Investigatore, scelta: Dictionary) -> void:
	var arma := {"nome": "Morso", "danno": _tipo.get("danno", "1D3"), "abilita": "Combattere (Rissa)", "trafigge": false}
	var arma_difesa: Dictionary = _arma(bersaglio, scelta.get("arma", "disarmato"))
	var r: Dictionary = Combattimento.attacco_mischia(partita.dadi, c, bersaglio, arma, scelta.get("risposta", Combattimento.SCHIVATA), {
		"penalita": _limita(penalita_di(c, true)), "penalita_difensore": _limita(penalita_di(bersaglio, false)),
		"arma_difensore": arma_difesa, "danno_estremo": not _tipo.get("speciali", {}).has("avvinghiare"),
	})
	match r["esito"]:
		"colpito":
			_racconta("colpisce", c, bersaglio, "%d danni a %s" % [r["danno"], bersaglio.nome], r)
			if r["estremo"] and _tipo.get("speciali", {}).has("avvinghiare") and bersaglio.puo_agire():
				avvinghiati[c.nome] = bersaglio.nome
				_racconta("avvinghia", c, bersaglio, "si stacca con FOR, successo Arduo")
			_stato_investigatore(bersaglio)
		"contrattacco":
			var ferite: Dictionary = r.get("ferite_attaccante", {})
			if r["danno_al_attaccante"] > 0:
				_racconta("ferito", c, bersaglio, "contrattacco: %d danni" % r["danno_al_attaccante"], r)
			else:
				_racconta("assorbito", c, bersaglio, "contrattacco: %d contro corazza %d" % [ferite.get("lordo", 0), c.armatura], r)
			_caduta(c)
		"evitato":
			_racconta("schivato", c, bersaglio, "", r)
		_:
			_racconta("manca", c, bersaglio, "", r)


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
	# Debolezza: un'arma precisa (per esempio il pugnale dello stregone)
	# lo distrugge al primo colpo, qualunque sia la sua protezione.
	if r["esito"] == "colpito" and str(_tipo.get("speciali", {}).get("debolezza", "")) == str(o["arma"]):
		c.pf = 0
		c.morto = true
		_racconta("distrutto", c, inv, "colpito con %s" % o["arma"], r)
		return
	match r["esito"]:
		"colpito":
			if r["danno"] > 0:
				_racconta("ferito", c, inv, "%d danni" % r["danno"], r)
			else:
				_racconta("assorbito", c, inv, "colpo da %d contro corazza %d" % [r["ferite"].get("lordo", 0), c.armatura], r)
			_caduta(c)
		"contrattacco":
			_racconta("colpisce", c, inv, "%s contrattacca: %d danni a %s" % [c.nome, r["danno_al_attaccante"], inv.nome], r)
			_stato_investigatore(inv)
		_:
			_racconta("mancato", c, inv, "", r)


func _spara(inv: Investigatore, o: Dictionary) -> void:
	var c: Investigatore = _creatura(o["bersaglio"])
	var mirato: bool = o.get("mirato", false)
	var colpi: int = mini(int(o.get("colpi", 1)), colpi_rimasti(inv, o["arma"]))
	var r: Dictionary = Combattimento.spara(partita.dadi, inv, c, _arma(inv, o["arma"]), {
		"colpi": colpi, "ignora_armatura": mirato,
		"penalita": maxi(_limita(penalita_di(inv, false) + (1 if mirato else 0) + (1 if colpi > 1 else 0)) - (1 if colpi > 1 else 0), 0),
	})
	partita.munizioni[inv.nome + "|" + o["arma"]] = colpi_rimasti(inv, o["arma"]) - r["colpi"].size()
	var a_segno: int = 0
	var lordo: int = 0
	for colpo in r["colpi"]:
		if colpo["colpito"]:
			a_segno += 1
			lordo += int(colpo["ferite"].get("lordo", 0))
	var spari: String = "%d %s, %d a segno" % [r["colpi"].size(), "colpo" if r["colpi"].size() == 1 else "colpi", a_segno]
	if a_segno == 0:
		_racconta("mancato", c, inv, spari, r)
	elif r["danno_totale"] > 0:
		_racconta("ferito", c, inv, "%s: %d danni" % [spari, r["danno_totale"]], r)
	else:
		_racconta("assorbito", c, inv, "%s: %d contro corazza %d" % [spari, lordo, c.armatura], r)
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
		_racconta("abbattuto", c, null)


## Una frase dalla narrazione della creatura, con i fatti di gioco fra parentesi.
func _racconta(chiave: String, c: Investigatore, inv: Investigatore, fatti: String = "", dettagli: Dictionary = {}) -> void:
	var frasi: Array = _tipo.get("narrazione", {}).get(chiave, FRASI.get(chiave, ["{c}"]))
	var frase: String = str(frasi[_caso.randi_range(0, frasi.size() - 1)])
	frase = frase.replace("{c}", c.nome).replace("{i}", inv.nome if inv != null else "")
	_nota(frase + (" (%s)" % fatti if not fatti.is_empty() else ""), dettagli)


func _stato_investigatore(inv: Investigatore) -> void:
	if inv.morto:
		_nota("%s non si rialza più." % inv.nome)
	elif inv.morente:
		_nota("%s è a terra in una pozza di sangue: sta morendo." % inv.nome)
	elif inv.svenuto:
		_nota("%s perde i sensi." % inv.nome)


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
