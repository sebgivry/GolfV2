extends SceneTree
## Planche du golfeur avec chaque bâton (outil de développement) : fond neutre, deux vues
## (de face et dans la ligne de jeu), à l'adresse, au sommet et à l'impact.
## xvfb-run godot --path . --script res://tools/golfeur2/batons.gd -- sortie.png [bâtons] [temps]
## bâtons : indices de Clubs.LIST séparés par des virgules (défaut 1,5,8,13,0)

var out := "/tmp/batons.png"
var clubs := [1, 5, 8, 13, 0]
var poses := ["adresse", "sommet", "impact"]
var g: GolferBody
var cam := Camera3D.new()
var vp := SubViewport.new()
var ball := MeshInstance3D.new()
var frames := 0
var zoom := false ## 3e argument « mains » : gros plan sur la prise
var zoom_d := 1.3
var step := 0
var wait := 0
var shots: Array[Image] = []
const W := 360
const H := 480


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		clubs = Array(args[1].split(",")).map(func(s): return int(s))
	if args.size() > 2:
		zoom = args[2].begins_with("mains")
		if args[2] == "mains2":
			zoom_d = 0.55
	root.size = Vector2i(W, H)
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#9fc3d8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.6
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.1
	vp.add_child(sun)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	floor_m.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#5d9a3c")
	floor_m.material_override = fm
	vp.add_child(floor_m)
	# grille : traits tous les 10 cm pour lire les écarts
	for i in range(-20, 21):
		for axis in 2:
			var l := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(4.0, 0.001, 0.004) if axis == 0 else Vector3(0.004, 0.001, 4.0)
			l.mesh = b
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(1, 1, 1, 0.5 if i % 5 == 0 else 0.18)
			lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			l.material_override = lm
			l.position = Vector3(0, 0.002, i * 0.1) if axis == 0 else Vector3(i * 0.1, 0.002, 0)
			vp.add_child(l)
	var sm := SphereMesh.new()
	sm.radius = 0.0214
	sm.height = 0.0428
	ball.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color.WHITE
	bm.emission_enabled = true
	bm.emission = Color(0.4, 0.4, 0.4)
	ball.material_override = bm
	ball.position = Vector3(0, 0.0214, 0)
	vp.add_child(ball)
	g = GolferBody.new()
	vp.add_child(g)
	vp.add_child(cam)
	cam.fov = 30.0
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames < 5:
		return false
	var n := clubs.size() * poses.size() * 2
	if step >= n:
		_save()
		return true
	var ci: int = clubs[step / (poses.size() * 2)]
	var pi: int = (step / 2) % poses.size()
	var view := step % 2
	if wait == 0:
		g.set_process(false)
		g.set_club(ci)
		g.place(Vector3.ZERO, -PI / 2.0) # cible vers -Z du monde
		g._swing_t = -1.0
		g._at_address = false
		g.address()
		if pi > 0:
			var t: float = GolferBody.T_TOP if pi == 1 else GolferBody.T_IMPACT
			g._k = 1.0
			if ci == 0: # le fer droit ne fait qu'un petit geste (comme dans le jeu) : montée courte, frappe à l'adresse
				t = GolferBody.T_TOP * sqrt(0.3) if pi == 1 else 0.0
			g._swing_t = t
			g.pose_at(t)
			g._update_position()
		var mid := Vector3(g.position.x * 0.5, 0.0, 0.0)
		if view == 0: # de face : devant le golfeur, au-delà de la balle
			cam.position = mid + Vector3(5.0, 1.1, 0.0)
		else: # dans la ligne de jeu : derrière la balle, on regarde vers la cible
			cam.position = mid + Vector3(0.0, 1.1, 5.0)
		cam.look_at(mid + Vector3(0, 0.95, 0), Vector3.UP)
		if zoom: # gros plan sur les mains
			var hands: Vector3 = g._skel.global_transform * g._skel.get_bone_global_pose(g._hand_bone).origin
			cam.position = hands + (cam.position - hands).normalized() * zoom_d
			cam.look_at(hands + Vector3(0, -0.1, 0), Vector3.UP)
	wait += 1
	if wait < 4:
		return false
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)
	wait = 0
	step += 1
	return false


func _save() -> void:
	var cols := poses.size() * 2
	var rows := clubs.size()
	var sheet := Image.create(W * cols, H * rows, false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, W, H), Vector2i((i % cols) * W, (i / cols) * H))
	sheet.save_png(out)
	print("planche ", out)
