extends SceneTree
## Bascules de modèle des arbres (outil de développement) : la caméra recule pas à pas face à un arbre du
## trou, en plongée de 34°, et enregistre une image juste avant et juste après chaque distance de bascule.
## godot --path . --script res://tools/rendu/lod.gd -- prefixe trou indice_arbre [haute]

var main: Node
var frames := 0
var args: PackedStringArray
var shots: Array = [] ## [nom, distance]
var k := 0
var foot := Vector3.ZERO
var dir := Vector3.ZERO


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	root.size = Vector2i(540, 1080)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3 and args.size() > 3 and args[3] == "haute":
		main.ui.render_quality = 1
		TreeModels.set_detail(TreeModels.DETAIL_HAUTE)
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(args[1]) - 1)
		main.world.skip_flyover()
	if frames == 8:
		main.world.set_process(false)
		main.world.golfer.visible = false
		var c: Course = main.world.course
		# Premier conifère (genre 0) à partir de l'indice donné
		var ti := int(args[2])
		while int(c.map.trees()[ti][2]) != 0:
			ti += 1
		var t: Array = c.map.trees()[ti]
		foot = Vector3(t[0], c.height(t[0], t[1]), t[1])
		# On recule vers le départ (dégagé en général)
		dir = (Vector3(c.green_cx, 0, c.green_cy) - Vector3(foot.x, 0, foot.z)).normalized()
		var md: TreeModels.Model = TreeModels.get_model(0, true)
		for d in [md.lod0 * 0.7, md.lod0 * 0.85, md.lod0 - 0.5, md.lod0 + 0.5, md.lod0 * 1.1, md.lod1 - 0.5, md.lod1 + 0.5]:
			shots.append(d)
		print("arbre ", foot, " bascules ", md.lod0, " ", md.lod1)
	if frames < 12:
		return false
	var step := (frames - 12) % 6
	if step == 0:
		if k >= shots.size():
			return true
		var d: float = shots[k]
		# En plongée de 34° (au-dessus des arbres voisins), à d mètres du pied en 3D
		var p := foot + dir * d * cos(0.6) + Vector3(0, d * sin(0.6), 0)
		var cam: Camera3D = main.world.camera
		cam.fov = rad_to_deg(2.0 * atan(14.0 / d))
		cam.look_at_from_position(p, foot + Vector3(0, 6, 0))
	if step == 5:
		main.ui.viewport.get_texture().get_image().save_png("%s_%d_%03dm.png" % [args[0], k, int(shots[k])])
		k += 1
	return false
