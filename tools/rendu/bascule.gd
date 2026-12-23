extends SceneTree
## Bascule arbre 3D -> image lointaine, à la taille réelle à l'écran (outil de développement) : chaque modèle
## vu juste avant et juste après sa distance de bascule, avec la caméra du jeu (52°, écran de 1080 x 2340), à
## plusieurs hauteurs de regard et plusieurs côtés. Les deux images voisines doivent être identiques.
## xvfb-run godot --path . --script res://tools/rendu/bascule.gd -- prefixe

const ELEV := [3.0, 12.0, 25.0, 45.0]
const AZ := [0.0, 50.0, 115.0]

var frames := 0
var args: PackedStringArray
var cam := Camera3D.new()
var holder := Node3D.new()
var shots: Array = [] ## [modèle, distance, élévation, azimut, nom]
var k := 0
var sv := SubViewport.new()


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	sv.size = Vector2i(1080, 2340)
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
	cam.far = 2000.0
	for mi in TreeModels.toon_models().size():
		var md: TreeModels.Model = TreeModels.get_model(mi, true)
		for e in ELEV:
			for a in AZ:
				for d in [md.lod1 - 0.2, md.lod1 + 0.2]:
					shots.append([mi, d, e, a, "%d_%s_e%02d_a%03d_%s" % [mi, md.name, e, a, "3d" if d < md.lod1 else "img"]])


func _show(mi: int) -> void:
	for c in holder.get_children():
		c.free()
	var md: TreeModels.Model = TreeModels.get_model(mi, true)
	var t := Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * (12.0 / md.height if mi != TreeModels.BUISSON else 1.6)), Vector3.ZERO)
	for m: Mesh in [md.mesh, md.mid]:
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
	var f := Forest.new()
	f._toon = true
	var node := f._image_node([[t, mi, 1.0]])
	node.visibility_range_begin = 0.0
	holder.add_child(node)


func _process(_delta: float) -> bool:
	frames += 1
	if frames < 3:
		return false
	var step := (frames - 3) % 4
	if step == 0:
		if k >= shots.size():
			return true
		var s: Array = shots[k]
		_show(s[0])
		var el := deg_to_rad(s[2])
		var az := deg_to_rad(s[3])
		var dir := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
		var c := Vector3(0, 5.0, 0)
		cam.look_at_from_position(dir * float(s[1]), c, Vector3.UP) # distance au pied = celle des shaders
	if step == 3:
		var img := sv.get_texture().get_image()
		# Seulement le centre (l'arbre)
		img = img.get_region(Rect2i(440, 1020, 200, 300))
		img.save_png("%s_%s.png" % [args[0], shots[k][4]])
		k += 1
	return false
