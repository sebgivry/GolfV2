class_name Flore
extends RefCounted
## Petite flore du style dessin : touffes d'herbe, fleurs, fougères, champignons, feuilles mortes, souches, et les
## ourlets d'herbe au bord du green, des fosses et de l'allée. Modèles : tools/blender/flore.py ; places calculées
## d'avance par tools/blender/semer_flore.gd (data/longchamp/trou_NN_flore.bin), donc rien à chercher au chargement.
## Purement visuel : la physique de la balle ne la connaît pas, et les plantes s'écartent de la balle.

const FICHIER := "res://assets/parcours/objets/flore.glb"
const PLACES := "res://data/%s/trou_%02d_flore.bin"
const ZONE := 50.0

const BETES := ["canard", "papillon", "oiseau"] ## elles bougent : vie.gdshader

static var _mat: ShaderMaterial


static func build(c: Course, parent: Node3D, terrain_mat: ShaderMaterial) -> void:
	if c.map == null:
		return
	var path := PLACES % [c.map.course_name, c.hole_number]
	if not FileAccess.file_exists(path) or not ResourceLoader.exists(FICHIER):
		return
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var zones: Dictionary = f.get_var()
	f.close()
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://game/world/flore.gdshader")
	for k: String in ["baked_light", "baked_origin", "baked_size", "use_baked", "detail"]:
		_mat.set_shader_parameter(k, terrain_mat.get_shader_parameter(k))
	_mat.set_shader_parameter("portee", TreeModels.flore_reach())
	var scene := (load(FICHIER) as PackedScene).instantiate()
	for nom: String in zones:
		var src := scene.get_node_or_null(nom) as MeshInstance3D
		if src == null:
			continue
		var mat := _mat
		if BETES.has(nom):
			mat = ShaderMaterial.new()
			mat.shader = preload("res://game/world/vie.gdshader")
			mat.set_shader_parameter("genre", BETES.find(nom))
		for z in zones[nom]:
			var a := _hors_tertre(zones[nom][z], c)
			if a.is_empty():
				continue
			var mi := _zone(src.mesh, a)
			mi.material_override = mat
			if mat != _mat:
				mi.multimesh.custom_aabb = mi.multimesh.custom_aabb.grow(70.0 if nom == "oiseau" else 3.0)
			parent.add_child(mi)
	scene.free()


## Un tertre ajouté (bleus, avancés) est tondu : pas de plantes dessus.
static func _hors_tertre(a: PackedFloat32Array, c: Course) -> PackedFloat32Array:
	if c.tee_x == 0.0 and c.tee_y == 0.0:
		return a
	var out := PackedFloat32Array()
	for s in range(0, a.size() - 7, 8):
		if absf(a[s] - c.tee_x) > 5.5 or absf(a[s + 2] - c.tee_y) > 7.5:
			out.append_array(a.slice(s, s + 8))
	return out


static func _zone(mesh: Mesh, a: PackedFloat32Array) -> MultiMeshInstance3D:
	var n := a.size() / 8
	var buf := PackedFloat32Array()
	buf.resize(n * 16)
	var lo := Vector3(a[0], a[1], a[2])
	var hi := lo
	var fin := 0.0
	for i in n:
		var s := i * 8
		var d := i * 16
		var co := cos(a[s + 3]) * a[s + 4]
		var si := sin(a[s + 3]) * a[s + 4]
		buf[d] = co
		buf[d + 2] = si
		buf[d + 3] = a[s]
		buf[d + 5] = a[s + 4]
		buf[d + 7] = a[s + 1]
		buf[d + 8] = -si
		buf[d + 10] = co
		buf[d + 11] = a[s + 2]
		buf[d + 12] = a[s + 5]
		buf[d + 13] = a[s + 6]
		buf[d + 14] = a[s + 7]
		var p := Vector3(a[s], a[s + 1], a[s + 2])
		lo = lo.min(p)
		hi = hi.max(p)
		fin = maxf(fin, a[s + 5])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = buf
	mm.custom_aabb = AABB(lo, hi - lo).grow(1.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = fin * TreeModels.flore_reach() + (hi - lo).length() * 0.5 + 25.0
	return mi


## La balle arrêtée : les plantes autour s'effacent, elle reste toujours visible.
static func degager(balle: Vector3) -> void:
	if _mat != null:
		_mat.set_shader_parameter("balle", balle)
