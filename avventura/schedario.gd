class_name Schedario
extends RefCounted
## Gli investigatori creati dal giocatore, salvati su questo dispositivo.

const FILE := "user://investigatori.json"


static func elenco() -> Array:
	if not FileAccess.file_exists(FILE):
		return []
	var letto: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return letto if typeof(letto) == TYPE_ARRAY else []


static func salva(scheda: Dictionary) -> void:
	var tutti: Array = elenco().filter(func(s): return s.get("nome", "") != scheda.get("nome", ""))
	tutti.append(scheda)
	_scrivi(tutti)


static func elimina(nome: String) -> void:
	_scrivi(elenco().filter(func(s): return s.get("nome", "") != nome))


static func _scrivi(tutti: Array) -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(tutti, "  "))
