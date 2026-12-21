extends SceneTree
## Captures d'un coup d'approche avec rétro-effet : la trace pendant le vol, puis la balle qui
## rebondit, mord et recule, puis l'analyse du coup (écran « Effet »). Outil de développement.
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --path . --fixed-fps 30 --script res://tools/rendu/effet_balle.gd -- /tmp/cap/effet [baton] [effet] [trou] [type]

var main: Node
var frames := 0
var out := "/tmp/cap/effet"
var club := 13
var spin := 2
var hole := 0
var style := 0
var t0 := -1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		club = int(args[1])
	if args.size() > 2:
		spin = int(args[2])
	if args.size() > 3:
		hole = int(args[3])
	if args.size() > 4:
		style = int(args[4])
	root.size = Vector2i(540, 1080)
	ImpactInset.details_open = true
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 20:
		main._close_menu()
		main._load_hole(hole)
		main.world.skip_flyover()
	if frames == 40:
		var c: Course = main.play.course
		var dx: float = c.tee_x - c.hole_x
		var dy: float = c.tee_y - c.hole_y
		var L := sqrt(dx * dx + dy * dy)
		var d := FlightSim.full_carry(club) * 0.97
		main.play.x = c.hole_x + dx * d / L
		main.play.y = c.hole_y + dy * d / L
		main._prepare_next_shot()
		main._set_club(club)
		main.style_full = style
		main.spin_ctl = spin
		main._update_controls()
	if frames == 60:
		var t: Shot = main._template_shot()
		main._launch(Shot.UP_US - 1, t.down_time_us(), PackedInt32Array(), PackedInt32Array())
		t0 = frames
	if t0 > 0 and (frames - t0) % 6 == 0:
		var img: Image = root.get_texture().get_image()
		var f: FlightSim = main.play.flight
		img.save_jpg("%s_%03d.jpg" % [out, frames - t0], 0.85)
		print("img %d phase %d bounces %d y %.1f" % [frames - t0, f.phase if f else -1, f.bounces if f else -1, f.y if f else 0.0])
	if t0 > 0 and frames - t0 > 300:
		return true
	return false
