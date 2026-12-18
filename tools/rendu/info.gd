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
		print("INFO map ", c.map.mx0, " ", c.map.my0, " ", c.map.mnx * c.map.mres, " ", c.map.mny * c.map.mres, " relief ", c.map.hx0, " ", c.map.hy0)
		var d := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y)
		var a := Vector2(c.hole_x, c.hole_y) + d * minf(130.0 / d.length(), 0.9)
		print("INFO tee %.0f,%.0f hole %.0f,%.0f appr %.0f,%.0f h %.1f" % [c.tee_x, c.tee_y, c.hole_x, c.hole_y, a.x, a.y, c.height(a.x, a.y)])
		# Eau dont la surface est loin du relevé (canopée, marais) : histogramme grossier
		var t: Terrain = main.world.ground
		var y := -80.0
		var cnt := {}
		while y < 520.0:
			var x := -180.0
			while x < 180.0:
				if c.map.sdf(CourseMap.Ch.WATER, x, y) < -0.5:
					var dz := t.water_h(x, y) - c.height(x, y)
					var key := "%d,%d %s" % [int(x / 40) * 40, int(y / 40) * 40, "ok" if x < 100.0 else "eau"]
					cnt[key] = cnt.get(key, 0) + 1
				x += 2.0
			y += 2.0
		for k in cnt:
			if not k.ends_with("ok"):
				print("WL ", k, " ", cnt[k])
		quit()
	return false
