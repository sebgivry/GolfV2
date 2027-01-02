extends SceneTree
## Un putt qui arrive au trou, en images : il tombe, ou il frôle le bord (outil de développement).
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --path . --fixed-fps 30 --script res://tools/rendu/arrivee.gd -- /tmp/cap/arrivee [trou] [vitesse m/s] [écart m] [images] [1 : vue du dessus] [départ : m du trou]

var main: Node
var frames := 0
var shots := 0
var out := "/tmp/cap/arrivee"
var hole := 0
var speed := 1.0
var off := 0.0
var count := 60
var top := false
var from := 0.45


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
	if a.size() > 4:
		count = int(a[4])
	top = a.size() > 5 and a[5] == "1"
	if a.size() > 6:
		from = float(a[6])
	root.size = Vector2i(360, 720)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	var play: HolePlay = main.play
	if frames == 5:
		main._close_menu()
		main.pin_seed = 0 # drapeau d'origine : toujours la même image
		main._load_hole(hole)
		main.world.skip_flyover()
		if top:
			main.view3d = false
	if frames == 8:
		var c: Course = play.course
		var d := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y).normalized()
		play.x = c.hole_x + d.x * 2.0
		play.y = c.hole_y + d.y * 2.0
		main._prepare_next_shot()
	if frames == 24:
		# Un vrai putt, puis on place la balle près du trou
		var c: Course = play.course
		var d := Vector2(c.hole_x - c.tee_x, c.hole_y - c.tee_y).normalized()
		var shot := Shot.make(d.angle(), 10, Shot.UP_US / 2, Shot.DOWN_US)
		print("putt : ", play.begin(shot))
		var p := play.putt
		p.x = c.green.hole_x - d.x * from - d.y * off
		p.y = c.green.hole_y - d.y * from + d.x * off
		p.vx = d.x * speed
		p.vy = d.y * speed
		main._hold = 0.0
		main._acc = 0.0
		main.trail = PackedVector2Array([Vector2(p.x, p.y)])
	if frames >= 24 and shots < count:
		root.get_texture().get_image().save_jpg("%s_%03d.jpg" % [out, shots], 0.95)
		shots += 1
	return shots >= count
