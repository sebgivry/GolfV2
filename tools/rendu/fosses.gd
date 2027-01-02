extends SceneTree
## Fosses de sable d'un trou vues de près, d'approche et de haut (outil de développement, avant / après) :
## godot --path . --script res://tools/rendu/fosses.gd -- prefixe trou [nombre_de_fosses]
## Pour chaque fosse (de la plus proche du green), trois images : à 9 m à hauteur d'yeux, à 35 m, et de haut.

var main: Node
var frames := 0
var args: PackedStringArray
var shots: Array = [] ## [position caméra, cible, nom]


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	root.size = Vector2i(540, 1080)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _w(c: Course, p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, c.height(p.x, p.y) + up, p.y)


## Centres des fosses : points de sable les plus profonds (distance signée la plus négative), un par fosse.
func _bunkers(c: Course) -> Array:
	var r: Rect2 = main.world.ground.area()
	var pts: Array = []
	var y := r.position.y
	while y < r.end.y:
		var x := r.position.x
		while x < r.end.x:
			var s := c.map.sdf(CourseMap.Ch.SAND, x, y)
			if s < -1.0:
				pts.append([s, Vector2(x, y)])
			x += 2.0
		y += 2.0
	pts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = []
	for e: Array in pts:
		var ok := true
		for o: Vector2 in out:
			if o.distance_to(e[1]) < 15.0:
				ok = false
		if ok:
			out.append(e[1])
	var g := Vector2(c.green_cx, c.green_cy)
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(g) < b.distance_to(g))
	return out


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(args[1]) - 1)
		main.world.skip_flyover()
		var c: Course = main.world.course
		var n := int(args[2]) if args.size() > 2 else 2
		var tee := Vector2(c.tee_x, c.tee_y)
		for i in mini(n, _bunkers(c).size()):
			var b: Vector2 = _bunkers(c)[i]
			# Bord de la fosse du côté du départ (là où le joueur arrive)
			var d := (tee - b).normalized()
			var e := b
			while c.map.sdf(CourseMap.Ch.SAND, e.x, e.y) < 0.0:
				e += d * 0.25
			shots.append([_w(c, e + d * 9.0, 1.7), _w(c, b), "%d_pres" % i])
			shots.append([_w(c, e + d * 35.0, 2.0), _w(c, b), "%d_approche" % i])
			shots.append([_w(c, b + d * 14.0, 22.0), _w(c, b), "%d_haut" % i])
	if frames > 8:
		main.world.set_process(false)
		main.world.golfer.visible = false
	var k := frames - 10
	if k >= 0 and k / 20 < shots.size():
		var s: Array = shots[k / 20]
		var cam: Camera3D = main.world.camera
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 55.0
		cam.look_at_from_position(s[0], s[1])
		if k % 20 == 19:
			main.ui.viewport.get_texture().get_image().save_png("%s_%s.png" % [args[0], s[2]])
	return frames > 10 + 20 * maxi(shots.size(), 1)
