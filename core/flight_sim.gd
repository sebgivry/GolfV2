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
var in_water := false ## la balle est tombée ou a roulé dans l'eau (point : x, y)
var carry := 0.0 ## distance du premier impact (m)
var bounces := 0
var start_x := 0.0
var start_y := 0.0
var lie: Course.Surface
var trees: TreeField
var tree_hits := 0 ## nombre de fois que la balle a touché un arbre (tronc ou branche)
var in_leaves := false ## la balle a traversé du feuillage
## Pour l'affichage seulement : vitesse et angle réels au départ.
var launch_speed := 0.0
var launch_angle_deg := 0.0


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
static var _calibrating := false
static var _tables := {}
const CAL_N := 24


static func effort(shot: Shot) -> float:
	var lv := shot.level()
	if lv >= 0.999 or lv <= 0.0:
		return lv
	var key := "%d/%d/%d/%d/%d" % [shot.club, shot.style, shot.spin_ctl, shot.side_ctl, shot.difficulty]
	if not _tables.has(key):
		_tables[key] = _table(shot)
	var t: PackedFloat32Array = _tables[key]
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
	_calibrating = true
	for i in range(1, CAL_N + 1):
		var e := float(i) / CAL_N
		var s := Shot.make_full(PI / 2.0, shot.club, mini(roundi(e * Shot.UP_US), Shot.UP_US - 1), 0, false, shot.style, shot.spin_ctl, shot.side_ctl)
		s.difficulty = shot.difficulty
		s.down_us = s.down_time_us()
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		f.start(s, Golfer.new())
		while f.phase == FlightSim.Phase.AIR:
			f.step()
		t.append(maxf(f.carry, t[i - 1]))
	_calibrating = false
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
	var spin_rpm: float = c.spin * lv * float(l[1]) * golfer.spin_factor()
	var launch_deg: float = c.launch + float(l[2])
	# Type de coup
	match shot.style:
		Shot.Style.PUNCH: # balle basse et perçante, moins d'effet, roule plus
			launch_deg *= 0.6
			spin_rpm *= 0.75
			speed *= 0.96
		Shot.Style.LOB: # balle haute et molle, face ouverte
			launch_deg += 12.0
			spin_rpm *= 1.1
			speed *= 0.78
		Shot.Style.CHIP: # petit élan : la jauge pleine donne un chip d'environ 25 à 40 m
			launch_deg *= 0.8
			spin_rpm *= 0.6
			speed *= 0.5
		Shot.Style.BUMP: # roulé : balle rasante, presque sans effet
			launch_deg *= 0.5
			spin_rpm *= 0.35
			speed *= 0.3
	# Plus de rétro-effet = un peu plus bas et un peu moins loin
	# Un long bâton tourne peu : son réglage d'effet compte davantage (et la jauge est plus rapide)
	var ctl_gain := 1.0 + shot.ctl_long()
	spin_rpm *= 1.0 + 0.15 * ctl_gain * shot.spin_ctl
	launch_deg -= 0.5 * shot.spin_ctl
	speed *= 1.0 - 0.01 * absi(shot.spin_ctl)
	# Haut de la face : plus haut et moins d'effet; bas de la face : plus bas, plus d'effet
	launch_deg += 3.5 * strike_v
	spin_rpm *= 1.0 - 0.28 * strike_v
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
	phase = Phase.AIR if speed > 0.0 else Phase.DONE


func step() -> void:
	if phase == Phase.DONE:
		return
	steps += 1
	if steps >= MAX_STEPS:
		phase = Phase.DONE
		return
	if phase == Phase.AIR:
		_air_step()
	else:
		_roll_step()


func _air_step() -> void:
	var wf := course.wind_factor(z - course.height(x, y))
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
	x += vx * DT
	y += vy * DT
	z += vz * DT
	spin *= exp(-DT / SPIN_TAU)
	var ground := course.height(x, y)
	if trees.size() > 0 and z - ground < trees.max_h + 2.0:
		_hit_trees()
	if z <= ground and vz < 0.0:
		z = ground
		_bounce()
	if absf(x - course.center_x(y)) > 160.0 or y < -80.0 or y > course.length + 150.0:
		phase = Phase.DONE # très loin hors limites : inutile de continuer


func _bounce() -> void:
	var surf := course.surface_at(x, y)
	if bounces == 0:
		carry = Course.dist(start_x, start_y, x, y)
	if surf == Course.Surface.WATER:
		in_water = true # plouf
		phase = Phase.DONE
		return
	bounces += 1
	var gr := course.gradient(x, y)
	var nx := -gr[0]
	var ny := -gr[1]
	var nz := 1.0
	var nl := sqrt(nx * nx + ny * ny + 1.0)
	nx /= nl
	ny /= nl
	nz /= nl
	var vn := vx * nx + vy * ny + vz * nz # < 0
	var tx := vx - vn * nx
	var ty := vy - vn * ny
	var tz := vz - vn * nz
	var vt := sqrt(tx * tx + ty * ty + tz * tz)
	var an := absf(vn)
	# Restitution mesurée sur un green (Haake) puis ajustée selon la surface
	var e: float = clampf(0.51 - 0.0375 * an + 0.000903 * an * an, 0.08, 0.6) * Course.BOUNCE[surf]
	# Frottement : la balle tend vers le roulement pur; le rétro-effet la freine, voire la fait revenir
	var back := spin * absf(ax_x * -ty + ax_y * tx) / maxf(vt, 1e-6) if vt > 1e-6 else spin
	# La balle s'enfonce d'abord dans le gazon : elle perd de la vitesse le long du sol, mais garde
	# son effet. Puis l'effet « mord » : sur un green, un gros rétro-effet peut la faire revenir.
	# Plus la balle tombe fort (vitesse vers le sol), plus elle s'enfonce : un chip bas qui arrive
	# doucement garde presque toute sa vitesse et roule, un coup complet qui plonge s'arrête net.
	var vt0 := vt
	vt *= 1.0 - (1.0 - Course.TURF_KEEP[surf]) * clampf(an / 10.0, 0.65, 1.0)
	var v_roll := (5.0 * vt - 2.0 * RADIUS * back) / 7.0
	var max_change: float = Course.GRIP[surf] * (1.0 + e) * an
	var new_vt := v_roll
	if absf(vt - v_roll) > max_change:
		new_vt = vt - max_change * signf(vt - v_roll)
	var used := absf(vt - new_vt)
	spin = maxf(0.0, spin - 2.5 * used / RADIUS) if new_vt >= 0.0 else 0.0
	var f := new_vt / vt0 if vt0 > 1e-6 else 0.0
	vx = tx * f - e * vn * nx
	vy = ty * f - e * vn * ny
	vz = tz * f - e * vn * nz
	if e * an < 0.7:
		# La balle ne rebondit presque plus : elle roule
		phase = Phase.ROLL
		vz = 0.0
		z = course.height(x, y)


func _roll_step() -> void:
	var gr := course.gradient(x, y)
	var gx := gr[0]
	var gy := gr[1]
	var sp := sqrt(vx * vx + vy * vy)
	var f := course.decel(x, y) + course.roll_drag(x, y) * sp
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
	x += vx * DT
	y += vy * DT
	z = course.height(x, y)
	if trees.size() > 0:
		_hit_trees()
	if course.water_q(x, y) < 1.0:
		in_water = true # la balle roule dans l'eau
		phase = Phase.DONE
		return
	# Le trou
	var dx := x - course.hole_x
	var dy := y - course.hole_y
	if dx * dx + dy * dy < PuttSim.HOLE_R * PuttSim.HOLE_R:
		var v := sqrt(vx * vx + vy * vy)
		var off := absf(dx * vy - dy * vx) / maxf(v, 1e-6) / PuttSim.HOLE_R
		if v < 1.3 * (1.0 - 0.6 * off * off):
			holed = true
			x = course.hole_x
			y = course.hole_y
			phase = Phase.DONE
	if absf(x - course.center_x(y)) > 160.0:
		phase = Phase.DONE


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


## Distance de vol (m) d'un bâton à pleine puissance, sur terrain plat et sans vent.
## Calculée une seule fois par bâton, puis gardée en mémoire.
static var _carry_cache := {}
static func full_carry(club: int) -> float:
	if not _carry_cache.has(club):
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		f.start(Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new())
		while f.phase == Phase.AIR:
			f.step()
		_carry_cache[club] = f.carry
	return _carry_cache[club]


func run_to_end() -> void:
	while phase != Phase.DONE:
		step()
