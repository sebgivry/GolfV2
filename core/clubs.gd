class_name Clubs
extends RefCounted
## Les bâtons du sac, avec des valeurs de lancement mesurées chez les pros (moyennes Trackman).
## vitesse = vitesse de balle à pleine puissance (m/s), angle = angle de lancement (°), effet = rétro-effet (tours/min).

const LIST := [
	{"name": "Fer droit", "short": "FD", "speed": 0.0, "launch": 0.0, "spin": 0.0},
	{"name": "Bois 1", "short": "B1", "speed": 74.7, "launch": 10.9, "spin": 2686.0},
	{"name": "Bois 3", "short": "B3", "speed": 70.6, "launch": 9.2, "spin": 3655.0},
	{"name": "Bois 5", "short": "B5", "speed": 67.9, "launch": 9.4, "spin": 4350.0},
	{"name": "Hybride", "short": "H", "speed": 65.3, "launch": 10.2, "spin": 4437.0},
	{"name": "Fer 4", "short": "F4", "speed": 61.2, "launch": 11.0, "spin": 4836.0},
	{"name": "Fer 5", "short": "F5", "speed": 59.0, "launch": 12.1, "spin": 5361.0},
	{"name": "Fer 6", "short": "F6", "speed": 56.8, "launch": 14.1, "spin": 6231.0},
	{"name": "Fer 7", "short": "F7", "speed": 53.6, "launch": 16.3, "spin": 7097.0},
	{"name": "Fer 8", "short": "F8", "speed": 51.4, "launch": 18.1, "spin": 7998.0},
	{"name": "Fer 9", "short": "F9", "speed": 48.7, "launch": 20.4, "spin": 8647.0},
	{"name": "Cocheur d'allée", "short": "CA", "speed": 45.6, "launch": 24.2, "spin": 9304.0},
	{"name": "Cocheur d'écart", "short": "CE", "speed": 41.0, "launch": 28.0, "spin": 9800.0},
	{"name": "Cocheur de sable", "short": "CS", "speed": 37.5, "launch": 31.0, "spin": 10200.0},
]


const DRIVER := 1 ## le bois 1


## Règle du jeu (choix de design) : le bois 1 se joue seulement sur le tertre de départ.
static func allowed_on(club: int, surface: int) -> bool:
	return club != DRIVER or surface == Course.Surface.TEE


## Le plus long bâton permis sur cette surface.
static func first_on(surface: int) -> int:
	return DRIVER if surface == Course.Surface.TEE else DRIVER + 1


static func count() -> int:
	return LIST.size()


static func is_wedge(i: int) -> bool:
	return i >= 11


## Famille du bâton, pour le dessiner : putter, driver, bois, hybride, fer ou cocheur.
static func family(i: int) -> String:
	if i <= 0:
		return "putter"
	if i == DRIVER:
		return "driver"
	if i <= 3:
		return "bois"
	if i == 4:
		return "hybride"
	return "cocheur" if is_wedge(i) else "fer"


## Loft de la face (degrés), valeurs usuelles d'un sac moderne.
const LOFTS := [3.0, 10.5, 15.0, 18.0, 21.0, 22.0, 25.0, 28.0, 32.0, 36.0, 41.0, 46.0, 52.0, 56.0]


static func loft(i: int) -> float:
	return LOFTS[clampi(i, 0, LOFTS.size() - 1)]


## Longueur du bâton (m), à l'échelle du golfeur du jeu.
static func length(i: int) -> float:
	var f := family(i)
	if f == "driver":
		return 1.10
	if f == "bois":
		return 1.06 - 0.02 * (i - 2)
	if f == "hybride":
		return 1.01
	if f == "putter":
		return 0.86
	return clampf(0.995 - 0.0125 * (i - 5), 0.90, 1.0)
