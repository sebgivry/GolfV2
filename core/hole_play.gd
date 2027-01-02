class_name HolePlay
extends RefCounted
## Le déroulement d'un trou, sans aucun affichage : c'est LA référence des règles.
## Le jeu l'utilise image par image; un serveur l'utilisera pour rejouer les coups d'un joueur.
##   - mode putting : seulement un green (Green), la balle en coordonnées du green;
##   - mode parcours : un trou complet (Course), la balle en coordonnées du trou.
## Sur le rectangle du green, on putte (PuttSim); ailleurs, coup complet (FlightSim).

var course: Course ## null en mode putting
var green: Green
var golfer := Golfer.new()
var x := 0.0
var y := 0.0
var strokes := 0
var holed := false
var shots: Array[Shot] = []
var splash_x := 0.0 ## où la balle est tombée dans l'eau (pour l'affichage)
var splash_y := 0.0
var putt: PuttSim
var flight: FlightSim
var last_x := 0.0 ## position avant le dernier coup (pour le hors limites)
var last_y := 0.0
var entry_x := 0.0 ## dernier point hors de l'eau pendant le coup (où la balle a franchi le bord)
var entry_y := 0.0
var relief_pending := false ## balle à l'eau : le joueur n'a pas encore choisi d'où il joue (choose_relief)
var penalty := "" ## message de pénalité du dernier coup, s'il y en a une


static func putting(p_seed: int) -> HolePlay:
	var h := HolePlay.new()
	h.green = Green.from_seed(p_seed)
	h.x = h.green.start_x
	h.y = h.green.start_y
	return h


## pin_seed : position du drapeau de la ronde (0 = position d'origine). En tournoi, tous ont le même.
static func full_hole(p_seed: int, pin_seed := 0) -> HolePlay:
	var h := HolePlay.new()
	h.course = Course.from_seed(p_seed)
	if pin_seed != 0:
		h.course.set_pin(pin_seed)
	h.green = h.course.green
	h.x = h.course.tee_x
	h.y = h.course.tee_y
	return h


## Le trou n (1 à 18) d'un vrai parcours (data/<layout>/), avec les drapeaux de la ronde.
static func map_hole(p_layout: String, n: int, pin_seed := 0, tee := "blancs") -> HolePlay:
	var h := HolePlay.new()
	h.course = Course.from_map(p_layout, n, pin_seed, tee)
	if pin_seed != 0:
		h.course.set_pin(pin_seed)
	h.green = h.course.green
	h.x = h.course.tee_x
	h.y = h.course.tee_y
	return h


## La balle est-elle sur le rectangle du green (on doit putter) ?
## Sur le green ou son collet : on joue avec le fer droit (vue du green).
## Une fosse de sable ou du rough près du green, même dans le cadre du green, se joue en coup complet.
func on_green_area() -> bool:
	if course == null:
		return true
	if not course.in_green_rect(x, y):
		return false
	var s := course.surface_at(x, y)
	return s == Course.Surface.GREEN or s == Course.Surface.FRINGE


## Sur le collet : on peut putter OU chipper avec un coup complet.
func can_chip() -> bool:
	return course != null and course.in_green_rect(x, y) and course.surface_at(x, y) == Course.Surface.FRINGE


## Position de la balle en coordonnées du green.
func green_x() -> float:
	return x if course == null else x - course.green_origin_x()


func green_y() -> float:
	return y if course == null else y - course.green_origin_y()


func hole_world() -> Vector2:
	if course == null:
		return Vector2(green.hole_x, green.hole_y)
	return Vector2(course.hole_x, course.hole_y)


## Dénivelé du drapeau par rapport à la balle (m) : + = le drapeau est plus haut.
func elevation_to_hole() -> float:
	if course == null:
		return 0.0
	var h := hole_world()
	return course.height(h.x, h.y) - course.height(x, y)


## Distance « jouée » (m) : un drapeau plus haut se joue plus long, plus bas se joue plus court
## (règle des caddies : environ 1 m de plus par mètre de dénivelé).
func plays_like() -> float:
	return distance_to_hole() + elevation_to_hole()


func distance_to_hole() -> float:
	var h := hole_world()
	return Course.dist(x, y, h.x, h.y)


func is_moving() -> bool:
	return (putt != null and putt.rolling) or (flight != null and flight.phase != FlightSim.Phase.DONE)


## Commence un coup. Renvoie "" si tout va bien, sinon la raison du refus.
func begin(shot: Shot) -> String:
	if holed:
		return "la balle est déjà dans le trou"
	if is_moving():
		return "la balle roule encore"
	if not shot.is_valid():
		return "coup invalide"
	var want := Shot.Kind.PUTT if on_green_area() else Shot.Kind.FULL
	if shot.kind != want and not can_chip():
		return "il faut putter sur le green" if want == Shot.Kind.PUTT else "le fer droit sert seulement sur le green"
	if shot.kind == Shot.Kind.FULL and course != null and not Clubs.allowed_on(shot.club, course.surface_at(x, y)):
		return "le bois 1 se joue seulement au départ"
	shots.append(shot)
	strokes += 1
	last_x = x
	last_y = y
	entry_x = x
	entry_y = y
	relief_pending = false
	penalty = ""
	putt = null
	flight = null
	if shot.kind == Shot.Kind.PUTT:
		putt = PuttSim.new(green, green_x(), green_y())
		putt.course = course
		putt.start(shot)
	else:
		flight = FlightSim.new(course, x, y)
		flight.start(shot, golfer, swing_for(shot))
	_sync()
	return ""


## Résultat du mini-jeu de l'élan pour un coup (mode expert si le coup a une ligne).
static func swing_for(shot: Shot) -> Dictionary:
	if shot.line.is_empty():
		return SwingTrace.neutral()
	return SwingTrace.evaluate(shot.line, shot.trace, SwingTrace.time_limit_ms(shot), shot.touch,
		SwingTrace.level_tolerance(shot))


## Avance d'un pas de temps fixe.
func step() -> void:
	if putt != null and putt.rolling:
		putt.step()
		_sync()
		if not putt.rolling:
			_settle(putt.holed)
	elif flight != null and flight.phase != FlightSim.Phase.DONE:
		flight.step()
		_sync()
		if flight.phase == FlightSim.Phase.DONE:
			_settle(flight.holed)


func _sync() -> void:
	if putt != null:
		x = putt.x + (0.0 if course == null else course.green_origin_x())
		y = putt.y + (0.0 if course == null else course.green_origin_y())
	elif flight != null:
		x = flight.x
		y = flight.y
	if course != null and course.water_q(x, y) >= 1.0:
		entry_x = x
		entry_y = y


func _settle(p_holed: bool) -> void:
	holed = p_holed
	if (flight != null and flight.in_water) or (putt != null and putt.in_water):
		# Dans l'eau : 1 coup de pénalité, balle déposée près de l'endroit où elle est entrée
		splash_x = x
		splash_y = y
		strokes += 1
		var p := course.water_drop(x, y, last_x, last_y)
		x = p.x
		y = p.y
		penalty = "Dans l'eau ! 1 coup de pénalité, balle déposée au bord."
		relief_pending = true
		var wanted := shots[-1].relief # coup rejoué (serveur, reprise) : le choix du joueur est déjà connu
		if wanted != Relief.AUTO and choose_relief(wanted):
			relief_pending = false
		return
	if course != null and not holed and course.out_of_bounds(x, y):
		# Hors limites : coup et distance (1 coup de pénalité, on rejoue de l'endroit précédent)
		strokes += 1
		x = last_x
		y = last_y
		penalty = "Hors limites : 1 coup de pénalité, on rejoue du même endroit."


## Où serait la balle avec ce choix (Relief.NONE : impossible ici). Après une balle à l'eau seulement.
func relief_spot(kind: int) -> Vector2:
	return Relief.spot(course, kind, Vector2(last_x, last_y), Vector2(entry_x, entry_y))


## Balle à l'eau : pose la balle selon le choix du joueur. Il peut changer d'idée jusqu'au coup suivant ou
## jusqu'à confirm_relief. La pénalité est déjà comptée. Faux si ce choix est impossible.
func choose_relief(kind: int) -> bool:
	if not relief_pending:
		return false
	var p := relief_spot(kind)
	if p == Relief.NONE:
		return false
	x = p.x
	y = p.y
	shots[-1].relief = kind
	return true


func confirm_relief() -> void:
	relief_pending = false


## Joue un coup jusqu'au bout, d'un coup (serveur, tests).
func play(shot: Shot) -> String:
	var err := begin(shot)
	if err != "":
		return err
	while is_moving():
		step()
	return ""
