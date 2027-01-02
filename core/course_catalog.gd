class_name CourseCatalog
extends RefCounted
## La liste des parcours qu'on peut choisir, et comment fabriquer chacun de leurs trous.
## Un parcours est un dictionnaire :
##   id       : identifiant court ("jour", "defi", "hasard", "longchamp"...)
##   name     : nom affiché
##   detail   : une ligne d'explication
##   kind     : "genere" (trous tirés d'un numéro) ou "donnees" (un vrai parcours décrit dans data/)
##   holes    : nombre de trous
##   first_seed : numéro du 1er trou (parcours générés : trou n = first_seed + n - 1)
##   pins     : "ronde" = drapeaux tirés au hasard à chaque ronde;
##              "fixe"  = drapeaux tirés d'un numéro commun (compétition : les mêmes pour tous)
##   pin_seed : le numéro commun des drapeaux (pins = "fixe")
##   ready    : false = affiché, mais pas encore jouable
##   tee      : tertre de départ de la ronde, une clé de TEES (kind = "donnees"); blancs si absent
##   where    : ville, affichée sous le nom
##   path     : (kind = "donnees") où lire le parcours
##
## Pour brancher un vrai parcours : ajouter son entrée dans list() avec kind = "donnees",
## et le cas correspondant dans make_hole() (un HolePlay dont course décrit le trou).
## Le serveur rejoue un trou avec make_hole(entrée, numéro, pin_seed) puis les coups du joueur.


## Tertres de départ : clé -> [nom, couleur des bornes]
const TEES := {"avances": ["Avancés", Color("#e5483c")], "blancs": ["Blancs", Color("#f4f2ea")], "bleus": ["Bleus", Color("#3d8bf0")]}


## Le même parcours, joué d'un autre tertre.
static func with_tee(entry: Dictionary, tee: String) -> Dictionary:
	var e := entry.duplicate()
	e.tee = tee if TEES.has(tee) else "blancs"
	return e


## Longueur du trou n (verges) du tertre choisi (0 si inconnue).
static func hole_yards(entry: Dictionary, n: int) -> int:
	if entry.get("kind", "") != "donnees":
		return 0
	return CourseMap.tee_yards(entry.get("layout", "longchamp"), n, str(entry.get("tee", "blancs")))


static func list(day_seed: int, random_seed: int) -> Array[Dictionary]:
	return [
		{"id": "jour", "name": "Parcours du jour", "detail": "18 trous, les mêmes pour tous aujourd'hui · drapeaux au hasard",
			"kind": "genere", "holes": 18, "first_seed": day_seed, "pins": "ronde", "ready": true},
		{"id": "defi", "name": "Défi du jour", "detail": "Compétition : mêmes trous ET mêmes drapeaux pour tous",
			"kind": "genere", "holes": 18, "first_seed": day_seed, "pins": "fixe", "pin_seed": day_seed, "ready": true},
		{"id": "hasard", "name": "Parcours surprise", "detail": "18 trous jamais vus",
			"kind": "genere", "holes": 18, "first_seed": random_seed, "pins": "ronde", "ready": true},
		{"id": "longchamp", "name": "Golf de Longchamp", "detail": "Le vrai parcours de Sherbrooke, recréé · normale 72 · drapeaux au hasard · © contributeurs OpenStreetMap",
			"kind": "donnees", "holes": 18, "first_seed": 0, "pins": "ronde", "ready": CourseMap.has_course("longchamp"),
			"where": "Sherbrooke, Québec", "layout": "longchamp", "path": "res://data/longchamp/"},
		{"id": "val_pinede", "name": "Val-Pinède", "detail": "Vallons, grands pins et buissons en fleurs · normale 72 · drapeaux au hasard · © contributeurs OpenStreetMap",
			"kind": "donnees", "holes": 18, "first_seed": 0, "pins": "ronde", "ready": CourseMap.has_course("val_pinede"),
			"where": "Terrain vallonné, grands pins", "layout": "val_pinede", "path": "res://data/val_pinede/"},
	]


## Numéro des drapeaux pour une nouvelle ronde : commun en compétition, sinon au hasard.
static func round_pin_seed(entry: Dictionary, random_value: int) -> int:
	if entry.get("pins", "ronde") == "fixe":
		return int(entry.pin_seed)
	return maxi(1, random_value & 0x3FFFFFFF)


## Le trou n (1 à holes) du parcours, avec les drapeaux de la ronde. null si pas jouable.
static func make_hole(entry: Dictionary, n: int, pin_seed: int) -> HolePlay:
	match entry.get("kind", ""):
		"genere":
			return HolePlay.full_hole(int(entry.first_seed) + n - 1, pin_seed)
		"donnees":
			return HolePlay.map_hole(entry.get("layout", "longchamp"), n, pin_seed, str(entry.get("tee", "blancs")))
	return null
