extends SceneTree
## Le chip de la vidéo du 24 déc. (plein centre, trop vite) en images : la balle frappe le poteau (outil de développement).
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --path . --fixed-fps 30 --script res://tools/rendu/poteau.gd -- /tmp/cap/poteau [trou] [vitesse m/s] [écart m]

var main: Node
var frames := 0
var shots := 0
var out := "/tmp/cap/poteau"
var hole := 0
var speed := 3.0
var off := 0.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		hole = int(a[1]) - 1
	if a.size() > 2:
		speed = float(a[2])
	if a.size() > 3:
		off = float(a[3])
	root.size = Vector2i(360, 720)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	var play: HolePlay = main.play
	if frames == 20:
		main._close_menu()
		main.pin_seed = 0 # drapeau d'origine : toujours la même image
		main._load_hole(hole)
		main.world.skip_flyover()
	if frames == 35:
		var c: Course = main.play.course
		var d := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y).normalized()
		play.x = c.hole_x + d.x * 24.0
		play.y = c.hole_y + d.y * 24.0
		main._prepare_next_shot()
	if frames == 60:
		# Un vrai chip, puis on place la balle à 1 m du trou, en roulement pur vers le poteau
		var c: Course = play.course
		var d := Vector2(c.hole_x - c.tee_x, c.hole_y - c.tee_y).normalized()
		print(play.begin(Shot.make_full(d.angle(), Clubs.LIST.size() - 1, Shot.UP_US / 3, Shot.DOWN_US, false, Shot.Style.CHIP)))
		var f := play.flight
		f.x = c.hole_x - d.x - d.y * off
		f.y = c.hole_y - d.y + d.x * off
		f.vx = d.x * speed
		f.vy = d.y * speed
		f.qx = f.vx
		f.qy = f.vy
		f.bounces = 1
		f.phase = FlightSim.Phase.ROLL
		f.z = c.height(f.x, f.y)
		main._hold = 0.0
		main._acc = 0.0
	if frames > 60 and shots < 75:
		if shots % 3 == 0:
			root.get_texture().get_image().save_png("%s_%03d.png" % [out, shots])
			print(shots, " ", main.play.distance_to_hole(), " ", main.play.flight.pin_hit, " ", main.play.holed, " bz ", main.ball_z, " drop ", main._drop, " | ", main.ui.msg.text)
		shots += 1
	return shots >= 75
