class_name SchedaVista
extends VBoxContainer
## La scheda completa di un investigatore in una sola schermata: ritratto,
## caratteristiche con meta' e quinto, valori derivati, tutte le abilita',
## trascorsi, oggetti e denaro. Senza pagine e senza barre di scorrimento.

signal chiudi
## Una foto nuova scelta o scattata (JPEG in base64).
signal foto_cambiata(base64: String)

const NOMI := {"FOR": "Forza", "COS": "Costituzione", "TAG": "Taglia", "DES": "Destrezza",
	"FAS": "Fascino", "INT": "Intelligenza", "POT": "Potere", "IST": "Istruzione"}
const VOCI_TRASCORSI := [["descrizione", "Descrizione"], ["ideologia", "Ideologia e credenze"], ["persone", "Persone importanti"],
	["luoghi", "Luoghi significativi"], ["beni", "Beni preziosi"], ["tratti", "Tratti"], ["residenza", "Residenza"], ["nascita", "Luogo di nascita"]]

var inv: Investigatore
var amb: Ambientazione
var volto: Texture2D
## Con il pulsante Chiudi in alto (la scheda a tutto schermo).
var con_chiudi: bool = false
## Con il pulsante per cambiare il ritratto.
var con_foto: bool = false
var _faccia: Volto
## Le armi e gli incantesimi del modulo in corso (se ce n'e' uno).
var armi_modulo: Dictionary = {}
var incantesimi_modulo: Dictionary = {}


func _init(investigatore: Investigatore, ambientazione: Ambientazione, faccia: Texture2D = null) -> void:
	inv = investigatore
	amb = ambientazione
	volto = faccia
	add_theme_constant_override("separation", 8)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var testa := HBoxContainer.new()
	testa.add_theme_constant_override("separation", 12)
	add_child(testa)
	# Il ritratto, con sotto il pulsante per cambiarlo.
	var colonna_volto := VBoxContainer.new()
	colonna_volto.add_theme_constant_override("separation", 4)
	testa.add_child(colonna_volto)
	_faccia = Volto.new(volto, inv.nome)
	_faccia.custom_minimum_size = Vector2(96, 120)
	colonna_volto.add_child(_faccia)
	if con_foto:
		var cambia: Button = Stile.bottone("Ritratto", "piatto", Vector2(96, 32))
		cambia.add_theme_font_size_override("font_size", 13)
		cambia.tooltip_text = "Scegli una foto o scattane una"
		colonna_volto.add_child(cambia)
		_attendi_foto(cambia)
	var destra := VBoxContainer.new()
	destra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	destra.add_theme_constant_override("separation", 6)
	testa.add_child(destra)
	var titolo := HBoxContainer.new()
	titolo.add_theme_constant_override("separation", 12)
	destra.add_child(titolo)
	var chi: Label = Stile.titolo(inv.nome, 24, Stile.ACCENTO, 200)
	chi.clip_text = true
	chi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titolo.add_child(chi)
	var sotto: String = inv.professione
	if inv.eta > 0:
		sotto += ", %d anni" % inv.eta
	titolo.add_child(Stile.etichetta(sotto, 15, Stile.TENUE, 200))
	if con_chiudi:
		var esci: Button = Stile.bottone("Chiudi", "primario", Vector2(110, 38))
		esci.pressed.connect(func(): chiudi.emit())
		titolo.add_child(esci)
	# Caratteristiche: valore, meta', quinto.
	var griglia := GridContainer.new()
	griglia.columns = 8
	griglia.add_theme_constant_override("h_separation", 5)
	destra.add_child(griglia)
	for sigla in ["FOR", "COS", "TAG", "DES", "FAS", "INT", "POT", "IST"]:
		griglia.add_child(_riquadro(NOMI[sigla].to_upper(), str(inv.car(sigla)), "%d  %d" % [inv.car(sigla) / 2, inv.car(sigla) / 5], true))
	var derivati := HBoxContainer.new()
	derivati.add_theme_constant_override("separation", 5)
	destra.add_child(derivati)
	for voce in [["Punti Ferita", "%d/%d" % [inv.pf, inv.pf_max]], ["Sanità", "%d/%d" % [inv.san, 99 - inv.valore("Miti di Cthulhu")]],
			["Punti Magia", "%d/%d" % [inv.pm, inv.pm_max]], ["Fortuna", str(inv.fortuna)], ["Movimento", str(inv.movimento)],
			["Bonus al danno", inv.bonus_danno], ["Struttura", str(inv.struttura)]]:
		derivati.add_child(_riquadro(voce[0].to_upper(), voce[1], "", false))
	var stati: Array = []
	if inv.ferita_grave: stati.append("Ferita grave")
	if inv.svenuto: stati.append("Svenuto")
	if inv.morente: stati.append("Morente")
	if inv.morto: stati.append("Morto")
	if inv.follia_temporanea: stati.append("Follia temporanea")
	if inv.follia_indefinita: stati.append("Follia indefinita")
	if inv.follia_permanente: stati.append("Follia permanente")
	for f in inv.fobie: stati.append("Fobia: %s" % f)
	for m in inv.manie: stati.append("Mania: %s" % m)
	if not stati.is_empty():
		var condizioni: Label = Stile.etichetta("Condizioni: " + ", ".join(stati), 13, Stile.FALLITO, 300)
		condizioni.clip_text = true
		add_child(condizioni)
	_abilita()
	_piede()


func _riquadro(titolo: String, valore: String, sotto: String, grande: bool) -> Control:
	var p: PanelContainer = Stile.pannello(Stile.SCURO)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", -2)
	p.add_child(c)
	var t: Label = Stile.etichetta(titolo, 10, Stile.TENUE, 60)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.clip_text = true
	c.add_child(t)
	var v: Label = Stile.titolo(valore, 21, Stile.TESTO, 60) if grande else Stile.etichetta(valore, 16, Stile.TESTO, 60)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(v)
	if not sotto.is_empty():
		var s: Label = Stile.etichetta(sotto, 11, Stile.TENUE, 60)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(s)
	return p


## Tutte le abilita' insieme: quelle studiate in evidenza, le altre al valore base.
func _abilita() -> void:
	var nomi: Array = amb.abilita_base().keys()
	for a in inv.abilita:
		if not nomi.has(a):
			nomi.append(a)
	# Le specializzazioni studiate prendono il posto del generico.
	nomi = nomi.filter(func(a): return not (amb.dati.get("specializzazioni", {}).has(a) and inv.abilita.keys().any(func(x): return str(x).begins_with(a + " ("))))
	nomi.sort()
	var griglia := GridContainer.new()
	griglia.columns = 4
	griglia.add_theme_constant_override("h_separation", 16)
	griglia.add_theme_constant_override("v_separation", 3)
	griglia.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(griglia)
	# In colonna, come sulla scheda di carta: dall'alto in basso, poi a destra.
	var righe: int = ceili(float(nomi.size()) / griglia.columns)
	for r in range(righe):
		for c in range(griglia.columns):
			var i: int = c * righe + r
			if i >= nomi.size():
				griglia.add_child(Control.new())
				continue
			var a: String = nomi[i]
			var riga := HBoxContainer.new()
			riga.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			riga.add_theme_constant_override("separation", 4)
			var studiata: bool = inv.abilita.has(a)
			var n: Label = Stile.etichetta(a + (" *" if inv.spunte.has(a) else ""), 15, Stile.TESTO if studiata else Stile.TENUE, 120)
			n.clip_text = true
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			riga.add_child(n)
			var v: int = inv.valore(a)
			var valori: Label = Stile.etichetta("%d  %d  %d" % [v, v / 2, v / 5], 15, Stile.ACCENTO if studiata else Stile.TENUE, 74)
			valori.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			riga.add_child(valori)
			griglia.add_child(riga)


## Trascorsi a sinistra, oggetti e denaro a destra.
func _piede() -> void:
	var nota: Label = Stile.etichetta("Valore, metà e quinto. Con l'asterisco le abilità usate con successo.", 11, Stile.TENUE, 200)
	add_child(nota)
	var piede := HBoxContainer.new()
	piede.add_theme_constant_override("separation", 12)
	add_child(piede)
	var trascorsi: PanelContainer = Stile.pannello(Stile.SCURO)
	trascorsi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trascorsi.size_flags_stretch_ratio = 1.8
	piede.add_child(trascorsi)
	var t := GridContainer.new()
	t.columns = 2
	t.add_theme_constant_override("h_separation", 14)
	t.add_theme_constant_override("v_separation", 6)
	trascorsi.add_child(t)
	var scritti: int = 0
	for voce in VOCI_TRASCORSI:
		var testo: String = str(inv.trascorsi.get(voce[0], "")).strip_edges()
		if testo.is_empty():
			continue
		scritti += 1
		var segno: String = ""
		if str(inv.trascorsi.get("chiave", "")) == voce[0]:
			segno = " (connessione chiave)"
		elif inv.trascorsi.get("incrinati", []).has(voce[0]):
			segno = " (incrinato)"
		var l: Label = Stile.a_capo(Stile.etichetta("%s%s: %s" % [voce[1], segno, testo], 14, Stile.ACCENTO if not segno.is_empty() else Stile.TESTO, 150))
		l.max_lines_visible = 3
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.tooltip_text = testo
		t.add_child(l)
	if scritti == 0:
		t.add_child(Stile.etichetta("Nessun trascorso scritto.", 13, Stile.TENUE, 200))
	trascorsi.size_flags_stretch_ratio = 1.3
	# Le armi: abilita' con meta' e quinto, danno (con il bonus in mischia), colpi.
	var armi: PanelContainer = Stile.pannello(Stile.SCURO)
	armi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armi.size_flags_stretch_ratio = 1.2
	piede.add_child(armi)
	var a := VBoxContainer.new()
	a.add_theme_constant_override("separation", 1)
	armi.add_child(a)
	a.add_child(Stile.etichetta("ARMI", 11, Stile.TENUE, 60))
	for voce in voci_armi(inv, amb, armi_modulo):
		var riga := HBoxContainer.new()
		riga.add_theme_constant_override("separation", 6)
		var n: Label = Stile.etichetta(voce["nome"], 14, Stile.TESTO, 90)
		n.clip_text = true
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.tooltip_text = voce["abilita"]
		riga.add_child(n)
		var v: Label = Stile.etichetta(voce["percentuali"], 14, Stile.ACCENTO, 70)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		riga.add_child(v)
		var d: Label = Stile.etichetta(voce["danno"], 14, Stile.TESTO, 80)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		d.tooltip_text = voce["dettagli"]
		riga.add_child(d)
		a.add_child(riga)
	var beni: PanelContainer = Stile.pannello(Stile.SCURO)
	beni.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	piede.add_child(beni)
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 0)
	beni.add_child(b)
	var equip: Array = voci_equipaggiamento(inv, amb, armi_modulo)
	var oggetti: Label = Stile.a_capo(Stile.etichetta("Equipaggiamento: " + (", ".join(equip) if not equip.is_empty() else "nessuno"), 14, Stile.TESTO, 150))
	oggetti.max_lines_visible = 4
	oggetti.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	oggetti.tooltip_text = ", ".join(equip)
	b.add_child(oggetti)
	var magie: Array = voci_incantesimi(inv, amb, incantesimi_modulo)
	var inc: Label = Stile.a_capo(Stile.etichetta("Incantesimi: " + (", ".join(magie) if not magie.is_empty() else "nessuno"), 14, Stile.ACCENTO if not magie.is_empty() else Stile.TENUE, 150))
	inc.max_lines_visible = 2
	inc.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	inc.tooltip_text = ", ".join(magie)
	b.add_child(inc)
	if not inv.denaro.is_empty():
		var soldi: Label = Stile.a_capo(Stile.etichetta("%s. Contanti %s, beni %s, spese fino a %s dollari." % [
			str(inv.denaro.get("tenore", "")).capitalize(), _soldi(inv.denaro.get("contanti", 0)), _soldi(inv.denaro.get("beni", 0)), _soldi(inv.denaro.get("spese", 0))], 13, Stile.TENUE, 150))
		soldi.max_lines_visible = 2
		soldi.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		b.add_child(soldi)


## Le armi della scheda, sempre con l'attacco disarmato in testa: nome,
## abilita' con meta' e quinto, danno (in mischia piu' il bonus), colpi.
static func voci_armi(chi: Investigatore, ambientazione: Ambientazione, armi_modulo: Dictionary) -> Array:
	var voci: Array = []
	var elenco: Array = [["Disarmato", ambientazione.arma("disarmato")]]
	for o in chi.oggetti:
		var arma: Dictionary = armi_modulo.get(o, {})
		if arma.is_empty():
			arma = ambientazione.arma_per_nome(str(o))
		if not arma.is_empty():
			elenco.append([str(o), arma])
	for coppia in elenco:
		var arma: Dictionary = coppia[1]
		var abilita: String = str(arma.get("abilita", "Combattere (Rissa)"))
		var v: int = chi.valore(abilita)
		var danno: String = str(arma.get("danno", "1D3"))
		var mischia: bool = arma.get("mischia", true)
		if mischia and chi.bonus_danno != "0" and not chi.bonus_danno.is_empty():
			danno += ("+" if not chi.bonus_danno.begins_with("-") else "") + chi.bonus_danno
		var dettagli: Array = [abilita]
		if arma.has("danno_ravvicinato"):
			dettagli.append("a bruciapelo %s" % arma["danno_ravvicinato"])
		if not mischia:
			dettagli.append("%d colpi per round" % int(arma.get("colpi_round", 1)))
			if arma.has("munizioni"):
				dettagli.append("caricatore da %d" % int(arma["munizioni"]))
		if arma.get("trafigge", false):
			dettagli.append("trafigge: con un successo Estremo, danno massimo più un altro tiro")
		voci.append({"nome": coppia[0], "abilita": "%s %d%%" % [abilita, v], "percentuali": "%d %d %d" % [v, v / 2, v / 5],
			"danno": danno, "dettagli": ", ".join(dettagli)})
	return voci


## Gli oggetti che non sono armi, con l'abilita' a cui danno un dado bonus.
static func voci_equipaggiamento(chi: Investigatore, ambientazione: Ambientazione, armi_modulo: Dictionary) -> Array:
	var tabella: Dictionary = ambientazione.dati.get("equipaggiamento", {})
	var voci: Array = []
	for o in chi.oggetti:
		if armi_modulo.has(o) or not ambientazione.arma_per_nome(str(o)).is_empty():
			continue
		var aiuta: Array = []
		for chiave in tabella:
			if str(o).to_lower().contains(str(chiave)):
				for a in tabella[chiave].get("abilita", []):
					if not aiuta.has(a):
						aiuta.append(a)
		voci.append(str(o) if aiuta.is_empty() else "%s (bonus %s)" % [o, ", ".join(aiuta)])
	return voci


## Gli incantesimi conosciuti, con il costo in Punti Magia e Sanita'.
static func voci_incantesimi(chi: Investigatore, ambientazione: Ambientazione, incantesimi_modulo: Dictionary) -> Array:
	var voci: Array = []
	for nome in chi.incantesimi:
		var d: Dictionary = incantesimi_modulo.get(nome, ambientazione.dati.get("grimorio", {}).get(nome, {}))
		var costo: Array = []
		if d.has("costo_pm"):
			costo.append("%s PM" % str(d["costo_pm"]))
		if d.has("costo_san") and str(d["costo_san"]) != "0":
			costo.append("%s SAN" % str(d["costo_san"]))
		voci.append(str(nome) if costo.is_empty() else "%s (%s)" % [nome, ", ".join(costo)])
	return voci


static func _soldi(v: Variant) -> String:
	var f: float = float(v)
	return str(int(f)) if f == floorf(f) else "%.2f" % f


## Il pulsante Ritratto apre la scelta delle foto (sull'iPad anche la
## fotocamera). Si riarma dopo ogni foto.
func _attendi_foto(pulsante: Button) -> void:
	while is_inside_tree() and is_instance_valid(pulsante):
		var scelti: Array = await SceltaFile.attendi(pulsante, "image/*", func(): return is_instance_valid(pulsante) and pulsante.is_inside_tree())
		if scelti.is_empty():
			return
		var base64: String = Volto.prepara_foto(scelti[0]["dati"])
		if base64.is_empty():
			continue
		inv.foto = base64
		volto = Volto.da_foto(base64)
		_faccia.immagine = volto
		_faccia.queue_redraw()
		foto_cambiata.emit(base64)
