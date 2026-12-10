class_name PuttSim
extends RefCounted
## Simulation du roulement d'un putt, DÉTERMINISTE :
##   - le pas de temps est FIXE (1/600 s), jamais lié aux images par seconde;
##   - aucune dépendance à l'affichage ni à l'heure;
##   - mêmes entrées (green + position + coup) = même résultat.
## Le jeu avance la simulation au rythme du temps réel, mais toujours par pas fixes.
## Un futur serveur pourra appeler run_to_end() pour rejouer un coup instantanément.

const G := 9.81
const HOLE_R := 0.054 ## rayon du trou (108 mm)
const ROLL := 5.0 / 7.0 ## facteur d'une sphère qui roule sans glisser
const DT := 1.0 / 600.0 ## pas de temps fixe (s)
const MAX_STEPS := 600 * 60 ## sécurité : 60 secondes de roulement au maximum
const STOP_SPEED := 0.015
const EDGE := 0.1
## La coupe en 3D : la balle (rayon BALL_R) peut s'appuyer sur le rebord, tomber, taper la paroi,
## ou faire le tour du trou et ressortir (« horseshoe ») si elle arrive trop vite.
const BALL_R := 0.02135
const CUP_DEPTH := 0.10
const RIM_E := 0.25 ## rebond sur le rebord (fraction de la vitesse vers le rebord gardée)
const WALL_E := 0.3 ## rebond sur la paroi intérieure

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
var _swept := 0.0 ## angle parcouru autour du trou pendant ce passage
var _last_ang := 0.0


func _init(p_green: Green, p_x: float, p_y: float) -> void:
	green = p_green
	x = p_x
	y = p_y


## Lance la balle. La force est la distance sur un green PLAT : depuis le collet,
## la balle freine plus et arrive donc plus court (la vitesse de sortie ne change pas).
func start(shot: Shot) -> void:
	# Frappe au mauvais moment : la balle sort un peu moins vite (50 ms = environ 3 % de distance en moins)
	var miss := maxf(0.5, 1.0 - 0.3 * absf(shot.late_s()))
	var v0 := sqrt(2.0 * green.green_decel() * shot.power_m()) * miss
	var a := shot.aim() + shot.face_error()
	vx = cos(a) * v0
	vy = sin(a) * v0
	rolling = v0 > 0.0
	holed = false
	lip = false
	horseshoe = false
	steps = 0
	zc = BALL_R
	vz = 0.0
	in_cup = false


## Avance d'un pas de temps fixe.
func step() -> void:
	if not rolling:
		return
	steps += 1
	if in_cup:
		_cup_step()
		return
	var g := green.gradient(x, y)
	var gx := g[0]
	var gy := g[1]
	var sp := sqrt(vx * vx + vy * vy)
	var f := green.decel(x, y) if course == null else course.decel(x + course.green_origin_x(), y + course.green_origin_y())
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
	x += vx * DT
	y += vy * DT
	if x < EDGE or y < EDGE or x > green.w - EDGE or y > green.h - EDGE:
		x = clampf(x, EDGE, green.w - EDGE)
		y = clampf(y, EDGE, green.h - EDGE)
		rolling = false
		return
	# Le trou : dès que le centre de la balle passe au-dessus, elle n'est plus portée par le gazon
	var dx := x - green.hole_x
	var dy := y - green.hole_y
	if dx * dx + dy * dy < HOLE_R * HOLE_R:
		in_cup = true
		zc = BALL_R
		vz = 0.0
		_swept = 0.0
		_last_ang = atan2(dy, dx)


## Un pas au-dessus (ou dans) le trou : chute libre, appui sur le rebord, paroi, fond.
func _cup_step() -> void:
	if steps >= MAX_STEPS:
		rolling = false
		return
	vz -= G * DT
	x += vx * DT
	y += vy * DT
	zc += vz * DT
	var dx := x - green.hole_x
	var dy := y - green.hole_y
	var d := sqrt(dx * dx + dy * dy)
	var rx := dx / d if d > 1e-9 else 1.0
	var ry := dy / d if d > 1e-9 else 0.0
	# Angle parcouru autour du trou (pour reconnaître le horseshoe)
	var ang := atan2(dy, dx)
	if d > HOLE_R * 0.6: # seulement le long du bord (en passant par le centre, l'angle saute)
		_swept += absf(wrapf(ang - _last_ang, -PI, PI))
	_last_ang = ang
	# Paroi : sous le niveau du green, la balle reste dans le cylindre du trou
	if zc < 0.0 and d > HOLE_R - BALL_R:
		x = green.hole_x + rx * (HOLE_R - BALL_R)
		y = green.hole_y + ry * (HOLE_R - BALL_R)
		var vr := vx * rx + vy * ry
		if vr > 0.0:
			vx -= (1.0 + WALL_E) * vr * rx
			vy -= (1.0 + WALL_E) * vr * ry
		d = HOLE_R - BALL_R
	# Rebord : le cercle du trou, au niveau du green. La balle s'y appuie ou rebondit dessus.
	var er := d - HOLE_R # distance horizontale au rebord (négatif = au-dessus du trou)
	var dist := sqrt(er * er + zc * zc)
	if dist < BALL_R and dist > 1e-9:
		var nr := er / dist
		var nz := zc / dist
		var push := BALL_R - dist
		x += rx * nr * push
		y += ry * nr * push
		zc += nz * push
		var vn := (vx * rx + vy * ry) * nr + vz * nz
		if vn < 0.0:
			var k := (1.0 + RIM_E) * vn
			vx -= k * nr * rx
			vy -= k * nr * ry
			vz -= k * nz
		# frottement sur le rebord
		vx *= 0.9995
		vy *= 0.9995
	# Hors du trou : la balle retombe sur le gazon
	if d >= HOLE_R and zc <= BALL_R:
		zc = BALL_R
		if vz < -0.3:
			vz = -vz * 0.25 # petit rebond
		else:
			vz = 0.0
			in_cup = false # elle roule de nouveau : ressortie du trou
			lip = true
			horseshoe = _swept > deg_to_rad(100.0)
	# Au fond, ou assez bas pour ne plus pouvoir ressortir : dans le trou
	if zc < -BALL_R * 0.6 or zc < -CUP_DEPTH + BALL_R:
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
