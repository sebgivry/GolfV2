extends SceneTree
## Images des arbres stylisés vus de loin (outil de développement) : pour chaque modèle, son maillage moyen
## vu de 8 côtés à 2 hauteurs de regard (5° et 40°), plus une vue d'en haut ; en 3 passes (couleur sans
## lumière, normale, occlusion). Le jeu les rallume comme le vrai arbre (game/world/tree_image.gdshader).
## xvfb-run godot --path . --script res://tools/rendu/imposteurs.gd -- dossier_sortie
## puis : python3 tools/rendu/imposteurs_atlas.py dossier_sortie (assemble assets/parcours/objets/arbres_images*.png)

var CELL := 384 ## rendu (réduit à la moitié à l'assemblage) ; CASE=n dans l'environnement pour un autre côté
const AZ := 8
const ELEV := [5.0, 40.0]

var frames := 0
var out := "/tmp/imp"
var cam := Camera3D.new()
var holder := Node3D.new()
var shots: Array = [] ## [modèle, passe, vue (0..16)]
var k := 0
var cadres := {}
var sv := SubViewport.new()


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	# MODELE=n : un seul modèle ; MAILLAGE=pres : le maillage proche au lieu du moyen (essai « arbres proches en image »)
	if OS.get_environment("CASE") != "":
		CELL = int(OS.get_environment("CASE"))
	# Une vue à part, de la taille d'une case (la fenêtre du jeu est étirée)
	sv.size = Vector2i(CELL, CELL)
	sv.transparent_bg = true
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	sv.add_child(env)
	sv.add_child(holder)
	sv.add_child(cam)
	cam.current = true
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.5
	cam.far = 400.0
	for mi in TreeModels.toon_models().size():
		if OS.get_environment("MODELE") != "" and mi != int(OS.get_environment("MODELE")):
			continue
		for passe in [1, 2, 3]:
			for v in AZ * ELEV.size() + 1:
				shots.append([mi, passe, v])


## Cadre d'un modèle (repère du modèle) : centre en hauteur, côté du carré vu de côté, côté vu d'en haut.
static func cadre(md: TreeModels.Model) -> Array:
	var box: AABB = md.cartes.custom_aabb if md.cartes != null else _maillage(md).get_aabb()
	if md.cartes != null and md.mesh != null:
		box = box.merge(md.mesh.get_aabb())
	var r := 0.0
	for x in [box.position.x, box.end.x]:
		for z in [box.position.z, box.end.z]:
			r = maxf(r, Vector2(x, z).length())
	var h := box.end.y - box.position.y
	var cy := box.position.y + h * 0.5
	return [cy, sqrt(h * h + 4.0 * r * r) * 1.02, 2.0 * r * 1.04]


static func _maillage(md: TreeModels.Model) -> Mesh:
	if md.cartes != null:
		return md.mesh # feuillage en 2D : le bois (les bouquets sont ajoutés à part)
	return md.mesh if OS.get_environment("MAILLAGE") == "pres" else md.mid


func _show(mi: int, passe: int) -> void:
	for c in holder.get_children():
		c.free()
	var md: TreeModels.Model = TreeModels.get_model(mi, true)
	for m: Mesh in [_maillage(md), md.cartes]:
		if m == null:
			continue
		var mat := (m.surface_get_material(0) as ShaderMaterial).duplicate() as ShaderMaterial
		mat.set_shader_parameter("lod0", 0.0)
		mat.set_shader_parameter("lod1", 1.0e6)
		mat.set_shader_parameter("sortie", passe)
		# Une instance de MultiMesh, comme dans le jeu (la teinte de l'instance vaut 1 : appliquée au jeu)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = m
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		mm.set_instance_custom_data(0, Color(1, 1, 1, 1))
		mm.custom_aabb = m.custom_aabb if m.custom_aabb.size != Vector3.ZERO else m.get_aabb()
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = mat
		holder.add_child(inst)


func _process(_delta: float) -> bool:
	frames += 1
	if frames < 3:
		return false
	var step := (frames - 3) % 4
	if step == 0:
		if k >= shots.size():
			var f := FileAccess.open(out + "/cadres.json", FileAccess.WRITE)
			f.store_string(JSON.stringify(cadres, "\t"))
			return true
		var s: Array = shots[k]
		var md: TreeModels.Model = TreeModels.get_model(s[0], true)
		var cd := cadre(md)
		cadres[md.name] = cd
		_show(s[0], s[1])
		var c := Vector3(0, cd[0], 0)
		var v: int = s[2]
		if v < AZ * ELEV.size():
			var az := TAU * float(v % AZ) / AZ
			var el := deg_to_rad(ELEV[v / AZ])
			var dir := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
			cam.size = cd[1]
			cam.look_at_from_position(c + dir * 150.0, c, Vector3.UP)
		else:
			cam.size = cd[2]
			cam.look_at_from_position(c + Vector3.UP * 150.0, c, Vector3(0, 0, -1))
	if step == 3:
		var s: Array = shots[k]
		sv.get_texture().get_image().save_png("%s/m%d_p%d_v%02d.png" % [out, s[0], s[1], s[2]])
		k += 1
	return false
