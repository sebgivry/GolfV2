extends SceneTree
## Vues rapprochées des transitions du sol (outil de développement) : bord d'une fosse de sable, et
## limite rough / gros rough, vues de 7 m à hauteur d'yeux. Pour comparer avant / après :
## godot --path . --script res://tools/rendu/transitions.gd -- /tmp/sortie_prefixe [trou]

var main: Node
var frames := 0
var shots: Array = [] # [position caméra, cible]
var out := "/tmp/transitions"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	root.size = Vector2i(720, 1440)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _w(c: Course, x: float, y: float) -> Vector3:
	return Vector3(x, c.height(x, y), y)


## Premier point (en partant du départ) d'une surface, voisin d'une autre surface.
func _edge(c: Course, inside: int, outside: int) -> Vector2:
	var y := 40.0
	while y < c.length:
		var x := c.tee_x - 60.0
		while x < c.tee_x + 60.0:
			if c.surface_at(x, y) == inside and c.surface_at(x + 1.5, y) == outside:
				return Vector2(x, y)
			x += 0.5
		y += 2.0
	return Vector2(INF, INF)


func _process(_delta: float) -> bool:
	frames += 1
	var args := OS.get_cmdline_user_args()
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole((int(args[1]) if args.size() > 1 else 1) - 1)
		main.world.skip_flyover()
		var c: Course = main.world.course
		for pair in [[Course.Surface.SAND, Course.Surface.ROUGH], [Course.Surface.SAND, Course.Surface.FAIRWAY], [Course.Surface.DEEP_ROUGH, Course.Surface.ROUGH]]:
			var e := _edge(c, pair[0], pair[1])
			if e.x == INF:
				e = _edge(c, pair[1], pair[0])
			if e.x != INF:
				var target := _w(c, e.x, e.y)
				shots.append([target + Vector3(5.0, 0.0, -5.0) + Vector3(0, 1.7, 0), target])
	if frames > 8:
		main.world.set_process(false)
	var k := frames - 10
	if k >= 0 and k / 30 < shots.size():
		var s: Array = shots[k / 30]
		var cam: Camera3D = main.world.camera
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 55.0
		cam.look_at_from_position(s[0], s[1])
		if k % 30 == 29:
			var path := "%s_%d.png" % [out, k / 30]
			main.ui.viewport.get_texture().get_image().save_png(path)
			print("capture ", path)
	return frames > 10 + 30 * maxi(shots.size(), 1)
