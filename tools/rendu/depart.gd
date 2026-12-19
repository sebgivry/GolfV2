extends SceneTree
## Captures du départ d'un trou, pour comparer avant / après (outil de développement) :
## godot --path . --script res://tools/rendu/depart.gd -- prefixe trou [largeur]
## Vues : adresse (celle du joueur), élan (caméra reculée), puis deux vues libres des abords.

const VUES := [["adresse"], ["elan"],
	["abords", Vector3(-7.5, 3.0, -9.0), Vector3(1.5, 0.2, 6.0)],
	["cote", Vector3(8.0, 2.2, -6.0), Vector3(-3.0, 0.3, 5.0)]]
const PAR_VUE := 60

var main: Node
var frames := 0
var args: PackedStringArray


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	var w := int(args[2]) if args.size() > 2 else 1080
	root.size = Vector2i(w, w * 2)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(args[1]) - 1)
		main.world.skip_flyover()
	if frames == 10:
		# 3D à la résolution d'un téléphone (1080 de large), même si la fenêtre est plus petite
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	var k := frames - 20
	if k < 0:
		return false
	var idx := k / PAR_VUE
	var f := k % PAR_VUE
	if idx >= VUES.size():
		return true
	var v: Array = VUES[idx]
	if f == 0:
		# main.gd remet la vue d'élan à zéro à chaque image : on l'arrête pendant les captures
		main.set_process(false)
		main.world.swing_view = v[0] == "elan"
		main.world.set_process(v.size() == 1)
	if v.size() > 1:
		var c: Course = main.play.course
		var z := c.height(c.tee_x, c.tee_y)
		var cam: Camera3D = main.world.camera
		cam.fov = 60.0
		cam.look_at_from_position(v[1] + Vector3(c.tee_x, z, c.tee_y), v[2] + Vector3(c.tee_x, z, c.tee_y))
	if f == PAR_VUE - 1:
		var path := "%s_%s.png" % [args[0], v[0]]
		main.ui.viewport.get_texture().get_image().save_png(path)
		print("capture ", path)
	return false
