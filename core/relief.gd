class_name Relief
extends RefCounted
## Après une balle à l'eau : les trois choix des règles du golf (zone à pénalité, règle 17.1d), chacun avec
## 1 coup de pénalité. Tous les plans d'eau du jeu sont traités comme des zones rouges (drop latéral permis).
##   - REPLAY  : rejouer d'où le coup a été frappé (coup et distance);
##   - LATERAL : à deux longueurs de bâton ou moins de l'endroit où la balle a franchi le bord de l'eau pour la
##               dernière fois, sans se rapprocher du trou;
##   - LINE    : derrière l'eau, sur la ligne qui part du drapeau et passe par ce même endroit.
## Le point exact est calculé ici, sans hasard : le choix voyage avec le coup (Shot.relief) et un serveur qui rejoue
## les coups retrouve la même balle.

## AUTO : aucun choix fait (robot des tests, coups gardés avant ces options) : Course.water_drop, comme avant.
## (l'ordre ne change jamais : il est enregistré avec les coups)
enum { AUTO, REPLAY, LATERAL, LINE }
const KINDS := [REPLAY, LATERAL, LINE]

const TWO_CLUBS := 2.3 ## deux longueurs du bois 1 (m)
const LATERAL_MAX := 9.0 ## berge impraticable : on cherche un peu plus loin, jamais plus près du trou
const EDGE := 0.45 ## place gardée entre la balle et l'eau (m)
const LINE_EDGE := 1.5
const LINE_MAX := 150.0 ## recul maximal sur la ligne du drapeau (m)
const NONE := Vector2.INF ## choix impossible ici

## Préférence du sol, en mètres de détour acceptés : TEE, FAIRWAY, ROUGH, DEEP_ROUGH, SAND, FRINGE, GREEN, WATER
const LATERAL_COST := [0.0, 0.0, 1.0, 2.5, 3.5, 0.0, 0.0, INF]
const LINE_COST := [0.0, 0.0, 10.0, 35.0, 45.0, 0.0, 0.0, INF]


## Où reposerait la balle pour ce choix (NONE si le choix est impossible).
## from : d'où le coup est parti; entry : dernier point hors de l'eau avant le plouf.
static func spot(c: Course, kind: int, from: Vector2, entry: Vector2) -> Vector2:
	match kind:
		REPLAY:
			return from
		LATERAL:
			return _lateral(c, entry)
		LINE:
			return _line(c, entry)
	return NONE


static func _lateral(c: Course, e: Vector2) -> Vector2:
	var hole := Vector2(c.hole_x, c.hole_y)
	var limit := e.distance_to(hole)
	var best := NONE
	var best_cost := INF
	var r := 0.5
	while r <= LATERAL_MAX:
		if r > TWO_CLUBS and best != NONE:
			break # une place existe dans la zone permise : on ne va pas plus loin
		for i in 48:
			var a := TAU * i / 48.0
			var p := e + Vector2(cos(a), sin(a)) * r
			if p.distance_to(hole) < limit or not playable(c, p, EDGE):
				continue
			var g := c.gradient(p.x, p.y)
			var cost: float = LATERAL_COST[c.surface_at(p.x, p.y)] + 6.0 * sqrt(g[0] * g[0] + g[1] * g[1]) + 0.2 * r
			if cost < best_cost:
				best_cost = cost
				best = p
		r += 0.45
	return best


static func _line(c: Course, e: Vector2) -> Vector2:
	var hole := Vector2(c.hole_x, c.hole_y)
	if e.distance_to(hole) < 0.01:
		return NONE
	var d := (e - hole).normalized()
	var best := NONE
	var best_cost := INF
	var t := 0.5
	while t <= LINE_MAX and t < best_cost: # plus loin, le recul coûterait à lui seul davantage
		var p := e + d * t
		if playable(c, p, LINE_EDGE):
			var cost: float = t + LINE_COST[c.surface_at(p.x, p.y)] + (30.0 if _under_tree(c, p) else 0.0)
			if cost < best_cost:
				best_cost = cost
				best = p
		t += 0.5
	return best


## Peut-on poser la balle ici ? Dans les limites, à « edge » mètres de l'eau, et pas contre un tronc.
static func playable(c: Course, p: Vector2, edge: float) -> bool:
	if c.out_of_bounds(p.x, p.y) or c.water_q(p.x, p.y) < 1.0:
		return false
	for i in 8:
		var a := TAU * i / 8.0
		if c.water_q(p.x + cos(a) * edge, p.y + sin(a) * edge) < 1.0:
			return false
	var tf := c.trees()
	for i in tf.near(p.x, p.y):
		if Vector2(tf.tx[i], tf.ty[i]).distance_to(p) < tf.trunk_r(i) + 0.9:
			return false
	return true


static func _under_tree(c: Course, p: Vector2) -> bool:
	var tf := c.trees()
	for i in tf.near(p.x, p.y):
		if Vector2(tf.tx[i], tf.ty[i]).distance_to(p) < tf.tr[i]:
			return true
	return false
