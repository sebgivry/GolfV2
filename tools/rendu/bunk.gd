extends SceneTree
## Profil des bunkers du trou : profondeur du sable sous la berge (outil de développement).
var main: Node
var frames := 0
func _initialize() -> void:
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
func _process(_d: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main._load_hole(int(OS.get_cmdline_user_args()[0]) - 1)
	if frames == 8:
		var c: Course = main.world.course
		var r: Rect2 = main.world.ground.area()
		var y := r.position.y
		while y < r.end.y:
			var x := r.position.x
			while x < r.end.x:
				var s := c.map.sdf(CourseMap.Ch.SAND, x, y)
				if s < -1.5:
					# profondeur : hauteur moyenne à la berge (s≈+1.5) moins le fond
					var rim := 0.0
					var n := 0
					for a in 16:
						var d := Vector2.from_angle(a * TAU / 16.0)
						for k in 40:
							var q := Vector2(x, y) + d * k * 0.5
							if c.map.sdf(CourseMap.Ch.SAND, q.x, q.y) > 1.0:
								rim += c.height(q.x, q.y); n += 1; break
					if n > 0:
						print("BUNK %.0f %.0f sdf %.1f depth %.2f" % [x, y, s, rim / n - c.height(x, y)])
				x += 6.0
			y += 6.0
		quit()
	return false
