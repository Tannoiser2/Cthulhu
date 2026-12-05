class_name Pedine
## Pedine viste dall'alto e figure per il ritratto, scelte dalla professione.
## Le immagini sono di Stefano: valgono per tutti i moduli.

const TOKEN := {
	"Giornalista": "taccuino", "Autore": "taccuino",
	"Artista": "tavolozza", "Musicista": "tavolozza", "Intrattenitore": "tavolozza",
	"Investigatore Privato": "pistola", "Investigatore di Polizia": "pistola", "Ufficiale di Polizia": "pistola", "Criminale": "pistola",
	"Antiquario": "cassetta", "Bibliotecario": "cassetta", "Dilettante": "cassetta",
	"Clero, Persona del": "crocifisso", "Missionario": "crocifisso", "Fanatico": "crocifisso",
	"Contadino": "secchio", "Membro della Tribù": "secchio",
}

const FIGURA := {
	"Antiquario": "antiquario", "Dilettante": "archeologo",
	"Artista": "pittore", "Musicista": "pittore", "Intrattenitore": "pittore",
	"Bibliotecario": "bibliotecario", "Avvocato": "bibliotecario", "Autore": "bibliotecario",
	"Investigatore Privato": "ispettore", "Investigatore di Polizia": "ispettore", "Ufficiale di Polizia": "ispettore", "Giornalista": "archeologo",
	"Criminale": "criminale",
	"Professore": "professore", "Ingegnere": "professore",
	"Parapsicologo": "parapsicologo",
	"Dottore in Medicina": "biologo", "Pilota": "biologo", "Soldato": "biologo", "Ufficiale Militare": "biologo",
}

## Le professioni dei moduli non sempre sono quelle del manuale
## ("Agente Federale", "Mercante di Antichità"): si cerca una parola chiave.
const PAROLE_TOKEN := [
	["agente|polizi|investigat|detective|ispettore|federale|criminal|gangster|soldato|militare", "pistola"],
	["antic|antiqu|mercante|biblio|collezion|dilettant", "cassetta"],
	["giornal|reporter|scritt|autor", "taccuino"],
	["artist|pittor|music|attor|attric", "tavolozza"],
	["prete|clero|revere|suora|missionar|fanatic", "crocifisso"],
	["contadin|fattor|giardin|guida dei boschi|meccanic", "secchio"],
]
const PAROLE_FIGURA := [
	["agente|polizi|investigat|detective|ispettore|federale", "ispettore"],
	["giornal|reporter", "archeologo"],
	["gangster|criminal", "criminale"],
	["antic|antiqu|mercante|collezion", "antiquario"],
	["professor|docente|ingegner|fisic|matemat", "professore"],
	["parapsicolog|occult|medium", "parapsicologo"],
	["medic|dottor|infermier|biolog|scienz|soldato|militare|aviat|pilota|guida|meccanic", "biologo"],
	["biblio|avvocat|scritt|autor", "bibliotecario"],
	["artist|pittor|music|attor|attric", "pittore"],
	["dilettant|archeolog|esplorat", "archeologo"],
]

static var _cache: Dictionary = {}


static func _cerca(professione: String, esatte: Dictionary, parole: Array) -> String:
	if esatte.has(professione):
		return esatte[professione]
	var p: String = professione.to_lower()
	for voce in parole:
		for parola in str(voce[0]).split("|"):
			if p.contains(parola):
				return voce[1]
	return ""


static func _carica(percorso: String) -> Texture2D:
	if not _cache.has(percorso):
		_cache[percorso] = load(percorso) if ResourceLoader.exists(percorso) else null
	return _cache[percorso]


## La pedina dall'alto per questa professione, null se non c'e'.
static func token(professione: String) -> Texture2D:
	var nome: String = _cerca(professione, TOKEN, PAROLE_TOKEN)
	return null if nome.is_empty() else _carica("res://interfaccia/immagini/pedine/%s.png" % nome)


## Una figura (testa e spalle) per chi non ha foto ne' ritratto.
static func figura(professione: String) -> Texture2D:
	var nome: String = _cerca(professione, FIGURA, PAROLE_FIGURA)
	return null if nome.is_empty() else _carica("res://interfaccia/immagini/figure/%s.jpg" % nome)
