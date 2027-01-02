class_name FlightSim
extends RefCounted
## Vol, rebonds et roulement d'un coup complet, DÉTERMINISTE (pas de temps fixe, comme PuttSim).
##   - Vol : gravité, traînée et portance (effet Magnus) de l'air, vent qui faiblit près du sol.
##   - Rebond : selon la surface et la pente; le rétro-effet freine la balle et peut la faire revenir.
##   - Roulement : freinage selon la surface (allée, rough, sable, collet, green), pente.
##   - Lie : rough et sable réduisent vitesse et effet; une pente sous les pieds change l'angle et la direction.

const G := 9.81
const MASS := 0.04593
const RADIUS := 0.02134
const AIR := 1.225 ## densité de l'air (kg/m³)
const K_AIR := 0.5 * AIR * PI * RADIUS * RADIUS / MASS
const CD0 := 0.22 ## traînée de base
const CD1 := 0.3 ## traînée supplémentaire due à l'effet
const CL_A := 0.5 ## portance : CL = CL_A · S / (CL_B + S), S = vitesse de rotation à la surface / vitesse
const CL_B := 0.2
const SPIN_TAU := 25.0 ## l'effet diminue d'environ 4 % par seconde
const DT := 1.0 / 600.0
const MAX_STEPS := 600 * 40
const ROLL := 5.0 / 7.0
const SPIN_IMPACT := 2.0 ## part du frottement du choc prise sur la rotation (2,5 pour une sphère pleine sur un sol dur)
const BACK_DECEL := 1.0 ## freinage en plus (m/s²) quand la balle revient vers le golfeur

## Selon le lie : [vitesse de balle, effet, +angle (°), sensibilité au timing]
## L'herbe coincée entre la face et la balle coupe la vitesse et l'effet, et la face tourne plus facilement.
const LIE := [
	[1.0, 1.0, 0.0, 1.0], # départ
	[1.0, 1.0, 0.0, 1.0], # allée
	[0.88, 0.55, 1.0, 1.3], # rough
	[0.7, 0.4, 3.0, 1.6], # gros rough
	[0.6, 0.5, 2.0, 1.4], # sable (meilleur avec un cocheur, voir plus bas)
	[0.97, 0.9, 0.0, 1.1], # collet
	[1.0, 1.0, 0.0, 1.0], # green
	[1.0, 1.0, 0.0, 1.0], # eau (jamais un lie : la balle est déposée hors de l'eau)
]

enum Phase { AIR, ROLL, DONE }

var course: Course
var phase := Phase.AIR
var x := 0.0
var y := 0.0
var z := 0.0
var vx := 0.0
var vy := 0.0
var vz := 0.0
var spin := 0.0 ## rétro-effet (rad/s)
var ax_x := 0.0 ## axe de rotation (unitaire)
var ax_y := 0.0
var ax_z := 0.0
var steps := 0
var holed := false
var in_cup := false ## la balle est au-dessus du trou ou dedans (voir Cup)
var pin_hit := false ## la balle a touché le poteau du drapeau
var lip := false ## la balle a accroché le trou et est ressortie
var _cup := Cup.new()
var _back_spin := false ## la balle recule à cause de son rétro-effet (et non parce que la pente la ramène)
var in_water := false ## la balle est tombée ou a roulé dans l'eau (point : x, y)
var carry := 0.0 ## distance du premier impact (m)
var bounces := 0
var start_x := 0.0
var start_y := 0.0
var lie: Course.Surface
var trees: TreeField
var ghost := false ## prévision seulement (LandingPreview) : sans vent, sans arbres, sans poteau ni trou
var tree_hits := 0 ## nombre de fois que la balle a touché un arbre (tronc ou branche)
var in_leaves := false ## la balle a traversé du feuillage
## Pour l'affichage seulement : vitesse et angle réels au départ.
var launch_speed := 0.0
var launch_angle_deg := 0.0
## Effet au sol : vitesse que l'effet donnerait à la balle si elle roulait sans glisser (m/s, à plat).
## Rétro-effet = qx, qy pointe vers l'arrière; la balle glisse tant que (vx, vy) ≠ (qx, qy).
var qx := 0.0
var qy := 0.0
## Pour l'analyse du coup (écran « Effet ») : d'où vient l'effet et ce qu'il a fait au sol.
var spin_info := {}
var land_angle_deg := 0.0 ## angle de descente au premier impact
var land_spin_rpm := 0.0 ## effet restant au premier impact
var land_surf := -1 ## surface du premier impact
var back_m := 0.0 ## recul de la balle (m) après son point le plus avancé au sol
var apex := 0.0 ## hauteur maximale du vol (m, au-dessus du départ)
var _hx := 0.0 ## direction de départ (unitaire)
var _hy := 0.0
var _max_prog := -1e9


func _init(p_course: Course, p_x: float, p_y: float) -> void:
	course = p_course
	x = p_x
	y = p_y
	start_x = p_x
	start_y = p_y
	z = course.height(x, y)
	lie = course.surface_at(x, y)
	trees = course.trees()


## swing : résultat du mini-jeu de l'élan (SwingTrace.evaluate), ou SwingTrace.neutral() en mode simple.
var swing := SwingTrace.neutral()


## Qualité du contact (smash factor relatif, 0,65 à 1) : point d'impact sur la face (fin du tracé)
## et fidélité du tracé. C'est le « contact % » affiché après le coup.
## Pointe ou talon franc : -12 %; bas de la face : -8 %; haut : -3 % (le haut de la face d'un bois
## reste efficace); tracé raté : jusqu'à -35 %.
## Force de l'effet d'engrenage (inclinaison de l'axe d'effet pour un impact franc sur la pointe).
static func gear_factor(club: int) -> float:
	match Clubs.family(club):
		"driver":
			return 0.30
		"bois":
			return 0.22
		"hybride":
			return 0.12
	return 0.01 # fers et cocheurs : à peine


## Point d'impact sur la face → effet et angle de départ (« effet d'engrenage » vertical) :
##   - haut de la face : la balle part plus haut avec moins d'effet; bas de la face : plus bas, plus
##     d'effet. Très marqué sur un bois (centre de gravité loin derrière la face), faible sur un fer.
##   - pointe : un peu moins de rétro-effet; talon : un peu plus.
## strike : -1 talon à +1 pointe; strike_v : -1 bas à +1 haut. Retourne { spin (facteur), launch (°) }.
static func impact_spin(club: int, strike: float, strike_v: float) -> Dictionary:
	var vg := 0.12 # changement d'effet pour un impact au bord haut ou bas de la face
	var vl := 1.6 # degrés de lancement en plus (haut) ou en moins (bas)
	var ht := 0.03 # pointe / talon
	match Clubs.family(club):
		"driver":
			vg = 0.28
			vl = 4.0
			ht = 0.10
		"bois":
			vg = 0.24
			vl = 3.5
			ht = 0.08
		"hybride":
			vg = 0.22
			vl = 2.5
			ht = 0.06
		"fer":
			vg = 0.15
			vl = 2.0
			ht = 0.04
	return {"spin": maxf(1.0 - vg * strike_v - ht * strike, 0.3), "launch": vl * strike_v}


static func contact(swing: Dictionary) -> float:
	var strike: float = swing.strike
	var strike_v: float = swing.strike_v
	var bad := 1.0 - float(swing.quality)
	var kv := 0.03 if strike_v > 0.0 else 0.08
	return 1.0 - 0.12 * strike * strike - kv * strike_v * strike_v - 0.35 * pow(bad, 1.5)


## Calibration de la jauge : X % de la jauge = X % de la portée du bâton (vidéo du 19 déc. : 67 % au
## cocheur de sable portait à 75 %, la vitesse ne fait pas la distance). Pour chaque bâton, type de coup et
## niveau, on calcule une fois, avec la vraie physique, la portée selon l'effort ; puis on inverse.
## L'effort remplace le niveau dans la vitesse et l'effet. Le moment de frappe, le contact, le lie, le
## vent et la pente gardent leurs effets, après.
## (Les tables servent aussi aux calculs faits sur un autre cœur : verrou, et marque de calibration par balle.)
static var _tables := {}
static var _tables_lock := Mutex.new()
var _calibrating := false
const CAL_N := 24


static func effort(shot: Shot) -> float:
	var lv := shot.level()
	if lv >= 0.999 or lv <= 0.0:
		return lv
	var key := "%d/%d/%d/%d/%d" % [shot.club, shot.style, shot.spin_ctl, shot.side_ctl, shot.difficulty]
	_tables_lock.lock()
	var t: PackedFloat32Array = _tables.get(key, PackedFloat32Array())
	_tables_lock.unlock()
	if t.is_empty():
		t = _table(shot)
		_tables_lock.lock()
		_tables[key] = t
		_tables_lock.unlock()
	var want := lv * t[CAL_N]
	for i in range(1, CAL_N + 1):
		if t[i] >= want:
			var e0 := float(i - 1) / CAL_N
			var k := (want - t[i - 1]) / maxf(t[i] - t[i - 1], 1e-4)
			return clampf(e0 + k / CAL_N, 0.0, 1.0)
	return 1.0


## Portée (m) pour un effort de 0, 1/N, ..., 1 : coup parfait, sol plat, sans vent.
static func _table(shot: Shot) -> PackedFloat32Array:
	var t := PackedFloat32Array([0.0])
	for i in range(1, CAL_N + 1):
		var e := float(i) / CAL_N
		var s := Shot.make_full(PI / 2.0, shot.club, mini(roundi(e * Shot.UP_US), Shot.UP_US - 1), 0, false, shot.style, shot.spin_ctl, shot.side_ctl)
		s.difficulty = shot.difficulty
		s.down_us = s.down_time_us()
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		f._calibrating = true
		f.start(s, Golfer.new())
		while f.phase == FlightSim.Phase.AIR:
			f.step()
		t.append(maxf(f.carry, t[i - 1]))
	return t


func start(shot: Shot, golfer: Golfer, p_swing := {}) -> void:
	if not p_swing.is_empty():
		swing = p_swing
	var c: Dictionary = Clubs.LIST[shot.club]
	var lv := shot.level() if _calibrating else effort(shot)
	var l: Array = LIE[lie]
	var lie_speed: float = l[0]
	if lie == Course.Surface.SAND and Clubs.is_wedge(shot.club):
		lie_speed = 0.8
	if lie == Course.Surface.SAND and shot.style == Shot.Style.SPLASH:
		lie_speed = 1.0 # l'explosion est prévue pour le sable (sa vitesse est réglée plus bas)
	# Vitesse : la distance suit à peu près la jauge (distance ∝ vitesse^1,6)
	var timing_sens: float = l[3]
	# Frappe au mauvais moment : la balle sort moins bien de la face, donc moins loin
	var miss := 1.0 - Shot.MISS_SPEED_LOSS * absf(shot.late_s()) * timing_sens
	# Point d'impact et qualité du contact (smash factor) : hors du centre = moins de vitesse
	var strike: float = swing.strike
	var strike_v: float = swing.strike_v
	# Contact raté (tracé tremblant ou gribouillé) : balle frappée mince ou gras, comme un vrai mauvais
	# contact. À 0 % de contact, la balle part à 65 % de la vitesse (environ la moitié de la distance),
	# plus basse et avec moins d'effet. Un tracé correct (80 % et plus) ne coûte presque rien.
	var bad := 1.0 - float(swing.quality)
	var smash := contact(swing)
	var speed: float = c.speed * pow(lv, 0.625) * lie_speed * golfer.speed_factor() * maxf(miss, 0.5) * smash \
		* (Shot.BOOST_SPEED if shot.boost else 1.0) * shot.level_speed()
	# L'effet suit la vitesse de la tête : un petit chip tourne beaucoup moins qu'un coup complet
	var club_rpm: float = c.spin * lv
	var spin_rpm: float = club_rpm * float(l[1]) * golfer.spin_factor()
	var launch_deg: float = c.launch + float(l[2])
	# Type de coup
	match shot.style:
		Shot.Style.PUNCH: # balle basse et perçante, moins d'effet, roule plus
			launch_deg *= 0.6
			spin_rpm *= 0.75
			speed *= 0.96
		Shot.Style.LOB: # balle haute et molle, face ouverte
			launch_deg += 12.0
			spin_rpm *= 0.8 # face très ouverte : la balle glisse sur la face, elle tourne moins
			speed *= 0.78
		Shot.Style.CHIP: # petit élan : la jauge pleine donne un chip d'environ 25 à 40 m
			launch_deg *= 0.8
			spin_rpm *= 0.6
			speed *= 0.5
		Shot.Style.BUMP: # roulé : balle rasante, presque sans effet
			launch_deg *= 0.4
			spin_rpm *= 0.2
			speed *= 0.3
		Shot.Style.PITCH: # demi-élan, face un peu ouverte : haute, avec presque tout l'effet
			launch_deg += 4.0
			spin_rpm *= 0.92
			speed *= 0.72
		Shot.Style.SPLASH: # le bâton entre dans le sable derrière la balle : elle sort avec le sable
			launch_deg += 9.0
			if lie == Course.Surface.SAND:
				spin_rpm *= 0.55 / maxf(float(l[1]), 0.1) # le sable coupe l'effet, mais moins qu'un coup « propre » raté
				speed *= 0.5
			else:
				spin_rpm *= 0.4
				speed *= 0.4 # hors du sable : coup gras
		Shot.Style.STINGER: # balle très basse et perçante, peu d'effet : elle roule loin
			launch_deg *= 0.5
			spin_rpm *= 0.6
			speed *= 0.97
	# Plus de rétro-effet = un peu plus bas et un peu moins loin
	# Un long bâton tourne peu : son réglage d'effet compte davantage (et la jauge est plus rapide)
	var ctl_gain := 1.0 + shot.ctl_long()
	spin_rpm *= 1.0 + 0.15 * ctl_gain * shot.spin_ctl
	launch_deg -= 0.5 * shot.spin_ctl
	speed *= 1.0 - 0.01 * absi(shot.spin_ctl)
	# Haut de la face : plus haut et moins d'effet; bas de la face : plus bas, plus d'effet
	var imp := impact_spin(shot.club, strike, strike_v)
	launch_deg += float(imp.launch)
	spin_rpm *= float(imp.spin)
	launch_deg -= 7.0 * bad * bad
	spin_rpm *= 1.0 - 0.45 * bad * bad
	var launch := deg_to_rad(launch_deg)
	# Pente sous les pieds : en montée la balle part plus haut; balle au-dessus des pieds = vers la gauche
	var aim := shot.aim()
	var dx := cos(aim)
	var dy := sin(aim)
	var gr := course.gradient(x, y)
	var along := gr[0] * dx + gr[1] * dy
	var across := gr[0] * -dy + gr[1] * dx # > 0 : le sol monte vers la droite (balle au-dessus des pieds)
	launch += atan(along) * 0.8
	var face := shot.face_error() * golfer.timing_factor() * timing_sens
	# Effet de côté voulu : un fade part un peu à gauche et revient vers la droite (et l'inverse pour un draw)
	var shape := float(shot.side_ctl) * golfer.shaping_factor() * (1.0 + 0.5 * shot.ctl_long())
	# Path du bâton (mode expert) : la balle part entre la face et le path (surtout la face),
	# et courbe selon l'écart face - path. Impact sur la pointe = effet d'engrenage vers la gauche (draw).
	var path := deg_to_rad(float(swing.path_deg))
	# Effet d'engrenage : sur la pointe, la face pivote (ouverte) et la balle part un peu à droite,
	# puis revient en draw; sur le talon, l'inverse (part à gauche, puis fade)
	# Impact décentré : la face tourne un peu à l'impact (pointe = face qui s'ouvre, départ à droite), et sur
	# les bois l'« effet d'engrenage » courbe la balle dans l'autre sens (pointe = draw, talon = fade).
	# Sur un fer, le centre de gravité est tout près de la face : l'engrenage est presque nul.
	var gear := gear_factor(shot.club)
	var dir := aim + 0.8 * face + 0.2 * path - atan(across) * 0.35 - 0.022 * shape + 0.02 * strike
	var face_to_path := face - path
	# Axe de l'effet incliné : face ouverte par rapport au path = la balle tourne vers la droite (slice)
	var tilt := clampf(face_to_path * 2.5 * sqrt(2700.0 / maxf(spin_rpm, 1000.0)) + 0.085 * shape - gear * strike, -0.9, 0.9)
	var hx := cos(dir)
	var hy := sin(dir)
	vx = hx * cos(launch) * speed
	vy = hy * cos(launch) * speed
	vz = sin(launch) * speed
	# Axe de rotation : horizontal et perpendiculaire au coup pour un rétro-effet pur
	# (la portance pousse alors vers le haut), penché de « tilt » : tilt > 0 = la balle courbe à droite.
	ax_x = hy * cos(tilt)
	ax_y = -hx * cos(tilt)
	ax_z = sin(tilt)
	spin = spin_rpm * TAU / 60.0
	launch_speed = speed
	launch_angle_deg = rad_to_deg(launch)
	_hx = hx
	_hy = hy
	spin_info = {"club_rpm": club_rpm, "lie_k": float(l[1]), "impact_k": float(imp.spin),
		"rpm": spin_rpm, "back_rpm": spin_rpm * cos(tilt), "side_rpm": spin_rpm * sin(tilt),
		"tilt_deg": rad_to_deg(tilt), "launch_deg": rad_to_deg(launch), "speed": speed}
	phase = Phase.AIR if speed > 0.0 else Phase.DONE


func step() -> void:
	if phase == Phase.DONE:
		return
	steps += 1
	if steps >= MAX_STEPS:
		phase = Phase.DONE
		return
	if in_cup:
		_cup_step()
	elif phase == Phase.AIR:
		_air_step()
		apex = maxf(apex, z - course.height(start_x, start_y))
	else:
		_roll_step()
	if bounces > 0:
		var prog := (x - start_x) * _hx + (y - start_y) * _hy
		_max_prog = maxf(_max_prog, prog)
		back_m = maxf(back_m, _max_prog - prog)


func _air_step() -> void:
	var wf := 0.0 if ghost else course.wind_factor(z - course.height(x, y))
	var rx := vx - course.wind_x * wf
	var ry := vy - course.wind_y * wf
	var rz := vz
	var sp := sqrt(rx * rx + ry * ry + rz * rz)
	if sp > 1e-6:
		var s := RADIUS * spin / sp
		var cd := CD0 + CD1 * s
		var cl := CL_A * s / (CL_B + s)
		var k := K_AIR * sp
		# Portance perpendiculaire à la vitesse : axe × vitesse
		var lx := ax_y * rz - ax_z * ry
		var ly := ax_z * rx - ax_x * rz
		var lz := ax_x * ry - ax_y * rx
		var ln := sqrt(lx * lx + ly * ly + lz * lz)
		if ln > 1e-9:
			lx = lx / ln * sp
			ly = ly / ln * sp
			lz = lz / ln * sp
		vx += (-k * (cd * rx - cl * lx)) * DT
		vy += (-k * (cd * ry - cl * ly)) * DT
		vz += (-G - k * (cd * rz - cl * lz)) * DT
	else:
		vz -= G * DT
	var px := x
	var py := y
	x += vx * DT
	y += vy * DT
	z += vz * DT
	_hit_pin(px, py)
	spin *= exp(-DT / SPIN_TAU)
	var ground := course.height(x, y)
	if not ghost and trees.size() > 0 and z - ground < trees.max_h + 2.0:
		_hit_trees()
	if z <= ground and vz < 0.0:
		if _over_hole():
			_enter_cup(z - ground, vz) # directement dans le trou, sans rebond sur le gazon
			return
		z = ground
		_bounce()
	if absf(x - course.center_x(y)) > 160.0 or y < minf(-80.0, course.tee_y - 50.0) or y > course.length + 150.0:
		phase = Phase.DONE # très loin hors limites : inutile de continuer


func _bounce() -> void:
	var surf := course.surface_at(x, y)
	if bounces == 0:
		carry = Course.dist(start_x, start_y, x, y)
		land_angle_deg = rad_to_deg(atan2(-vz, sqrt(vx * vx + vy * vy)))
		land_spin_rpm = spin * 60.0 / TAU
		land_surf = surf
	if surf == Course.Surface.WATER:
		in_water = true # plouf
		phase = Phase.DONE
		return
	bounces += 1
	var gr := course.gradient(x, y)
	var nl := sqrt(gr[0] * gr[0] + gr[1] * gr[1] + 1.0)
	var n := Vector3(-gr[0] / nl, -gr[1] / nl, 1.0 / nl) # normale du sol
	var v := Vector3(vx, vy, vz)
	var w := Vector3(ax_x, ax_y, ax_z) * spin # vecteur rotation (rad/s)
	# Dans l'herbe haute, l'effet ne mord pas : l'herbe tourne avec la balle
	w *= Course.SPIN_BITE[surf]
	# Cratère (Penner, « The run of a golf ball ») : une balle qui plonge vite et à pic s'enfonce dans
	# le gazon; elle rebondit alors sur une pente qui fait face à son arrivée : elle ressort freinée,
	# et le rétro-effet peut la ramener vers l'arrière. Rien de tel pour un chip qui arrive en douceur.
	var hv := Vector2(vx, vy).length()
	var sp := v.length()
	var dn := -v.dot(n)
	if hv > 1e-6 and dn > 0.0:
		var th_in := rad_to_deg(asin(clampf(dn / sp, 0.0, 1.0)))
		var crater: float = deg_to_rad(15.4) * (sp / 18.6) * (th_in / 44.4) * Course.CRATER[surf]
		# Une balle qui tombe à la verticale creuse un cratère symétrique : il ne la renvoie nulle part
		crater = minf(crater, deg_to_rad(minf(28.0, 0.5 * (90.0 - th_in))))
		var back := Vector3(-vx / hv, -vy / hv, 0.0)
		n = (n * cos(crater) + back * sin(crater)).normalized()
	var vn := v.dot(n)
	if vn >= 0.0:
		vn = -0.01
	var an := absf(vn)
	var t := v - n * vn # vitesse le long du sol
	# Restitution mesurée sur un green (Haake) puis ajustée selon la surface (allée ferme : plus haut)
	var e: float = minf(clampf(0.51 - 0.0375 * an + 0.000903 * an * an, 0.08, 0.6) * Course.BOUNCE[surf], 0.75)
	# La balle s'enfonce un peu : elle perd de la vitesse le long du sol, mais garde son effet
	t *= 1.0 - (1.0 - Course.TURF_KEEP[surf]) * clampf(an / 10.0, 0.65, 1.0)
	# Frottement de Coulomb pendant le choc : le point de contact glisse à u = t − q, où q est la
	# vitesse que l'effet donnerait en roulant. Le frottement rapproche t et q (roulement sans
	# glissement : t = q, atteint après un changement de 2/7 de u); il est limité par l'impulsion.
	var q := w.cross(n) * RADIUS
	var u := t - q
	var ul := u.length()
	if ul > 1e-9:
		# (Pour une sphère pleine, la rotation change de 2,5 fois la vitesse; ici, le gazon qui
		# cède en absorbe une partie : l'effet survit mieux au choc, comme on le voit sur un vrai green.)
		var d := minf(ul / (1.0 + SPIN_IMPACT), Course.GRIP[surf] * (1.0 + e) * an)
		t -= u / ul * d
		q += u / ul * (SPIN_IMPACT * d)
	v = t - n * (e * vn)
	vx = v.x
	vy = v.y
	vz = v.z
	# Nouvelle rotation : la part autour de la normale (effet de côté) reste, le reste suit q
	w = n * w.dot(n) + n.cross(q) / RADIUS
	spin = w.length()
	if spin > 1e-6:
		ax_x = w.x / spin
		ax_y = w.y / spin
		ax_z = w.z / spin
	qx = q.x
	qy = q.y
	if e * an < 1.0 or vz < 1.4:
		# La balle ne rebondit presque plus : elle glisse puis roule
		phase = Phase.ROLL
		_back_spin = vx * _hx + vy * _hy < 0.0
		vz = 0.0
		z = course.height(x, y)


func _roll_step() -> void:
	var gr := course.roll_gradient(x, y)
	var lip_g := Cup.lip_gradient(x - course.hole_x, y - course.hole_y)
	var gx := gr[0] + lip_g.x
	var gy := gr[1] + lip_g.y
	var sp := sqrt(vx * vx + vy * vy)
	var ux := vx - qx
	var uy := vy - qy
	var ul := sqrt(ux * ux + uy * uy)
	var forward := vx * _hx + vy * _hy
	if ul > 0.03:
		# La balle glisse sur l'herbe (rétro-effet ou coulé pas encore « absorbé ») : le frottement
		# freine la balle et change sa rotation, jusqu'au roulement pur. Un gros rétro-effet la fait
		# alors revenir vers l'arrière.
		var mu: float = Course.GRIP[course.surface_at(x, y)] * G
		var fx := mu * ux / ul
		var fy := mu * uy / ul
		vx += (-fx - G * gx) * DT
		vy += (-fy - G * gy) * DT
		qx += 2.5 * fx * DT
		qy += 2.5 * fy * DT
		# Le gazon « mange » aussi l'effet pendant que la balle glisse (brins qui plient)
		var damp := exp(-Course.SPIN_DAMP[course.surface_at(x, y)] * DT)
		qx *= damp
		qy *= damp
		if (vx - qx) * ux + (vy - qy) * uy <= 0.0:
			vx = (5.0 * vx + 2.0 * qx) / 7.0
			vy = (5.0 * vy + 2.0 * qy) / 7.0
			qx = vx
			qy = vy
		_back_spin = vx * _hx + vy * _hy < 0.0
	else:
		var f := course.decel(x, y) + course.roll_drag(x, y) * sp
		# (une balle que la pente ramène roule comme n'importe quel putt)
		if _back_spin and forward >= 0.0:
			_back_spin = false
		if _back_spin and ROLL * G * sqrt(gx * gx + gy * gy) < f:
			# La balle revient vers le golfeur grâce à son rétro-effet : elle remonte le « grain »
			# du gazon qu'elle vient d'écraser, et freine plus vite qu'un putt
			f += BACK_DECEL
		var slope_acc := ROLL * G * sqrt(gx * gx + gy * gy)
		if sp < 0.015 and slope_acc < f:
			phase = Phase.DONE
			return
		var axx := -ROLL * G * gx
		var ayy := -ROLL * G * gy
		if sp > 1e-6:
			axx -= f * vx / sp
			ayy -= f * vy / sp
		vx += axx * DT
		vy += ayy * DT
		qx = vx
		qy = vy
	var px := x
	var py := y
	x += vx * DT
	y += vy * DT
	_hit_pin(px, py)
	z = course.height(x, y)
	if not ghost and trees.size() > 0:
		_hit_trees()
	if course.water_q(x, y) < 1.0:
		in_water = true # la balle roule dans l'eau
		phase = Phase.DONE
		return
	if _over_hole():
		_enter_cup(0.0, 0.0)
		return
	if absf(x - course.center_x(y)) > 160.0:
		phase = Phase.DONE


func _over_hole() -> bool:
	if ghost:
		return false
	var dx := x - course.hole_x
	var dy := y - course.hole_y
	return dx * dx + dy * dy < Cup.HOLE_R * Cup.HOLE_R


## Le poteau du drapeau est planté pour tous les coups joués ici (on ne le retire que pour putter).
func _hit_pin(px: float, py: float) -> void:
	if ghost or absf(x - course.hole_x) > 0.5 or absf(y - course.hole_y) > 0.5:
		return
	if z - course.height(course.hole_x, course.hole_y) > Cup.PIN_H:
		return
	var r := Cup.pin_contact(px - course.hole_x, py - course.hole_y, x - course.hole_x, y - course.hole_y, vx, vy, vz)
	if r.is_empty():
		return
	pin_hit = true
	x = course.hole_x + r[0]
	y = course.hole_y + r[1]
	vx = r[2]
	vy = r[3]
	vz = r[4]
	spin *= 0.5
	qx = vx
	qy = vy


func _enter_cup(lift: float, p_vz: float) -> void:
	in_cup = true
	_cup.pin = true
	_cup.enter(x - course.hole_x, y - course.hole_y, vx, vy, qx, qy, lift + Cup.BALL_R, p_vz)
	if phase == Phase.AIR:
		_cup.w = Vector3(ax_x, ax_y, ax_z) * spin


## Un pas au-dessus (ou dans) le trou : exactement le même trou que pour un putt, avec le poteau.
func _cup_step() -> void:
	var st := _cup.step(DT)
	x = course.hole_x + _cup.x
	y = course.hole_y + _cup.y
	z = course.height(x, y) + _cup.zc - Cup.BALL_R
	vx = _cup.vx
	vy = _cup.vy
	vz = _cup.vz
	pin_hit = pin_hit or _cup.pin_hit
	if st == Cup.State.HOLED:
		holed = true
		in_cup = false
		phase = Phase.DONE
		x = course.hole_x
		y = course.hole_y
	elif st == Cup.State.OUT:
		in_cup = false
		lip = true
		phase = Phase.ROLL
		var q := _cup.roll_velocity()
		qx = q.x
		qy = q.y
		_back_spin = false


## Arbres : seul le tronc fait rebondir la balle (un peu); le feuillage la laisse passer en la freinant,
## et une branche la freine net en la déviant à peine.
## Le « hasard » vient d'un hachage de l'arbre et du pas de calcul : identique à chaque rejeu.
func _hit_trees() -> void:
	for i in trees.near(x, y):
		var zr := z - trees.tz[i]
		var h: float = trees.th[i]
		if zr < -0.5 or zr > h:
			continue
		var dx := x - trees.tx[i]
		var dy := y - trees.ty[i]
		var d2 := dx * dx + dy * dy
		var cr: float = trees.tr[i]
		if d2 > cr * cr:
			continue
		var trk := trees.trunk_r(i)
		var b := trees.crown_base(i)
		if d2 < trk * trk and zr < b + (h - b) * 0.6:
			# Tronc : rebond sur un cylindre, la balle perd de la vitesse et de l'effet
			var d := maxf(sqrt(d2), 1e-4)
			var nx := dx / d
			var ny := dy / d
			if d2 < 1e-8:
				nx = -vx / maxf(sqrt(vx * vx + vy * vy), 1e-6)
				ny = -vy / maxf(sqrt(vx * vx + vy * vy), 1e-6)
			var vn := vx * nx + vy * ny
			if vn < 0.0:
				var tvx := vx - vn * nx
				var tvy := vy - vn * ny
				vx = tvx * 0.6 - TreeField.TRUNK_E * vn * nx
				vy = tvy * 0.6 - TreeField.TRUNK_E * vn * ny
				vz *= 0.6
				spin *= 0.4
				tree_hits += 1
			if phase == Phase.ROLL:
				qx = vx
				qy = vy
			x = trees.tx[i] + nx * (trk + 0.01)
			y = trees.ty[i] + ny * (trk + 0.01)
			continue
		var rc := trees.crown_radius_at(i, zr)
		if d2 >= rc * rc:
			continue
		# Feuillage : la balle perd un peu de vitesse et d'effet à chaque mètre parcouru
		in_leaves = true
		var sp := sqrt(vx * vx + vy * vy + vz * vz)
		var ds := sp * DT
		var k := TreeField.NEEDLE_K if trees.tc[i] == 1 else TreeField.LEAF_K
		var keep := exp(-k * ds)
		spin *= exp(-0.5 * ds)
		if TreeField.hash01(i, steps, 1) < TreeField.BRANCH_P * ds:
			# Une branche : la balle est freinée net mais continue À TRAVERS l'arbre, à peine déviée et
			# un peu vers le bas (pas de rebond dans tous les sens : une branche plie, elle ne renvoie pas)
			keep *= clampf(TreeField.BRANCH_KEEP * (0.6 + 0.8 * TreeField.hash01(i, steps, 2)), 0.25, 0.8)
			var ux := vx / maxf(sp, 1e-6) + (TreeField.hash01(i, steps, 3) * 2.0 - 1.0) * TreeField.BRANCH_DEFLECT
			var uy := vy / maxf(sp, 1e-6) + (TreeField.hash01(i, steps, 4) * 2.0 - 1.0) * TreeField.BRANCH_DEFLECT
			var uz := vz / maxf(sp, 1e-6) + (TreeField.hash01(i, steps, 5) * 2.0 - 1.0) * 0.15 - 0.2
			var ul := maxf(sqrt(ux * ux + uy * uy + uz * uz), 1e-6)
			vx = ux / ul * sp
			vy = uy / ul * sp
			vz = uz / ul * sp
			spin *= 0.5
			tree_hits += 1
		vx *= keep
		vy *= keep
		vz *= keep
		if phase == Phase.ROLL:
			vz = 0.0
			qx = vx
			qy = vy


## Distance de vol (m) d'un bâton à pleine puissance, sur terrain plat et sans vent, au niveau de difficulté
## donné (2 = Pro, la référence). Calculée une seule fois par bâton et niveau, puis gardée en mémoire.
static var _carry_cache := {}
static func full_carry(club: int, level := 2) -> float:
	var key := club * 10 + level
	if not _carry_cache.has(key):
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		var s := Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, 0)
		s.difficulty = level
		s.down_us = s.down_time_us()
		f.start(s, Golfer.new())
		while f.phase == Phase.AIR:
			f.step()
		_carry_cache[key] = f.carry
	return _carry_cache[key]


## Résumé de l'effet pour l'analyse du coup (écran « Effet ») : au départ, à l'atterrissage, au sol.
func spin_summary() -> Dictionary:
	var d := spin_info.duplicate()
	d.land_angle = land_angle_deg
	d.land_rpm = land_spin_rpm
	d.land_surf = land_surf
	d.back = back_m
	d.apex = apex
	d.bounces = bounces
	d.carry = carry
	d.total = (x - start_x) * _hx + (y - start_y) * _hy
	return d


func run_to_end() -> void:
	while phase != Phase.DONE:
		step()
