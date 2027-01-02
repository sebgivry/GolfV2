extends SceneTree
## Place les autres tertres de départ d'un vrai parcours (data/<parcours>/departs.json) : les blancs restent au point du
## relevé. Les bleus reculent de l'écart écrit sur la carte du club ; les avancés (choix du jeu, pas une donnée du club)
## avancent d'environ 18 % du trou (22 % en normale 3). Chaque tertre est posé à l'endroit le plus plat proche de la
## distance voulue, loin des arbres, du sable, de l'eau et des limites, avec une ligne de vol dégagée.
## godot --headless --path . --script res://tools/parcours/departs.gd -- longchamp

const EDGE := 8.0 ## marge au bord de la carte (m)


func _initialize() -> void:
	var layout: String = OS.get_cmdline_user_args()[0]
	var out := {"avances": [], "bleus": []}
	for n in range(1, CourseMap.hole_count(layout) + 1):
		var c := Course.from_map(layout, n)
		var d: Dictionary = c.map.data
		var fwd := clampf(c.length * (0.22 if c.par == 3 else 0.18), 20.0, 85.0)
		var back := float(int(d.get("verges_bleu", 0)) - int(d.verges_blanc)) * 0.9144
		var a := _best(c, -fwd)
		var b := {"p": Vector2(d.tertre_bleu[0], d.tertre_bleu[1]), "got": back, "slope": 0.0} if d.has("tertre_bleu") \
				else _best(c, back) if back > 2.0 else {"p": Vector2.ZERO, "got": 0.0, "slope": 0.0}
		out.avances.append([snappedf(a.p.x, 0.1), snappedf(a.p.y, 0.1)])
		out.bleus.append([snappedf(b.p.x, 0.1), snappedf(b.p.y, 0.1)])
		print("trou %2d  avancés %4.0f m (voulu %4.0f) pente %.1f %%   bleus %+4.0f m (voulu %+4.0f) pente %.1f %%" % [n,
			a.got, -fwd, a.slope * 100.0, b.got, back, b.slope * 100.0])
	var f := FileAccess.open("res://data/%s/departs.json" % layout, FileAccess.WRITE)
	f.store_string(JSON.stringify(out) + "\n")
	quit()


func _best(c: Course, want: float) -> Dictionary:
	var axe: Array = c.map.data.axe
	var ahead := Vector2(c.green_cx, c.green_cy)
	if c.par > 3: # la ligne de vol va vers l'allée, à 170 m
		for q in axe:
			if Vector2(q[0], q[1]).length() > 170.0:
				ahead = Vector2(q[0], q[1])
				break
	# Point de base : sur l'axe vers l'avant, ou en arrière dans le prolongement
	var base := Vector2.ZERO
	if want < 0.0:
		for i in range(1, axe.size()):
			var q0 := Vector2(axe[i - 1][0], axe[i - 1][1])
			var q1 := Vector2(axe[i][0], axe[i][1])
			if q1.length() >= -want:
				base = q0.lerp(q1, clampf((-want - q0.length()) / maxf(q1.length() - q0.length(), 0.1), 0.0, 1.0))
				break
	else:
		base = -ahead.normalized() * want
	var tf := c.trees()
	var best := {"p": Vector2.ZERO, "got": 0.0, "slope": 0.0}
	var best_s := 40.0 # pire que ça : on reste aux blancs
	for dy in range(-24, 25, 2):
		for dx in range(-18, 19, 2):
			var p := base + Vector2(dx, dy)
			if p.y < c.map.my0 + EDGE or p.length() < 9.0:
				continue
			if c.out_of_bounds(p.x, p.y) or c.map.sdf(CourseMap.Ch.WATER, p.x, p.y) < 7.0 \
					or c.map.sdf(CourseMap.Ch.SAND, p.x, p.y) < 6.5 or c.map.sdf(CourseMap.Ch.OTHER_GREEN, p.x, p.y) < 8.0:
				continue
			var got := p.distance_to(ahead) - ahead.length() # + : plus loin que les blancs
			var s := absf(got - want) * 1.6 + Vector2(dx, 0).length() * 0.25
			# Pente du tertre : la plus forte sur 8 m x 12 m
			var sl := 0.0
			for k in 9:
				var g := c.gradient(p.x + (k % 3 - 1) * 3.0, p.y + (k / 3 - 1) * 4.5)
				sl = maxf(sl, Vector2(g[0], g[1]).length())
			s += maxf(sl - 0.04, 0.0) * 160.0 + maxf(sl - 0.085, 0.0) * 900.0 # le tertre est ensuite aplani (CourseMap.add_tee)
			var to := (ahead - p).normalized()
			for i in tf.size():
				var t := Vector2(tf.tx[i], tf.ty[i]) - p
				var along := t.dot(to)
				var r: float = tf.tr[i]
				if t.length() < r + 5.0:
					s += 100.0
				elif along > 0.0 and along < 90.0 and absf(t.cross(to)) < r + 1.5:
					s += 30.0
				elif along < 0.0 and along > -9.0 and absf(t.cross(to)) < r + 1.0:
					s += 6.0 # derrière : la caméra
				if s > best_s:
					break
			if s < best_s:
				best_s = s
				best = {"p": p, "got": got, "slope": sl}
	return best
