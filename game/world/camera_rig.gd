class_name CameraRig
extends RefCounted
## Caméra cinématique du coup (purement visuelle : elle lit l'état de la balle, ne change rien).
##
## Plans, enchaînés en douceur (amortissement exponentiel, jamais de saut) :
##  - DÉPART  : au premier instant du vol, la caméra reste près de l'adresse et lève les yeux vers la balle;
##  - SUIVI   : derrière la balle, de plus en plus loin quand elle va vite, le champ de vision s'élargit
##              un peu avec la vitesse (sensation de vitesse sans déformer);
##  - ARRIVÉE : pour les coups longs, quand la balle redescend, la caméra file se placer de biais un peu avant
##              le point de chute prévu, regarde la zone d'arrivée, et la balle entre par le haut, rebondit, roule;
##  - retour à l'adresse plus lent après le coup (le temps de voir où on est).
## Plus une petite secousse sur les gros drives, au moment de l'impact.

const FOV := 52.0
const FOV_FAST := 60.0 ## champ de vision à pleine vitesse de balle
const LAUNCH_S := 0.55 ## durée du plan de départ (s)
const LANDING_MIN := 70.0 ## plan d'arrivée seulement si la balle porte au moins à cette distance (m)
const LANDING_LEAD := 1.6 ## on part vers le plan d'arrivée quand la chute est prévue dans ce délai (s)
const SHAKE_SPEED := 62.0 ## vitesse de balle (m/s) à partir de laquelle la caméra tremble à l'impact
const RETURN_S := 1.1 ## durée du retour en douceur à l'adresse (s)

const SHORT_SPEED := 32.0
const AERIAL_DIST := 45.0 ## la balle va tomber à moins de 45 m du trou : vue d'arrivée aérienne ## en dessous (m/s au départ) : approche, chip : plan « court »

enum Shot { NONE, LAUNCH, FOLLOW, LANDING, SHORT }

var state := Shot.NONE
var fov := FOV
var _t := 0.0 ## temps depuis l'impact
var _shake := 0.0 ## force de la secousse (m), qui retombe
var _return := 0.0 ## temps restant du retour à l'adresse
var _land := Vector3.ZERO ## point de chute prévu (monde)
var _land_set := false
var _start := Vector3.ZERO ## position de la balle à l'impact
var _addr := Vector3.ZERO ## position de la caméra à l'impact
var _seed := 0.0
var _aerial := false ## plan d'arrivée vu d'en haut (balle qui arrive au green)
var _side := 1.0 ## plan d'arrivée : côté choisi (1 = droite, -1 = gauche), celui sans arbres
var trees: TreeField ## arbres du trou (lus seulement) : le plan d'arrivée les évite


## Appelé quand la balle part (après l'élan). speed : vitesse de la balle au départ (m/s).
func launch(ball_pos: Vector3, speed: float, cam_pos: Vector3) -> void:
	state = Shot.LAUNCH
	_t = 0.0
	_land_set = false
	_start = ball_pos
	_addr = cam_pos
	_seed = fmod(ball_pos.x * 1.37 + ball_pos.z * 0.71, 100.0)
	if speed < SHORT_SPEED:
		state = Shot.SHORT # chip, petite approche : on regarde la balle d'où l'on est, sans grand travelling
	if speed > SHAKE_SPEED:
		_shake = clampf((speed - SHAKE_SPEED) / 20.0, 0.0, 1.0) * 0.07 + 0.03


## Appelé quand la balle s'arrête.
func stop() -> void:
	if state != Shot.NONE:
		_return = RETURN_S
	state = Shot.NONE


## Temps de lissage (s) de la caméra pour cette image : plus il est long, plus elle glisse doucement.
func smooth_time(delta: float) -> float:
	_shake = maxf(_shake - delta * 0.28, 0.0)
	match state:
		Shot.LAUNCH:
			return 0.22
		Shot.FOLLOW:
			return 0.3
		Shot.LANDING:
			return 0.6
		Shot.SHORT:
			return 0.45
	if _return > 0.0:
		_return -= delta
		return lerpf(0.13, 0.5, _return / RETURN_S) # lent au début, puis aussi vif qu'avant pour viser
	return 0.13


## Ressort amorti critique (sans rebond) : la caméra garde sa vitesse d'une image à l'autre, donc aucun
## à-coup quand la cible change de vitesse ou de plan (au contraire d'un simple rapprochement).
## Renvoie [nouvelle position, nouvelle vitesse].
static func smooth_damp(cur: Vector3, target: Vector3, vel: Vector3, smooth: float, dt: float) -> Array:
	var omega := 2.0 / maxf(smooth, 0.0001)
	var x := omega * dt
	var k := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var temp := (vel + omega * change) * dt
	var new_vel := (vel - omega * temp) * k
	return [target + (change + temp) * k, new_vel]


## Cible de la caméra pendant le vol et le roulé : [position, regard]. Met aussi à jour fov.
## f : la simulation (lue seulement), aim : direction du coup (rad), ground : Callable(x, z) -> hauteur du sol.
func target(f: FlightSim, ball_pos: Vector3, aim: float, ground: Callable, delta: float) -> Array:
	_t += delta
	var d := Vector3(cos(aim), 0, sin(aim))
	var right := Vector3(-d.z, 0, d.x)
	var vel := Vector3(f.vx, f.vz, f.vy)
	var speed := vel.length()
	var pos: Vector3
	var look: Vector3
	var want_fov := FOV
	if state == Shot.SHORT:
		return _short(f, ball_pos, d, ground, delta)
	if state == Shot.LAUNCH and _t > LAUNCH_S:
		state = Shot.FOLLOW
	if state != Shot.LANDING and f.phase == FlightSim.Phase.AIR and vel.y < 0.0:
		var land := _predict_land(f, ground)
		var long_shot := Vector2(land.x - _start.x, land.z - _start.z).length() > LANDING_MIN
		var to_green := Vector2(land.x - hole.x, land.z - hole.z).length() < AERIAL_DIST
		var t_left := _time_to_ground(f, ground)
		if (long_shot or to_green) and t_left < LANDING_LEAD:
			state = Shot.LANDING
			_aerial = to_green
			_land = land
			_land_set = true
			_side = 1.0 if _clear(_landing_pos(d, right, 1.0)) or not _clear(_landing_pos(d, right, -1.0)) else -1.0
	match state:
		Shot.LAUNCH:
			# On reste à l'adresse, on recule à peine et on lève les yeux vers la balle
			pos = _addr - d * 1.5 + Vector3(0, 0.6, 0)
			look = ball_pos + d * 6.0
		Shot.FOLLOW:
			# Derrière la balle, à peine plus haut qu'elle, le regard loin devant : on voit où elle va
			# (le green, l'horizon), pas le sol ni l'eau juste dessous.
			var back := lerpf(12.0, 18.0, clampf(speed / 70.0, 0.0, 1.0))
			pos = ball_pos - d * back + Vector3(0, 2.2 + (back - 12.0) * 0.15, 0) + right * 1.2
			look = ball_pos + d * 45.0 + Vector3(0, vel.y * 0.25 - 1.5, 0)
			want_fov = lerpf(FOV, FOV_FAST, clampf((speed - 25.0) / 45.0, 0.0, 1.0))
		Shot.LANDING:
			if f.phase == FlightSim.Phase.AIR and vel.y < 0.0:
				_land = _land.lerp(_predict_land(f, ground), clampf(delta * 3.0, 0.0, 1.0)) # prévision affinée
			# Comme à la télé : un peu avant le point de chute et de biais, la caméra regarde la zone
			# d'arrivée; la balle entre par le haut de l'image, se pose, rebondit et roule vers l'avant.
			pos = _landing_pos(d, right, _side)
			if _aerial:
				# Arrivée au green, vue d'en haut et de biais : on voit la balle tomber, rebondir et rouler vers le
				# drapeau (vidéo du 19 déc. : la caméra restait basse, face aux arbres, sans voir la balle)
				pos = _land - d * 13.0 + right * 7.0 * _side + Vector3(0, 17.0, 0)
			if not _clear(pos):
				pos.y = maxf(pos.y, _tree_top(pos) + 3.0) # un arbre quand même : on passe au-dessus
			var roll_to := _land + d * 6.0
			if f.phase != FlightSim.Phase.AIR:
				roll_to = roll_to.lerp(ball_pos + d * 4.0, 0.6) # on accompagne le roulé
			look = roll_to
			want_fov = 48.0
			if _aerial:
				# Le point de chute puis la balle qui roule, toujours avec le drapeau dans l'image
				var b := _land if f.phase == FlightSim.Phase.AIR else ball_pos
				look = b.lerp(hole, 0.35)
				want_fov = 50.0
		_:
			pos = _addr
			look = ball_pos + d * 20.0
	pos.y = maxf(pos.y, ground.call(pos.x, pos.z) + 2.0)
	# Jamais dans le feuillage affiché (plus large que celui de la physique) : on monte au-dessus.
	# Vu sur téléphone : la caméra finissait dans un arbre, l'image pleine de feuilles (et lente).
	if state != Shot.LAUNCH and inside_tree(pos):
		for i in 14:
			pos.y += 1.5
			if not inside_tree(pos):
				break
	fov = lerpf(fov, want_fov, 1.0 - exp(-3.0 * delta))
	return [pos, _cap_pitch(pos, look, 14.0 if state == Shot.LAUNCH else 3.0)]


## Le regard ne monte jamais plus de max_deg au-dessus de l'horizontale : vu sur téléphone, la caméra
## suivait une balle haute et l'écran n'était plus que du ciel. La balle peut sortir un instant par le haut,
## la trace et le sol restent à l'image.
static func _cap_pitch(pos: Vector3, look: Vector3, max_deg: float) -> Vector3:
	var to := look - pos
	var flat := Vector2(to.x, to.z).length()
	var up := tan(deg_to_rad(max_deg)) * maxf(flat, 1.0)
	if to.y > up:
		look.y = pos.y + up
	return look


## Chip et petite approche (comme les jeux de golf à la télé) : la caméra reste derrière le joueur, monte un
## peu et tourne la tête pour suivre la balle ; si la balle s'éloigne, elle avance doucement derrière elle
## (jamais plus de 9 m), à hauteur d'homme, et regarde un peu devant elle (on voit le drapeau et la
## pente du green). Pas de coupure, pas de plan d'arrivée.
var hole := Vector3.ZERO ## trou (monde), lu par le plan court


func _short(f: FlightSim, ball_pos: Vector3, d: Vector3, ground: Callable, delta: float) -> Array:
	var flat := Vector3(ball_pos.x - _addr.x, 0.0, ball_pos.z - _addr.z)
	var dist := flat.length()
	var dir := flat / dist if dist > 0.5 else d
	# Un peu surélevée : on voit la balle se poser et rouler sur le green
	var pos := _addr + Vector3(0, 2.0, 0)
	if dist > 9.0:
		pos = Vector3(ball_pos.x, 0.0, ball_pos.z) - dir * 9.0
		pos.y = maxf(_addr.y + 2.0, ground.call(pos.x, pos.z) + 3.2)
	var look := ball_pos + Vector3(0, 0.3, 0)
	# Balle haute (petit coup lobé) : on regarde entre la balle et son point de chute, pas le ciel
	if f.phase == FlightSim.Phase.AIR:
		look = look.lerp(_predict_land(f, ground), 0.45)
	# Près du trou, on cadre la balle ET la coupe
	var to_hole := Vector2(hole.x - ball_pos.x, hole.z - ball_pos.z).length()
	if f.phase != FlightSim.Phase.AIR and to_hole < 6.0:
		look = look.lerp(hole, 0.4 * (1.0 - to_hole / 6.0))
	pos.y = maxf(pos.y, ground.call(pos.x, pos.z) + 1.4)
	fov = lerpf(fov, 46.0, 1.0 - exp(-3.0 * delta))
	return [pos, _cap_pitch(pos, look, 12.0)]


func _landing_pos(d: Vector3, right: Vector3, side: float) -> Vector3:
	# Plus près pour une approche : on doit voir la balle rebondir, mordre et reculer
	var k := clampf(Vector2(_land.x - _start.x, _land.z - _start.z).length() / 160.0, 0.55, 1.0)
	return _land - d * 24.0 * k + right * 9.0 * k * side + Vector3(0, 7.0 * k, 0)


## Vrai si aucun arbre n'occupe la place de la caméra (avec 2 m de marge autour de la couronne).
func _clear(p: Vector3) -> bool:
	return p.y > _tree_top(p) + 1.0


## Haut du plus haut arbre dont la couronne (+ 2 m) couvre ce point; -INF s'il n'y en a pas.
func _tree_top(p: Vector3) -> float:
	var top := -INF
	if trees == null:
		return top
	for o: Vector2 in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
		for i in trees.near(p.x + o.x, p.z + o.y):
			var dx := p.x - trees.tx[i]
			var dz := p.z - trees.ty[i]
			var r := trees.tr[i] + 2.0
			if dx * dx + dz * dz < r * r:
				top = maxf(top, trees.tz[i] + trees.th[i])
	return top


## Vrai si la caméra en p serait dans le feuillage ou contre un tronc. Les couronnes affichées débordent
## du volume de la physique (rameaux, arbres élargis au hasard) : on prend large.
func inside_tree(p: Vector3) -> bool:
	if trees == null:
		return false
	for o: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		for i in trees.near(p.x + o.x, p.z + o.y):
			var dx := p.x - trees.tx[i]
			var dz := p.z - trees.ty[i]
			var dd := sqrt(dx * dx + dz * dz)
			var zr := p.y - trees.tz[i]
			var h := trees.th[i]
			if dd < trees.trunk_r(i) + 0.6 and zr < h:
				return true
			if zr > trees.crown_base(i) * 0.6 and zr < h + 1.0 and dd < maxf(trees.tr[i] * 1.5, h * 0.3) + 1.0:
				return true
	return false


## Vrai si la vue de p jusqu'à la balle traverse une couronne.
func view_blocked(p: Vector3, ball: Vector3) -> bool:
	for k: float in [0.25, 0.5, 0.75]:
		if inside_tree(p.lerp(ball + Vector3(0, 1.0, 0), k)):
			return true
	return false


## Position d'adresse qui ne soit pas dans un arbre et d'où l'on voit la balle : on se rapproche
## de la balle, puis on monte au-dessus des arbres (vue plongeante, comme sous les arbres à la télé).
func clear_address(ball: Vector3, ideal: Vector3) -> Vector3:
	if not inside_tree(ideal) and not view_blocked(ideal, ball):
		return ideal
	var back := ideal - ball
	var flat := Vector3(back.x, 0.0, back.z)
	# 1) Se rapprocher, puis tourner autour de la balle (à gauche, à droite) à hauteur normale
	for k: float in [1.0, 0.7, 0.5, 0.35]:
		for a: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05]:
			if k == 1.0 and a == 0.0:
				continue
			var p := ball + flat.rotated(Vector3.UP, a) * k
			p.y = maxf(ball.y + back.y * k, ball.y + 1.6)
			if not inside_tree(p) and not view_blocked(p, ball):
				return p
	# 2) Dernier recours : monter juste ce qu'il faut, assez près de la balle pour la voir.
	# Balle dans le feuillage même (arbre en contrebas) : on la verra mal de toute façon,
	# on se contente de passer au-dessus de la couronne.
	var buried := inside_tree(ball + Vector3(0, 1.0, 0))
	var ahead := ball - flat.normalized() * 22.0 + Vector3(0, -2.6, 0) # là où regarde l'adresse
	var up := ball + back * 0.4
	up.y = maxf(up.y, ball.y + 1.6)
	for i in 20:
		up.y += 1.0
		if inside_tree(up) or inside_tree(up + Vector3(0, -2.0, 0)):
			continue
		if buried:
			# Le regard vers l'avant doit sortir du feuillage (les couronnes affichées sont bombées)
			if not _sight_blocked(up, ahead):
				return up
		elif not view_blocked(up, ball):
			return up
	return up


func _sight_blocked(p: Vector3, target: Vector3) -> bool:
	for k: float in [0.12, 0.25, 0.4, 0.55]:
		if inside_tree(p.lerp(target, k)):
			return true
	return false


## Décalage de la secousse pour cette image (à ajouter à la position de la caméra).
func shake_offset(time: float) -> Vector3:
	if _shake <= 0.0:
		return Vector3.ZERO
	var a := _shake * _shake * 12.0 # retombe vite
	return Vector3(sin(time * 61.0 + _seed), sin(time * 47.0 + _seed * 1.7) * 0.6, sin(time * 53.0 + _seed * 0.3)) * a


## Retour vers le champ de vision normal quand il n'y a pas de coup en cours.
func relax_fov(delta: float) -> void:
	fov = lerpf(fov, FOV, 1.0 - exp(-3.0 * delta))


## Temps avant que la balle touche le sol, en chute libre (sans l'air : pour cadrer, pas pour calculer).
func _time_to_ground(f: FlightSim, ground: Callable) -> float:
	# Hauteur au-dessus du sol de la PHYSIQUE (f.z est dans son repère) : sur un vrai parcours,
	# le sol affiché (ground) est décalé en hauteur, et la prévision tombait loin derrière la balle :
	# la caméra d'arrivée se plaçait 50 m trop tôt et on ne voyait pas la balle rebondir.
	var h := maxf(f.z - f.course.height(f.x, f.y), 0.0)
	var g := FlightSim.G
	return maxf((f.vz + sqrt(maxf(f.vz * f.vz + 2.0 * g * h, 0.0))) / g, 0.0)


func _predict_land(f: FlightSim, ground: Callable) -> Vector3:
	var t := _time_to_ground(f, ground)
	# L'air freine : la balle tombe plus court que la chute libre (environ 30 % de moins en descente)
	var x := f.x + f.vx * t * 0.7
	var y := f.y + f.vy * t * 0.7
	return Vector3(x, float(ground.call(x, y)), y)
