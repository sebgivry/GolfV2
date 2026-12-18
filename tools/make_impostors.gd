extends SceneTree
## Précalcule les images des arbres lointains : assets/arbres/lointains.png.
## Chaque case est un arbre modèle construit et éclairé exactement comme dans le jeu (game/world/forest.gd,
## foliage.gdshader), vu de côté, le soleil derrière l'épaule gauche (comme le joueur qui regarde le trou).
##   VK_ICD_FILENAMES=... xvfb-run godot --path . --script res://tools/make_impostors.gd
## 4 colonnes (pin, chêne, frêne, tremble : rangées de l'atlas des bouquets) × 2 variantes.

const TILE := 512
var vp := SubViewport.new()
var cam := Camera3D.new()
var holder := Node3D.new()
var frames := 0
var cell := 0
var out := Image.create(TILE * 4, TILE * 2, false, Image.FORMAT_RGBA8)


func _initialize() -> void:
	vp.size = Vector2i(TILE, TILE)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#9fb6cf")
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = Forest.IMP_FRAME
	cam.near = 1.0
	cam.far = 200.0
	vp.add_child(cam)
	vp.add_child(holder)
	# Le joueur regarde vers +z (le soleil vient de -x, -z) : la caméra regarde l'arbre vers +z
	cam.look_at_from_position(Vector3(0, Forest.IMP_FRAME * 0.5 - Forest.IMP_FOOT, -60), Vector3(0, Forest.IMP_FRAME * 0.5 - Forest.IMP_FOOT, 0))
	cam.current = true
	_place()


func _place() -> void:
	for n in holder.get_children():
		n.queue_free()
	var row := cell % 4
	var variant := cell / 4
	var leaf := ShaderMaterial.new()
	leaf.shader = load("res://game/world/foliage.gdshader")
	leaf.set_shader_parameter("atlas", load("res://assets/arbres/feuillage.png"))
	leaf.set_shader_parameter("atlas_n", load("res://assets/arbres/feuillage_n.png"))
	leaf.set_shader_parameter("lod0", 1.0e5)
	leaf.set_shader_parameter("lod1", 1.0e5 + 1.0)
	var bark := ShaderMaterial.new()
	bark.shader = load("res://game/world/bark.gdshader")
	bark.set_shader_parameter("detail", load("res://assets/sol/detail.png"))
	var core := ShaderMaterial.new()
	core.shader = load("res://game/world/crown.gdshader")
	core.set_shader_parameter("detail", load("res://assets/sol/detail.png"))
	var kind: int = [0, 1, 2, 3][row]
	var r := Forest.IMP_R_PINE if row == Forest.ROW_PINE else Forest.IMP_R
	holder.add_child(Forest.single(kind, Forest.IMP_H, r, 0.21 + 0.47 * variant, leaf, bark, core))


func _process(_d: float) -> bool:
	frames += 1
	if frames % 12 == 0:
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		out.blit_rect(img, Rect2i(0, 0, TILE, TILE), Vector2i((cell % 4) * TILE, (cell / 4) * TILE))
		cell += 1
		if cell >= 8:
			_finish()
			return true
		_place()
	return false


func _finish() -> void:
	# Les bords à demi couverts gardent la couleur de l'arbre (pas de liseré sombre une fois réduits)
	out.fix_alpha_edges()
	out.save_png("res://assets/arbres/lointains.png")
	print("ok lointains.png")
