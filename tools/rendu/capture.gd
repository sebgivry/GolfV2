extends SceneTree
## Captures du rendu pour comparer avant / après (outil de développement, pas dans le jeu).
## xvfb-run godot --path . --script res://tools/rendu/capture.gd -- sortie_prefixe trou1,trou2,...
## Pour chaque trou de Longchamp : vue à l'adresse (départ), vue d'approche (balle à 130 m du drapeau)
## et vue de putting (balle sur le green).

var main: Node
var frames := 0
var out := "/tmp/rendu"
var holes: Array = [1]
var step := 0
var spot := Vector2(INF, INF) ## 3e argument « x,y » : position de la balle pour la vue d'approche


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		holes = Array(args[1].split(",")).map(func(s): return int(s))
	if args.size() > 2 and args[2] != "":
		var xy := args[2].split(",")
		spot = Vector2(float(xy[0]), float(xy[1]))
	root.size = Vector2i(540, 1080)
	if args.size() > 3: # 4e argument : largeur de l'écran
		root.size = Vector2i(int(args[3]), int(args[3]) * 2)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 5:
		var entry: Dictionary = main.longchamp()
		main.round_course = entry
		main.mode = "parcours"
		main.pin_seed = 3
	if frames == 10 and OS.get_environment("PLEINE") != "":
		# PLEINE=1 : 3D à la résolution d'un téléphone (1080 de large), même si la fenêtre est plus petite
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	var per := 90
	var k := frames - 10
	if k < 0:
		return false
	var idx := k / per
	var f := k % per
	var shot := idx % 3
	var hi := idx / 3
	if hi >= holes.size():
		return true
	if f == 0:
		main._load_hole(int(holes[hi]) - 1) # trou n = numéro n - 1 (premier numéro : 0)
		if shot == 1:
			var c: Course = main.play.course
			# Balle posée dans l'allée, environ 130 m avant le drapeau
			var dx: float = c.tee_x - c.hole_x
			var dy: float = c.tee_y - c.hole_y
			var L := sqrt(dx * dx + dy * dy)
			var t := minf(130.0 / L, 0.9)
			main.play.x = c.hole_x + dx * t
			main.play.y = c.hole_y + dy * t
			if spot.x < INF:
				main.play.x = spot.x
				main.play.y = spot.y
			main._prepare_next_shot()
		elif shot == 2:
			# Balle sur le green, à 5 m du drapeau : vue de putting
			var c2: Course = main.play.course
			main.play.x = c2.hole_x - 5.0
			main.play.y = c2.hole_y - 1.0
			main._prepare_next_shot()
		main.world.skip_flyover()
	if f == per - 1:
		var img: Image = main.ui.viewport.get_texture().get_image()
		var path := "%s_t%02d_%s.png" % [out, int(holes[hi]), ["depart", "approche", "green"][shot]]
		img.save_png(path)
		print("capture ", path)
	return false
