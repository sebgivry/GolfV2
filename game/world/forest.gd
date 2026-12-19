class_name Forest
extends RefCounted
## Les arbres et arbustes du trou (mêmes positions, hauteurs et couronnes que la physique,
## core/tree_field.gd). Chaque arbre est un vrai modèle 3D allégé (game/world/tree_models.gd :
## bois + cartes de feuillage), mis à l'échelle de la couronne de la physique et tourné au hasard ;
## au loin, il devient son image vue du côté de la caméra (tree_far.gdshader). Les arbustes restent
## des bouquets pré-rendus (foliage.gdshader). Le tout est regroupé par zones de 100 m (une zone hors
## de l'écran n'est pas dessinée).

const ZONE := 100.0
## Atlas des bouquets d'arbustes (assets/arbres/feuillage.png) : une rangée par feuillage, 4 variantes
const ROW_OAK := 1
const ROW_ASPEN := 3
const TINTS := [Color(0.80, 0.92, 0.86), Color(1.0, 1.0, 1.0), Color(1.04, 1.04, 0.92), Color(0.88, 0.94, 0.86)]

var _clumps := {} ## zone (Vector2i) -> Array de [pos, taille, teinte (Color), décalage vers le centre, case + rotation]
var _near := {} ## Vector3i(zone x, zone y, modèle) -> Array de [Transform3D, teinte (Color)]
var _far := {} ## zone -> Array de [pied, échelle x, échelle y, rotation, modèle, hauteur du centre, teinte]
var _sparse := false ## arbres du décor lointain
var _toon := false ## arbres stylisés (allure « dessin ») : un volume plein proche et lointain, sans image
var _far_toon := {} ## arbres stylisés : comme _near, pour les maillages lointains

## Couleurs du feuillage des arbres stylisés (sRGB), par modèle : surtout des verts, quelques arbres
## d'automne parmi les feuillus.
const TOON_GREENS := [Color(0.27, 0.50, 0.18), Color(0.22, 0.44, 0.17), Color(0.33, 0.55, 0.20), Color(0.24, 0.48, 0.24)]
const TOON_AUTUMN := [Color(0.90, 0.58, 0.16), Color(0.84, 0.36, 0.14), Color(0.90, 0.75, 0.25)]
const TOON_ASPEN := [Color(0.42, 0.60, 0.22), Color(0.50, 0.64, 0.24), Color(0.38, 0.56, 0.22), Color(0.80, 0.68, 0.22)]
const TOON_PINE := [Color(0.18, 0.38, 0.24), Color(0.21, 0.42, 0.25), Color(0.16, 0.34, 0.23)]
const TOON_SHRUB := [Color(0.26, 0.46, 0.17), Color(0.31, 0.50, 0.19)]


static func build(c: Course, ground: Terrain, parent: Node3D, shrub_mat: Material, toon := false) -> void:
	var f := Forest.new()
	f._toon = toon
	var m := c.map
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
		var bh := clampf(float(b[2]) * 0.45, 1.0, 2.6)
		if toon:
			f._place(TreeModels.BUISSON, Vector3(x, c.height(x, y), y), bh, bh * 0.65, rnd)
		else:
			f._shrub(Vector3(x, c.height(x, y), y), bh, rnd)
	f._decor(c, ground)
	if shrub_mat != null:
		for zone in f._clumps:
			parent.add_child(f._leaves_node(f._clumps[zone], shrub_mat))
	for key in f._near:
		if not f._near[key].is_empty():
			parent.add_child(f._near_node(key.z, f._near[key]))
	for zone in f._far:
		parent.add_child(f._far_node(f._far[zone]))
	for key in f._far_toon:
		parent.add_child(f._near_node(key.z, f._far_toon[key], true))


static func _zone(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / ZONE), floori(p.z / ZONE))


## Le modèle d'un arbre : conifère -> un des 3 sapins ; feuillu (chêne, frêne) -> le grand feuillu,
## parfois le tremble ; tremble -> le tremble.
static func pick(kind: int, rnd: float) -> int:
	var j := fmod(rnd * 7.31, 1.0)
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
	_place(pick(kind, rnd), foot, h, r, rnd)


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
		if not _far_toon.has(key):
			_far_toon[key] = []
			_near[key] = []
		_far_toon[key].append([Transform3D(b, p), tint])
		# Décor lointain : seulement le maillage lointain (jamais vu de près)
		if not _sparse:
			_near[key].append([Transform3D(b, p), tint])
		return
	if not _near.has(key):
		_near[key] = []
	_near[key].append([Transform3D(b, p), tint])
	if not _far.has(z):
		_far[z] = []
	var fk := (tint.r + tint.g + tint.b) / 3.0
	_far[z].append([p, md.frame * sxz, md.frame * sy, yaw, mi, md.crown_c.y * sy, fk])


static func _toon_tint(mi: int, rnd: float) -> Color:
	var j := fmod(rnd * 9.73, 1.0)
	var pal: Array = TOON_GREENS
	match mi:
		TreeModels.FEUILLU:
			pal = TOON_AUTUMN if j < 0.08 else TOON_GREENS
		TreeModels.TREMBLE:
			pal = TOON_ASPEN
		TreeModels.BUISSON:
			pal = TOON_SHRUB
		_:
			pal = TOON_PINE
	var c: Color = pal[int(fmod(rnd * 31.7, 1.0) * pal.size()) % pal.size()]
	return c * (0.93 + 0.14 * fmod(rnd * 5.3, 1.0))


## Arbres proches d'un modèle dans une zone (far : arbres stylisés, leur maillage lointain).
func _near_node(model: int, list: Array, far := false) -> MultiMeshInstance3D:
	var md: TreeModels.Model = TreeModels.get_model(model, _toon)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = md.far_mesh if far else md.mesh
	mm.instance_count = list.size()
	var box := AABB((list[0][0] as Transform3D).origin, Vector3.ZERO)
	for i in list.size():
		var t: Transform3D = list[i][0]
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, list[i][1])
		box = box.merge(t * mm.mesh.get_aabb())
	mm.custom_aabb = box
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Une zone entière plus loin que le fondu : rien à dessiner
	if not far:
		mi.visibility_range_end = (TreeModels.TOON_LOD1 if _toon else TreeModels.LOD1) + ZONE * 0.75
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
	mi.material_override = TreeModels.far_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Un bouquet. shrub : bouquet d'arbuste (pas d'image lointaine : il disparaît simplement au loin).
func _add(p: Vector3, size: float, tint: Color, center: Vector3, row: int, rnd: float, shrub := false) -> void:
	var z := _zone(p)
	if not _clumps.has(z):
		_clumps[z] = []
	var cell := row * 4 + int(rnd * 4.0) % 4 + (16 if shrub else 0)
	_clumps[z].append([p, size, tint, center - p, float(cell) + _fr(rnd * 7.31) * 0.99])



## Décor hors jeu : une forêt continue sur les talus, au-delà des arbres du parcours (ferme l'horizon).
func _decor(c: Course, ground: Terrain) -> void:
	var a := ground.area()
	var inner := Rect2(-Terrain.BANK_X + 6.0, a.position.y + Terrain.BANK_END - 6.0, 2.0 * (Terrain.BANK_X - 6.0),
		a.size.y - 2.0 * (Terrain.BANK_END - 6.0))
	var outer := a.grow(70.0)
	var r := Mulberry32.new(c.seed_value * 17 + 5)
	const STEP := 11.0
	_sparse = true
	var y := outer.position.y
	while y < outer.end.y:
		var x := outer.position.x
		while x < outer.end.x:
			var px := x + (r.next() - 0.5) * STEP
			var py := y + (r.next() - 0.5) * STEP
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
				if r.next() < conif:
					_tree(foot, h, h * 0.28, 0, rnd)
				else:
					_tree(foot, h, h * (0.3 + 0.08 * rnd), 1 + int(rnd * 3.0) % 3, rnd)
			x += STEP
		y += STEP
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
