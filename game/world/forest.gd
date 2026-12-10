class_name Forest
extends RefCounted
## Les arbres et arbustes du trou (mêmes positions, hauteurs et couronnes que la physique,
## core/tree_field.gd). Chaque couronne est faite de bouquets pré-rendus (foliage.gdshader) posés sur
## la forme de la couronne de la physique : ellipsoïde pour les feuillus, cône pour les conifères.
## Les troncs sont de vrais cylindres. Le tout est regroupé par zones de 100 m (une zone hors de
## l'écran n'est pas dessinée).

const ZONE := 100.0
## Atlas des bouquets (assets/arbres/feuillage.png) : une rangée par feuillage, 4 variantes
const ROW_PINE := 0
const ROW_OAK := 1
const ROW_ASH := 2
const ROW_ASPEN := 3
const TINTS := [Color(0.80, 0.92, 0.86), Color(1.0, 1.0, 1.0), Color(1.04, 1.04, 0.92), Color(1.06, 1.08, 0.94)]
const BARK := [Color("#4a3b2e"), Color("#5a4a3c"), Color("#6b5f55"), Color("#8c877c")]

var _clumps := {} ## zone (Vector2i) -> Array de [pos, taille, teinte (Color), décalage vers le centre, case + rotation]
var _bark := {} ## zone -> SurfaceTool
var _sparse := false ## arbres du décor lointain : moins de bouquets, plus gros
var _far := true ## noter aussi l'image lointaine de chaque arbre
var _imps := {} ## zone -> Array de [pied, hauteur, rayon, case]

## Images des arbres lointains (assets/arbres/lointains.png, tools/make_impostors.gd) : 4 colonnes
## (feuillages, dans l'ordre des rangées de l'atlas), 2 variantes ; chaque case cadre un arbre
## modèle de IMP_H m de haut (rayon IMP_R, ou IMP_R_PINE), le pied IMP_FOOT m au-dessus du bas.
const IMP_H := 14.0
const IMP_R := 5.0
const IMP_R_PINE := 3.6
const IMP_FRAME := 16.0
const IMP_FOOT := 0.4


static func build(c: Course, ground: Terrain, parent: Node3D, leaf_mat: Material, bark_mat: Material, imp_mat: Material) -> void:
	var f := Forest.new()
	var m := c.map
	for t in m.trees():
		var x: float = t[0]
		var y: float = t[1]
		var kind := int(t[2])
		var h: float = t[4] if t.size() > 4 else 12.0
		var r: float = t[5] if t.size() > 4 else 4.0
		var z := c.height(x, y)
		var rnd := TreeField.hash01(roundi(x * 10.0), roundi(y * 10.0), 7)
		if kind == 0:
			f._conifer(Vector3(x, z, y), h, r, rnd)
		else:
			f._broadleaf(Vector3(x, z, y), h, r, kind, rnd)
	for b in m.data.get("arbustes", []):
		var x: float = b[0]
		var y: float = b[1]
		var rnd := TreeField.hash01(roundi(x * 10.0), roundi(y * 10.0), 3)
		f._shrub(Vector3(x, c.height(x, y), y), clampf(float(b[2]) * 0.45, 1.0, 2.6), rnd)
	f._decor(c, ground)
	for zone in f._clumps:
		parent.add_child(f._leaves_node(f._clumps[zone], leaf_mat))
	for zone in f._imps:
		parent.add_child(f._imps_node(f._imps[zone], imp_mat))
	for zone in f._bark:
		var st: SurfaceTool = f._bark[zone]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = bark_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


## Un arbre seul (pour précalculer les images des arbres lointains, tools/make_impostors.gd).
static func single(kind: int, h: float, r: float, rnd: float, leaf_mat: Material, bark_mat: Material) -> Node3D:
	var f := Forest.new()
	f._far = false
	if kind == 0:
		f._conifer(Vector3.ZERO, h, r, rnd)
	else:
		f._broadleaf(Vector3.ZERO, h, r, kind, rnd)
	var node := Node3D.new()
	for zone in f._clumps:
		node.add_child(f._leaves_node(f._clumps[zone], leaf_mat))
	for zone in f._bark:
		var mi := MeshInstance3D.new()
		mi.mesh = (f._bark[zone] as SurfaceTool).commit()
		mi.material_override = bark_mat
		node.add_child(mi)
	return node


static func _zone(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / ZONE), floori(p.z / ZONE))


## Un bouquet. shrub : bouquet d'arbuste (pas d'image lointaine : il disparaît simplement au loin).
func _add(p: Vector3, size: float, tint: Color, center: Vector3, row: int, rnd: float, shrub := false) -> void:
	var z := _zone(p)
	if not _clumps.has(z):
		_clumps[z] = []
	var cell := row * 4 + int(rnd * 4.0) % 4 + (16 if shrub else 0)
	_clumps[z].append([p, size, tint, center - p, float(cell) + _fr(rnd * 7.31) * 0.99])


## Feuillu : couronne en ellipsoïde de 0,3 h à h (comme la physique), bouquets en surface et au cœur.
func _broadleaf(foot: Vector3, h: float, r: float, kind: int, rnd: float) -> void:
	var row: int = [ROW_OAK, ROW_OAK, ROW_ASH, ROW_ASPEN][kind]
	var base := h * 0.3
	var cy := (base + h) * 0.5
	var ry := (h - base) * 0.5
	var center := foot + Vector3(0, cy, 0)
	var tint: Color = TINTS[row] * (0.9 + 0.2 * rnd)
	# Assez de bouquets pour une couronne pleine, pas plus : chaque bouquet de trop se dessine
	# par-dessus les autres (environ 3 épaisseurs en moyenne)
	var s := clampf(maxf(r, ry) * 0.95, 1.3, 6.0)
	var n := clampi(roundi(6.0 + r * r * 0.45), 8, 22)
	if _sparse:
		n = 6
		s *= 1.15
	var lean := Vector3(_fr(rnd * 13.1) - 0.5, 0, _fr(rnd * 5.7) - 0.5) * r * 0.15
	for i in n:
		# Points répartis sur la boule (spirale de Fibonacci), un peu au hasard
		var u := (i + 0.5) / n
		var yy := 1.0 - 2.0 * u
		var ring := sqrt(maxf(0.0, 1.0 - yy * yy))
		var a := i * 2.39996 + rnd * 6.28
		var j := _fr(sin(float(i) * 12.9898 + rnd * 78.233) * 43758.55)
		var k := 0.55 + 0.3 * j
		if yy < -0.3:
			yy *= 0.7 # dessous plus plat
		var d := Vector3(cos(a) * ring * r, yy * ry, sin(a) * ring * r) * k
		var depth := clampf(k, 0.0, 1.0)
		var low := clampf(0.5 + yy * 0.5, 0.0, 1.0)
		var t := tint
		t.a = clampf(0.55 + 0.25 * low + 0.2 * depth, 0.0, 1.0)
		_add(center + lean * (yy + 1.0) + d, s * (0.85 + 0.3 * j), t, center, row, _fr(j * 3.7 + rnd))
	# Quelques bouquets au cœur (on ne voit jamais à travers la couronne)
	for i in (1 if _sparse else 3):
		var j := _fr(rnd * (i + 3.3) * 9.1)
		var t := tint
		t.a = 0.5
		_add(center + Vector3((j - 0.5) * r * 0.4, (i - 1) * ry * 0.3, (_fr(j * 7.0) - 0.5) * r * 0.4), s * 1.05, t, center, row, j)
	_trunk(foot, h * 0.78, 0.12 + 0.011 * h, kind, rnd, base, r)
	_imp(foot, h, r, row, rnd)


## Conifère : cône de 0,12 h à h (comme la physique), étages de bouquets de plus en plus petits.
func _conifer(foot: Vector3, h: float, r: float, rnd: float) -> void:
	var base := h * 0.12
	var tint: Color = TINTS[ROW_PINE] * (0.88 + 0.2 * rnd)
	var center := foot + Vector3(0, base + (h - base) * 0.4, 0)
	var z := base + 0.4
	var tier := 0
	while z < h - 0.3:
		var rz := r * (h - z) / (h - base)
		var s := clampf(rz * 1.1, 0.9, 3.8)
		var n := clampi(ceili(TAU * rz * 0.8 / s), 1, 9)
		var off := rnd * 6.28 + tier * 1.3
		for i in n:
			var a := off + TAU * i / n
			var p := foot + Vector3(cos(a) * rz * 0.6, z, sin(a) * rz * 0.6)
			var t := tint
			t.a = clampf(0.6 + 0.4 * (z - base) / (h - base), 0.0, 1.0)
			var cc := foot + Vector3(0, z + rz * 0.3, 0)
			_add(p, s, t, cc, ROW_PINE, _fr(rnd * 3.1 + i * 0.37 + tier * 0.21))
		z += maxf(s * 0.42, 0.6)
		tier += 1
	var t2 := tint
	t2.a = 1.0
	_add(foot + Vector3(0, h - 0.5, 0), 1.3, t2, foot + Vector3(0, h - 1.5, 0), ROW_PINE, _fr(rnd * 9.7))
	_trunk(foot, h * 0.9, 0.12 + 0.011 * h, 0, rnd, base, 0.0)
	_imp(foot, h, r, ROW_PINE, rnd)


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
				var foot := Vector3(px, ground.vis_height(px, py) - 0.3, py)
				if r.next() < 0.22:
					_conifer(foot, h, h * 0.28, rnd)
				else:
					_broadleaf(foot, h, h * (0.3 + 0.08 * rnd), 1 + int(rnd * 3.0) % 3, rnd)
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


func _imp(foot: Vector3, h: float, r: float, row: int, rnd: float) -> void:
	if not _far:
		return
	var z := _zone(foot)
	if not _imps.has(z):
		_imps[z] = []
	_imps[z].append([foot, h, r, row + 4 * (int(rnd * 7.0) % 2)])


func _imps_node(list: Array, mat: Material) -> MultiMeshInstance3D:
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
		var h: float = e[1]
		var r: float = e[2]
		var cell: int = e[3]
		var k := h / IMP_H
		var r0 := IMP_R_PINE if cell % 4 == ROW_PINE else IMP_R
		var sx := IMP_FRAME * clampf(r / r0, k * 0.75, k * 1.3)
		var sy := IMP_FRAME * k
		var b := Basis.IDENTITY.scaled(Vector3(sx, sy, 1.0))
		mm.set_instance_transform(i, Transform3D(b, foot - Vector3(0, IMP_FOOT * k, 0)))
		# centre de la couronne (même repère que les bouquets) : le passage d'une forme à l'autre se
		# décide sur le même point
		var cy := (0.3 + 0.7 * 0.5) * h if cell % 4 != ROW_PINE else (0.12 + 0.88 * 0.4) * h
		mm.set_instance_custom_data(i, Color(0.0, cy, 0.0, float(cell)))
		box = box.expand(foot + Vector3(0, h, 0))
	mm.custom_aabb = box.grow(10.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Tronc (cylindre effilé, 7 côtés), et pour un feuillu trois branches maîtresses vers la couronne.
func _trunk(foot: Vector3, top: float, rad: float, kind: int, rnd: float, crown_base: float, crown_r: float) -> void:
	var z := _zone(foot)
	if not _bark.has(z):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_bark[z] = st
	var st: SurfaceTool = _bark[z]
	var col: Color = BARK[kind]
	col.a = 0.35 # le tronc est surtout sous la couronne
	_limb(st, foot - Vector3(0, 0.3, 0), foot + Vector3(0, top, 0), rad * 1.15, rad * 0.35, col, 0.0)
	if kind != 0 and crown_r > 0.0:
		for i in 3:
			var a := rnd * 6.28 + TAU * i / 3.0
			var from := foot + Vector3(0, crown_base * (0.85 + 0.15 * i), 0)
			var to := from + Vector3(cos(a) * crown_r * 0.55, crown_r * 0.6, sin(a) * crown_r * 0.55)
			_limb(st, from, to, rad * 0.5, rad * 0.15, col, crown_base)


func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, v0: float) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP).normalized()
	var side2 := axis.cross(side).normalized()
	var L := a.distance_to(b)
	const N := 7
	for i in N:
		var a0 := TAU * i / N
		var a1 := TAU * (i + 1) / N
		var d0 := side * cos(a0) + side2 * sin(a0)
		var d1 := side * cos(a1) + side2 * sin(a1)
		var q := [[a + d0 * r0, d0, Vector2(i, v0)], [a + d1 * r0, d1, Vector2(i + 1, v0)],
			[b + d1 * r1, d1, Vector2(i + 1, v0 + L)], [b + d0 * r1, d0, Vector2(i, v0 + L)]]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.set_normal(q[k][1])
			st.set_uv(q[k][2])
			st.add_vertex(q[k][0])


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
