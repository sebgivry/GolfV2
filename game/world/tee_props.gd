class_name TeeProps
extends RefCounted
## Objets du départ d'un trou : bornes, panneau, banc, lave-balles, massifs de fleurs, roches. Modelés et
## disposés dans Blender (tools/blender/objets_depart.py), un fichier par trou. Purement visuel : la balle
## ne les touche pas. Tout est fondu en un seul maillage (un seul appel de dessin), posé sur le relief.

const FICHIER := "res://assets/parcours/objets/depart_%02d.glb"
## Objets étalés au sol : chaque sommet suit le relief (les autres restent droits, posés d'un bloc)
const SOUPLES := ["massif", "roches"]
## Objets rigides qui s'inclinent avec la pente du sol
const PENCHES := ["voiturette", "cloture"]


## Pose les objets du trou sous parent. Renvoie faux si le trou n'en a pas.
static func build(c: Course, ground: Terrain, parent: Node3D, terrain_mat: ShaderMaterial) -> bool:
	var path := FICHIER % c.hole_number
	if c.map == null or not ResourceLoader.exists(path):
		return false
	var scene := (load(path) as PackedScene).instantiate()
	var origin := Vector3.ZERO # les objets entourent le tertre blanc, même si on joue d'un autre
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var uv := PackedVector2Array() ## place dans le grain
	var uv2 := PackedVector2Array() ## x : matière ; y = 1 : ombre portée cuite dans le sol, l'objet lui-même reste au soleil
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var b := mi.transform.basis
		var at := mi.position + origin
		at.y = ground.vis_height(at.x, at.z)
		var nom := String(mi.name)
		if PENCHES.any(func(s: String) -> bool: return nom.begins_with(s)):
			var e := 0.9
			var up := Vector3(ground.vis_height(at.x - e, at.z) - ground.vis_height(at.x + e, at.z), 2.0 * e,
				ground.vis_height(at.x, at.z - e) - ground.vis_height(at.x, at.z + e)).normalized()
			b = Basis(Quaternion(Vector3.UP, up)) * b
		var souple := SOUPLES.any(func(s: String) -> bool: return nom.begins_with(s))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var base := verts.size()
			var sv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var sn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var sm: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
			for i in sv.size():
				var p := b * sv[i] + at
				if souple:
					p.y += ground.vis_height(p.x, p.z) - at.y
				verts.append(p)
				norms.append((b * sn[i]).normalized())
				uv2.append(Vector2(sm[i].x, 1.0 if nom == "voiturette" else 0.0))
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
			cols.append_array(a[Mesh.ARRAY_COLOR])
			for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
				idx.append(base + i)
		if nom == "panneau":
			_texte(parent, Transform3D(b, at), c)
	scene.free()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/tee_props.gdshader")
	mat.set_shader_parameter("grain", load("res://assets/parcours/objets/grain_objets.png"))
	for k in ["baked_light", "baked_origin", "baked_size"]:
		mat.set_shader_parameter(k, terrain_mat.get_shader_parameter(k))
	mat.set_shader_parameter("use_baked", terrain_mat.get_shader_parameter("use_baked"))
	var out := MeshInstance3D.new()
	out.name = "ObjetsDepart"
	out.mesh = mesh
	out.material_override = mat
	out.layers = 1 | 2 # couche 2 : projette l'ombre du soleil (comme le golfeur et le drapeau)
	out.visibility_range_end = 220.0
	parent.add_child(out)
	return true


## Le texte du panneau : numéro, normale et longueur du trou (départs blancs).
static func _texte(parent: Node3D, t: Transform3D, c: Course) -> void:
	var lignes := [
		[str(c.hole_number), preload("res://assets/police/BarlowCondensed-ExtraBoldItalic.ttf"), 250, Vector3(-0.28, 1.03, 0.072), Color("#f7ecd0")],
		["NORMALE %d\n%d V" % [c.par, int(c.map.data.get("verges_blanc", 0))], preload("res://assets/police/BarlowCondensed-BoldItalic.ttf"), 54, Vector3(0.16, 1.03, 0.072), Color("#f5c64a")],
	]
	for l: Array in lignes:
		var lb := Label3D.new()
		lb.text = l[0]
		lb.font = l[1]
		lb.font_size = l[2]
		lb.modulate = l[4]
		lb.pixel_size = 0.0021
		lb.outline_size = 0
		lb.double_sided = false
		lb.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		lb.transform = t * Transform3D(Basis.IDENTITY, l[3])
		lb.visibility_range_end = 120.0
		parent.add_child(lb)
