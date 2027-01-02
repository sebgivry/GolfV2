class_name Cup
extends RefCounted
## La balle au-dessus du trou (ou dedans), pour TOUS les coups : putt, chip, approche, coup complet.
## Chute libre, appui sur le rebord, paroi, fond : la balle tombe, accroche le rebord ou fait le tour
## du trou et ressort (« horseshoe ») si elle arrive trop vite.
## Le poteau du drapeau est solide quand il est planté (tous les coups sauf les putts, où on le retire).
## Repère : le centre du trou est en (0, 0), zc = hauteur du centre de la balle au-dessus du green.

const G := 9.81
const HOLE_R := 0.054 ## rayon du trou (108 mm)
const BALL_R := 0.02135
const DEPTH := 0.10
const RIM_E := 0.25 ## rebond sur le rebord (fraction de la vitesse vers le rebord gardée)
const WALL_E := 0.3 ## rebond sur la paroi intérieure
const PIN_R := 0.0095 ## rayon du poteau (19 mm de diamètre)
const PIN_H := 2.2 ## hauteur du poteau
const PIN_E := 0.3 ## rebond sur le poteau : il plie et bouge dans le trou, il absorbe donc beaucoup
const PIN_KEEP := 0.8 ## part de la vitesse le long du poteau gardée après le choc

## Le bord du trou est un peu usé et arrondi : le gazon plonge doucement vers la coupe sur les derniers
## centimètres. Une balle qui frôle le trou est donc un peu tirée vers lui.
## La pente reste plus faible que le frottement du gazon : une balle qui s'arrête à côté y reste (avant le
## 28 déc., elle y tombait, et le trou comptait pour 1,5 fois sa largeur).
const LIP_W := 0.02 ## largeur de ce bord arrondi, à partir du trou (m)
const LIP_SLOPE := 0.035 ## pente au ras du trou (elle diminue jusqu'à 0 au bout de LIP_W)
## Frottement de la balle sur le bord du trou et sur la paroi. C'est lui qui fait « tourner » une balle autour
## du trou : elle arrive en roulant, son effet mord sur le bord et la relance.
const RIM_MU := 0.35
const WALL_MU := 0.2

enum State { IN, OUT, HOLED }

var x := 0.0
var y := 0.0
var zc := BALL_R
var vx := 0.0
var vy := 0.0
var vz := 0.0
var w := Vector3.ZERO ## rotation (rad/s ; x, y au sol, z vers le haut)
var pin := false ## le poteau est planté dans le trou
var pin_hit := false ## la balle a touché le poteau
var swept := 0.0 ## angle parcouru autour du trou pendant ce passage
var _last_ang := 0.0


## qx, qy : vitesse de roulement que donne l'effet de la balle (égale à sa vitesse quand elle roule sans glisser).
func enter(p_x: float, p_y: float, p_vx: float, p_vy: float, qx: float, qy: float, p_zc := BALL_R, p_vz := 0.0) -> void:
	x = p_x
	y = p_y
	zc = p_zc
	vx = p_vx
	vy = p_vy
	vz = p_vz
	w = Vector3(-qy, qx, 0.0) / BALL_R
	swept = 0.0
	_last_ang = atan2(y, x)


## Pente ajoutée par le bord arrondi, à (dx, dy) du centre du trou (même convention que Course.gradient :
## elle monte quand on s'éloigne du trou). Nulle au-dessus du trou et au-delà du bord.
static func lip_gradient(dx: float, dy: float) -> Vector2:
	var d2 := dx * dx + dy * dy
	if d2 >= (HOLE_R + LIP_W) * (HOLE_R + LIP_W) or d2 < HOLE_R * HOLE_R:
		return Vector2.ZERO
	var d := sqrt(d2)
	return Vector2(dx, dy) * (LIP_SLOPE * (1.0 - (d - HOLE_R) / LIP_W) / d)


## Vitesse de roulement que donne la rotation actuelle, sur le gazon.
func roll_velocity() -> Vector2:
	return Vector2(w.y, -w.x) * BALL_R


## Frottement au point de contact (n : de l'appui vers le centre de la balle ; jn : choc le long de n, en m/s).
## Il freine le glissement et change la rotation, au plus jusqu'au roulement sans glisser (sphère pleine).
func _rub(n: Vector3, jn: float, mu: float) -> void:
	var arm := n * -BALL_R
	var u := Vector3(vx, vy, vz) + w.cross(arm)
	u -= n * u.dot(n)
	var ul := u.length()
	if ul < 1e-6:
		return
	var j := u * (-minf(mu * jn, ul * 2.0 / 7.0) / ul)
	vx += j.x
	vy += j.y
	vz += j.z
	w += arm.cross(j) * (2.5 / (BALL_R * BALL_R))


## La balle a-t-elle fait plus de 100° autour du trou ?
func horseshoe() -> bool:
	return swept > deg_to_rad(100.0)


## Un pas de temps fixe. OUT : la balle roule de nouveau sur le green; HOLED : elle est dans le trou.
func step(dt: float) -> State:
	vz -= G * dt
	var x0 := x
	var y0 := y
	x += vx * dt
	y += vy * dt
	zc += vz * dt
	if pin:
		_hit_pin(x0, y0)
	var d := sqrt(x * x + y * y)
	var rx := x / d if d > 1e-9 else 1.0
	var ry := y / d if d > 1e-9 else 0.0
	# Angle parcouru autour du trou (pour reconnaître le horseshoe)
	var ang := atan2(y, x)
	if d > HOLE_R * 0.6: # seulement le long du bord (en passant par le centre, l'angle saute)
		swept += absf(wrapf(ang - _last_ang, -PI, PI))
	_last_ang = ang
	# Paroi : sous le niveau du green, la balle reste dans le cylindre du trou
	if zc < 0.0 and d > HOLE_R - BALL_R:
		x = rx * (HOLE_R - BALL_R)
		y = ry * (HOLE_R - BALL_R)
		var vr := vx * rx + vy * ry
		if vr > 0.0:
			vx -= (1.0 + WALL_E) * vr * rx
			vy -= (1.0 + WALL_E) * vr * ry
			_rub(Vector3(-rx, -ry, 0.0), (1.0 + WALL_E) * vr, WALL_MU)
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
			_rub(Vector3(rx * nr, ry * nr, nz), -k, RIM_MU)
	# Hors du trou : la balle retombe sur le gazon
	if d >= HOLE_R and zc <= BALL_R:
		zc = BALL_R
		if vz < -0.3:
			vz = -vz * 0.25 # petit rebond
		else:
			vz = 0.0
			return State.OUT # elle roule de nouveau : ressortie du trou
	# Au fond, ou assez bas pour ne plus pouvoir ressortir : dans le trou
	if zc < -BALL_R * 0.6 or zc < -DEPTH + BALL_R:
		return State.HOLED
	return State.IN


func _hit_pin(x0: float, y0: float) -> void:
	var r := pin_contact(x0, y0, x, y, vx, vy, vz)
	if r.is_empty():
		return
	pin_hit = true
	x = r[0]
	y = r[1]
	vx = r[2]
	vy = r[3]
	vz = r[4]


## Choc avec le poteau pendant le trajet (x0, y0) → (x1, y1), par rapport au centre du trou.
## On cherche le premier contact SUR le trajet : même une balle rapide ne peut pas passer au travers.
## Renvoie [x, y, vx, vy, vz] après le choc, ou vide si la balle ne touche pas le poteau.
static func pin_contact(x0: float, y0: float, x1: float, y1: float, p_vx: float, p_vy: float, p_vz: float) -> PackedFloat64Array:
	var r := PIN_R + BALL_R
	var dx := x1 - x0
	var dy := y1 - y0
	var a := dx * dx + dy * dy
	var b := x0 * dx + y0 * dy
	var c := x0 * x0 + y0 * y0 - r * r
	if a < 1e-18 or b >= 0.0:
		return PackedFloat64Array() # immobile, ou qui s'éloigne déjà
	var disc := b * b - a * c
	if disc <= 0.0:
		return PackedFloat64Array()
	var t := maxf((-b - sqrt(disc)) / a, 0.0)
	if t > 1.0:
		return PackedFloat64Array()
	var px := x0 + dx * t
	var py := y0 + dy * t
	var d := sqrt(px * px + py * py)
	if d < 1e-6:
		return PackedFloat64Array()
	var nx := px / d
	var ny := py / d
	var vn := p_vx * nx + p_vy * ny
	if vn >= 0.0:
		return PackedFloat64Array()
	return PackedFloat64Array([nx * r, ny * r,
		(p_vx - vn * nx) * PIN_KEEP - PIN_E * vn * nx,
		(p_vy - vn * ny) * PIN_KEEP - PIN_E * vn * ny, p_vz])
