class_name PuttReport
extends RefCounted
## Analyse d'un putt raté : ce qu'il aurait fallu faire (force et visée), et ce qui a manqué le plus.
## On cherche, avec la même physique déterministe, le putt qui passe au centre du trou et qui s'arrêterait
## PAST_M plus loin sur du plat. Purement informatif.

const PAST_M := 0.35 ## un bon putt dépasse le trou d'environ un pied s'il le manque
const PLANE := PuttSim.HOLE_R + 0.02 ## on mesure la ligne et la vitesse juste avant le bord du trou

enum Fault { FORCE, AIM, TIMING, BOTH }


## x, y : départ du putt, en coordonnées du green. Renvoie {} si aucune bonne ligne n'est trouvée, sinon :
##   dist : distance au trou (m) ; power, need : force choisie et force qu'il fallait (m, sur plat) ;
##   aim, need_aim : visée choisie et visée qu'il fallait, mesurées à côté du trou (m, + = à droite) ;
##   late_ms, face : retard de la 3e touche et ce qu'il a déplacé au trou (m, + = à droite) ;
##   break_m : ce dont la pente fait tourner la balle (m, + = vers la droite) ;
##   slope_m : distance en plus (+, ça monte) ou en moins (-, ça descend) à cause de la pente ; fault : voir Fault.
static func analyse(green: Green, course: Course, x: float, y: float, shot: Shot) -> Dictionary:
	var to := Vector2(green.hole_x - x, green.hole_y - y)
	var dist := to.length()
	if dist < 0.15:
		return {}
	var direct := to.angle()
	var ideal := _solve(green, course, x, y, direct, dist, -1.0)
	if ideal.is_empty():
		return {}
	var off := wrapf(shot.aim() - direct, -PI, PI)
	var face := shot.face_error()
	# La force réelle de la frappe : une 3e touche décalée coûte un peu de vitesse (voir PuttSim.start)
	var hit := maxf(0.5, 1.0 - 0.3 * absf(shot.late_s()))
	var power := shot.power_m() * hit * hit
	# Changer une seule chose : la ligne (avec la même force), ou la force (avec la même ligne)
	var line_fix := _solve(green, course, x, y, direct, dist, power)
	var line_ok := not line_fix.is_empty() and _drops(green, course, x, y, direct + float(line_fix.off), power)
	var force_ok := _drops(green, course, x, y, direct + off + face, ideal.power)
	var line_err: float = off + face - float(ideal.off)
	var fault := Fault.BOTH
	var need: float = ideal.power
	if not force_ok and line_ok and absf(power - need) > maxf(need * 0.25, 0.45):
		line_ok = false # la ligne seule aurait suffi, mais la force était loin aussi : on nomme les deux
	if line_ok and force_ok:
		# Les deux suffisaient : on nomme l'écart le plus grand
		line_ok = absf(line_err) * dist / PuttSim.HOLE_R > absf(power - float(ideal.power)) / maxf(dist * 0.15, 0.5)
		force_ok = not line_ok
	if shot.down_us != shot.down_time_us() and _drops(green, course, x, y, direct + off, shot.power_m()):
		fault = Fault.TIMING # avec une 3e touche parfaite, ce putt rentrait
	elif force_ok:
		fault = Fault.FORCE
	elif line_ok:
		# Visée ou 3e touche : celle qui a le plus poussé du mauvais côté
		var side := signf(line_err)
		fault = Fault.TIMING if face * side > (off - float(ideal.off)) * side else Fault.AIM
	return {"dist": dist, "power": shot.power_m(), "hit_power": power, "need": ideal.power,
		"aim": tan(clampf(off, -1.4, 1.4)) * dist, "need_aim": tan(float(ideal.off)) * dist,
		"late_ms": roundi(shot.late_s() * 1000.0), "face": tan(face) * dist,
		"break_m": -tan(float(ideal.off)) * dist, "slope_m": float(ideal.power) - dist - PAST_M, "fault": fault}


## Cherche la visée (écart avec la ligne directe, rad) et la force (m sur plat) qui passent au centre du trou.
## fixed_power >= 0 : force imposée, on ne cherche que la visée.
static func _solve(green: Green, course: Course, x: float, y: float, direct: float, dist: float, fixed_power: float) -> Dictionary:
	var dec := green.green_decel()
	var want := 2.0 * dec * PAST_M # vitesse au carré voulue au bord du trou
	var fixed := fixed_power >= 0.0
	var power := fixed_power if fixed else dist + PAST_M
	var off := 0.0
	for i in 24:
		var r := _pass(green, course, x, y, direct, dist, off, power)
		if not r.reached:
			if fixed:
				return {}
			power += maxf(dist - float(r.along), 0.05) + 0.15
			continue
		var lat: float = r.lat
		var dv: float = want - float(r.v2)
		if absf(lat) < 0.006 and (fixed or absf(dv) < want * 0.15 or power <= 0.051):
			return {"off": off, "power": power}
		off = clampf(off - lat / dist * 0.9, -1.2, 1.2)
		if not fixed:
			power = maxf(power + dv / (2.0 * dec) * 0.8, 0.05)
	return {}


static func _sim(green: Green, course: Course, x: float, y: float, a: float, power: float) -> PuttSim:
	var p := PuttSim.new(green, x, y)
	p.course = course
	var v0 := sqrt(2.0 * green.green_decel() * power)
	p.vx = cos(a) * v0
	p.vy = sin(a) * v0
	p.rolling = v0 > 0.0
	return p


## Fait rouler la balle jusqu'à la hauteur du trou : écart à droite (m) et vitesse au carré à cet endroit.
static func _pass(green: Green, course: Course, x: float, y: float, direct: float, dist: float, off: float, power: float) -> Dictionary:
	var p := _sim(green, course, x, y, direct + off, power)
	var ux := cos(direct)
	var uy := sin(direct)
	var goal := dist - PLANE
	var along := 0.0
	var best := 0.0
	while p.rolling:
		p.step()
		along = (p.x - x) * ux + (p.y - y) * uy
		best = maxf(best, along)
		if along >= goal:
			var v_along := p.vx * ux + p.vy * uy
			var v_side := -p.vx * uy + p.vy * ux
			var lat := -(p.x - x) * uy + (p.y - y) * ux + v_side / maxf(v_along, 0.05) * (dist - along)
			return {"reached": true, "lat": lat, "v2": p.vx * p.vx + p.vy * p.vy}
	return {"reached": false, "along": best}


static func _drops(green: Green, course: Course, x: float, y: float, a: float, power: float) -> bool:
	var p := _sim(green, course, x, y, a, power)
	p.run_to_end()
	return p.holed
