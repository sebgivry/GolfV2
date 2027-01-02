extends SceneTree
## Images du golfeur dans le jeu, au vrai rendu : élan au trou 1, puis putt.
## godot --path . --script res://tools/golfeur3/capture.gd -- sortie.png [trou]
var main: Node
var frames := 0
var out := "user://capture.png"
var hole := 1
var times := [-1.0, 0.45, 0.83, 1.05, 1.2167, 1.45, 3.0]
var shots: Array[Image] = []
var ti := 0
var wait := 0
const W := 720
const H := 1440


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		hole = int(args[1])
	root.size = Vector2i(W, H)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
	if frames == 10:
		main._load_hole(hole - 1)
		main.world.skip_flyover()
	if frames >= 15: # 3D à la résolution d'un téléphone (1080 de large)
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	if frames < 120:
		return false
	var g: GolferBody = main.world.golfer
	main.ui.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if wait == 0:
		main.set_process(false) # le jeu ne remet plus le golfeur à l'adresse
		main.world.set_process(false)
		g.set_process(false)
		g._k = 1.0
		g._swing_t = times[ti]
		g._anim.play("Elan")
		g.pose_at(times[ti])
		g._anim.pause()
		g._update_position()
	wait += 1
	if wait < 6:
		return false
	var im: Image = main.ui.viewport.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	shots.append(im)
	wait = 0
	ti += 1
	if ti < times.size():
		return false
	# cadre autour du golfeur
	var cam: Camera3D = main.ui.viewport.get_camera_3d()
	var c := cam.unproject_position(g.global_position + Vector3(0, 0.9, 0))
	var up := cam.unproject_position(g.global_position + Vector3(0, 1.9, 0))
	var vs := Vector2(main.ui.viewport.size)
	var h := int(minf((c.y - up.y) * 3.0, vs.y))
	var w := int(h * 0.85)
	var r := Rect2i(clampi(int(c.x) - int(w * 0.42), 0, maxi(0, int(vs.x) - w)), clampi(int(c.y) - h / 2, 0, int(vs.y) - h), mini(w, int(vs.x)), h)
	var sheet := Image.create(340 * shots.size(), 400, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var p := shots[i].get_region(r)
		p.resize(340, 400, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(p, Rect2i(0, 0, 340, 400), Vector2i(i * 340, 0))
	sheet.save_png(out)
	shots[0].save_png(out.get_basename() + "_plein.png")
	print("capture ", out, " ", r, " ", vs)
	return true