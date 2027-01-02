extends SceneTree
## Enregistre le son du vrai jeu sur une suite de coups, la vue 3D éteinte (outil de développement) :
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 64x128 --fixed-fps 60 --write-movie /tmp/son/x.png --script res://tools/sons/ecoute.gd
## Le son est dans /tmp/son/x.wav (effacer les images). Écrit le début de chaque scène dans la sortie.

var SCENES := ["bois1", "fer", "sable", "poteau", "arbre", "eau", "putt"] ## ou la liste donnée après « -- »
const STRIKES := {"bois1": 1, "bois3": 2, "hybride": 4, "fer": 8, "cocheur": 11} ## frappe à plein élan : bâton
const FPS := 60.0

var main: Node
var frames := 0
var scene := -1
var t := 0 ## images depuis le début de la scène
var done_at := -1
var _short := false ## liste demandée : on coupe 2 s après la frappe, sans attendre la fin du vol


func _initialize() -> void:
	seed(7)
	if not OS.get_cmdline_user_args().is_empty():
		SCENES = Array(OS.get_cmdline_user_args())
		_short = true
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _find(surf: int) -> Vector2:
	var c: Course = main.play.course
	for r in range(6, 200, 2):
		for a in 36:
			var p := Vector2(c.hole_x, c.hole_y) + Vector2.from_angle(TAU * a / 36.0) * r
			if c.surface_at(p.x, p.y) == surf and c.surface_at(p.x + 1.0, p.y) == surf and c.surface_at(p.x - 1.0, p.y) == surf:
				return p
	return Vector2.INF


func _hole_dir() -> Vector2:
	var c: Course = main.play.course
	return Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y).normalized()


func _place(p: Vector2) -> void:
	main.play.x = p.x
	main.play.y = p.y
	main._prepare_next_shot()


func _shoot(club: int, power: float) -> void:
	main._set_club(club)
	main._update_controls()
	main._launch(int((Shot.UP_US - 1) * power), main._template_shot().down_time_us(), PackedInt32Array(), PackedInt32Array())


## Met la balle en vol à un endroit précis (pour viser à coup sûr l'eau, un arbre ou le poteau).
func _throw(p: Vector2, h: float, v: Vector3) -> void:
	var f: FlightSim = main.play.flight
	f.x = p.x
	f.y = p.y
	f.z = f.course.height(p.x, p.y) + h
	f.vx = v.x
	f.vy = v.y
	f.vz = v.z


func _setup(name: String) -> void:
	main.pin_seed = 0
	main._load_hole(1 if name == "eau" else 0)
	main.world.skip_flyover()
	var c: Course = main.play.course
	var hole := Vector2(c.hole_x, c.hole_y)
	match name:
		"bois3", "hybride", "fer", "cocheur": _place(hole + _hole_dir() * FlightSim.full_carry(STRIKES[name]))
		"sable": _place(_find(Course.Surface.SAND))
		"poteau": _place(hole + _hole_dir() * 24.0)
		"arbre", "eau": _place(hole + _hole_dir() * 130.0)
		"putt": _place(hole + _hole_dir() * 2.0)


func _fire(name: String) -> void:
	var c: Course = main.play.course
	var hole := Vector2(c.hole_x, c.hole_y)
	match name:
		"bois1", "bois3", "hybride", "fer", "cocheur": _shoot(STRIKES[name], 1.0)
		"arbre", "eau": _shoot(8, 1.0)
		"sable": _shoot(Clubs.LIST.size() - 1, 0.5)
		"poteau": _shoot(Clubs.LIST.size() - 1, 0.3)
		"putt":
			main._launch(900_000, main._template_shot().down_time_us(), PackedInt32Array(), PackedInt32Array())
			var to := Vector2(main.play.green.hole_x - main.play.putt.x, main.play.green.hole_y - main.play.putt.y).normalized()
			main.play.putt.vx = to.x * 1.9
			main.play.putt.vy = to.y * 1.9


func _redirect(name: String) -> void:
	var c: Course = main.play.course
	var hole := Vector2(c.hole_x, c.hole_y)
	match name:
		"poteau": _throw(hole + _hole_dir() * 1.5, 1.2, Vector3(-_hole_dir().x * 7.0, -_hole_dir().y * 7.0, -1.0))
		"eau": _throw(_find(Course.Surface.WATER), 14.0, Vector3(0, 0, -10.0))
		"arbre":
			var tr: TreeField = main.play.flight.trees
			var best := 0
			for i in tr.size():
				var d := Vector2(tr.tx[i] - c.center_x(tr.ty[i]), tr.ty[i] - c.length * 0.5).length()
				if d < Vector2(tr.tx[best] - c.center_x(tr.ty[best]), tr.ty[best] - c.length * 0.5).length():
					best = i
			# Droit sur le tronc, à travers les feuilles
			_throw(Vector2(tr.tx[best], tr.ty[best]) + Vector2(0, -tr.tr[best] - 3.0), tr.crown_base(best) + 0.5, Vector3(0, 28.0, 0.5))


func _process(_delta: float) -> bool:
	frames += 1
	main.ui.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	main.ui.visible = false
	if frames == 5:
		main.day_seed = 1
		main._close_menu()
	if frames < 10:
		return false
	if scene < 0 or (done_at >= 0 and t > done_at + 110):
		scene += 1
		if scene >= SCENES.size():
			return true
		t = 0
		done_at = -1
		_setup(SCENES[scene])
		print("SCENE %s %.3f" % [SCENES[scene], frames / FPS])
	t += 1
	if t == 60:
		_fire(SCENES[scene])
	if t == 60 + 150: # l'élan est fini, la balle est partie
		if main.play.flight != null and SCENES[scene] in ["poteau", "eau", "arbre"]:
			_redirect(SCENES[scene])
	if _short and STRIKES.has(SCENES[scene]) and t == 120:
		done_at = t
	if t > 215 and done_at < 0 and not main.is_rolling() and main._drop < 0.0:
		done_at = t
		var f: FlightSim = main.play.flight
		print("  fin %s : %s" % [SCENES[scene], ("rebonds %d arbres %d poteau %s eau %s" % [f.bounces, f.tree_hits, f.pin_hit, f.in_water]) if f else "coupe %s" % main.play.holed])
	return t > 60 * 25
