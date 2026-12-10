extends SceneTree
## Départ, trou, point d'approche (130 m) et étangs d'un trou (outil de développement, --headless).
var main: Node
var f := 0
func _initialize():
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
func _process(_d):
	f += 1
	if f == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main._load_hole(int(OS.get_cmdline_user_args()[0]) - 1)
	if f == 8:
		var c: Course = main.world.course
		var d := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y)
		var a := Vector2(c.hole_x, c.hole_y) + d * minf(130.0 / d.length(), 0.9)
		print("INFO tee %.0f,%.0f hole %.0f,%.0f appr %.0f,%.0f h %.1f" % [c.tee_x, c.tee_y, c.hole_x, c.hole_y, a.x, a.y, c.height(a.x, a.y)])
		var yy := 155.0
		for xi in range(-30, 31, 2):
			print("XS x %d sdf %.2f h %.2f wl %.2f" % [xi, c.map.sdf(CourseMap.Ch.WATER, xi, yy), c.height(xi, yy), main.world.ground.water_h(xi, yy)])
		# Profil : le long de y, points d'eau (sdf<0) les plus proches de l'axe, hauteur du relief
		var y := -80.0
		while y < 500.0:
			var best := Vector2(INF, 0)
			var x := -180.0
			while x < 180.0:
				var w := c.map.sdf(CourseMap.Ch.WATER, x, y)
				if w < -0.5 and absf(x) < absf(best.x):
					best = Vector2(x, w)
				x += 1.0
			if best.x < INF:
				print("WATER y %.0f x %.0f sdf %.1f h %.2f" % [y, best.x, best.y, c.height(best.x, y)])
			y += 20.0
		quit()
	return false
