class_name Terrain
extends RefCounted
## Le sol du trou : un maillage en tuiles de 80 m, à la hauteur exacte du relief de la physique
## (Course.height). Maille de 1 m sur tout le terrain de jeu, 2 m au-delà, 0,25 m sur le green (le
## putting y lit des pentes fines). Chaque tuile a une jupe (bord replié vers le bas) : deux tuiles de
## mailles différentes ne laissent jamais voir de fente entre elles.
## Le maillage ne porte que la forme : couleurs, bords des surfaces et lumière sont dans le shader.

const TILE := 80.0
const SKIRT := 0.35
const SKIRT_OUT := 0.3
const SKIRT_TOP := 0.03 ## la jupe part 3 cm sous le bord : jamais à égalité avec le sol voisin
const GREEN_STEP := 0.25
const FAR_STEP := 25.0 ## au-delà du relief : grand plateau jusqu'à l'horizon
const BANK_X := 238.0 ## au-delà (et 45 m avant les bouts du relief), le sol remonte en talus boisés
const BANK_END := 45.0
const BANK_H := 24.0

var course: Course
var _ponds: Array = [] ## [polygone, niveau de l'eau, Rect2 élargi]
var _area := Rect2()
var _jobs: Array = [] ## [x0, y0, nx, ny, step, cut (Rect2), green?]
var _out: Array = []


## Construit le sol sous parent, avec ce matériau. Renvoie le terrain (pour vis_height).
static func build(c: Course, parent: Node3D, mat: Material) -> Terrain:
	var t := Terrain.new()
	t.course = c
	var m := c.map
	var area := Rect2(m.hx0, m.hy0, m.hstep * (m.hnx - 1), m.hstep * (m.hny - 1))
	t._area = area
	for poly in m.ponds:
		t._ponds.append([poly, water_level(c, poly), Rect2(poly[0], Vector2.ZERO).expand(poly[0])])
		for q in poly:
			t._ponds[-1][2] = (t._ponds[-1][2] as Rect2).expand(q)
		t._ponds[-1][2] = (t._ponds[-1][2] as Rect2).grow(5.0)
	var play := Rect2(m.mx0, m.my0, m.mnx * m.mres, m.mny * m.mres)
	# Le green : rectangle du green arrondi au mètre (les tuiles s'arrêtent à son bord)
	var g0 := Vector2(c.green_origin_x(), c.green_origin_y())
	var g1 := g0 + c.green_half * 2.0
	var cut := Rect2(Vector2(floorf(g0.x), floorf(g0.y)), Vector2.ZERO).expand(Vector2(ceilf(g1.x), ceilf(g1.y)))
	var steps := {} ## coin de la tuile -> maille
	var tx0 := floorf(area.position.x / TILE) * TILE
	var ty0 := floorf(area.position.y / TILE) * TILE
	var ty := ty0
	while ty < area.end.y:
		var tx := tx0
		while tx < area.end.x:
			var r := Rect2(tx, ty, TILE, TILE)
			var step := 1.0 if r.intersects(play.grow(4.0)) else 2.0
			if step == 1.0 and _has_sand(c, r):
				step = 0.5 # fosses de sable : la lèvre et la pente sous la lèvre restent bien rondes
			var n := int(TILE / step)
			steps[Vector2i(roundi(tx / TILE), roundi(ty / TILE))] = step
			t._jobs.append([tx, ty, n, n, step, cut, false, []])
			tx += TILE
		ty += TILE
	# Jupe seulement là où les mailles diffèrent (ou au bord du relief) : entre deux tuiles de même
	# maille, les sommets sont exactement les mêmes, sans fente possible (et une jupe se verrait en
	# fil clair le long de la jointure)
	for job in t._jobs:
		var k := Vector2i(roundi(job[0] / TILE), roundi(job[1] / TILE))
		var sides := []
		for o in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			sides.append(steps.get(k + o, -1.0) != job[4])
		job[7] = sides
	t._jobs.append([cut.position.x, cut.position.y, int(cut.size.x / GREEN_STEP), int(cut.size.y / GREEN_STEP), GREEN_STEP, Rect2(), true, [true, true, true, true]])
	t._out.resize(t._jobs.size())
	var task := WorkerThreadPool.add_group_task(t._build_job, t._jobs.size(), -1, true, "terrain")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in t._jobs.size():
		var arrays: Array = t._out[i]
		if arrays.is_empty():
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	t._add_far(parent, mat, area)
	return t


## Hauteur du sol affiché (talus et fonds d'étangs compris), au-delà du relief aussi.
func vis_height(x: float, y: float) -> float:
	if _area.has_point(Vector2(x, y)):
		return _h(x, y)
	return _shape(x, y, course.map.base_height(x, y)) - 0.8


func area() -> Rect2:
	return _area


## Creux ajouté aux bunkers (affichage seulement) : la face descend nettement sous la berge, comme
## dans les jeux, au lieu des 40 cm du relevé. La balle posée dans le sable suit ce creux (golf_world).
const SAND_DIP := 0.4

func sand_dip(x: float, y: float) -> float:
	var s := course.map.sdf(CourseMap.Ch.SAND, x, y)
	if s > -0.2:
		return 0.0
	return SAND_DIP * smoothstep(-0.2, -2.2, s)


static func _has_sand(c: Course, r: Rect2) -> bool:
	var y := r.position.y
	while y <= r.end.y:
		var x := r.position.x
		while x <= r.end.x:
			if c.map.sdf(CourseMap.Ch.SAND, x, y) < 1.5:
				return true
			x += 2.0
		y += 2.0
	return false


## Niveau de l'eau d'un étang : juste sous sa berge la plus basse (le plan d'eau, golf_world.gd).
static func water_level(c: Course, poly: PackedVector2Array) -> float:
	var lvl := INF
	for q in poly:
		lvl = minf(lvl, c.height(q.x, q.y))
	return lvl - 0.12


## Hauteur affichée : celle de la physique, sauf sous l'eau (le fond descend sous le plan d'eau, la
## ligne d'eau suit la berge) et au-delà des arbres (talus boisés qui ferment le paysage, hors jeu).
func _h(x: float, y: float) -> float:
	return _shape(x, y, course.height(x, y))


func _shape(x: float, y: float, h: float) -> float:
	var m := course.map
	h -= sand_dip(x, y)
	if not _ponds.is_empty():
		var ws := m.sdf(CourseMap.Ch.WATER, x, y)
		if ws < 3.0:
			for pond in _ponds:
				if (pond[2] as Rect2).has_point(Vector2(x, y)):
					var lvl: float = pond[1]
					h = minf(h, lvl - 0.25 + 0.3 * maxf(ws, 0.0) - 1.2 * smoothstep(0.0, 4.0, -ws))
					break
	var e := maxf(absf(x) - BANK_X, maxf(_area.position.y + BANK_END - y, y - (_area.end.y - BANK_END)))
	if e > 0.0:
		var s := smoothstep(0.0, 130.0, e)
		h += s * BANK_H * (0.6 + 0.25 * sin(y * 0.021 + x * 0.013) + 0.15 * sin(y * 0.057 - x * 0.03))
	return h


func _build_job(k: int) -> void:
	var job: Array = _jobs[k]
	var x0: float = job[0]
	var y0: float = job[1]
	var nx: int = job[2]
	var ny: int = job[3]
	var s: float = job[4]
	var cut: Rect2 = job[5]
	var is_green: bool = job[6]
	# Hauteurs avec une rangée de plus tout autour (pour les normales)
	var w := nx + 3
	var hs := PackedFloat32Array()
	hs.resize(w * (ny + 3))
	for j in ny + 3:
		for i in w:
			hs[j * w + i] = _h(x0 + (i - 1) * s, y0 + (j - 1) * s)
	if is_green:
		# Bord du green : les sommets entre deux mètres suivent la ligne droite de la tuile voisine
		# (maille de 1 m), sinon une fente s'ouvrirait entre les deux maillages.
		var per := int(roundf(1.0 / s))
		for j in ny + 1:
			for i in nx + 1:
				if (i != 0 and i != nx and j != 0 and j != ny):
					continue
				var on_x := j == 0 or j == ny # bord horizontal : on interpole le long de x
				var a := i if on_x else j
				var r := a % per
				if r == 0:
					continue
				var a0 := a - r
				var a1 := a0 + per
				var f := float(r) / per
				var h0: float
				var h1: float
				if on_x:
					h0 = hs[(j + 1) * w + a0 + 1]
					h1 = hs[(j + 1) * w + a1 + 1]
				else:
					h0 = hs[(a0 + 1) * w + i + 1]
					h1 = hs[(a1 + 1) * w + i + 1]
				hs[(j + 1) * w + i + 1] = lerpf(h0, h1, f)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize((nx + 1) * (ny + 1))
	norms.resize(verts.size())
	for j in ny + 1:
		for i in nx + 1:
			var c := (j + 1) * w + i + 1
			var gx := (hs[c + 1] - hs[c - 1]) / (2.0 * s)
			var gy := (hs[c + w] - hs[c - w]) / (2.0 * s)
			var v := j * (nx + 1) + i
			verts[v] = Vector3(x0 + i * s, hs[c], y0 + j * s)
			norms[v] = Vector3(-gx, 1.0, -gy).normalized()
	var idx := PackedInt32Array()
	var has_cut := cut.size.x > 0.0
	for j in ny:
		for i in nx:
			if has_cut and cut.has_point(Vector2(x0 + (i + 0.5) * s, y0 + (j + 0.5) * s)):
				continue
			var a := j * (nx + 1) + i
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	if idx.is_empty():
		_out[k] = []
		return
	# Jupe sur les côtés demandés (bas, droite, haut, gauche), et tout autour du green
	var sides: Array = job[7]
	var edges := []
	if sides[0]:
		edges.append(range(0, nx + 1).map(func(i): return i))
	if sides[1]:
		edges.append(range(0, ny + 1).map(func(j): return j * (nx + 1) + nx))
	if sides[2]:
		edges.append(range(nx, -1, -1).map(func(i): return ny * (nx + 1) + i))
	if sides[3]:
		edges.append(range(ny, -1, -1).map(func(j): return j * (nx + 1)))
	for e in edges:
		_skirt(verts, norms, idx, e, nx, ny)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	_out[k] = arrays


## Jupe le long d'une suite de sommets du bord : elle part un peu sous le bord et s'évase vers
## l'extérieur en descendant. Vue de haut comme de côté, elle bouche la moindre fente entre deux
## maillages, et reste cachée sous le sol voisin.
func _skirt(verts: PackedVector3Array, norms: PackedVector3Array, idx: PackedInt32Array, edge: Array, nx: int, ny: int) -> void:
	var base := verts.size()
	for v: int in edge:
		var vi := v % (nx + 1)
		var vj := v / (nx + 1)
		var out := Vector3(-1.0 if vi == 0 else (1.0 if vi == nx else 0.0), 0.0, -1.0 if vj == 0 else (1.0 if vj == ny else 0.0))
		verts.append(verts[v] - Vector3(0, SKIRT_TOP, 0))
		norms.append(norms[v])
		verts.append(verts[v] + out * SKIRT_OUT - Vector3(0, SKIRT, 0))
		norms.append(norms[v])
	for q in edge.size() - 1:
		var a := base + q * 2
		var b := a + 2
		idx.append_array([a, b, a + 1, b, b + 1, a + 1])


## Grand plateau autour du relief jusqu'à l'horizon (même shader : gros rough, puis brume).
func _add_far(parent: Node3D, mat: Material, area: Rect2) -> void:
	var m := course.map
	var big := area.grow(1600.0)
	var nx := int(big.size.x / FAR_STEP)
	var ny := int(big.size.y / FAR_STEP)
	var inner := area.grow(-FAR_STEP * 1.5)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for j in ny + 1:
		for i in nx + 1:
			var x := big.position.x + i * FAR_STEP
			var y := big.position.y + j * FAR_STEP
			verts.append(Vector3(x, _shape(x, y, m.base_height(x, y)) - 0.8, y))
			norms.append(Vector3.UP)
	var idx := PackedInt32Array()
	for j in ny:
		for i in nx:
			var c := big.position + Vector2((i + 0.5) * FAR_STEP, (j + 0.5) * FAR_STEP)
			if inner.has_point(c):
				continue
			var a := j * (nx + 1) + i
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
