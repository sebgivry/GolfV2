extends SceneTree
## Plusieurs vues d'un trou en un seul lancement, pour comparer avant / après (outil de développement) :
## godot --path . --script res://tools/rendu/vues.gd -- prefixe trou vue [vue ...]
##   joueur:nom:x,y                         balle en (x, y), caméra du jeu à l'adresse
##   libre:nom:x,y,haut:x,y,haut[:champ]    œil et point regardé, hauteurs au-dessus du sol affiché
## (x, y) : repère du trou. Image 3D de 1080 de large, sans l'interface.

const PAR_VUE := 60

var main: Node
var frames := 0
var args: PackedStringArray


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	root.size = Vector2i(1080, 2160)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _pt(s: String) -> Vector3:
	var p := s.split(",")
	var x := float(p[0])
	var y := float(p[1])
	return Vector3(x, main.world.vis_height(x, y) + float(p[2]), y)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.parcours(OS.get_environment("PARCOURS"))
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(args[1]) - 1)
		main.world.skip_flyover()
	if frames == 10:
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	var k := frames - 20
	if k < 0:
		return false
	var idx := k / PAR_VUE + 2
	var f := k % PAR_VUE
	if idx >= args.size():
		return true
	var v := args[idx].split(":")
	if v[0] == "joueur":
		if f == 0:
			main.world.set_process(true)
			var xy := v[2].split(",")
			main.play.x = float(xy[0])
			main.play.y = float(xy[1])
			main._prepare_next_shot()
			main.world.skip_flyover()
	else:
		main._force_render = 3
		main.world.set_process(false)
		main.world.golfer.visible = false
		var cam: Camera3D = main.world.camera
		cam.fov = float(v[4]) if v.size() > 4 else 52.0
		cam.look_at_from_position(_pt(v[2]), _pt(v[3]))
	if f == PAR_VUE - 1:
		var path := "%s_%s.png" % [args[0], v[1]]
		main.ui.viewport.get_texture().get_image().save_png(path)
		print("capture ", path)
	return false
