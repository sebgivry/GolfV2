extends SceneTree
## Atterrissage d'un coup de départ dans l'allée, image par image : rebonds et ombre de la balle (outil de développement).
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --path . --fixed-fps 30 --script res://tools/rendu/rebond.gd -- /tmp/cap/rebond [trou] [bâton] [départ : m du trou]

var main: Node
var frames := 0
var shots := 0
var out := "/tmp/cap/rebond"
var hole := 0
var club := 1
var from := 0.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		hole = int(a[1]) - 1
	if a.size() > 2:
		club = int(a[2])
	if a.size() > 3:
		from = float(a[3])
	root.size = Vector2i(540, 1080)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 20:
		main._close_menu()
		main.pin_seed = 0
		main._load_hole(hole)
		main.world.skip_flyover()
	if frames == 25 and from > 0.0:
		var p: HolePlay = main.play
		var t := Vector2(p.course.tee_x - p.course.hole_x, p.course.tee_y - p.course.hole_y).normalized() * from
		p.x = p.course.hole_x + t.x
		p.y = p.course.hole_y + t.y
		main._prepare_next_shot()
	if frames == 35:
		var play: HolePlay = main.play
		var c: Course = play.course
		var a := atan2(c.hole_y - play.y, c.hole_x - play.x)
		print(play.begin(Shot.make_full(a, club, Shot.UP_US - 1, Shot.DOWN_US)))
		main._hold = 0.0
		main._acc = 0.0
		if from > 0.0:
			return false # coup d'approche : vol complet, pour que la caméra suive comme en jeu
		# On saute le vol jusqu'à 0,5 s avant l'impact
		var f := FlightSim.new(c, play.x, play.y)
		f.start(play.shots[-1], play.golfer, HolePlay.swing_for(play.shots[-1]))
		while f.bounces == 0 and f.phase != FlightSim.Phase.DONE:
			f.step()
		for i in maxi(f.steps - 300, 0):
			play.step()
	if frames > 35 and (from == 0.0 or (main.play.flight != null and main.play.flight.bounces > 0)):
		if shots % 3 == 0:
			root.get_texture().get_image().save_png("%s_%03d.png" % [out, shots])
			var f: FlightSim = main.play.flight
			print("img %d rebonds %d hauteur %.2f reste %.1f" % [shots, f.bounces, f.z - main.play.course.height(f.x, f.y), main.play.distance_to_hole()])
		shots += 1
	return shots >= 70
