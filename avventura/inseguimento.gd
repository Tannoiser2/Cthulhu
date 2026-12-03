class_name Inseguimento
extends RefCounted
## Un inseguimento a piedi secondo il capitolo 7 del manuale.
## Tiro Velocita' (COS) per il MOV, piazzamento di inseguitori e fuggitivi,
## luoghi liberi o con pericoli (tiro abilita', danni e ritardi), azioni di
## movimento pari a 1 + (MOV - MOV del piu' lento), turni in ordine di DES.
## Gli investigatori scappano ("fuga": true) oppure inseguono.
##
## Definizione nell'avventura, sotto "inseguimenti":
## {"nome", "fuga": true, "inseguitori": [{"tipo": id creatura, "numero": n}],
##  "lunghezza": 8, "pericoli": [{"testo", "abilita": [...], "difficolta", "danno"}],
##  "seminati": [effetti], "raggiunti": [effetti], "presi": [effetti], "persi": [effetti]}

const PERICOLI := [
	{"testo": "Una folla che non si apre", "abilita": ["DES"], "danno": "1D3"},
	{"testo": "Un muretto da scavalcare", "abilita": ["Saltare", "Scalare"], "danno": "1D3"},
	{"testo": "Un tratto di fango e pozzanghere", "abilita": ["DES"], "danno": "1D2"},
	{"testo": "Un cancello chiuso", "abilita": ["Scalare"], "danno": "1D3"},
	{"testo": "Una scarpata ripida", "abilita": ["Saltare", "DES"], "danno": "1D4"},
	{"testo": "Un carretto che sbuca da un vicolo", "abilita": ["Schivare"], "danno": "1D4"},
]

var partita: Partita
var id: String = ""
var definizione: Dictionary = {}
var fuga: bool = true
## Ogni partecipante: {"chi": Investigatore, "creatura": bool, "mov": n, "pos": n, "fuori": bool, "azioni": n}
var partecipanti: Array = []
var luoghi: Array = []
var lunghezza: int = 8
var numero_round: int = 0
var finito: bool = false
var esito: String = ""
var attesa: Dictionary = {}
var _ordine: Array = []
var _indice: int = 0


static func avvia(p: Partita, id_inseguimento: String) -> Inseguimento:
	var s := Inseguimento.new()
	s.partita = p
	s.id = id_inseguimento
	s.definizione = p.avventura.get("inseguimenti", {}).get(id_inseguimento, {})
	s.fuga = s.definizione.get("fuga", true)
	s.lunghezza = int(s.definizione.get("lunghezza", 8))
	for inv in p.gruppo:
		if inv.puo_agire():
			s.partecipanti.append({"chi": inv, "creatura": false})
	for schiera in s.definizione.get("inseguitori", s.definizione.get("fuggitivi", [])):
		var tipo: Dictionary = p.avventura.get("creature", {}).get(str(schiera.get("tipo", "")), {})
		var quante: int = int(schiera.get("numero", 1))
		for i in range(quante):
			var dati: Dictionary = tipo.duplicate(true)
			dati["nome"] = str(tipo.get("nome", "Inseguitore")) if quante == 1 else "%s %d" % [tipo.get("nome", "Inseguitore"), i + 1]
			s.partecipanti.append({"chi": Investigatore.crea(dati, p.ambientazione), "creatura": true})
	s._tiro_velocita()
	if not s.finito:
		s._disponi()
		s._nuovo_round()
		s.avanza()
	return s


func scappano(voce: Dictionary) -> bool:
	return (not voce["creatura"]) == fuga


func _nota(testo: String, dettagli: Dictionary = {}) -> void:
	partita._scrivi("inseguimento", testo, {"round": numero_round, "dettagli": dettagli})


## Tiro Velocita': COS. Successo: MOV invariato; Estremo +1; fallimento -1.
func _tiro_velocita() -> void:
	var righe: Array = []
	for v in partecipanti:
		var c: Investigatore = v["chi"]
		var r: Dictionary = Prove.tiro_abilita(partita.dadi, c.car("COS"))
		var mov: int = c.movimento + (1 if r["riuscito"] and r["livello"] >= Prove.ESTREMO else 0) - (0 if r["riuscito"] else 1)
		v["mov"] = maxi(mov, 1)
		v["pos"] = 0
		v["fuori"] = false
		righe.append("%s MOV %d" % [c.nome, v["mov"]])
	_nota("Tiro Velocità: " + ", ".join(righe))
	var lepri: Array = partecipanti.filter(func(v): return scappano(v))
	var cani: Array = partecipanti.filter(func(v): return not scappano(v))
	if lepri.is_empty() or cani.is_empty():
		_chiudi("seminati" if fuga else "persi")
		return
	var lepre_lenta: int = lepri.map(func(v): return v["mov"]).min()
	var cane_veloce: int = cani.map(func(v): return v["mov"]).max()
	if lepre_lenta > cane_veloce:
		_nota("Sono troppo veloci: l'inseguimento finisce prima di cominciare.")
		_chiudi("seminati" if fuga else "persi")
		return
	# Chi e' piu' lento del fuggitivo piu' lento resta tagliato fuori.
	for v in cani:
		if v["mov"] < lepre_lenta:
			v["fuori"] = true
			_nota("%s è troppo lento e resta indietro." % v["chi"].nome)


## Piazzamento: inseguitori dal piu' lento, fuggitivi due luoghi avanti al
## piu' vicino degli inseguitori; i luoghi hanno pericoli a caso.
func _disponi() -> void:
	var cani: Array = partecipanti.filter(func(v): return not scappano(v) and not v["fuori"])
	var lepri: Array = partecipanti.filter(func(v): return scappano(v))
	var cane_lento: int = cani.map(func(v): return v["mov"]).min()
	for v in cani:
		v["pos"] = v["mov"] - cane_lento
	var vicino: int = cani.map(func(v): return v["pos"]).max()
	var lepre_lenta: int = lepri.map(func(v): return v["mov"]).min()
	for v in lepri:
		v["pos"] = vicino + 2 + (v["mov"] - lepre_lenta)
	var fine: int = vicino + 2 + lunghezza
	var propri: Array = definizione.get("pericoli", [])
	luoghi = []
	for i in range(fine + 1):
		var t: int = partita.dadi.d(100)
		var luogo: Dictionary = {}
		if i > vicino + 2 and i < fine and t >= 60:
			var scelta: Dictionary = (propri if not propri.is_empty() else PERICOLI)[partita.dadi.d((propri if not propri.is_empty() else PERICOLI).size()) - 1]
			luogo = scelta.duplicate(true)
			luogo["difficolta"] = "normale" if t < 85 else ("arduo" if t < 96 else "estremo")
		luoghi.append(luogo)


func fine() -> int:
	return luoghi.size() - 1


func _nuovo_round() -> void:
	numero_round += 1
	var piu_lento: int = 99
	for v in partecipanti:
		if not v["fuori"]:
			piu_lento = mini(piu_lento, v["mov"])
	for v in partecipanti:
		v["azioni"] = 1 + v["mov"] - piu_lento
		v["chi"].nuovo_round()
	var attivi: Array = partecipanti.filter(func(v): return not v["fuori"])
	attivi.sort_custom(func(a, b): return a["chi"].car("DES") > b["chi"].car("DES"))
	_ordine = attivi
	_indice = 0


## Procede da solo finche' non tocca scegliere a un investigatore.
func avanza() -> void:
	while not finito and attesa.is_empty():
		if _controlla_fine():
			return
		if _indice >= _ordine.size():
			_nuovo_round()
			continue
		var v: Dictionary = _ordine[_indice]
		_indice += 1
		if v["fuori"] or not v["chi"].puo_agire():
			continue
		if v["creatura"]:
			_muovi(v, false)
		else:
			attesa = {"chi": v["chi"].nome}


## Scelte per l'investigatore di turno: correre, correre con prudenza
## (un'azione in piu' per un dado bonus sui pericoli), fermarsi ad affrontarli.
func opzioni() -> Array:
	if attesa.is_empty():
		return []
	var elenco: Array = [{"azione": "corri"}]
	var v: Dictionary = _voce(attesa["chi"])
	var avanti: int = v["pos"] + (1 if fuga else 1)
	if avanti < luoghi.size() and not luoghi[avanti].is_empty() and v["azioni"] >= 2:
		elenco.append({"azione": "prudenza"})
	if fuga and definizione.has("raggiunti"):
		elenco.append({"azione": "affronta"})
	return elenco


func scegli(o: Dictionary) -> void:
	if finito or attesa.is_empty():
		return
	var v: Dictionary = _voce(attesa["chi"])
	attesa = {}
	match o.get("azione", "corri"):
		"affronta":
			_nota("%s si ferma e si volta ad affrontare gli inseguitori." % v["chi"].nome)
			_chiudi("raggiunti")
			return
		"prudenza":
			_muovi(v, true)
		_:
			_muovi(v, false)
	avanza()


func _voce(nome: String) -> Dictionary:
	for v in partecipanti:
		if v["chi"].nome == nome:
			return v
	return {}


## Spende le azioni di movimento: un luogo per azione; i pericoli chiedono
## un tiro (con prudenza: un'azione in piu' per un dado bonus). Un
## inseguitore che raggiunge un fuggitivo lo prende.
func _muovi(v: Dictionary, prudente: bool) -> void:
	var c: Investigatore = v["chi"]
	var mosse: int = 0
	while v["azioni"] > 0 and not finito:
		if not scappano(v):
			var preda: Dictionary = _preda_vicina(v)
			if not preda.is_empty() and preda["pos"] == v["pos"]:
				_presa(v, preda)
				return
		var prossimo: int = v["pos"] + 1
		if prossimo > fine():
			break
		var pericolo: Dictionary = luoghi[prossimo]
		var bonus: int = 0
		if not pericolo.is_empty():
			if prudente and v["azioni"] >= 2:
				v["azioni"] -= 1
				bonus = 1
			var abilita: String = _migliore(c, pericolo.get("abilita", ["DES"]))
			var valore: int = c.valore(abilita) if not v["creatura"] else maxi(c.valore(abilita), c.car("DES") / 2)
			var livelli := {"normale": Prove.NORMALE, "arduo": Prove.ARDUO, "estremo": Prove.ESTREMO}
			var r: Dictionary = Prove.tiro_abilita(partita.dadi, valore, livelli.get(str(pericolo.get("difficolta", "normale")), Prove.NORMALE), bonus)
			if not r["riuscito"]:
				var danno: int = partita.dadi.tira(str(pericolo.get("danno", "1D3")))["totale"]
				Combattimento.applica_danno(partita.dadi, c, danno)
				var ritardo: int = partita.dadi.d(3)
				v["azioni"] = maxi(v["azioni"] - ritardo, 0)
				_nota("%s: %s. %s inciampa e perde terreno (%s %d su %d, %d danni)." % [c.nome, pericolo["testo"], c.nome, abilita, r["tiro"], r["soglia"], danno], r)
				if not c.puo_agire():
					v["fuori"] = true
					_nota("%s non si rialza." % c.nome)
					return
				continue
			_nota("%s supera: %s." % [c.nome, str(pericolo["testo"]).to_lower()], r)
		v["pos"] = prossimo
		v["azioni"] -= 1
		mosse += 1
	if mosse > 0 and not finito:
		_nota("%s avanza di %d %s." % [c.nome, mosse, "luogo" if mosse == 1 else "luoghi"])
	if scappano(v) and v["pos"] >= fine():
		v["fuori"] = true
		_nota("%s si dilegua." % c.nome)
	if not scappano(v):
		var preda2: Dictionary = _preda_vicina(v)
		if not preda2.is_empty() and preda2["pos"] <= v["pos"]:
			_presa(v, preda2)


func _migliore(c: Investigatore, abilita: Array) -> String:
	var m: String = abilita[0]
	for a in abilita:
		if c.valore(a) > c.valore(m):
			m = a
	return m


func _preda_vicina(v: Dictionary) -> Dictionary:
	var migliore: Dictionary = {}
	for w in partecipanti:
		if scappano(w) and not w["fuori"] and w["pos"] >= v["pos"] and (migliore.is_empty() or w["pos"] < migliore["pos"]):
			migliore = w
	return migliore


func _presa(cane: Dictionary, lepre: Dictionary) -> void:
	_nota("%s raggiunge %s." % [cane["chi"].nome, lepre["chi"].nome])
	_chiudi("raggiunti" if fuga else "presi")


func _controlla_fine() -> bool:
	if finito:
		return true
	var lepri: Array = partecipanti.filter(func(v): return scappano(v) and not v["fuori"])
	var cani: Array = partecipanti.filter(func(v): return not scappano(v) and not v["fuori"] and v["chi"].puo_agire())
	if lepri.is_empty():
		_chiudi("seminati" if fuga else "persi")
	elif cani.is_empty():
		_chiudi("seminati" if fuga else "persi")
	return finito


func _chiudi(come: String) -> void:
	finito = true
	esito = come
	attesa = {}
	partita.chiudi_inseguimento(id, come)
