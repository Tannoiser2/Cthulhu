class_name Collaudo
extends RefCounted
## Gioca un'avventura molte volte con scelte a caso, per scoprire che cosa
## non si raggiunge mai e come finiscono le partite.


static func esegui(avventura: Dictionary, amb: Ambientazione, partite: int = 200) -> Dictionary:
	var azioni_viste: Dictionary = {}
	var indizi_visti: Dictionary = {}
	var luoghi_visti: Dictionary = {}
	var chiusure: Dictionary = {}
	var minuti_totali: int = 0
	# Le avventure lunghe possono chiedere piu' tempo di gioco e piu' mosse.
	var limiti: Dictionary = avventura.get("collaudo", {})
	var massimo_minuti: int = int(limiti.get("minuti", 24 * 60))
	var massimo_passi: int = int(limiti.get("passi", 400))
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
		var esito: String = "limite di mosse"
		var passi: int = 0
		while passi < massimo_passi:
			passi += 1
			if not p.finale.is_empty():
				esito = "finale: " + p.finale
				break
			if not p.inseguimento_richiesto.is_empty():
				var corsa: Inseguimento = Inseguimento.avvia(p, p.inseguimento_richiesto)
				var mosse: int = 0
				while not corsa.finito and mosse < 300:
					mosse += 1
					var scelte_corsa: Array = corsa.opzioni()
					corsa.scegli(scelte_corsa[dadi.d(scelte_corsa.size()) - 1] if not scelte_corsa.is_empty() else {})
				continue
			if not p.scontro_richiesto.is_empty():
				var s: Scontro = Scontro.avvia(p, p.scontro_richiesto)
				var scelte: int = 0
				while not s.finito and scelte < 300:
					scelte += 1
					var possibili: Array = s.opzioni()
					s.scegli(possibili[dadi.d(possibili.size()) - 1])
				continue
			var vivi: Array = gruppo.filter(func(m): return m.puo_agire())
			if vivi.is_empty():
				esito = "nessuno in grado di agire"
				break
			if p.minuti > massimo_minuti:
				esito = "oltre il tempo massimo di gioco"
				break
			var inv: Investigatore = vivi[dadi.d(vivi.size()) - 1]
			if not p.in_sospeso.is_empty():
				p.accetta_sospeso()
				continue
			# Le azioni di regola (cure, riposo) non misurano l'avventura.
			var azioni: Array = p.azioni_disponibili(inv).filter(func(a): return not a.get("regola", false))
			# Le azioni "rare" (rinunciare, tornare a casa) chiuderebbero subito
			# quasi tutte le partite a caso: si scelgono di rado.
			if dadi.d(40) > 1:
				azioni = azioni.filter(func(a): return not a.get("rara", false))
			var uscite: Array = p.uscite(inv)
			if azioni.is_empty() and uscite.is_empty():
				esito = "vicolo cieco in " + p.luogo_di(inv)
				break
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
	var mai: Array = []
	for a in avventura.get("azioni", []):
		if not azioni_viste.has(a["id"]):
			mai.append("azione %s" % a["id"])
	for id in avventura.get("indizi", {}):
		if not indizi_visti.has(id):
			mai.append("indizio %s" % id)
	for id in avventura.get("luoghi", {}):
		if not luoghi_visti.has(id):
			mai.append("luogo %s" % id)
	return {"partite": partite, "chiusure": chiusure, "minuti_medi": minuti_totali / maxi(partite, 1), "mai": mai}
