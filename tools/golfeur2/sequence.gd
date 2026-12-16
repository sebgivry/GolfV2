extends SceneTree
## Images de l'élan dans le jeu (outil de développement) : trou 1 de Longchamp, vue à l'adresse.
## xvfb-run godot --path golfpro --script res://tools/golfeur2/sequence.gd -- sortie.png [trou]

var main: Node
var frames := 0
var out := "/tmp/sequence.png"
var hole := 1
var times := [0.0, 0.45, 0.86, 1.05, 1.167, 1.35, 1.98]
var shots: Array[Image] = []
var ti := -1
var wait := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		hole = int(args[1])
	root.size = Vector2i(540, 1080)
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
	if frames < 100:
		return false
	var g: GolferBody = main.world.golfer
	if ti == -1:
		g.set_process(false)
		ti = 0
		wait = 0
	if wait == 0:
		g._anim.play("Elan")
		g._anim.seek(times[ti], true)
		g._anim.pause()
		g._club_root.basis = g._club_basis_at(times[ti] if ti > 0 else -1.0)
		g._swing_t = times[ti] if ti > 0 else -1.0
		g._update_position()
	wait += 1
	if wait < 4:
		return false
	shots.append(main.ui.viewport.get_texture().get_image())
	wait = 0
	ti += 1
	if ti < times.size():
		return false
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	# on garde le haut de l'image (le golfeur), réduit de moitié
	var crop_h := int(h * 0.6)
	var sheet := Image.create(w / 2 * shots.size(), crop_h / 2, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var im := shots[i].get_region(Rect2i(0, int(h * 0.1), w, crop_h))
		im.convert(Image.FORMAT_RGB8)
		im.resize(w / 2, crop_h / 2, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im, Rect2i(0, 0, w / 2, crop_h / 2), Vector2i(i * w / 2, 0))
	sheet.save_png(out)
	print("sequence ", out)
	return true
