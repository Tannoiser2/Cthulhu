class_name SchedaVista
extends VBoxContainer
## La scheda completa di un investigatore: caratteristiche con meta' e
## quinto, valori derivati, tutte le abilita' (a pagine), trascorsi,
## oggetti e denaro. Senza barre di scorrimento.

const NOMI := {"FOR": "Forza", "COS": "Costituzione", "TAG": "Taglia", "DES": "Destrezza",
	"FAS": "Fascino", "INT": "Intelligenza", "POT": "Potere", "IST": "Istruzione"}
const PER_PAGINA := 42
const VOCI_TRASCORSI := [["descrizione", "Descrizione"], ["ideologia", "Ideologia e credenze"], ["persone", "Persone importanti"],
	["luoghi", "Luoghi significativi"], ["beni", "Beni preziosi"], ["tratti", "Tratti"], ["residenza", "Residenza"], ["nascita", "Luogo di nascita"]]

var inv: Investigatore
var amb: Ambientazione
var _sezione: String = "abilita"
var _pagina: int = 0
var _corpo: VBoxContainer


func _init(investigatore: Investigatore, ambientazione: Ambientazione) -> void:
	inv = investigatore
	amb = ambientazione
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var testa := HBoxContainer.new()
	testa.add_theme_constant_override("separation", 12)
	add_child(testa)
	var chi: Label = Stile.titolo(inv.nome, 26, Stile.ACCENTO, 200)
	chi.clip_text = true
	chi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	testa.add_child(chi)
	var sotto: String = inv.professione
	if inv.eta > 0:
		sotto += ", %d anni" % inv.eta
	testa.add_child(Stile.etichetta(sotto, 16, Stile.TENUE, 220))
	# Caratteristiche: valore, meta', quinto.
	var griglia := GridContainer.new()
	griglia.columns = 8
	griglia.add_theme_constant_override("h_separation", 6)
	add_child(griglia)
	for sigla in ["FOR", "COS", "TAG", "DES", "FAS", "INT", "POT", "IST"]:
		var p: PanelContainer = Stile.pannello(Stile.SCURO)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 0)
		p.add_child(c)
		var s: Label = Stile.etichetta(NOMI[sigla].to_upper(), 11, Stile.TENUE, 70)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(s)
		var v: Label = Stile.titolo(str(inv.car(sigla)), 26, Stile.TESTO, 70)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(v)
		var mq: Label = Stile.etichetta("%d  %d" % [inv.car(sigla) / 2, inv.car(sigla) / 5], 12, Stile.TENUE, 70)
		mq.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(mq)
		griglia.add_child(p)
	# Derivati e condizioni.
	var derivati := HBoxContainer.new()
	derivati.add_theme_constant_override("separation", 6)
	add_child(derivati)
	for voce in [["Punti Ferita", "%d/%d" % [inv.pf, inv.pf_max]], ["Sanità", "%d/%d" % [inv.san, 99 - inv.valore("Miti di Cthulhu")]],
			["Punti Magia", "%d/%d" % [inv.pm, inv.pm_max]], ["Fortuna", str(inv.fortuna)], ["Movimento", str(inv.movimento)],
			["Bonus al danno", inv.bonus_danno], ["Struttura", str(inv.struttura)]]:
		var p: PanelContainer = Stile.pannello(Stile.SCURO)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 0)
		p.add_child(c)
		var n: Label = Stile.etichetta(voce[0].to_upper(), 11, Stile.TENUE, 80)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(n)
		var v: Label = Stile.etichetta(voce[1], 18, Stile.TESTO, 80)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(v)
		derivati.add_child(p)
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
		add_child(Stile.a_capo(Stile.etichetta("Condizioni: " + ", ".join(stati), 14, Stile.FALLITO, 300)))
	var schede := HBoxContainer.new()
	schede.add_theme_constant_override("separation", 6)
	add_child(schede)
	for s in [["abilita", "Abilità"], ["trascorsi", "Trascorsi"], ["beni", "Oggetti e denaro"]]:
		var b: Button = Stile.bottone(s[1], "primario" if s[0] == _sezione else "piatto", Vector2(160, 40))
		var id: String = s[0]
		b.pressed.connect(func(): _sezione = id; _pagina = 0; _ridisegna())
		schede.add_child(b)
	_corpo = VBoxContainer.new()
	_corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_corpo.add_theme_constant_override("separation", 6)
	add_child(_corpo)
	_disegna_corpo()


func _ridisegna() -> void:
	for figlio in get_children():
		remove_child(figlio)
		figlio.queue_free()
	_ready()


func _disegna_corpo() -> void:
	match _sezione:
		"abilita":
			_abilita()
		"trascorsi":
			var griglia := GridContainer.new()
			griglia.columns = 2
			griglia.add_theme_constant_override("h_separation", 16)
			griglia.add_theme_constant_override("v_separation", 8)
			_corpo.add_child(griglia)
			var vuoto: bool = true
			for voce in VOCI_TRASCORSI:
				var testo: String = str(inv.trascorsi.get(voce[0], ""))
				if testo.is_empty():
					continue
				vuoto = false
				var c := VBoxContainer.new()
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var segno: String = ""
				if str(inv.trascorsi.get("chiave", "")) == voce[0]:
					segno = "  -  CONNESSIONE CHIAVE"
				elif inv.trascorsi.get("incrinati", []).has(voce[0]):
					segno = "  -  INCRINATO"
				c.add_child(Stile.etichetta(voce[1].to_upper() + segno, 11, Stile.ACCENTO if not segno.is_empty() else Stile.TENUE, 200))
				var t: Label = Stile.a_capo(Stile.etichetta(testo, 15, Stile.TESTO, 260))
				t.max_lines_visible = 3
				t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				c.add_child(t)
				griglia.add_child(c)
			if vuoto:
				_corpo.add_child(Stile.etichetta("Nessun trascorso scritto per questo investigatore.", 15, Stile.TENUE, 300))
		"beni":
			var oggetti: String = ", ".join(inv.oggetti) if not inv.oggetti.is_empty() else "nessuno"
			_corpo.add_child(Stile.a_capo(Stile.etichetta("Oggetti: " + oggetti, 16, Stile.TESTO, 300)))
			if not inv.denaro.is_empty():
				_corpo.add_child(Stile.a_capo(Stile.etichetta("Tenore di vita: %s. Contanti: %s dollari. Beni: %s dollari. Spese quotidiane: fino a %s dollari." % [
					inv.denaro.get("tenore", ""), _soldi(inv.denaro.get("contanti", 0)), _soldi(inv.denaro.get("beni", 0)), _soldi(inv.denaro.get("spese", 0))], 16, Stile.TESTO, 300)))
			_corpo.add_child(Stile.etichetta("Valore di Credito: %d" % inv.valore("Valore di Credito"), 16, Stile.TENUE, 300))


static func _soldi(v: Variant) -> String:
	var f: float = float(v)
	return str(int(f)) if f == floorf(f) else "%.2f" % f


## Tutte le abilita': quelle studiate in evidenza, le altre al valore base.
func _abilita() -> void:
	var nomi: Array = amb.abilita_base().keys()
	for a in inv.abilita:
		if not nomi.has(a):
			nomi.append(a)
	# Le specializzazioni studiate prendono il posto del generico.
	nomi = nomi.filter(func(a): return not (amb.dati.get("specializzazioni", {}).has(a) and inv.abilita.keys().any(func(x): return str(x).begins_with(a + " ("))))
	nomi.sort()
	var pagine: int = maxi(1, ceili(float(nomi.size()) / PER_PAGINA))
	_pagina = clampi(_pagina, 0, pagine - 1)
	var griglia := GridContainer.new()
	griglia.columns = 3
	griglia.add_theme_constant_override("h_separation", 18)
	griglia.add_theme_constant_override("v_separation", 2)
	griglia.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_corpo.add_child(griglia)
	for i in range(_pagina * PER_PAGINA, mini(nomi.size(), (_pagina + 1) * PER_PAGINA)):
		var a: String = nomi[i]
		var riga := HBoxContainer.new()
		riga.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var studiata: bool = inv.abilita.has(a)
		var n: Label = Stile.etichetta(a + (" *" if inv.spunte.has(a) else ""), 14, Stile.TESTO if studiata else Stile.TENUE, 200)
		n.clip_text = true
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		riga.add_child(n)
		var v: int = inv.valore(a)
		var valori: Label = Stile.etichetta("%d  %d  %d" % [v, v / 2, v / 5], 14, Stile.ACCENTO if studiata else Stile.TENUE, 90)
		valori.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		riga.add_child(valori)
		griglia.add_child(riga)
	var piede := HBoxContainer.new()
	_corpo.add_child(piede)
	var nota: Label = Stile.etichetta("Valore, metà e quinto. Con l'asterisco le abilità usate con successo.", 12, Stile.TENUE, 200)
	nota.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	piede.add_child(nota)
	if pagine > 1:
		var prima: Button = Stile.bottone("Indietro", "piatto", Vector2(100, 36))
		prima.disabled = _pagina == 0
		prima.pressed.connect(func(): _pagina -= 1; _ridisegna())
		piede.add_child(prima)
		piede.add_child(Stile.etichetta("%d di %d" % [_pagina + 1, pagine], 13, Stile.TENUE, 60))
		var dopo: Button = Stile.bottone("Avanti", "piatto", Vector2(100, 36))
		dopo.disabled = _pagina >= pagine - 1
		dopo.pressed.connect(func(): _pagina += 1; _ridisegna())
		piede.add_child(dopo)
