class_name Horizon
extends RefCounted
## L'horizon réel autour du club (data/<parcours>/course.json, « horizon ») : chaque bande de distance
## (0,8-3 km, 3-10 km, 10-45 km) devient une couronne de collines posée à quelques centaines de mètres,
## qui garde l'angle réel de la crête vue du parcours. Couleurs déjà fondues dans la brume.


static func build(c: Course, parent: Node3D, vif := false) -> void:
	var hz: Dictionary = CourseMap.course_data(c.map.course_name).get("horizon", {})
	if hz.is_empty():
		return
	var az: Array = hz.az_deg
	var cap := deg_to_rad(float(c.map.data.cap_deg))
	var fwd := Vector2(sin(cap), cos(cap))
	var lft := Vector2(-fwd.y, fwd.x)
	var eye := float(hz.oeil_m) - float(c.map.data.get("altitude_depart", hz.oeil_m))
	var center := Vector2(0.0, c.length * 0.5)
	var radii := [700.0, 950.0, 1250.0]
	var haze := Color("#c4dbee")
	var cols := [[Color("#2e5a2a"), 0.30], [Color("#3c6247"), 0.52], [Color("#5a7590"), 0.72]]
	if vif: # style dessin : collines bleutées et claires, de la couleur du bas du ciel peint
		haze = Color("#cce8f7")
		cols = [[Color("#4f9a55"), 0.62], [Color("#5c9f8c"), 0.72], [Color("#6f9fcb"), 0.80]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in range(2, -1, -1):
		var angs: Array = hz.bandes[b].angles
		var rad: float = radii[b]
		var base_col: Color = cols[b][0]
		var mist: float = cols[b][1]
		var n := az.size()
		for i in n:
			var pts := []
			for k in [i, (i + 1) % n]:
				var a := deg_to_rad(float(az[k]))
				var gdir := Vector2(sin(a), cos(a))
				var ldir := Vector2(gdir.dot(lft), gdir.dot(fwd))
				var crest := eye + tan(deg_to_rad(float(angs[k]))) * rad + 12.0
				var p := center + ldir * rad
				var back := center + ldir * (rad + 120.0)
				pts.append([Vector3(p.x, eye - 60.0, p.y), Vector3(back.x, crest, back.y)])
			var top := base_col.lerp(haze, mist)
			var bottom := base_col.darkened(0.1).lerp(haze, mist * 0.85)
			var q := [[pts[0][0], bottom], [pts[1][0], bottom], [pts[1][1], top], [pts[0][1], top]]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[idx][1])
				st.add_vertex(q[idx][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
