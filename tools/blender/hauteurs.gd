extends SceneTree
## Exporte, pour Blender, le sol d'un trou tel que le jeu l'affiche (outil de développement).
##   godot --headless --path . --script res://tools/blender/hauteurs.gd -- 2 /tmp/trou_02 [dessin]
## « dessin » : trou au style vif, arbres et arbustes sculptés (arbres.py).
## Écrit <sortie>.f32 (altitudes du sol affiché, float32, lignes = y croissants) et <sortie>.json
## (grille, arbres et arbustes avec l'altitude de leur pied, départ, green, drapeau).

const RES := 0.5
const MARGIN := 24.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 2
	var out: String = args[1] if args.size() > 1 else "/tmp/trou_%02d" % n
	var toon := args.size() > 2 and args[2] == "dessin"
	var env := OS.get_environment("PARCOURS")
	var c := Course.from_map(env if env != "" else "longchamp", n)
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
		var mi := Forest.pick(int(tr[2]), rnd, toon, Forest.sud(c.map))
		var tf := Forest.placement(mi, Vector3(x, z, y), h, r, rnd, toon)
		var bs := tf.basis
		var p := tf.origin
		placed.append([mi, bs.x.x, bs.x.y, bs.x.z, bs.y.x, bs.y.y, bs.y.z, bs.z.x, bs.z.y, bs.z.z, p.x, p.y, p.z])
	var shrubs := []
	for b in m.data.get("arbustes", []):
		var x: float = b[0]
		var y: float = b[1]
		var bh := Forest.shrub_h(b)
		shrubs.append([x, y, c.height(x, y), bh])
		if toon: # arbustes stylisés : un modèle comme les arbres (game/world/forest.gd, build)
			var rb := TreeField.hash01(roundi(x * 10.0), roundi(y * 10.0), 3)
			var mb := TreeModels.AZALEE if b.size() > 3 else TreeModels.BUISSON
			var tb := Forest.placement(mb, Vector3(x, c.height(x, y), y), bh, bh * (0.8 if b.size() > 3 else 0.65), rb, true)
			var q := tb.basis
			placed.append([mb, q.x.x, q.x.y, q.x.z, q.y.x, q.y.y, q.y.z, q.z.x, q.z.y, q.z.z,
				tb.origin.x, tb.origin.y, tb.origin.z])
	var info := {
		"trou": n, "dossier": CourseMap.baked_dir(c.map.course_name, n).trim_prefix("res://").trim_suffix("/"), "x0": x0, "y0": y0, "res": RES, "nx": nx, "ny": ny,
		"carte": [m.mx0, m.my0, m.mnx * m.mres, m.mny * m.mres],
		"depart": [c.tee_x, c.tee_y, c.height(c.tee_x, c.tee_y)],
		"green": [c.green_cx, c.green_cy, c.green_half.x, c.green_half.y],
		"drapeau": [c.hole_x, c.hole_y],
		"axe": [c.green_cx - c.tee_x, c.green_cy - c.tee_y],
		"arbres": trees, "modeles": placed, "arbustes": shrubs, "dessin": toon,
	}
	var fj := FileAccess.open(out + ".json", FileAccess.WRITE)
	fj.store_string(JSON.stringify(info))
	fj.close()
	print("trou %d : %dx%d points, %d arbres -> %s" % [n, nx, ny, trees.size(), out])
	quit()
