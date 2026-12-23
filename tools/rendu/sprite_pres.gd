extends SceneTree
## Un arbre en image lisse vu de près (outil de développement) : rendu normal puis couleur, normale, occlusion.
## xvfb-run godot --path . --script res://tools/rendu/sprite_pres.gd -- prefixe [modèle] [distance]
var frames := 0
var sv := SubViewport.new()
var cam := Camera3D.new()
var args: PackedStringArray
var k := 0

func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	sv.size = Vector2i(720, 1280)
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.95)
	sv.add_child(env)
	sv.add_child(cam)
	cam.fov = 52.0
	var mi := int(args[1]) if args.size() > 1 else 0
	var d := float(args[2]) if args.size() > 2 else 18.0
	var md: TreeModels.Model = TreeModels.get_model(mi, true)
	var s := 12.0 / md.height
	var f := Forest.new()
	f._toon = true
	sv.add_child(f._sprite_node([[Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3.ZERO), mi, 1.0, 0.0]]))
	cam.look_at_from_position(Vector3(0, 3.0, d), Vector3(0, 7.0, 0), Vector3.UP)

func _process(_d: float) -> bool:
	frames += 1
	if frames % 4 == 0:
		sv.get_texture().get_image().save_png("%s_%d.png" % [args[0], k])
		k += 1
		if k > 3:
			return true
		TreeModels.sprite_material().set_shader_parameter("voir", k)
	return false
