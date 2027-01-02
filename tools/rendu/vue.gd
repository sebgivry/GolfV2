extends SceneTree
## Capture d'une vue libre du trou (outil de développement) :
## godot --path . --script res://tools/rendu/vue.gd -- sortie.png trou "cx,cy,cz" "lx,ly,lz" [fov] [haut|3d]
## haut : vue du dessus du jeu (le reste est ignoré).

var main: Node
var frames := 0
var args: PackedStringArray


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	root.size = Vector2i(540, 1080)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.parcours(OS.get_environment("PARCOURS"))
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(args[1]) - 1)
		main.world.skip_flyover()
		if args.size() > 5 and args[5] == "haut":
			main._set_view(false)
	if frames > 8 and not (args.size() > 5 and args[5] == "haut"):
		main.world.set_process(false)
		var cam: Camera3D = main.world.camera
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = float(args[4]) if args.size() > 4 else 52.0
		cam.look_at_from_position(_v(args[2]), _v(args[3]))
	if frames == 40:
		main.ui.viewport.get_texture().get_image().save_png(args[0])
		print("capture ", args[0])
		return true
	return false
