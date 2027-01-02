class_name Terrain
extends RefCounted
## Le sol du trou : un maillage en tuiles de 80 m, à la hauteur exacte du relief de la physique
## (Course.height). Maille de 1 m sur tout le terrain de jeu, 2 m au-delà, 0,25 m sur le green (le
## putting y lit des pentes fines). Chaque tuile a une jupe (bord replié vers le bas) : deux tuiles de
## mailles différentes ne laissent jamais voir de fente entre elles.
## Le maillage ne porte que la forme : couleurs, bords des surfaces et lumière sont dans le shader.

const TILE := 80.0
const SKIRT := 0.7
const SKIRT_OUT := 0.3
const SKIRT_TOP := 0.2 ## la jupe part 20 cm sous le bord : jamais à égalité avec le sol voisin, même de loin sur le
## téléphone (profondeur 24 bits : à 3 cm sous le sol, elle perçait en pointillés au-delà de 100 m)
const GREEN_STEP := 0.25
const LOD_DIST := 130.0 ## au-delà (centre de la tuile), maille 4 fois plus large
const LOD_GREEN := 110.0 ## green (0,25 m) : maille de 1 m au-delà
const FAR_STEP := 25.0 ## au-delà du relief : grand plateau jusqu'à l'horizon
const BANK_X := 238.0 ## au-delà (et 45 m avant les bouts du relief), le sol remonte en talus boisés
const BANK_END := 45.0
const BANK_H := 24.0

var course: Course
## Niveau de l'eau, point par point (grille de WL_RES m sur la carte, NAN loin de l'eau) : un ruisseau
## descend avec le terrain (un seul plan à la berge la plus basse creusait une tranchée de plusieurs
## mètres en amont) ; un étang reste plat.
const WL_RES := 1.0
var _wl := PackedFloat32Array()
var _wl_o := Vector2.ZERO
var _wl_nx := 0
var _wl_ny := 0
var _area := Rect2()
var _jobs: Array = [] ## [x0, y0, nx, ny, step, cut (Rect2), green?, jupes, maille du pourtour (tuile allégée), rôle (0, 1 fine, 2 allégée), distance de bascule]
var _out: Array = []


## Construit le sol sous parent, avec ce matériau. Renvoie le terrain (pour vis_height).
static func build(c: Course, parent: Node3D, mat: Material) -> Terrain:
	return attach(prepare(c), c, parent, mat)


## Le calcul du maillage (sans toucher à la scène) : peut tourner en arrière-plan pendant qu'on joue le
## trou d'avant (GolfWorld.prefetch). threads : nombre de fils de calcul (-1 = tous).
static func prepare(c: Course, threads := -1) -> Terrain:
	var t := Terrain.new()
	t.course = c
	var m := c.map
	var area := Rect2(m.hx0, m.hy0, m.hstep * (m.hnx - 1), m.hstep * (m.hny - 1))
	t._area = area
	if not m.ponds.is_empty():
		t._build_levels()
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
			# Tuile à bunkers : 0,5 m autour des lèvres seulement, son pourtour reste à 1 m
			var edge_step := maxf(step, 1.0)
			steps[Vector2i(roundi(tx / TILE), roundi(ty / TILE))] = edge_step
			t._jobs.append([tx, ty, n, n, step, cut, false, [], 0.0])
			# Version allégée pour le loin (sauf autour du green) : même pourtour que la tuile fine,
			# sans fente possible avec les voisines
			if not r.intersects(cut.grow(2.0)):
				var cs := 2.0 if step == 0.5 else step * 4.0
				t._jobs[-1].append_array([1, LOD_DIST])
				t._jobs.append([tx, ty, int(TILE / cs), int(TILE / cs), cs, Rect2(), false, [], edge_step, 2, LOD_DIST])
			else:
				t._jobs[-1].append_array([0, 0.0])
			tx += TILE
		ty += TILE
	# Jupe seulement là où les mailles diffèrent (ou au bord du relief) : entre deux tuiles de même
	# maille, les sommets sont exactement les mêmes, sans fente possible (et une jupe se verrait en
	# fil clair le long de la jointure)
	var lod_tiles := {} ## tuiles qui ont une version allégée
	for job in t._jobs:
		if job[9] == 2:
			lod_tiles[Vector2i(roundi(job[0] / TILE), roundi(job[1] / TILE))] = true
	for job in t._jobs:
		var k := Vector2i(roundi(job[0] / TILE), roundi(job[1] / TILE))
		var own: float = job[8] if job[8] > 0.0 else maxf(job[4], 1.0) # maille du bord de la tuile
		var sides := []
		for o in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			# (26 déc.) Jupe aussi entre deux tuiles de même maille quand l'une des deux peut passer en version
			# allégée : sur le téléphone, la jointure entre une tuile fine et sa voisine allégée laissait voir un
			# double trait pointillé en travers de l'allée, tous les 80 m (vidéos du 24 au 26 déc.), alors que les
			# sommets sont les mêmes. La jupe, sous le sol, bouche cette fente.
			sides.append(steps.get(k + o, -1.0) != own or job[9] != 0 or lod_tiles.has(k + o))
		job[7] = sides
	# Le green : 0,25 m de près (le putting y lit les pentes fines), 1 m de loin
	t._jobs.append([cut.position.x, cut.position.y, int(cut.size.x / GREEN_STEP), int(cut.size.y / GREEN_STEP), GREEN_STEP, Rect2(), true, [true, true, true, true], 0.0, 1, LOD_GREEN])
	t._jobs.append([cut.position.x, cut.position.y, int(cut.size.x), int(cut.size.y), 1.0, Rect2(), true, [true, true, true, true], 0.0, 2, LOD_GREEN])
	t._out.resize(t._jobs.size())
	var task := WorkerThreadPool.add_group_task(t._build_job, t._jobs.size(), threads, threads < 0, "terrain")
	WorkerThreadPool.wait_for_group_task_completion(task)
	return t


## Pose dans la scène le maillage calculé par prepare (pour le trou c, le même que celui préparé).
static func attach(t: Terrain, c: Course, parent: Node3D, mat: Material) -> Terrain:
	t.course = c
	var area := t._area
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
		# Fine de près, allégée au loin (distance au centre de la tuile). Pas de marge : avec une marge,
		# une bande de tuiles n'était ni fine ni allégée (on voyait le plateau lointain à travers).
		var job: Array = t._jobs[i]
		if job[9] == 2:
			mi.visibility_range_begin = job[10]
			mi.visibility_range_begin_margin = 0.0
			mi.set_instance_shader_parameter("tuile_allegee", 1.0)
		elif job[9] == 1:
			mi.visibility_range_end = job[10]
			mi.visibility_range_end_margin = 0.0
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


## Creux ajouté aux bunkers : le même que suit la balle qui roule (Course.sand_dip).
func sand_dip(x: float, y: float) -> float:
	return course.sand_dip(x, y)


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


## Grille des niveaux : dans l'eau, la surface du relevé (plate sur un étang, en pente le long d'un
## ruisseau), débarrassée de ses bosses (minimum local) puis prolongée sous la berge et lissée.
func _build_levels() -> void:
	var m := course.map
	_wl_o = Vector2(m.mx0, m.my0)
	_wl_nx = int(m.mnx * m.mres / WL_RES) + 1
	_wl_ny = int(m.mny * m.mres / WL_RES) + 1
	var n := _wl_nx * _wl_ny
	var raw := PackedFloat32Array()
	raw.resize(n)
	var near := PackedByteArray() # 0 loin, 1 près (berge), 2 dans l'eau
	near.resize(n)
	for j in _wl_ny:
		for i in _wl_nx:
			var x := _wl_o.x + i * WL_RES
			var y := _wl_o.y + j * WL_RES
			var ws := m.sdf(CourseMap.Ch.WATER, x, y)
			var k := j * _wl_nx + i
			raw[k] = NAN
			if ws < 0.0:
				near[k] = 2
				raw[k] = course.height(x, y)
			elif ws < 5.0:
				near[k] = 1
	# Minimum local dans l'eau (2 m autour) : les retours du relevé au-dessus de l'eau disparaissent
	var lv := raw.duplicate()
	for j in _wl_ny:
		for i in _wl_nx:
			var k := j * _wl_nx + i
			if near[k] != 2:
				continue
			var lo: float = raw[k]
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var ii := i + di
					var jj := j + dj
					if ii >= 0 and jj >= 0 and ii < _wl_nx and jj < _wl_ny:
						var v := raw[jj * _wl_nx + ii]
						if not is_nan(v):
							lo = minf(lo, v)
			lv[k] = lo
	# Sous la berge : moyenne des voisins déjà connus, de proche en proche
	for pass_i in 6:
		var nxt := lv.duplicate()
		for j in _wl_ny:
			for i in _wl_nx:
				var k := j * _wl_nx + i
				if near[k] != 1 or not is_nan(lv[k]):
					continue
				var sum := 0.0
				var cnt := 0
				for o: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
					var ii: int = i + o.x
					var jj: int = j + o.y
					if ii >= 0 and jj >= 0 and ii < _wl_nx and jj < _wl_ny:
						var v := lv[jj * _wl_nx + ii]
						if not is_nan(v):
							sum += v
							cnt += 1
				if cnt > 0:
					nxt[k] = sum / cnt
		lv = nxt
	for j in _wl_ny:
		for i in _wl_nx:
			var k := j * _wl_nx + i
			if near[k] != 0 and is_nan(lv[k]):
				lv[k] = course.height(_wl_o.x + i * WL_RES, _wl_o.y + j * WL_RES) - 0.3
	# Lissage (3 passes de 3 × 3)
	for pass_i in 3:
		var nxt := lv.duplicate()
		for j in range(1, _wl_ny - 1):
			for i in range(1, _wl_nx - 1):
				var k := j * _wl_nx + i
				if near[k] == 0:
					continue
				var sum := 0.0
				var cnt := 0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						var v := lv[k + dj * _wl_nx + di]
						if not is_nan(v):
							sum += v
							cnt += 1
				nxt[k] = sum / cnt
		lv = nxt
	for k in n:
		if not is_nan(lv[k]):
			lv[k] -= 0.12
	_wl = lv


## Niveau de l'eau en (x, y) (près de l'eau ; ailleurs, la hauteur du sol).
func water_h(x: float, y: float) -> float:
	if _wl.is_empty():
		return course.height(x, y)
	var u := (x - _wl_o.x) / WL_RES
	var v := (y - _wl_o.y) / WL_RES
	var i := clampi(int(floor(u)), 0, _wl_nx - 2)
	var j := clampi(int(floor(v)), 0, _wl_ny - 2)
	var fu := clampf(u - i, 0.0, 1.0)
	var fv := clampf(v - j, 0.0, 1.0)
	var k := j * _wl_nx + i
	var a := _wl[k]
	var b := _wl[k + 1]
	var c := _wl[k + _wl_nx]
	var d := _wl[k + _wl_nx + 1]
	if is_nan(a) or is_nan(b) or is_nan(c) or is_nan(d):
		var best := NAN
		for q in [a, b, c, d]:
			if not is_nan(q):
				best = q if is_nan(best) else minf(best, q)
		return best if not is_nan(best) else course.height(x, y) - 0.3
	return lerpf(lerpf(a, b, fu), lerpf(c, d, fu), fv)


## Le plan d'eau : une grille de WL_RES m à la hauteur de l'eau, sur l'eau et sa berge (le shader
## découpe le bord exact d'après la carte). Par zones de 80 m (une zone hors de l'écran n'est pas dessinée).
func water_meshes() -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if _wl.is_empty():
		return out
	var zones := {}
	var m := course.map
	for j in _wl_ny - 1:
		for i in _wl_nx - 1:
			var x := _wl_o.x + (i + 0.5) * WL_RES
			var y := _wl_o.y + (j + 0.5) * WL_RES
			if m.sdf(CourseMap.Ch.WATER, x, y) > 1.2:
				continue
			var k := j * _wl_nx + i
			var hs := [_wl[k], _wl[k + 1], _wl[k + _wl_nx], _wl[k + _wl_nx + 1]]
			if hs.any(func(h): return is_nan(h)):
				continue
			var z := Vector2i(floori(x / TILE), floori(y / TILE))
			if not zones.has(z):
				zones[z] = PackedVector3Array()
			var x0 := _wl_o.x + i * WL_RES
			var y0 := _wl_o.y + j * WL_RES
			var a := Vector3(x0, hs[0], y0)
			var b := Vector3(x0 + WL_RES, hs[1], y0)
			var c := Vector3(x0, hs[2], y0 + WL_RES)
			var d := Vector3(x0 + WL_RES, hs[3], y0 + WL_RES)
			zones[z].append_array([a, b, c, b, d, c])
	for z in zones:
		var verts: PackedVector3Array = zones[z]
		var norms := PackedVector3Array()
		norms.resize(verts.size())
		norms.fill(Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.append(mesh)
	return out


## Hauteur affichée : celle de la physique, sauf sous l'eau (le fond descend sous le plan d'eau, la
## ligne d'eau suit la berge) et au-delà des arbres (talus boisés qui ferment le paysage, hors jeu).
func _h(x: float, y: float, sand := true) -> float:
	return _shape(x, y, course.height(x, y), sand)


## sand : la tuile peut contenir du sable (sinon, pas besoin de chercher le creux des bunkers).
func _shape(x: float, y: float, h: float, sand := true) -> float:
	var m := course.map
	if sand:
		h -= sand_dip(x, y)
	if not _wl.is_empty():
		var ws := m.sdf(CourseMap.Ch.WATER, x, y)
		if ws < 3.0:
			var lvl := water_h(x, y)
			h = minf(h, lvl - 0.25 + 0.3 * maxf(ws, 0.0) - 1.2 * smoothstep(0.0, 4.0, -ws))
	var e := maxf(absf(x) - BANK_X, maxf(_area.position.y + BANK_END - y, y - (_area.end.y - BANK_END)))
	if e > 0.0:
		var s := smoothstep(0.0, 130.0, e)
		h += s * BANK_H * (0.6 + 0.25 * sin(y * 0.021 + x * 0.013) + 0.15 * sin(y * 0.057 - x * 0.03))
	return h


func _build_job(k: int) -> void:
	var job: Array = _jobs[k]
	if job[9] == 2 and not job[6] and _jobs[k - 1][9] == 1:
		return # bâtie avec la tuile fine (mêmes hauteurs)
	var x0: float = job[0]
	var y0: float = job[1]
	var nx: int = job[2]
	var ny: int = job[3]
	var s: float = job[4]
	var cut: Rect2 = job[5]
	var is_green: bool = job[6]
	var maybe_sand := s == 0.5 or is_green
	# Hauteurs avec une rangée de plus tout autour (pour les normales)
	var w := nx + 3
	var hs := PackedFloat32Array()
	hs.resize(w * (ny + 3))
	for j in ny + 3:
		for i in w:
			hs[j * w + i] = _h(x0 + (i - 1) * s, y0 + (j - 1) * s, maybe_sand)
	if job[9] == 1 and not is_green:
		_build_coarse(k + 1, hs, w, s)
	if s == 0.5 and not is_green:
		_build_sand_tile(k, hs, w)
		return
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


## Tuile à bunkers : grille de 0,5 m, mais seules les cases de 1 m proches d'une lèvre de sable
## (où le creux descend) sont fines ; les autres restent à 1 m. Entre une case fine et une case de
## 1 m, le sommet du milieu de l'arête est posé sur la droite (comme au bord du green) et la case
## de 1 m l'inclut en éventail : aucune fente. Le pourtour de la tuile est à 1 m.
func _build_sand_tile(k: int, hs: PackedFloat32Array, w: int) -> void:
	var job: Array = _jobs[k]
	var x0: float = job[0]
	var y0: float = job[1]
	var n: int = job[2] # sommets 0..n à 0,5 m
	var cut: Rect2 = job[5]
	var nc := n / 2 # cases de 1 m
	var fine := PackedByteArray()
	fine.resize(nc * nc)
	for cj in nc:
		for ci in nc:
			var sd := course.map.sdf(CourseMap.Ch.SAND, x0 + ci + 0.5, y0 + cj + 0.5)
			# Une case du rectangle du green n'est pas fine : le bord du green suit des droites de 1 m, la tuile aussi
			# (sinon, une fente laissait voir le ciel dans une fosse à cheval sur ce bord)
			var au_green := cut.size.x > 0.0 and cut.has_point(Vector2(x0 + ci + 0.5, y0 + cj + 0.5))
			fine[cj * nc + ci] = 1 if (sd > -2.9 and sd < 0.9 and not au_green) else 0
	# Milieux d'arêtes qui ne sont pas entre deux cases fines : sur la droite
	for j in n + 1:
		for i in n + 1:
			var oi := i % 2
			var oj := j % 2
			if oi == oj:
				continue # coin de case (exact) ou centre (traité plus bas)
			var keep := false
			if oi == 1: # arête horizontale : cases dessous (j-1) et dessus (j)
				keep = _fine(fine, nc, i / 2, j / 2 - 1) and _fine(fine, nc, i / 2, j / 2)
				if not keep:
					hs[(j + 1) * w + i + 1] = 0.5 * (hs[(j + 1) * w + i - 1 + 1] + hs[(j + 1) * w + i + 1 + 1])
			else:
				keep = _fine(fine, nc, i / 2 - 1, j / 2) and _fine(fine, nc, i / 2, j / 2)
				if not keep:
					hs[(j + 1) * w + i + 1] = 0.5 * (hs[(j - 1 + 1) * w + i + 1] + hs[(j + 1 + 1) * w + i + 1])
	for cj in nc:
		for ci in nc:
			if fine[cj * nc + ci] == 0:
				var i := ci * 2
				var j := cj * 2
				hs[(j + 1 + 1) * w + i + 1 + 1] = 0.25 * (hs[(j + 1) * w + i + 1] + hs[(j + 1) * w + i + 2 + 1] + hs[(j + 2 + 1) * w + i + 1] + hs[(j + 2 + 1) * w + i + 2 + 1])
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize((n + 1) * (n + 1))
	norms.resize(verts.size())
	for j in n + 1:
		for i in n + 1:
			var c := (j + 1) * w + i + 1
			# Normales sur 1 m (lisses, les mêmes que la tuile voisine au bord)
			var gx := (hs[c + 1] - hs[c - 1]) / 1.0
			var gy := (hs[c + w] - hs[c - w]) / 1.0
			if i % 2 == 0 and j % 2 == 0 and (i == 0 or j == 0 or i == n or j == n):
				gx = (_h(x0 + i * 0.5 + 1.0, y0 + j * 0.5) - _h(x0 + i * 0.5 - 1.0, y0 + j * 0.5)) / 2.0
				gy = (_h(x0 + i * 0.5, y0 + j * 0.5 + 1.0) - _h(x0 + i * 0.5, y0 + j * 0.5 - 1.0)) / 2.0
			var v := j * (n + 1) + i
			verts[v] = Vector3(x0 + i * 0.5, hs[c], y0 + j * 0.5)
			norms[v] = Vector3(-gx, 1.0, -gy).normalized()
	var idx := PackedInt32Array()
	var has_cut := cut.size.x > 0.0
	for cj in nc:
		for ci in nc:
			if has_cut and cut.has_point(Vector2(x0 + ci + 0.5, y0 + cj + 0.5)):
				continue
			var i := ci * 2
			var j := cj * 2
			if fine[cj * nc + ci] == 1:
				for dj in 2:
					for di in 2:
						var a: int = (j + dj) * (n + 1) + i + di
						idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
				continue
			# Case de 1 m : ses coins, plus les milieux d'arête partagés avec une case fine
			var ring := PackedInt32Array([(j) * (n + 1) + i])
			var any := false
			if _fine(fine, nc, ci, cj - 1):
				ring.append((j) * (n + 1) + i + 1); any = true
			ring.append((j) * (n + 1) + i + 2)
			if _fine(fine, nc, ci + 1, cj):
				ring.append((j + 1) * (n + 1) + i + 2); any = true
			ring.append((j + 2) * (n + 1) + i + 2)
			if _fine(fine, nc, ci, cj + 1):
				ring.append((j + 2) * (n + 1) + i + 1); any = true
			ring.append((j + 2) * (n + 1) + i)
			if _fine(fine, nc, ci - 1, cj):
				ring.append((j + 1) * (n + 1) + i); any = true
			if not any:
				var a: int = (j) * (n + 1) + i
				idx.append_array([a, a + 2, a + 2 * (n + 1), a + 2, a + 2 * (n + 1) + 2, a + 2 * (n + 1)])
				continue
			var ctr: int = (j + 1) * (n + 1) + i + 1
			for q in ring.size():
				_tri(verts, idx, ctr, ring[q], ring[(q + 1) % ring.size()])
	var sides: Array = job[7]
	var edges := []
	if sides[0]:
		edges.append(range(0, n + 1).map(func(i): return i))
	if sides[1]:
		edges.append(range(0, n + 1).map(func(j): return j * (n + 1) + n))
	if sides[2]:
		edges.append(range(n, -1, -1).map(func(i): return n * (n + 1) + i))
	if sides[3]:
		edges.append(range(n, -1, -1).map(func(j): return j * (n + 1)))
	for e in edges:
		_skirt(verts, norms, idx, e, n, n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	_out[k] = arrays


static func _fine(fine: PackedByteArray, nc: int, ci: int, cj: int) -> bool:
	return ci >= 0 and cj >= 0 and ci < nc and cj < nc and fine[cj * nc + ci] == 1


## Tuile allégée : intérieur à la grande maille, mais le pourtour garde les sommets de la tuile fine
## (une bande de triangles relie les deux) : elle se raccorde sans fente aux tuiles voisines, fines
## ou allégées.
## hs : hauteurs de la tuile fine (maille gs, une rangée de plus tout autour), reprises telles quelles.
func _build_coarse(k: int, hs: PackedFloat32Array, w: int, gs: float) -> void:
	var job: Array = _jobs[k]
	var x0: float = job[0]
	var y0: float = job[1]
	var nc: int = job[2]
	var cs: float = job[4]
	var fs: float = job[8]
	var nf := int(TILE / fs)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var add := func(x: float, y: float) -> int:
		var c := (roundi((y - y0) / gs) + 1) * w + roundi((x - x0) / gs) + 1
		var gx := (hs[c + 1] - hs[c - 1]) / (2.0 * gs)
		var gy := (hs[c + w] - hs[c - w]) / (2.0 * gs)
		verts.append(Vector3(x, hs[c], y))
		norms.append(Vector3(-gx, 1.0, -gy).normalized())
		return verts.size() - 1
	# Intérieur : grille grossière de 1 à nc-1
	var m := nc - 1 # sommets par côté de la grille intérieure
	var inner := PackedInt32Array()
	inner.resize(m * m)
	for j in m:
		for i in m:
			inner[j * m + i] = add.call(x0 + (i + 1) * cs, y0 + (j + 1) * cs)
	for j in m - 1:
		for i in m - 1:
			var a := inner[j * m + i]
			var b := inner[j * m + i + 1]
			var c := inner[(j + 1) * m + i]
			var d := inner[(j + 1) * m + i + 1]
			idx.append_array([a, b, c, b, d, c])
	# Pourtour fin (dans l'ordre : bas, droite, haut, gauche), chacun relié à la rangée intérieure
	var ring := []
	for e in 4:
		var outer := PackedInt32Array()
		var inn := PackedInt32Array()
		for q in nf + 1:
			var u := q * fs
			var pt: Vector2 = [Vector2(x0 + u, y0), Vector2(x0 + TILE, y0 + u), Vector2(x0 + TILE - u, y0 + TILE), Vector2(x0, y0 + TILE - u)][e]
			outer.append(add.call(pt.x, pt.y))
		for q in m:
			var ii: int = [q, m - 1, m - 1 - q, 0][e]
			var jj: int = [0, q, m - 1, m - 1 - q][e]
			inn.append(inner[jj * m + ii])
		ring.append(outer)
		# Bande : on avance sur les deux bords selon la position le long du côté
		var a := 0
		var b := 0
		while a < nf or b < m - 1:
			var ta := float(a + 1) / nf
			var tb := float(b + 1 + 1) * cs / TILE
			if b >= m - 1 or (a < nf and ta <= tb):
				_tri(verts, idx, outer[a], outer[a + 1], inn[b])
				a += 1
			else:
				_tri(verts, idx, outer[a], inn[b + 1], inn[b])
				b += 1
	var sides: Array = job[7]
	for e in 4:
		if sides[e]:
			var edge := []
			for v in ring[e]:
				edge.append(v)
			_skirt_free(verts, norms, idx, edge, [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][e])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	_out[k] = arrays


## Triangle dans le même sens que ceux de la grille (face vers le haut du même côté).
static func _tri(verts: PackedVector3Array, idx: PackedInt32Array, a: int, b: int, c: int) -> void:
	var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	if n.y < 0.0:
		idx.append_array([a, b, c])
	else:
		idx.append_array([a, c, b])


func _skirt_free(verts: PackedVector3Array, norms: PackedVector3Array, idx: PackedInt32Array, edge: Array, out: Vector3) -> void:
	var base := verts.size()
	for v: int in edge:
		verts.append(verts[v] - Vector3(0, SKIRT_TOP, 0))
		norms.append(norms[v])
		verts.append(verts[v] + out * SKIRT_OUT - Vector3(0, SKIRT, 0))
		norms.append(norms[v])
	for q in edge.size() - 1:
		var a := base + q * 2
		var b := a + 2
		idx.append_array([a, b, a + 1, b, b + 1, a + 1])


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
			verts.append(Vector3(x, _shape(x, y, m.base_height(x, y), false) - 0.8, y))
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
