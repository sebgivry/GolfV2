extends SceneTree
## Positions de drapeau d'un vrai parcours aux greens très penchés (data/<parcours>/fanions.json). Les zones sont les
## endroits où le trou est coupé en tournoi, d'après des comptes rendus publiés (profondeur : 0 = avant, 1 = arrière ;
## largeur : 0 = gauche, 1 = droite, vu de l'allée). Dans chaque zone, le trou va à l'endroit le plus plat.
## Les pentes du green ne changent pas. Une zone sans endroit assez plat est laissée de côté.
## godot --headless --path . --script res://tools/parcours/fanions.gd -- val_pinede

const AV := 0.18
const MI := 0.5
const AR := 0.82
const G := 0.2
const C := 0.5
const D := 0.8
## Sources : Golf Monthly (2021, les quatre jours), The Fried Egg, Golf Channel (2016), The Golf News Net (2025-2026).
const ZONES := {"val_pinede": {
	1: [[AV, G], [MI, D], [AR, G]], 2: [[AR, D], [AR, C], [AR, G]], 3: [[AV, G], [AV, D], [AR, D]],
	4: [[AR, G], [AV, C]], 5: [[MI, C], [AV, G]], 6: [[AR, D], [AV, G]],
	7: [[AV, D], [AV, 0.38], [AR, 0.38]], 8: [[AR, G], [MI, C], [MI, D]], 9: [[AV, G], [AV, D], [MI, G], [AR, G]],
	10: [[MI, D], [AV, D], [AV, G], [AR, G]], 11: [[AR, G], [AV, C]], 12: [[AR, D], [MI, C], [AV, G]],
	13: [[AV, C], [AR, D], [AR, G]], 14: [[AR, C], [MI, G], [MI, D]], 15: [[AV, D], [MI, G], [AR, D]],
	16: [[AR, G], [AV, D], [AR, D]], 17: [[AR, D], [AR, G]], 18: [[AV, G], [AR, D], [AR, G]],
}}
const MARGE := 2.4 ## distance au bord (m) ; la règle du jeu est 1,83 m
const PENTE := 0.029


func _initialize() -> void:
	var layout: String = OS.get_cmdline_user_args()[0]
	var out := {}
	for n: int in ZONES[layout]:
		var c := Course.from_map(layout, n)
		var g := c.green
		var axe: Array = c.map.data.axe
		var bout := Vector2(c.green_cx, c.green_cy)
		var f := Vector2(0, 1)
		for i in range(axe.size() - 1, -1, -1): # d'où vient le coup au green : au moins 60 m avant
			var p := Vector2(axe[i][0], axe[i][1])
			if p.distance_to(bout) > 60.0:
				f = (bout - p).normalized()
				break
		var l := Vector2(-f.y, f.x) # la droite du joueur (x va vers la gauche)
		var pts: Array = []
		var u0 := 1e9
		var u1 := -1e9
		var y := 0.0
		while y < g.h:
			var x := 0.0
			while x < g.w:
				if g.inside_by(x, y, MARGE):
					var p := Vector2(x, y)
					pts.append(p)
					u0 = minf(u0, p.dot(f))
					u1 = maxf(u1, p.dot(f))
				x += 0.25
			y += 0.25
		# Largeur du green à chaque profondeur
		var lo := {}
		var hi := {}
		for p: Vector2 in pts:
			var k := roundi(p.dot(f))
			lo[k] = minf(lo.get(k, 1e9), p.dot(l))
			hi[k] = maxf(hi.get(k, -1e9), p.dot(l))
		var choix: Array = []
		var txt := ""
		for z: Array in ZONES[layout][n]:
			var best := INF
			var bp := Vector2.ZERO
			var bs := 0.0
			for p: Vector2 in pts:
				var k := roundi(p.dot(f))
				var du := (p.dot(f) - u0) / (u1 - u0) - float(z[0])
				var dl: float = (p.dot(l) - lo[k]) / maxf(hi[k] - lo[k], 4.0) - float(z[1])
				if absf(du) > 0.19 or absf(dl) > 0.3:
					continue
				var s := _pente(g, p)
				var autour := s
				for a in 6:
					autour = maxf(autour, _pente(g, p + Vector2.from_angle(a * TAU / 6.0)))
				if s > PENTE or autour > 0.045:
					continue
				var note := s + autour + 0.03 * Vector2(du, dl).length()
				if note < best:
					best = note
					bp = p
					bs = s
			var nom := "%s-%s" % [{AV: "avant", MI: "milieu", AR: "arrière"}[z[0]], "gauche" if z[1] < 0.45 else "droite" if z[1] > 0.55 else "centre"]
			if best == INF:
				txt += "  %s : trop penché" % nom
			else:
				choix.append([snappedf(bp.x, 0.01), snappedf(bp.y, 0.01)])
				txt += "  %s %.1f %%" % [nom, bs * 100.0]
		out[str(n)] = choix
		print("trou %2d (%d)%s" % [n, choix.size(), txt])
	var w := FileAccess.open("res://data/%s/fanions.json" % layout, FileAccess.WRITE)
	w.store_string(JSON.stringify(out) + "\n")
	quit()


func _pente(g: Green, p: Vector2) -> float:
	var q := g.gradient(p.x, p.y)
	return sqrt(q[0] * q[0] + q[1] * q[1])
