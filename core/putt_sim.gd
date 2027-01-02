class_name PuttSim
extends RefCounted
## Simulation du roulement d'un putt, DÉTERMINISTE :
##   - le pas de temps est FIXE (1/600 s), jamais lié aux images par seconde;
##   - aucune dépendance à l'affichage ni à l'heure;
##   - mêmes entrées (green + position + coup) = même résultat.
## Le jeu avance la simulation au rythme du temps réel, mais toujours par pas fixes.
## Un futur serveur pourra appeler run_to_end() pour rejouer un coup instantanément.

const G := 9.81
const HOLE_R := Cup.HOLE_R
const ROLL := 5.0 / 7.0 ## facteur d'une sphère qui roule sans glisser
const DT := 1.0 / 600.0 ## pas de temps fixe (s)
const MAX_STEPS := 600 * 60 ## sécurité : 60 secondes de roulement au maximum
const STOP_SPEED := 0.015
const EDGE := 0.1
## Le putter donne presque pas de rotation : la balle part en glissant, puis le gazon la met à rouler
## (environ 10 % de la distance, comme on le mesure sur de vrais putts).
const START_ROLL := 0.15 ## part du roulement déjà là au départ
const BALL_R := Cup.BALL_R
const CUP_DEPTH := Cup.DEPTH

var green: Green
## En mode parcours : le trou complet, pour le freinage autour du green (allée, rough...).
var course: Course
var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var rolling := false
var holed := false
var lip := false ## la balle a accroché le trou et est ressortie
var horseshoe := false ## ... après en avoir fait le tour (plus de 100°)
var steps := 0
## Hauteur du centre de la balle au-dessus du green (BALL_R quand elle roule) et vitesse verticale
var zc := BALL_R
var vz := 0.0
var in_cup := false ## la balle est au-dessus du trou (ou dedans) : mouvement en 3D
## Au départ, la balle glisse avant de rouler : qx, qy est la vitesse de roulement que donne sa rotation.
var sliding := false
var qx := 0.0
var qy := 0.0
var in_water := false ## la balle a roulé dans l'eau (mode parcours)
var _cup := Cup.new() ## sans poteau : on le retire pour putter


func _init(p_green: Green, p_x: float, p_y: float) -> void:
	green = p_green
	x = p_x
	y = p_y


## Lance la balle. La force est la distance sur un green PLAT : depuis le collet,
## la balle freine plus et arrive donc plus court (la vitesse de sortie ne change pas).
func start(shot: Shot) -> void:
	# Frappe au mauvais moment : la balle sort un peu moins vite (50 ms = environ 3 % de distance en moins)
	var miss := maxf(0.5, 1.0 - 0.3 * absf(shot.late_s()))
	launch(shot.aim() + shot.face_error(), shot.power_m(), miss)


## Lance la balle dans la direction a (rad), assez fort pour rouler power_m sur un green plat (glisse comprise).
func launch(a: float, power_m: float, miss := 1.0) -> void:
	var c := (5.0 + 2.0 * START_ROLL) / 7.0 # part de la vitesse qui reste quand la balle se met à rouler
	var mu_g: float = Course.GRIP[Course.Surface.GREEN] * G
	var v0 := sqrt(2.0 * power_m / ((1.0 - c * c) / mu_g + c * c / green.green_decel())) * miss
	vx = cos(a) * v0
	vy = sin(a) * v0
	qx = vx * START_ROLL
	qy = vy * START_ROLL
	sliding = true
	rolling = v0 > 0.0
	holed = false
	lip = false
	horseshoe = false
	steps = 0
	zc = BALL_R
	vz = 0.0
	in_cup = false
	in_water = false


## Avance d'un pas de temps fixe.
func step() -> void:
	if not rolling:
		return
	steps += 1
	if in_cup:
		_cup_step()
		return
	# En mode parcours, le sol et l'herbe viennent du trou complet, comme pour les autres coups :
	# un putt qui sort du green suit le collet, le rough ou le sable.
	var wx := x + (0.0 if course == null else course.green_origin_x())
	var wy := y + (0.0 if course == null else course.green_origin_y())
	var g := green.gradient(x, y) if course == null else course.roll_gradient(wx, wy)
	var lip_g := Cup.lip_gradient(x - green.hole_x, y - green.hole_y)
	var gx := g[0] + lip_g.x
	var gy := g[1] + lip_g.y
	var sp := sqrt(vx * vx + vy * vy)
	if sliding and _slide_step(gx, gy, wx, wy):
		_move()
		return
	var f := green.decel(x, y) if course == null else course.decel(wx, wy) + course.roll_drag(wx, wy) * sp
	var slope_acc := ROLL * G * sqrt(gx * gx + gy * gy)
	if (sp < STOP_SPEED and slope_acc < f) or steps >= MAX_STEPS:
		rolling = false # la balle s'arrête
		return
	var ax := -ROLL * G * gx
	var ay := -ROLL * G * gy
	if sp > 1e-6:
		ax -= f * vx / sp
		ay -= f * vy / sp
	vx += ax * DT
	vy += ay * DT
	_move()


## La balle glisse encore : le frottement la freine et la met en rotation. Faux dès qu'elle roule sans glisser.
func _slide_step(gx: float, gy: float, wx: float, wy: float) -> bool:
	var ux := vx - qx
	var uy := vy - qy
	var ul := sqrt(ux * ux + uy * uy)
	var surf: int = Course.Surface.GREEN if course == null else course.surface_at(wx, wy)
	var mu: float = Course.GRIP[surf] * G
	if ul <= 3.5 * mu * DT:
		sliding = false # le dernier pas de glisse : vitesse commune
		vx = (5.0 * vx + 2.0 * qx) / 7.0
		vy = (5.0 * vy + 2.0 * qy) / 7.0
		return false
	vx += (-mu * ux / ul - G * gx) * DT
	vy += (-mu * uy / ul - G * gy) * DT
	qx += 2.5 * mu * ux / ul * DT
	qy += 2.5 * mu * uy / ul * DT
	return true


func _move() -> void:
	x += vx * DT
	y += vy * DT
	if course != null:
		if course.water_q(x + course.green_origin_x(), y + course.green_origin_y()) < 1.0:
			in_water = true
			rolling = false
			return
	elif x < EDGE or y < EDGE or x > green.w - EDGE or y > green.h - EDGE:
		x = clampf(x, EDGE, green.w - EDGE)
		y = clampf(y, EDGE, green.h - EDGE)
		rolling = false
		return
	# Le trou : dès que le centre de la balle passe au-dessus, elle n'est plus portée par le gazon
	var dx := x - green.hole_x
	var dy := y - green.hole_y
	if dx * dx + dy * dy < HOLE_R * HOLE_R:
		in_cup = true
		if not sliding:
			qx = vx
			qy = vy
		_cup.enter(dx, dy, vx, vy, qx, qy)


## Rotation de la balle (rad/s ; x, y au sol, z vers le haut), pour l'affichage.
func spin() -> Vector3:
	if in_cup or holed:
		return _cup.w
	return Vector3(-qy, qx, 0.0) / BALL_R if sliding else Vector3(-vy, vx, 0.0) / BALL_R


## Un pas au-dessus (ou dans) le trou (voir Cup).
func _cup_step() -> void:
	if steps >= MAX_STEPS:
		rolling = false
		return
	var st := _cup.step(DT)
	x = green.hole_x + _cup.x
	y = green.hole_y + _cup.y
	zc = _cup.zc
	vx = _cup.vx
	vy = _cup.vy
	vz = _cup.vz
	if st == Cup.State.OUT:
		in_cup = false
		lip = true
		horseshoe = _cup.horseshoe()
		var q := _cup.roll_velocity() # ressortie avec un reste d'effet : elle glisse un peu avant de rouler
		qx = q.x
		qy = q.y
		sliding = true
	elif st == Cup.State.HOLED:
		holed = true
		rolling = false
		in_cup = false
		x = green.hole_x
		y = green.hole_y
		zc = -CUP_DEPTH + BALL_R


## Fait rouler la balle jusqu'à l'arrêt, d'un coup (pour le serveur et les tests).
func run_to_end() -> void:
	while rolling:
		step()
