extends SceneTree
## Exporte, pour Blender, le sol d'un trou tel que le jeu l'affiche (outil de développement).
##   godot --headless --path . --script res://tools/blender/hauteurs.gd -- 2 /tmp/trou_02
## Écrit <sortie>.f32 (altitudes du sol affiché, float32, lignes = y croissants) et <sortie>.json
## (grille, arbres et arbustes avec l'altitude de leur pied, départ, green, drapeau).

const RES := 0.5
const MARGIN := 24.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 2
	var out: String = args[1] if args.size() > 1 else "/tmp/trou_%02d" % n
	var c := Course.from_map("longchamp", n)
	var holder := Node3D.new()
	root.add_child(holder)
	var t := Terrain.build(c, holder, StandardMaterial3D.new())
	var m := c.map
	var x0 := m.mx0 - MARGIN
	var y0 := m.my0 - MARGIN
	var nx := int((m.mnx * m.mres + 2.0 * MARGIN) / RES) + 1
	var ny := int((m.mny * m.mres + 2.0 * MARGIN) / RES) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * ny)
	for j in ny:
		for i in nx:
			var x := x0 + i * RES
			var y := y0 + j * RES
			hs[j * nx + i] = t.vis_height(x, y)
	var f := FileAccess.open(out + ".f32", FileAccess.WRITE)
	f.store_buffer(hs.to_byte_array())
	f.close()
	var trees := []
	var placed := [] ## les vrais modèles, placés comme game/world/forest.gd (_tree) : [modèle, base (9), origine (3)]
	for tr in m.trees():
		var x: float = tr[0]
		var y: float = tr[1]
		var h: float = tr[4] if tr.size() > 4 else 12.0
		var r: float = tr[5] if tr.size() > 4 else 4.0
		var z := c.height(x, y)
		trees.append([x, y, z, int(tr[2]), h, r])
		var rnd := TreeField.hash01(roundi(x * 10.0), roundi(y * 10.0), 7)
		var mi := Forest.pick(int(tr[2]), rnd)
		var md: TreeModels.Model = TreeModels.get_model(mi)
		var sy := h / md.height
		var mr := maxf(md.crown_r.x, md.crown_r.z)
		var sxz := clampf(r / mr, sy * 0.7, sy * 1.35)
		var yaw := fmod(rnd * 113.7, 1.0) * TAU
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sxz, sy, sxz))
		var off := Basis(Vector3.UP, yaw) * Vector3(md.crown_c.x * sxz, 0.0, md.crown_c.z * sxz)
		var p := Vector3(x, z, y) - off - Vector3(0, 0.15, 0)
		placed.append([mi, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, p.x, p.y, p.z])
	var shrubs := []
	for b in m.data.get("arbustes", []):
		var x: float = b[0]
		var y: float = b[1]
		shrubs.append([x, y, c.height(x, y), clampf(float(b[2]) * 0.45, 1.0, 2.6)])
	var info := {
		"trou": n, "x0": x0, "y0": y0, "res": RES, "nx": nx, "ny": ny,
		"carte": [m.mx0, m.my0, m.mnx * m.mres, m.mny * m.mres],
		"depart": [c.tee_x, c.tee_y, c.height(c.tee_x, c.tee_y)],
		"green": [c.green_cx, c.green_cy, c.green_half.x, c.green_half.y],
		"drapeau": [c.hole_x, c.hole_y],
		"axe": [c.green_cx - c.tee_x, c.green_cy - c.tee_y],
		"arbres": trees, "modeles": placed, "arbustes": shrubs,
	}
	var fj := FileAccess.open(out + ".json", FileAccess.WRITE)
	fj.store_string(JSON.stringify(info))
	fj.close()
	print("trou %d : %dx%d points, %d arbres -> %s" % [n, nx, ny, trees.size(), out])
	quit()
