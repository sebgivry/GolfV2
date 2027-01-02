extends SceneTree
## Sème la petite flore d'un trou (touffes, fleurs, fougères, ourlets d'herbe), une fois pour toutes, hors du jeu :
##   godot --headless --path . --script res://tools/blender/semer_flore.gd -- 2
## Écrit data/longchamp/trou_NN_flore.bin : par modèle (flore.py) et par zone, 8 nombres par plante : x, hauteur, y,
## rotation, échelle, distance d'effacement (m), part de couleur d'allée (0 rough, 1 allée), teinte. Lu par
## game/world/flore.gd. À relancer quand le relief, la carte ou les arbres du trou changent.

const ZONE := 50.0

var c: Course
var m: CourseMap
var t: Terrain
var zones := {}
var total := {}
var axe := PackedVector2Array()


func _initialize() -> void:
	var n := int(OS.get_cmdline_user_args()[0])
	var env := OS.get_environment("PARCOURS")
	c = Course.from_map(env if env != "" else "longchamp", n)
	var sortie := "res://data/%s/trou_%02d_flore.bin" % [c.map.course_name, n]
	m = c.map
	var h := Node3D.new()
	root.add_child(h)
	t = Terrain.build(c, h, StandardMaterial3D.new())
	for q in m.data.get("axe", []):
		axe.append(Vector2(q[0], q[1]))
	_rough()
	_arbres()
	_bords()
	_betes()
	var f := FileAccess.open_compressed(sortie, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var(zones)
	f.close()
	var s := 0
	for k in total:
		s += total[k]
	print("trou %d : %d plantes %s, %d o" % [n, s, total, FileAccess.get_file_as_bytes(sortie).size()])
	quit()


func _h(i: int, j: int, k: int) -> float:
	return TreeField.hash01(i, j, k)


func _pose(nom: String, x: float, y: float, yaw: float, ech: float, fin: float, allee := 0.0, teinte := 1.0) -> void:
	var z := Vector2i(floori(x / ZONE), floori(y / ZONE))
	if not zones.has(nom):
		zones[nom] = {}
	if not zones[nom].has(z):
		zones[nom][z] = PackedFloat32Array()
	var a: PackedFloat32Array = zones[nom][z]
	a.append_array(PackedFloat32Array([x, t.vis_height(x, y), y, yaw, ech, fin, allee, teinte]))
	zones[nom][z] = a
	total[nom] = total.get(nom, 0) + 1


## Distance à la ligne de jeu (m) : on ne garnit que ce trou, pas les allées voisines.
func _loin(x: float, y: float) -> float:
	var best := INF
	for i in axe.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(Vector2(x, y), axe[i], axe[i + 1]).distance_squared_to(Vector2(x, y)))
	return sqrt(best)


## Distance au bord du green (m), collet compris ; grand loin du green.
func _green(x: float, y: float) -> float:
	var gx := x - c.green_origin_x()
	var gy := y - c.green_origin_y()
	if gx < 0.0 or gy < 0.0 or gx > m.green_w or gy > m.green_h:
		return 9.0
	return m.green_sdf(gx, gy)


## Bruit doux (0..1) pour grouper les plantes en plages.
func _plage(x: float, y: float, k: float) -> float:
	return 0.5 + 0.25 * (sin(x * k + 1.7 * sin(y * k * 0.7)) + sin(y * k * 1.13 + 1.3 * sin(x * k * 0.6 + 2.0)))


func _libre(x: float, y: float) -> bool:
	if absf(x - c.tee_x) < 5.4 and absf(y - c.tee_y) < 7.4:
		return false
	return m.sdf(CourseMap.Ch.SAND, x, y) > 0.5 and m.sdf(CourseMap.Ch.WATER, x, y) > 0.9 \
		and m.sdf(CourseMap.Ch.OTHER_GREEN, x, y) > 1.3 and _green(x, y) > 2.6


func _rough() -> void:
	const PAS := 1.05
	for j in int(m.mny * m.mres / PAS):
		for i in int(m.mnx * m.mres / PAS):
			var x := m.mx0 + (i + _h(i, j, 1)) * PAS
			var y := m.my0 + (j + _h(i, j, 2)) * PAS
			var fw := m.sdf(CourseMap.Ch.FAIRWAY, x, y)
			if fw < 2.1:
				continue
			var dg := Vector2(x - c.green_cx, y - c.green_cy).length()
			var dt := Vector2(x - c.tee_x, y - c.tee_y).length()
			var jeu := minf(fw, minf(dg - 24.0, dt - 14.0))
			if jeu > 24.0 or _loin(x, y) > 52.0:
				continue
			var r := _h(i, j, 3)
			var p := _plage(x, y, 0.16)
			if r > 0.26 + 0.60 * p * p + 0.12 * smoothstep(2.0, 9.0, fw) or not _libre(x, y) or m.paille(x, y) > 0.35:
				continue
			var q := _h(i, j, 4)
			var yaw := _h(i, j, 5) * TAU
			var fin := 30.0 + 62.0 * _h(i, j, 6)
			var tn := 0.86 + 0.28 * _h(i, j, 7)
			var fl := _plage(x + 40.0, y - 17.0, 0.085)
			if fw > 4.0 and fl > 0.62 and q < 0.42:
				_pose(["marguerites", "boutons_or", "violettes"][int(_plage(x, y, 0.05) * 5.0) % 3], x, y, yaw, 0.95 + 0.5 * q, fin + 22.0, 0.0, tn)
			elif fw > 11.0 and q < 0.30 + 0.3 * p:
				_pose("herbe_c", x, y, yaw, 0.75 + 0.45 * _h(i, j, 8), fin + 12.0, 0.0, tn)
			else:
				_pose("herbe_a" if fw < 5.0 or q < 0.5 else "herbe_b", x, y, yaw, 0.8 + 0.55 * _h(i, j, 8), fin, 0.0, tn)


func _arbres() -> void:
	for tr in m.trees():
		var x0: float = tr[0]
		var y0: float = tr[1]
		var fw := m.sdf(CourseMap.Ch.FAIRWAY, x0, y0)
		if _loin(x0, y0) > 62.0:
			continue
		var a := roundi(x0 * 10.0)
		var b := roundi(y0 * 10.0)
		var rnd := _h(a, b, 7)
		var mi := Forest.pick(int(tr[2]), rnd, true, Forest.sud(m))
		var conif := (mi >= TreeModels.SAPIN_A and mi <= TreeModels.SAPIN_C) or mi >= TreeModels.PIN
		for k in 5 + int(_h(a, b, 20) * 4.0):
			var q := _h(a, b, 30 + k)
			var an := k * 2.39996 + rnd * TAU
			var ray := 0.50 + 1.25 * _h(a, b, 50 + k)
			var x := x0 + cos(an) * ray
			var y := y0 + sin(an) * ray
			if not _libre(x, y) or m.sdf(CourseMap.Ch.FAIRWAY, x, y) < 1.9:
				continue
			var nom := "herbe_b"
			var ech := 0.8 + 0.5 * _h(a, b, 70 + k)
			if q < 0.50 and m.paille(x, y) > 0.5:
				continue # aiguilles de pin : pas d'herbe ni de fougère
			if q < 0.26:
				nom = "fougere"
				ech *= 0.95
			elif q < 0.50:
				nom = "herbe_c"
				ech *= 0.8
			elif q < 0.66 and not conif:
				nom = "feuilles"
			elif q < 0.72:
				nom = "champignons"
				ech *= 1.5
			elif q < 0.79:
				nom = "cailloux"
			_pose(nom, x, y, q * 40.0, ech, 48.0 + 30.0 * _h(a, b, 90 + k), 0.0, 0.85 + 0.25 * q)
		# De loin en loin, une souche ou une bûche moussue
		var s := _h(a, b, 99)
		if s < 0.07:
			var an2 := s * 900.0
			var x2 := x0 + cos(an2) * 3.2
			var y2 := y0 + sin(an2) * 3.2
			if _libre(x2, y2) and m.sdf(CourseMap.Ch.FAIRWAY, x2, y2) > 5.0:
				_pose("souche" if s < 0.035 else "buche", x2, y2, an2, 1.0, 95.0)


## Canards sur l'eau près du jeu, papillons au-dessus des fleurs, oiseaux haut dans le ciel (game/world/vie.gdshader).
func _betes() -> void:
	var poses := PackedVector2Array()
	for k in 6000:
		var x := m.mx0 + 8.0 + _h(k, 1, 5) * (m.mnx * m.mres - 16.0)
		var y := m.my0 + 8.0 + _h(k, 2, 5) * (m.mny * m.mres - 16.0)
		var p := Vector2(x, y)
		if poses.size() >= 14 or m.sdf(CourseMap.Ch.WATER, x, y) > -3.2 or _loin(x, y) > 75.0:
			continue
		var pres := 0
		for q in poses:
			if q.distance_to(p) < 3.5 or (q.distance_to(p) < 22.0 and _h(k, 3, 5) > 0.25):
				pres = 1
		if pres == 0:
			poses.append(p)
			_pose("canard", x, y, _h(k, 4, 5) * TAU, 1.25 + 0.2 * _h(k, 5, 5), 120.0)
			var a: PackedFloat32Array = zones["canard"][Vector2i(floori(x / ZONE), floori(y / ZONE))]
			a[a.size() - 7] = t.water_h(x, y)
			zones["canard"][Vector2i(floori(x / ZONE), floori(y / ZONE))] = a
	for nom: String in ["marguerites", "violettes"]:
		for z in zones.get(nom, {}).keys():
			var a: PackedFloat32Array = zones[nom][z]
			for i in range(0, a.size() / 8, 11):
				_pose("papillon", a[i * 8], a[i * 8 + 2], a[i * 8 + 3], 1.3 + 0.6 * _h(i, z.x, 8), 45.0, 0.0, 0.8 + 0.4 * _h(i, z.y, 9))
	for k in 11:
		var milieu := axe[axe.size() * (2 + k % 3) / 5]
		_pose("oiseau", milieu.x + 30.0 * (_h(k, 1, 6) - 0.5), milieu.y + 40.0 * (_h(k, 2, 6) - 0.5), _h(k, 3, 6) * TAU, 1.1 + 0.4 * _h(k, 4, 6), 600.0, _h(k, 5, 6))


## Ourlets : frange d'herbe au bord du collet du green, des fosses de sable et de la 1re coupe.
func _bords() -> void:
	var col := Green.COLLAR * Green.EDGE_UNIT
	_suivre(func(x: float, y: float) -> float: return _green(x, y) - col - 0.05, Rect2(c.green_origin_x(), c.green_origin_y(), m.green_w, m.green_h),
		func(x: float, y: float) -> bool: return m.sdf(CourseMap.Ch.FAIRWAY, x, y) > 0.8 and m.sdf(CourseMap.Ch.SAND, x, y) > 0.2, 0.24, 1.0, 50.0, 0.35)
	var tout := Rect2(m.mx0 + 2.0, m.my0 + 2.0, m.mnx * m.mres - 4.0, m.mny * m.mres - 4.0)
	# (Plus d'ourlet au bord des fosses depuis le 21 déc. : le contour du sable doit rester net et
	# bien dessiné ; c'est la lèvre peinte du sol, terrain.gdshader, qui le marque.)
	_suivre(func(x: float, y: float) -> float: return m.sdf(CourseMap.Ch.FAIRWAY, x, y) - 1.78, tout,
		func(x: float, y: float) -> bool: return _green(x, y) > 1.6 and m.sdf(CourseMap.Ch.SAND, x, y) > 0.3 and m.sdf(CourseMap.Ch.WATER, x, y) > 0.8 and _loin(x, y) < 52.0, 0.33, 0.95, 46.0, 0.2)


## Suit la ligne f = 0 : cases de pas m, point ramené sur la ligne, un ourlet par case.
func _suivre(f: Callable, r: Rect2, garde: Callable, pas: float, ech: float, fin: float, allee: float) -> void:
	const GROS := 4.0
	var pris := {}
	for gj in int(r.size.y / GROS) + 1:
		for gi in int(r.size.x / GROS) + 1:
			var ox := r.position.x + gi * GROS
			var oy := r.position.y + gj * GROS
			if absf(f.call(ox + GROS * 0.5, oy + GROS * 0.5)) > GROS * 1.1 and r.size.x > 60.0:
				continue
			var n := int(GROS / pas)
			for j in n:
				for i in n:
					var x := ox + (i + 0.5) * pas
					var y := oy + (j + 0.5) * pas
					var d: float = f.call(x, y)
					if absf(d) > pas:
						continue
					var g := Vector2(f.call(x + 0.2, y) - f.call(x - 0.2, y), f.call(x, y + 0.2) - f.call(x, y - 0.2)) / 0.4
					if g.length() < 0.3 or g.length() > 2.0:
						continue
					g = g.normalized()
					x -= g.x * d
					y -= g.y * d
					var k := Vector2i(floori(x / pas), floori(y / pas))
					if pris.has(k) or absf(f.call(x, y)) > 0.06 or not garde.call(x, y):
						continue
					pris[k] = true
					var a := _h(k.x, k.y, 61)
					# Penché vers le côté ras : -Y du modèle (+Z dans Godot) = -g
					_pose("ourlet", x, y, atan2(-g.x, -g.y) + (a - 0.5) * 0.5, ech * (0.8 + 0.45 * _h(k.x, k.y, 62)), fin * (0.7 + 0.6 * a), allee, 0.9 + 0.2 * _h(k.x, k.y, 63))
