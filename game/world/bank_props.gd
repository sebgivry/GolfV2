class_name BankProps
extends RefCounted
## Berges du style dessin : roseaux, pierres, touffes d'herbe et nénuphars semés le long de l'eau (modèles :
## tools/blender/berges.py). Purement visuel. Le long de l'allée, la berge reste dégagée : on lit le bord
## de l'eau et rien ne cache la balle. Fondu par zones de 60 m (un appel de dessin chacune).

const FICHIER := "res://assets/parcours/objets/berges.glb"
const ZONE := 60.0
const PAS := 2.2


static func build(c: Course, ground: Terrain, parent: Node3D, terrain_mat: ShaderMaterial) -> void:
	if c.map == null or not ResourceLoader.exists(FICHIER):
		return
	var scene := (load(FICHIER) as PackedScene).instantiate()
	var modeles := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		modeles[String(mi.name)] = mi.mesh.surface_get_arrays(0)
	scene.free()
	var m := c.map
	var zones := {}
	var nx := int(m.mnx * m.mres / PAS)
	var ny := int(m.mny * m.mres / PAS)
	for j in ny:
		for i in nx:
			var h1 := TreeField.hash01(i, j, 41)
			var h2 := TreeField.hash01(i, j, 42)
			var h3 := TreeField.hash01(i, j, 43)
			var x := m.mx0 + (i + h1) * PAS
			var y := m.my0 + (j + h2) * PAS
			var d := m.sdf(CourseMap.Ch.WATER, x, y)
			if d > 1.6 or d < -4.5:
				continue
			# Pente de la distance : ramène le point sur la rive
			var g := Vector2(m.sdf(CourseMap.Ch.WATER, x + 0.5, y) - m.sdf(CourseMap.Ch.WATER, x - 0.5, y),
				m.sdf(CourseMap.Ch.WATER, x, y + 0.5) - m.sdf(CourseMap.Ch.WATER, x, y - 0.5))
			if g.length() < 0.4:
				continue
			g = g.normalized()
			# Groupes : grandes plages de roseaux, de pierres, ou nues (bruit lent le long de la rive)
			var grp := sin(x * 0.11 + 1.3) * cos(y * 0.093 - 0.4) + 0.5 * sin((x + y) * 0.23)
			var jeu := minf(m.sdf(CourseMap.Ch.FAIRWAY, x, y), Vector2(x - c.green_cx, y - c.green_cy).length() - 24.0)
			var nom := ""
			var cible := 0.0 # distance voulue au bord (+ : sur la berge)
			var k := 0.85 + 0.45 * h3
			if d < -1.2:
				if grp < 0.15 or h3 > 0.30:
					continue
				nom = "nenuphars_a" if h1 < 0.5 else "nenuphars_b"
				cible = d
			elif jeu < 7.0:
				if h3 > 0.16:
					continue
				nom = "pierres_b" if h1 < 0.6 else "herbes"
				cible = 0.15
				k *= 0.7
			elif grp > 0.25:
				if h3 > 0.80:
					continue
				nom = ["roseaux_a", "roseaux_b", "roseaux_b", "herbes"][int(h1 * 4.0)]
				cible = -0.35 + 0.8 * h2
			elif grp < -0.35:
				if h3 > 0.50:
					continue
				nom = "pierres_a" if h1 < 0.5 else "pierres_b"
				cible = 0.1
			else:
				if h3 > 0.45:
					continue
				nom = "herbes"
				cible = 0.5 + 0.5 * h2
			var p := Vector2(x, y) + g * (cible - d)
			var sol := ground.vis_height(p.x, p.y)
			var z := maxf(sol, ground.water_h(p.x, p.y) - (0.0 if nom.begins_with("nenu") else 0.12))
			var t := Transform3D(Basis(Vector3.UP, h2 * TAU).scaled(Vector3.ONE * k), Vector3(p.x, z, p.y))
			var key := Vector2i(floori(p.x / ZONE), floori(p.y / ZONE))
			if not zones.has(key):
				zones[key] = []
			zones[key].append([t, modeles[nom]])
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/tee_props.gdshader")
	mat.set_shader_parameter("grain", load("res://assets/parcours/objets/grain_objets.png"))
	for k: String in ["baked_light", "baked_origin", "baked_size", "use_baked"]:
		mat.set_shader_parameter(k, terrain_mat.get_shader_parameter(k))
	for key in zones:
		parent.add_child(_zone_mesh(zones[key], mat))


static func _zone_mesh(list: Array, mat: Material) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for e: Array in list:
		var t: Transform3D = e[0]
		var a: Array = e[1]
		var base := verts.size()
		verts.append_array(t * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		norms.append_array(Transform3D(t.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		cols.append_array(a[Mesh.ARRAY_COLOR])
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		for q in (a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array):
			uv2.append(Vector2(q.x, 0.0))
		for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
			idx.append(base + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 130.0
	return mi
