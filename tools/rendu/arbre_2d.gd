extends SceneTree
## Essai « arbres proches en image » (outil de développement) : un même arbre en 3D et en image 2D, de près,
## en tournant autour et d'en haut. Images d'essai : tools/rendu/imposteurs.gd (MAILLAGE=pres CASE=1024),
## assemblées en une rangée par tools/rendu/imposteurs_atlas.py.
## xvfb-run godot --path . --script res://tools/rendu/arbre_2d.gd -- prefixe modele dossier_atlas

const VUES := [ ## [distance, azimut (°), hauteur de regard (°), nom]
	[15.0, 0.0, 8.0, "15m_face"], [15.0, 22.0, 8.0, "15m_22deg"], [15.0, 45.0, 8.0, "15m_45deg"],
	[40.0, 0.0, 8.0, "40m"], [30.0, 0.0, 80.0, "dessus"],
]

var frames := 0
var args: PackedStringArray
var cam := Camera3D.new()
var holder := Node3D.new()
var shots: Array = []
var k := 0
var sv := SubViewport.new()


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	sv.size = Vector2i(540, 720)
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.95)
	sv.add_child(env)
	sv.add_child(holder)
	sv.add_child(cam)
	cam.current = true
	cam.fov = 52.0
	cam.far = 1000.0
	var modes := ["3d"] if args.size() < 3 else ["3d", "2d"]
	for v in VUES:
		for mode in modes:
			shots.append([v, mode])


func _show(mode: String) -> void:
	for c in holder.get_children():
		c.free()
	var mi := int(args[1])
	var md: TreeModels.Model = TreeModels.get_model(mi, true)
	var t := Transform3D(Basis(Vector3.UP, 0.6).scaled(Vector3.ONE * (12.0 / md.height)), Vector3.ZERO)
	if mode == "3d":
		for m: Mesh in [md.mesh, md.cartes]:
			if m == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = m
			mm.instance_count = 1
			mm.set_instance_transform(0, t)
			mm.set_instance_custom_data(0, Color(1, 1, 1))
			var inst := MultiMeshInstance3D.new()
			inst.multimesh = mm
			holder.add_child(inst)
		return
	var dir := args[2]
	var cadres: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/arbres_images.json"))
	var cd: Array = cadres[md.name]
	var f := Forest.new()
	f._toon = true
	var node := f._image_node([[t, mi, 1.0]])
	var mat := TreeModels.image_material().duplicate() as ShaderMaterial
	var tex := func(p: String) -> Texture2D:
		var im := Image.load_from_file(p)
		im.generate_mipmaps()
		return ImageTexture.create_from_image(im)
	mat.set_shader_parameter("atlas", tex.call(dir + "/arbres_images.png"))
	mat.set_shader_parameter("atlas_n", tex.call(dir + "/arbres_images_n.png"))
	mat.set_shader_parameter("modeles", 1.0)
	mat.set_shader_parameter("lod_arbre", 0.0)
	mat.set_shader_parameter("lod_buisson", 0.0)
	mat.set_shader_parameter("buisson", -10.0)
	node.material_override = mat
	node.visibility_range_begin = 0.0
	# Une seule rangée : modèle 0 ; cadre de l'image proche
	var sxz := t.basis.x.length()
	var sy := t.basis.y.length()
	var h := float(cd[0]) * sy
	node.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(cd[1] * sxz, cd[1] * sy, cd[2] * sxz)), t.origin + Vector3(0, h, 0)))
	node.multimesh.set_instance_custom_data(0, Color(0.6, 0.0, h, 1.0))
	holder.add_child(node)


func _process(_delta: float) -> bool:
	frames += 1
	if frames < 3:
		return false
	var step := (frames - 3) % 5
	if step == 0:
		if k >= shots.size():
			return true
		var s: Array = shots[k]
		_show(s[1])
		var v: Array = s[0]
		var az := deg_to_rad(v[1])
		var el := deg_to_rad(v[2])
		var c := Vector3(0, 5.5, 0)
		cam.look_at_from_position(c + Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el)) * v[0], c, Vector3.UP if v[2] < 70.0 else Vector3(0, 0, -1))
	if step == 4:
		var s: Array = shots[k]
		sv.get_texture().get_image().save_png("%s_%s_%s.png" % [args[0], s[0][3], s[1]])
		k += 1
	return false
