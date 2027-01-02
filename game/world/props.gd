class_name Props
extends RefCounted
## Petits objets du trou : balle, ombre de la balle, trou, drapeau, disques posés au sol.


static func radial(stops: Array) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	grad.colors = PackedColorArray(stops.map(func(s): return s[1]))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	return tex


## Disque posé à plat (ombre de la balle, trou...).
static func flat_decal(size: float, tex: Texture2D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.render_priority = 1
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


const BALL_WHITE := Color(0.97, 0.97, 0.95)
const BALL_GLOW := Color(0.2, 0.2, 0.195)
const BALL_MARK := preload("res://assets/balle/ball_mark.png")
const BALL_BLUR := preload("res://assets/balle/ball_mark_blur.png")
const BLUR_TURN := 0.8 ## au-delà de ce tour par image (rad), l'œil ne suit plus le marquage : on le montre en traînée


static func make_ball(radius: float) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	ball.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = BALL_WHITE
	# Trait d'alignement, nom et numéro (tools/make_ball_mark.py) : sans eux, une balle blanche ne se voit pas rouler
	bm.albedo_texture = BALL_MARK
	bm.roughness = 0.32
	bm.emission_enabled = true # une balle de golf reste bien blanche, même à l'ombre
	bm.emission = BALL_GLOW
	bm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	bm.emission_texture = BALL_MARK
	# Alvéoles (tools/make_ball_normal.py) : la balle a l'air d'une vraie balle de près
	# (pas de vernis : il reflétait le ciel et bleuissait la balle)
	bm.normal_enabled = true
	bm.normal_texture = preload("res://assets/balle/ball_normal.png")
	bm.normal_scale = 1.0
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ball.material_override = bm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ball


static func make_ball_shadow() -> MeshInstance3D:
	# Ombre de contact nette et foncée sous la balle, puis un halo doux
	return flat_decal(0.06, radial([[0.0, Color(0, 0, 0, 0.75)], [0.35, Color(0, 0, 0, 0.6)], [0.6, Color(0, 0, 0, 0.22)], [1.0, Color(0, 0, 0, 0)]]))


## Trou : fond noir, paroi qui s'assombrit, liner blanc sur le bord intérieur.
static func make_cup() -> MeshInstance3D:
	# Liner blanc fin et un peu cassé, juste sous le bord (épais et blanc pur, il faisait un « pot » en relief)
	return flat_decal(0.108, radial([[0.0, Color("#010201")], [0.7, Color("#060807")], [0.86, Color("#1c201c")],
		[0.89, Color("#cfd0c4")], [0.93, Color("#b9bbae")], [0.95, Color("#2b3a24")], [1.0, Color(0.23, 0.35, 0.2, 0.0)]]))


const CUP_SIDES := 48
const CUP_LIP := 0.0025 ## brins de gazon qui dépassent au bord du trou (m)


## Le trou en 3D (le gazon est découpé au-dessus par le shader) : paroi et fond, pour voir la balle tomber.
static func make_cup_3d() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	# Anneaux de haut en bas : pointe des brins, ras du gazon, bas de la paroi, centre du fond ; et une collerette
	# cachée sous le gazon, qui bouche le joint de 0,3 mm (sinon le ciel s'y voyait). UV : profondeur, et 1 si
	# le sommet suit la hauteur du gazon (cup.gdshader).
	var r := PuttSim.HOLE_R - 0.0003
	var d := PuttSim.CUP_DEPTH
	var rings := [[r + 0.006, 0.002, 1.0], [r, 0.0, 1.0], [r, -CUP_LIP, 1.0], [r, 0.0, 1.0], [r, d, 0.0], [0.0, d, 0.0]]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for ring: Array in rings:
		for k in CUP_SIDES + 1:
			var a := TAU * k / CUP_SIDES
			verts.append(Vector3(cos(a) * ring[0], d * 0.5 - ring[1], sin(a) * ring[0]))
			uvs.append(Vector2(ring[1], ring[2]))
	for band in [0, 2, 3, 4]:
		for k in CUP_SIDES:
			var v: int = band * (CUP_SIDES + 1) + k
			idx.append_array([v, v + 1, v + CUP_SIDES + 1, v + 1, v + CUP_SIDES + 2, v + CUP_SIDES + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = am
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/world/cup.gdshader")
	m.set_shader_parameter("depth", PuttSim.CUP_DEPTH)
	m.set_shader_parameter("radius", PuttSim.HOLE_R)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Drapeau : bâton jaune et blanc, fanion qui flotte au vent.
static func make_pin() -> Node3D:
	var pin := Node3D.new()
	# Mât en fibre : bandes blanches et jaunes de 30 cm, assez épais pour se voir de loin
	var stripes := Image.create(4, 64, false, Image.FORMAT_RGB8)
	for j in 64:
		for i in 4:
			stripes.set_pixel(i, j, Color("#f7f4ea") if (j / 9) % 2 == 1 else Color("#f0c419"))
	var stick := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	# En bas, le vrai diamètre (19 mm, celui de la physique) : le poteau ne remplit pas le trou.
	# Il descend jusqu'au fond de la coupe.
	cm.top_radius = 0.011
	cm.bottom_radius = Cup.PIN_R
	cm.height = 2.2 + Cup.DEPTH
	cm.radial_segments = 12
	stick.mesh = cm
	var stm := StandardMaterial3D.new()
	stm.albedo_texture = ImageTexture.create_from_image(stripes)
	stm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	stm.roughness = 0.4
	stm.emission_enabled = true
	stm.emission = Color(0.25, 0.25, 0.22)
	stick.material_override = stm
	stick.position.y = 1.1 - Cup.DEPTH * 0.5
	pin.add_child(stick)
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.018
	sm.height = 0.036
	top.mesh = sm
	top.material_override = stm
	top.position.y = 2.2
	pin.add_child(top)
	var flag := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.55, 0.38)
	qm.subdivide_width = 16
	qm.subdivide_depth = 6
	qm.center_offset = Vector3(0.275, 0, 0)
	flag.mesh = qm
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://game/world/flag.gdshader")
	flag.material_override = fm
	flag.position = Vector3(0.012, 1.98, 0)
	pin.add_child(flag)
	for mi: MeshInstance3D in [stick, top, flag]:
		mi.layers = 1 | 2 # couche 2 : projette l'ombre du soleil sur le green
	# Le mât ne projette pas d'ombre : vue de près, elle faisait une grosse barre noire sur le green
	stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pin

## La balle roule : elle tourne sur elle-même d'autant qu'elle a avancé au sol (purement visuel).
## prev, now : centre de la balle à l'image précédente et à celle-ci ; radius : rayon affiché.
static func roll_ball(ball: MeshInstance3D, prev: Vector3, now: Vector3, radius: float) -> void:
	var d := Vector3(now.x - prev.x, 0.0, now.z - prev.z)
	var dist := d.length()
	if dist < 1e-5 or dist > 5.0 or radius <= 0.0:
		return
	var axis := Vector3.UP.cross(d / dist)
	spin_ball(ball, axis * (dist / radius))


## Balle posée : le trait d'alignement vers la cible, le nom penché vers le joueur.
static func aim_ball(ball: MeshInstance3D, dir: Vector3) -> void:
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	if fwd == Vector3.ZERO:
		return
	var left := Vector3.UP.cross(fwd)
	ball.quaternion = (Quaternion(left, -0.75) * Basis(Vector3.UP, left, -fwd).get_rotation_quaternion()).normalized()
	blur_ball(ball, 0.0)


## Fait tourner la balle de turn (axe x angle, rad) et choisit le marquage net ou en traînée.
static func spin_ball(ball: MeshInstance3D, turn: Vector3) -> void:
	var a := turn.length()
	if a > 1e-5:
		ball.quaternion = (Quaternion(turn / a, a) * ball.quaternion).normalized()
	blur_ball(ball, a)


static func blur_ball(ball: MeshInstance3D, turn: float) -> void:
	var m: StandardMaterial3D = ball.material_override
	var tex := BALL_BLUR if turn > BLUR_TURN else BALL_MARK
	if m.albedo_texture != tex:
		m.albedo_texture = tex
		m.emission_texture = tex
		m.normal_scale = 0.35 if tex == BALL_BLUR else 1.0


## La balle s'assombrit en descendant dans la coupe (depth : mètres sous le gazon).
static func shade_ball(ball: MeshInstance3D, depth: float, glow := 1.0) -> void:
	var m: StandardMaterial3D = ball.material_override
	var k := lerpf(1.0, 0.42, smoothstep(0.0, 0.075, depth))
	m.albedo_color = Color(BALL_WHITE.r * k, BALL_WHITE.g * k, BALL_WHITE.b * k)
	k *= glow
	m.emission = Color(BALL_GLOW.r * k, BALL_GLOW.g * k, BALL_GLOW.b * k)


## Ligne qui suit la balle (trace du coup).
static func line_material(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
