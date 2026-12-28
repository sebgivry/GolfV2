class_name PartnerPutt
extends RefCounted
## Le putt du partenaire : au golf, on apprend beaucoup en regardant la balle d'un autre rouler vers le même trou. Le
## partenaire putte d'un autre angle, droit au trou, avec assez de force pour l'atteindre : sa balle tourne avec la vraie
## pente. Au joueur de deviner ce que ça change pour sa ligne à lui. Aucune ligne, aucun chiffre.

const ANGLES := [22.0, 30.0, 38.0, 46.0] ## écart entre les deux lignes (degrés), selon le niveau
const MIN_M := 1.2 ## plus près, il n'y a rien à apprendre
const PAST_M := 0.4 ## il vise à dépasser le trou de 40 cm


## Point de départ du partenaire (coordonnées du green), ou Vector2.INF s'il n'y a pas de place sur le green.
static func spot(g: Green, x: float, y: float, level: int, side_seed: int) -> Vector2:
	var from := Vector2(x - g.hole_x, y - g.hole_y)
	var len := clampf(from.length(), 1.8, 7.0)
	if from.length() < MIN_M:
		return Vector2.INF
	var side := 1.0 if side_seed % 2 == 0 else -1.0
	for a: float in [ANGLES[level], ANGLES[level] * 1.25, ANGLES[level] * 0.75]:
		for s: float in [side, -side]:
			for k: float in [1.0, 0.75, 0.5]:
				var p := Vector2(g.hole_x, g.hole_y) + from.normalized().rotated(deg_to_rad(a) * s) * len * k
				if g.inside_by(p.x, p.y, 0.3):
					return p
	return Vector2.INF


## Sa frappe : droit au trou, à la force qui dépasse le trou de PAST_M une fois la pente comptée.
static func shot(g: Green, c: Course, p: Vector2) -> Shot:
	var to := Vector2(g.hole_x, g.hole_y) - p
	var want := to.length() + PAST_M
	var lo := 0.3
	var hi := want * 3.0 + 1.0
	var s: Shot
	for i in 7:
		var m := (lo + hi) * 0.5
		s = _putt(to.angle(), m)
		var sim := roll(g, c, p, s)
		var far := 0.0
		while sim.rolling and not sim.in_cup:
			sim.step()
			far = maxf(far, (Vector2(sim.x, sim.y) - p).dot(to.normalized()))
		if sim.in_cup or far >= want:
			hi = m
			if sim.in_cup:
				break
		else:
			lo = m
	return s


static func _putt(angle: float, metres: float) -> Shot:
	var mode: int = Shot.MODES[-1]
	for f: int in Shot.MODES:
		if f * Shot.FT > metres:
			mode = f
			break
	return Shot.make(angle, mode, clampi(roundi(metres / (mode * Shot.FT) * Shot.UP_US), 1, Shot.UP_US - 1), Shot.DOWN_US)


static func roll(g: Green, c: Course, p: Vector2, s: Shot) -> PuttSim:
	var sim := PuttSim.new(g, p.x, p.y)
	sim.course = c
	sim.start(s)
	return sim
