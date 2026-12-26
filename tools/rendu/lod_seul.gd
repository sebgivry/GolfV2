extends SceneTree
## Un arbre seul, vu juste avant et juste après chaque bascule de modèle (outil de développement) :
## godot --path . --script res://tools/rendu/lod_seul.gd -- prefixe [haute]
## Pour chaque modèle stylisé : une rangée d'images (près, juste avant/après la bascule près -> moyen,
## juste avant/après la bascule moyen -> loin). Un saut visible entre deux images voisines = une bascule qui se voit.

var frames := 0
var args: PackedStringArray
var cam := Camera3D.new()
var shots: Array = [] ## [modèle, distance, nom]
var k := 0
var holder := Node3D.new()


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	if args.size() > 1 and args[1] == "haute":
		TreeModels.set_detail(TreeModels.DETAIL_HAUTE)
	root.size = Vector2i(256, 384)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.95)
	root.add_child(env)
	root.add_child(holder)
	root.add_child(cam)
	cam.current = true
	for mi in TreeModels.toon_models().size():
		var md: TreeModels.Model = TreeModels.get_model(mi, true)
		for d in [md.lod0 * 0.5, md.lod0 - 0.3, md.lod0 + 0.3, md.lod1 - 0.3, md.lod1 + 0.3]:
			shots.append([mi, d, "%d_%s_%05.1f" % [mi, md.name, d]])


func _show(mi: int) -> void:
	for c in holder.get_children():
		c.free()
	var md: TreeModels.Model = TreeModels.get_model(mi, true)
	var t := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (12.0 / md.height)), Vector3.ZERO)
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
	# Loin : le maillage léger, comme dans forest.gd (_far_mesh)
	var f := Forest.new()
	f._toon = true
	holder.add_child(f._image_node([[t, mi, 1.0]]))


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
		var d: float = s[1]
		var foot := Vector3.ZERO
		var dir := Vector3(0, sin(0.25), cos(0.25))
		cam.fov = rad_to_deg(2.0 * atan(8.0 / d))
		cam.far = 1000.0
		cam.look_at_from_position(foot + dir * d, foot + Vector3(0, 6, 0))
	if step == 3:
		root.get_texture().get_image().save_png("%s_%s.png" % [args[0], shots[k][2]])
		k += 1
	return false
