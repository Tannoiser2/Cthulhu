class_name Ambientazione
extends RefCounted
## Dati di un'ambientazione: abilita' base, armi e regole opzionali attive.
## Cambiando il file JSON lo stesso motore regge altri generi.

var dati: Dictionary = {}


static func carica(percorso: String) -> Ambientazione:
	var a := Ambientazione.new()
	var testo: String = FileAccess.get_file_as_string(percorso)
	var letto: Variant = JSON.parse_string(testo)
	if typeof(letto) == TYPE_DICTIONARY:
		a.dati = letto
	return a


func regola(nome: String, predefinito: Variant = false) -> Variant:
	return dati.get("regole", {}).get(nome, predefinito)


func arma(id: String) -> Dictionary:
	return dati.get("armi", {}).get(id, {})


func abilita_base() -> Dictionary:
	return dati.get("abilita", {})


func episodio_follia(numero: int) -> String:
	var elenco: Array = dati.get("episodi_follia", [])
	if numero >= 1 and numero <= elenco.size():
		return elenco[numero - 1]
	return ""
