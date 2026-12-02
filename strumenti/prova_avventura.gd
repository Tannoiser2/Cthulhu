extends SceneTree
## Controlla un'avventura e la gioca a caso molte volte, per trovare
## riferimenti rotti e contenuti irraggiungibili. Uso:
##   godot --headless --path . -s strumenti/prova_avventura.gd -- /percorso/avventura.json [partite]


func _init() -> void:
	var argomenti: PackedStringArray = OS.get_cmdline_user_args()
	if argomenti.is_empty():
		print("Manca il percorso del file dell'avventura.")
		quit(2)
		return
	var testo: String = FileAccess.get_file_as_string(argomenti[0])
	var letto: Variant = JSON.parse_string(testo)
	if typeof(letto) != TYPE_DICTIONARY:
		print("Il file non e' un JSON valido: %s" % argomenti[0])
		quit(2)
		return
	var avventura: Dictionary = letto
	var partite: int = int(argomenti[1]) if argomenti.size() > 1 else 300
	var amb: Ambientazione = Ambientazione.carica("res://ambientazioni/cthulhu_7e.json")
	var problemi: Array = Partita.controlla(avventura)
	for riga in problemi:
		print("PROBLEMA  " + riga)
	var azioni_viste: Dictionary = {}
	var indizi_visti: Dictionary = {}
	var luoghi_visti: Dictionary = {}
	var chiusure: Dictionary = {}
	var scontri: Dictionary = {}
	var minuti_totali: int = 0
	for n in range(partite):
		var dadi := Dadi.new(n + 1)
		var gruppo: Array = []
		for scheda in avventura.get("investigatori", []):
			var dati: Dictionary = scheda.duplicate(true)
			dati["fortuna"] = (dadi.d(6) + dadi.d(6) + dadi.d(6)) * 5
			gruppo.append(Investigatore.crea(dati, amb))
		if gruppo.is_empty():
			gruppo.append(Investigatore.crea({"nome": "Prova", "caratteristiche": {"FOR": 50, "COS": 50, "TAG": 50, "DES": 50, "FAS": 50, "INT": 50, "POT": 50, "IST": 50}, "fortuna": 50}, amb))
		var p: Partita = Partita.nuova(avventura, amb, gruppo, dadi)
		var passi: int = 0
		var esito: String = "limite di mosse"
		while passi < 400:
			passi += 1
			if not p.finale.is_empty():
				esito = "finale: " + p.finale
				break
			# Gli scontri si giocano con scelte a caso.
			if not p.scontro_richiesto.is_empty():
				var nome_scontro: String = p.scontro_richiesto
				var s: Scontro = Scontro.avvia(p, nome_scontro)
				var scelte: int = 0
				while not s.finito and scelte < 300:
					scelte += 1
					var possibili: Array = s.opzioni()
					s.scegli(possibili[dadi.d(possibili.size()) - 1])
				var chiave: String = "%s: %s" % [nome_scontro, s.esito if s.finito else "non concluso"]
				scontri[chiave] = scontri.get(chiave, 0) + 1
				continue
			var vivi: Array = gruppo.filter(func(m): return m.puo_agire())
			if vivi.is_empty():
				esito = "nessuno in grado di agire"
				break
			if p.minuti > 24 * 60:
				esito = "oltre un giorno di gioco"
				break
			var inv: Investigatore = vivi[dadi.d(vivi.size()) - 1]
			if not p.in_sospeso.is_empty():
				var scelta: int = dadi.d(3)
				if scelta == 1 and p.in_sospeso["forzabile"]:
					p.forza_sospeso()
				elif scelta == 2 and p.in_sospeso["fortuna"]:
					p.fortuna_sospeso()
				else:
					p.accetta_sospeso()
				continue
			var azioni: Array = p.azioni_disponibili(inv)
			var uscite: Array = p.uscite(inv)
			if azioni.is_empty() and uscite.is_empty():
				esito = "vicolo cieco in " + p.luogo_di(inv)
				break
			# Tre volte su quattro si agisce, altrimenti ci si sposta.
			if not azioni.is_empty() and (uscite.is_empty() or dadi.d(4) > 1):
				var a: Dictionary = azioni[dadi.d(azioni.size()) - 1]
				azioni_viste[a["id"]] = true
				p.esegui(a["id"], inv)
			else:
				p.muovi(inv, uscite[dadi.d(uscite.size()) - 1]["verso"], dadi.d(4) > 1)
		chiusure[esito] = chiusure.get(esito, 0) + 1
		minuti_totali += p.minuti
		for id in p.indizi:
			indizi_visti[id] = true
		for id in p.visitati:
			luoghi_visti[id] = true
	print("\nPartite giocate a caso: %d, durata media %d minuti di gioco" % [partite, minuti_totali / partite])
	for esito in chiusure:
		print("  %4d  %s" % [chiusure[esito], esito])
	for id in scontri:
		print("  %4d  scontro %s" % [scontri[id], id])
	var mai: int = 0
	for a in avventura.get("azioni", []):
		if not azioni_viste.has(a["id"]):
			print("MAI DISPONIBILE  azione %s" % a["id"])
			mai += 1
	for id in avventura.get("indizi", {}):
		if not indizi_visti.has(id):
			print("MAI TROVATO  indizio %s" % id)
			mai += 1
	for id in avventura.get("luoghi", {}):
		if not luoghi_visti.has(id):
			print("MAI RAGGIUNTO  luogo %s" % id)
			mai += 1
	print("Riferimenti rotti: %d, contenuti mai raggiunti: %d" % [problemi.size(), mai])
	quit(1 if problemi.size() > 0 else 0)
