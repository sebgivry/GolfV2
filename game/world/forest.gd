class_name Forest
extends RefCounted
## Les arbres et arbustes du trou (mêmes positions, hauteurs et couronnes que la physique,
## core/tree_field.gd). Chaque arbre est un vrai modèle 3D allégé (game/world/tree_models.gd :
## bois + cartes de feuillage), mis à l'échelle de la couronne de la physique et tourné au hasard ;
## au loin, il devient son image vue du côté de la caméra (tree_far.gdshader). Les arbustes restent
## des bouquets pré-rendus (foliage.gdshader). Le tout est regroupé par zones de 100 m (une zone hors
## de l'écran n'est pas dessinée).

const ZONE := 100.0
const TOON_ZONE := 70.0 ## zones des arbres du style dessin (un appel de dessin par zone et par modèle)
const FAR_TOON_ZONE := 60.0 ## zones des arbres lointains du style dessin
## Atlas des bouquets d'arbustes (assets/arbres/feuillage.png) : une rangée par feuillage, 4 variantes
const ROW_OAK := 1
const ROW_ASPEN := 3
const TINTS := [Color(0.80, 0.92, 0.86), Color(1.0, 1.0, 1.0), Color(1.04, 1.04, 0.92), Color(0.88, 0.94, 0.86)]

var _clumps := {} ## zone (Vector2i) -> Array de [pos, taille, teinte (Color), décalage vers le centre, case + rotation]
var _near := {} ## Vector3i(zone x, zone y, modèle) -> Array de [Transform3D, teinte (Color)]
var _far := {} ## zone -> Array de [pied, échelle x, échelle y, rotation, modèle, hauteur du centre, teinte]
var _sparse := false ## arbres du décor lointain
var _sud := false ## grands pins, printemps (voir sud)
var _toon := false ## arbres du style dessin : volumes pleins modelés dans Blender (tools/blender/arbres.py)

## Teintes du feuillage des arbres stylisés (leurs images sont déjà peintes) : des verts un peu
## plus profonds ou plus clairs, pour que deux arbres voisins ne soient pas identiques.
const AZALEES := [Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(1.2, 2.3, 1.45), Color(1.25, 1.5, 0.75)]
const TOON_TINTS := [Color(0.94, 0.97, 0.94), Color(1.0, 1.0, 1.0), Color(0.9, 0.95, 0.92), Color(1.05, 1.04, 0.98)]


## Terrain de grands pins (course.json, 'decor') ?
static func sud(m: CourseMap) -> bool:
	return m != null and CourseMap.course_data(m.course_name).get("decor", "") == "pins"


static func build(c: Course, ground: Terrain, parent: Node3D, shrub_mat: Material, toon := false) -> void:
	var f := Forest.new()
	f._toon = toon
	var m := c.map
	f._sud = sud(m)
	for t in m.trees():
		var x: float = t[0]
		var y: float = t[1]
		var kind := int(t[2])
		var h: float = t[4] if t.size() > 4 else 12.0
		var r: float = t[5] if t.size() > 4 else 4.0
		var z := c.height(x, y)
		var rnd := TreeField.hash01(roundi(x * 10.0), roundi(y * 10.0), 7)
		f._tree(Vector3(x, z, y), h, r, kind, rnd)
	for b in m.data.get("arbustes", []):
		var x: float = b[0]
		var y: float = b[1]
		var rnd := TreeField.hash01(roundi(x * 10.0), roundi(y * 10.0), 3)
		var bh := shrub_h(b)
		if toon:
			f._place(TreeModels.AZALEE if b.size() > 3 else TreeModels.BUISSON, Vector3(x, c.height(x, y), y), bh, bh * (0.8 if b.size() > 3 else 0.65), rnd)
		else:
			f._shrub(Vector3(x, c.height(x, y), y), bh, rnd)
	f._decor(c, ground)
	if shrub_mat != null:
		for zone in f._clumps:
			parent.add_child(f._leaves_node(f._clumps[zone], shrub_mat))
	if toon:
		# Style dessin : un seul maillage plein par arbre, de près comme de loin (aucune bascule selon la distance)
		var fond := f._fond_de_foret()
		for key in f._near:
			parent.add_child(f._near_node(key.z, f._near[key]))
			var md := TreeModels.get_model(key.z, true)
			if md.cartes == null:
				continue
			# Grappes de feuilles : toutes au bord de la forêt ; au fond, seulement celles du dessus (le reste est
			# caché par les arbres de devant, mais se voit d'en haut pendant le survol). Fixe, selon la place de l'arbre.
			var bord := []
			var fond_l := []
			for e: Array in f._near[key]:
				(fond_l if fond.has(e) else bord).append(e)
			if not bord.is_empty():
				parent.add_child(f._near_node(key.z, bord, false, true))
			if not fond_l.is_empty():
				parent.add_child(f._near_node(key.z, fond_l, false, true, true))
		return
	for key in f._near:
		parent.add_child(f._near_node(key.z, f._near[key]))
		if toon and TreeModels.get_model(key.z, true).mid != null:
			parent.add_child(f._near_node(key.z, f._near[key], true))
	for zone in f._far:
		parent.add_child(f._image_node(f._far[zone]) if toon else f._far_node(f._far[zone]))


## Hauteur affichée d'un arbuste [x, y, hauteur, 1 si en fleurs] : ceux en fleurs forment de vrais massifs.
static func shrub_h(b: Array) -> float:
	return clampf(float(b[2]) * 0.9, 1.4, 2.4) if b.size() > 3 else clampf(float(b[2]) * 0.45, 1.0, 2.6)


static func _zone(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / ZONE), floori(p.z / ZONE))


## Le modèle d'un arbre : conifère -> un des 3 sapins ; feuillu (chêne, frêne) -> le grand feuillu,
## parfois le tremble ; tremble -> le tremble.
## sud : terrain de grands pins au printemps, sans érables d'automne ni trembles à tronc blanc.
static func pick(kind: int, rnd: float, toon := false, sud := false) -> int:
	var j := fmod(rnd * 7.31, 1.0)
	if kind == 4: # grands pins
		return TreeModels.PIN if j < 0.6 else TreeModels.PIN_B
	if sud:
		return TreeModels.FEUILLU_B if j < 0.5 else TreeModels.FEUILLU
	if toon and kind != 0 and kind != 3:
		# Feuillus stylisés : deux silhouettes, et quelques érables d'automne
		var k := fmod(rnd * 3.91, 1.0)
		if k < 0.1:
			return TreeModels.ERABLE
		if kind == 2 and j < 0.3:
			return TreeModels.TREMBLE
		return TreeModels.FEUILLU_B if k < 0.55 else TreeModels.FEUILLU
	match kind:
		0:
			return [TreeModels.SAPIN_A, TreeModels.SAPIN_B, TreeModels.SAPIN_C][int(j * 3.0) % 3]
		3:
			return TreeModels.TREMBLE
		2:
			return TreeModels.TREMBLE if j < 0.35 else TreeModels.FEUILLU
	return TreeModels.FEUILLU


## Un arbre : le modèle mis à la hauteur h et au rayon de couronne r de la physique.
func _tree(foot: Vector3, h: float, r: float, kind: int, rnd: float) -> void:
	_place(pick(kind, rnd, _toon, _sud), foot, h, r, rnd)


## Où poser le modèle mi pour un arbre de hauteur h et de rayon de couronne r (ceux de la physique) :
## mis à l'échelle, tourné au hasard autour de son pied, couronne recentrée sur celle de la physique.
static func placement(mi: int, foot: Vector3, h: float, r: float, rnd: float, toon: bool) -> Transform3D:
	var md: TreeModels.Model = TreeModels.get_model(mi, toon)
	var sy := h / md.height
	var mr := maxf(md.crown_r.x, md.crown_r.z)
	var sxz := clampf(r / mr, sy * 0.7, sy * 1.35)
	var yaw := fmod(rnd * 113.7, 1.0) * TAU
	var b := Basis(Vector3.UP, yaw).scaled(Vector3(sxz, sy, sxz))
	var off := Basis(Vector3.UP, yaw) * Vector3(md.crown_c.x * sxz, 0.0, md.crown_c.z * sxz)
	return Transform3D(b, foot - off - Vector3(0, 0.15, 0))


func _place(mi: int, foot: Vector3, h: float, r: float, rnd: float) -> void:
	var md: TreeModels.Model = TreeModels.get_model(mi, _toon)
	var tr := placement(mi, foot, h, r, rnd, _toon)
	var b := tr.basis
	var p := tr.origin
	var sy := h / md.height
	var sxz := b.x.length()
	var yaw := fmod(rnd * 113.7, 1.0) * TAU
	var j := fmod(rnd * 3.17, 1.0)
	var tint := Color(0.92 + 0.14 * j, 0.94 + 0.1 * fmod(rnd * 5.3, 1.0), 0.9 + 0.12 * j)
	var z := _zone(foot)
	var key := Vector3i(z.x, z.y, mi)
	if _toon:
		tint = _toon_tint(mi, rnd)
		key = Vector3i(floori(foot.x / TOON_ZONE), floori(foot.z / TOON_ZONE), mi)
	if not _near.has(key):
		_near[key] = []
	_near[key].append([Transform3D(b, p), tint])
	var fk := (tint.r + tint.g + tint.b) / 3.0
	if _toon:
		# Arbres lointains : petites zones, buissons à part (ils basculent plus près). Une zone dont tous les
		# arbres sont encore en version proche n'est pas du tout envoyée à la carte graphique (_far_mesh).
		var fz := Vector3i(floori(foot.x / FAR_TOON_ZONE), floori(foot.z / FAR_TOON_ZONE), 1 if mi == TreeModels.BUISSON else 0)
		if not _far.has(fz):
			_far[fz] = []
		_far[fz].append([tr, mi, fk, rnd])
		return
	if not _far.has(z):
		_far[z] = []
	_far[z].append([p, md.frame * sxz, md.frame * sy, yaw, mi, md.crown_c.y * sy, fk])


static func _toon_tint(mi: int, rnd: float) -> Color:
	var c: Color = TOON_TINTS[int(fmod(rnd * 31.7, 1.0) * TOON_TINTS.size()) % TOON_TINTS.size()]
	if mi == TreeModels.ERABLE:
		c = Color(1.0, 1.0, 1.0) # érable : ses couleurs d'automne telles quelles
	elif mi == TreeModels.AZALEE: # massifs fuchsia, rose pâle et corail
		c = AZALEES[int(fmod(rnd * 31.7, 1.0) * AZALEES.size()) % AZALEES.size()]
	return c * (0.94 + 0.12 * fmod(rnd * 5.3, 1.0))


## Arbres du fond de la forêt (style dessin) : à plus de PROFONDEUR m de toute clairière (aucun pied d'arbre à moins de
## 8 m). Rend l'ensemble des entrées de _near concernées.
const PROFONDEUR := 22.0
func _fond_de_foret() -> Dictionary:
	const CASE := 4.0
	var tous := []
	var lo := Vector2(INF, INF)
	var hi := -lo
	for key in _near:
		for e: Array in _near[key]:
			var o: Vector3 = (e[0] as Transform3D).origin
			tous.append([e, Vector2(o.x, o.z)])
			lo = lo.min(Vector2(o.x, o.z))
			hi = hi.max(Vector2(o.x, o.z))
	var out := {}
	if tous.is_empty():
		return out
	lo -= Vector2.ONE * 12.0
	hi += Vector2.ONE * 12.0
	var nx := int((hi.x - lo.x) / CASE) + 1
	var ny := int((hi.y - lo.y) / CASE) + 1
	# Cases occupées : un pied d'arbre à moins de 8 m
	var occ := PackedByteArray()
	occ.resize(nx * ny)
	occ.fill(0)
	var r := int(ceil(8.0 / CASE))
	for t: Array in tous:
		var c: Vector2 = (t[1] - lo) / CASE
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var x := int(c.x) + dx
				var y := int(c.y) + dy
				if x >= 0 and y >= 0 and x < nx and y < ny and Vector2(dx, dy).length() * CASE <= 8.0:
					occ[y * nx + x] = 1
	# Distance (en cases) à la plus proche case libre : parcours en largeur depuis les cases libres
	var dist := PackedInt32Array()
	dist.resize(nx * ny)
	dist.fill(1 << 20)
	var file := PackedInt32Array()
	for i in nx * ny:
		if occ[i] == 0:
			dist[i] = 0
			file.append(i)
	var k := 0
	while k < file.size():
		var i := file[k]
		k += 1
		var x := i % nx
		var y := i / nx
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var x2 := x + d.x
			var y2 := y + d.y
			if x2 >= 0 and y2 >= 0 and x2 < nx and y2 < ny and dist[y2 * nx + x2] > dist[i] + 1:
				dist[y2 * nx + x2] = dist[i] + 1
				file.append(y2 * nx + x2)
	for t: Array in tous:
		var c: Vector2 = (t[1] - lo) / CASE
		if dist[int(c.y) * nx + int(c.x)] * CASE > PROFONDEUR:
			out[t[0]] = true
	return out


func _near_node(model: int, list: Array, mid := false, cartes := false, dessus := false) -> MultiMeshInstance3D:
	var md: TreeModels.Model = TreeModels.get_model(model, _toon)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = (md.cartes_dessus if dessus else md.cartes) if cartes else (md.mid if mid else md.mesh)
	mm.instance_count = list.size()
	var box := AABB((list[0][0] as Transform3D).origin, Vector3.ZERO)
	for i in list.size():
		var t: Transform3D = list[i][0]
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, list[i][1])
		box = box.merge(t * (md.cartes.custom_aabb if cartes else md.mesh.get_aabb()))
	mm.custom_aabb = box
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Une zone entière plus loin que le fondu : rien à dessiner
	if _toon:
		# Godot mesure jusqu'au centre de la boîte ; les shaders, jusqu'au pied de chaque arbre (même distance 3D).
		# La demi-diagonale est donc la marge exacte : aucun arbre ne manque, aucune zone inutile n'est dessinée.
		var marge := box.size.length() * 0.5 + 1.0
		mi.visibility_range_end = (md.lod1 if mid else md.lod0) + marge
		if mid:
			mi.visibility_range_begin = maxf(md.lod0 - marge, 0.0)
	else:
		mi.visibility_range_end = TreeModels.LOD1 + ZONE * 0.75
	return mi


func _far_node(list: Array) -> MultiMeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	qm.center_offset = Vector3(0, 0.5, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = qm
	mm.instance_count = list.size()
	var box := AABB(list[0][0], Vector3.ZERO)
	for i in list.size():
		var e: Array = list[i]
		var foot: Vector3 = e[0]
		var b := Basis.IDENTITY.scaled(Vector3(e[1], e[2], 1.0))
		mm.set_instance_transform(i, Transform3D(b, foot))
		mm.set_instance_custom_data(i, Color(e[3], float(e[4]), e[5], e[6]))
		box = box.expand(foot + Vector3(0, e[2], 0))
	mm.custom_aabb = box.grow(15.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = TreeModels.far_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Un bouquet. shrub : bouquet d'arbuste (pas d'image lointaine : il disparaît simplement au loin).
func _add(p: Vector3, size: float, tint: Color, center: Vector3, row: int, rnd: float, shrub := false) -> void:
	var z := _zone(p)
	if not _clumps.has(z):
		_clumps[z] = []
	var cell := row * 4 + int(rnd * 4.0) % 4 + (16 if shrub else 0)
	_clumps[z].append([p, size, tint, center - p, float(cell) + _fr(rnd * 7.31) * 0.99])



## Arbres lointains du style dessin : toute la zone dans un seul maillage.
func _far_mesh(list: Array) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var pied := PackedFloat32Array()
	var idx := PackedInt32Array()
	for e: Array in list:
		var t: Transform3D = e[0]
		var md: TreeModels.Model = TreeModels.get_model(e[1], true)
		var base := verts.size()
		var v: PackedVector3Array = t * (md.far[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		verts.append_array(v)
		norms.append_array(Transform3D(t.basis.inverse().transposed(), Vector3.ZERO) * (md.far[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		cols.append_array(md.far[Mesh.ARRAY_COLOR])
		uv2.append_array(md.far[Mesh.ARRAY_TEX_UV2])
		var conif := 10.0 if e[1] in [TreeModels.SAPIN_A, TreeModels.SAPIN_B, TreeModels.SAPIN_C] else 0.0 ## aiguilles
		for q in (md.far[Mesh.ARRAY_TEX_UV] as PackedVector2Array):
			uv.append(Vector2(e[2] + conif if q.x > 0.5 else -1.0, md.lod1))
			pied.append(t.origin.x)
			pied.append(t.origin.y)
			pied.append(t.origin.z)
		for i in (md.far[Mesh.ARRAY_INDEX] as PackedInt32Array):
			idx.append(base + i)
	for i in norms.size():
		norms[i] = norms[i].normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = pied
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# Le shader cache chaque arbre plus proche que sa distance de bascule (lod1), mais ses triangles étaient
	# quand même envoyés : au départ du trou 1, la moitié des triangles de l'image. Godot mesure la distance
	# jusqu'au centre de la boîte : la zone est sautée tant qu'aucun de ses arbres ne peut avoir basculé.
	var centre := mesh.get_aabb().get_center()
	var reach := 0.0
	var lod_min := INF
	for e: Array in list:
		reach = maxf(reach, (e[0] as Transform3D).origin.distance_to(centre))
		lod_min = minf(lod_min, TreeModels.get_model(e[1], true).lod1)
	mi.visibility_range_begin = maxf(lod_min - reach - 1.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/tree_dessin_loin.gdshader")
	mat.set_shader_parameter("feuilles", load("res://assets/parcours/objets/feuilles.png"))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Arbres du style dessin depuis le 23 déc. : une image lisse par arbre (tree_sprite.gdshader), à toutes les
## distances, toute la zone en un seul appel de dessin. Rien ne change avec la distance : ni maillage qui
## bascule, ni bouquets qui apparaissent, ni facettes ou grain de feuilles qui scintillent en bougeant.
func _sprite_node(list: Array) -> MultiMeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = qm
	mm.instance_count = list.size()
	var cadres := TreeModels.sprite_frames()
	var box := AABB()
	for i in list.size():
		var e: Array = list[i]
		var t: Transform3D = e[0]
		var md: TreeModels.Model = TreeModels.get_model(e[1], true)
		var cd: Array = cadres[md.name]
		var sxz := t.basis.x.length()
		var sy := t.basis.y.length()
		var version := int(fmod(float(e[3]) * 57.31, 1.0) * 8.0) % 8
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(cd[1] * sxz, cd[1] * sy, 1.0)), t.origin))
		mm.set_instance_custom_data(i, Color(float(version), float(e[1]), float(cd[0]) * sy, e[2]))
		var r := float(cd[1]) * maxf(sxz, sy)
		var b := AABB(t.origin - Vector3(r, r, r), Vector3.ONE * r * 2.0)
		box = b if i == 0 else box.merge(b)
	mm.custom_aabb = box
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = TreeModels.sprite_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Arbres lointains du style dessin : leur image (tree_image.gdshader), toute la zone en un seul appel de dessin.
## Remplace le maillage lointain (_far_mesh, gardé pour comparer) depuis le 21 déc. : plus de bascule de forme
## au loin, et 4 triangles par arbre au lieu d'une centaine.
func _image_node(list: Array) -> MultiMeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = qm
	mm.instance_count = list.size()
	var cadres := TreeModels.image_frames()
	var box := AABB()
	var lod_min := INF
	var centres: Array[Vector3] = []
	for i in list.size():
		var e: Array = list[i]
		var t: Transform3D = e[0]
		var md: TreeModels.Model = TreeModels.get_model(e[1], true)
		var cd: Array = cadres[md.name]
		var sxz := t.basis.x.length()
		var sy := t.basis.y.length()
		var yaw := atan2(-t.basis.x.z, t.basis.x.x) # Basis(UP, yaw).x = (cos, 0, -sin)
		var h := float(cd[0]) * sy
		var c := t.origin + Vector3(0, h, 0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(cd[1] * sxz, cd[1] * sy, cd[2] * sxz)), c))
		mm.set_instance_custom_data(i, Color(yaw, float(e[1]), h, e[2]))
		var r := float(cd[1]) * maxf(sxz, sy) * 0.5
		var b := AABB(c - Vector3.ONE * r, Vector3.ONE * r * 2.0)
		box = b if i == 0 else box.merge(b)
		centres.append(t.origin)
		lod_min = minf(lod_min, md.lod1)
	mm.custom_aabb = box
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = TreeModels.image_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Comme _far_mesh : la zone est sautée tant qu'aucun de ses arbres ne peut avoir basculé
	var centre := box.get_center()
	var reach := 0.0
	for p in centres:
		reach = maxf(reach, p.distance_to(centre))
	mi.visibility_range_begin = maxf(lod_min - reach - 1.0, 0.0)
	return mi


## Décor hors jeu : une forêt continue sur les talus, au-delà des arbres du parcours (ferme l'horizon).
func _decor(c: Course, ground: Terrain) -> void:
	var a := ground.area()
	var inner := Rect2(-Terrain.BANK_X + 6.0, a.position.y + Terrain.BANK_END - 6.0, 2.0 * (Terrain.BANK_X - 6.0),
		a.size.y - 2.0 * (Terrain.BANK_END - 6.0))
	var outer := a.grow(70.0)
	var r := Mulberry32.new(c.seed_value * 17 + 5)
	# 14 m depuis le 19 déc. (un tiers d'arbres de décor en moins, la lisière reste fermée) ; 11 m en Haute
	var step := 11.0 if TreeModels.detail > 1.0 else 14.0
	_sparse = true
	var pins := sud(c.map)
	var y := outer.position.y
	while y < outer.end.y:
		var x := outer.position.x
		while x < outer.end.x:
			var px := x + (r.next() - 0.5) * step
			var py := y + (r.next() - 0.5) * step
			var rnd := r.next()
			if not inner.has_point(Vector2(px, py)):
				var h := 11.0 + rnd * 9.0
				var conif := 0.22
				if _toon:
					# Allure dessin : lisière irrégulière (grands sapins au-dessus des feuillus), pas un mur
					var rh := r.next()
					h = 9.0 + rh * rh * 19.0
					conif = 0.4
				var foot := Vector3(px, ground.vis_height(px, py) - 0.3, py)
				if r.next() < (0.75 if pins else conif):
					if pins:
						_tree(foot, h + 6.0, (h + 6.0) * 0.19, 4, rnd)
					else:
						_tree(foot, h, h * 0.28, 0, rnd)
				else:
					_tree(foot, h, h * (0.3 + 0.08 * rnd), 1 + int(rnd * 3.0) % 3, rnd)
			x += step
		y += step
	_sparse = false


func _shrub(foot: Vector3, h: float, rnd: float) -> void:
	var row: int = ROW_OAK if rnd < 0.5 else ROW_ASPEN
	var tint: Color = TINTS[row] * Color(0.82, 0.88, 0.8) * (0.9 + 0.2 * rnd)
	var center := foot + Vector3(0, h * 0.35, 0)
	var n := 3 + int(rnd * 3.0)
	for i in n:
		var a := rnd * 6.28 + TAU * i / n
		var t := tint
		t.a = 0.75
		_add(center + Vector3(cos(a) * h * 0.35, (_fr(rnd * (i + 1) * 5.3) - 0.3) * h * 0.3, sin(a) * h * 0.35), h * 1.1, t, center, row, _fr(rnd * (i + 2) * 3.9), true)


func _leaves_node(list: Array, mat: Material) -> MultiMeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = qm
	mm.instance_count = list.size()
	var box := AABB(list[0][0], Vector3.ZERO)
	for i in list.size():
		var e: Array = list[i]
		var p: Vector3 = e[0]
		var s: float = e[1]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), p))
		mm.set_instance_color(i, e[2])
		var off: Vector3 = e[3]
		mm.set_instance_custom_data(i, Color(off.x, off.y, off.z, e[4]))
		box = box.expand(p)
	mm.custom_aabb = box.grow(7.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _fr(x: float) -> float:
	return x - floorf(x)
