class_name GolfWorld
extends Node3D
## Le monde 3D de GolfPro : UN seul monde pour tout le trou, du départ au fond de la coupe (le putting
## se joue sur le même terrain, sans changer de scène). Il ne fait que MONTRER l'état du jeu, lu dans
## main.gd ; il ne décide jamais où va la balle.
## Coordonnées : x du parcours -> X, y du parcours -> Z, altitude -> Y (mètres).
## Le green a ses propres coordonnées (0..w, 0..h) : on y ajoute l'origine du green.

## Vue du dessus du trou, prise une fois au chargement (cadre : MiniMap.frame) : la carte de l'interface.
signal photo_ready(c: Course, tex: Texture2D)

const BALL_R := 0.0214
const ADDR_BACK := 3.0
const ADDR_UP := 1.2
const ADDR_BACK_GOLFER := 5.6 ## recul de la caméra quand le golfeur est là (m)
const ADDR_UP_GOLFER := 1.85
const ADDR_DROP := 3.8
const FLYOVER_S := 5.5
const SETTLE_S := 1.4
## Vue d'élan (coups complets, pas au putting) : pendant la jauge et le tracé, la caméra recule et
## monte pour montrer le coup en entier (comme les jeux de golf à la télé). Purement visuel.
const SWING_BACK := 10.0 ## recul derrière la balle (m)
const SWING_UP := 4.2 ## hauteur au-dessus de la balle (m)
const SWING_TILT := 6.0 ## la balle est à ce nombre de degrés sous le centre de l'image
const SWING_S := 0.35 ## durée du passage à la vue d'élan (s)
## Petits coups près du green : la caméra regarde par-dessus la tête du golfeur, qui cachait le trou et le point visé
## (vidéo du 26 déc., chip de 7 verges)
const CHIP_UP := 3.4
const CUP_CAM_DIST := 1.6
const CUP_CAM_NEAR := 0.6 ## la balle passera à moins de 60 cm du trou
const PUTT_BALL_DEG := 4.0 ## putting, à l'adresse : la balle est à ce nombre de degrés sous le centre de l'image
const PUTT_EYE_BACK := 1.7 ## putting, à l'adresse : recul de l'œil derrière la balle (m)
## Vue haute du green (bouton « Vue haute ») : toujours derrière la balle, mais debout et en recul, pour lire la
## pente et la distance. La vue basse reste celle par défaut.
const PUTT_HIGH_S := 0.35 ## durée du passage d'une vue à l'autre (s)
## Putt court : le drapeau est retiré dès l'adresse, le mât cachait le trou (vidéos du 25 déc.)
const PIN_OUT_M := 10.0 * 0.3048
const PUTT_EYE_UP := 0.4 ## hauteur de l'œil au-dessus du green (m) : accroupi ; plus bas, le trou disparaît derrière la moindre bosse

var game: Node
var course: Course
var green: Green
var camera := Camera3D.new()
var realtime_shadows := false ## (réglage de l'ancienne version : ici, les ombres sont précalculées)
var grass_enabled := true
var style := "shade"

var _env: Environment
var _ciel_photo: ShaderMaterial
var _ciel_dessin: ShaderMaterial ## style « vif » (tools/blender/ciel_dessin.py)
var _hole := Node3D.new() ## terrain, arbres, eau du trou (refaits à chaque trou)
var _terrain_mat := ShaderMaterial.new()
var _vif := false ## trou au style « vif » (dessin) : arbres stylisés, étalonnage chaud
var _leaf_mat := ShaderMaterial.new() ## bouquets des arbustes
var _water_mat := ShaderMaterial.new()
var _ponds: Array = [] ## polygones des étangs
var ground: Terrain
var _slope: Dictionary = {}
var _green_pts := PackedVector2Array() ## points du green, tous les mètres : cadre de la vue du dessus
var _detail: Texture2D = preload("res://assets/sol/detail.png")
var _photo: Texture2D = preload("res://assets/sol/photo_sol.png")
var _photo_n: Texture2D = preload("res://assets/sol/photo_normales.png")

var ball: MeshInstance3D
var ball_shadow: MeshInstance3D
var cup: MeshInstance3D
var cup3d: MeshInstance3D
var _cup_key := [] ## ce pour quoi le haut de la coupe a été ajusté (_fit_cup)
var pin: Node3D
var target_ring: MeshInstance3D
# Repères de visée, dessinés par-dessus la vue par AimMarks (game/aim_marks.gd)
var aim_shown := false
var aim_point := Vector3.ZERO ## point visé, au sol
# Direction affichée du point visé. La caméra rejoint la visée en douceur : la flèche passe par le même
# ressort, sinon elle suit le doigt d'un coup, s'éloigne du centre puis y revient (vidéo du 25 déc.).
var _aim_dir := Vector3.RIGHT
var _aim_dir_vel := Vector3.ZERO
var _aim_dir_set := false ## calculée par la caméra pour cette image
var aim_text := "" ## sa distance ("" quand c'est celle du drapeau)
var cup_mark := PackedVector3Array() ## contour du trou à souligner (putt court, drapeau retiré), vide sinon
var aim_water := 0 ## LandingPreview.Water
var pin_shown := false
var pin_point := Vector3.ZERO ## pied du drapeau
var pin_text := ""
## Relief ressenti : au putting, les pentes du green se voient plus marquées, comme l'œil les perçoit sur place (la photo
## et l'écran les aplatissent). Rien n'est dessiné par-dessus et la physique ne change pas (demande du 27 déc.).
## (2 janv.) Moins fort et selon la pente du putt : x3 partout donnait des bosses irréelles sur les verts en pente. Une
## petite pente (1 %) paraît 2,5 fois plus forte, une grosse (4 %) 1,7 fois ; plus de pente se voit toujours plus.
const RELIEF_MAX := 0.030 ## pente ajoutée au plus
const RELIEF_SOFT := 0.014 ## pente où l'on en a déjà ajouté les deux tiers
var relief_k := 0.0
var _relief_ref := 0.0
var _relief_key := Vector4.ZERO ## putt pour lequel la force a été calculée
var mate_ball: MeshInstance3D ## balle du partenaire
var mate_shadow: MeshInstance3D
var _degage := 0.0 ## force du feuillage replié devant la balle (degage.gdshaderinc)
var trail_mesh := ImmediateMesh.new()
var _putt_fade := 1.0 ## opacité de la trace du putt
var _trail_fade := 1.0 ## opacité de la trace (1 en vol, s'efface après l'arrêt)
var _trail_mat := ShaderMaterial.new()
var putt_trail := ImmediateMesh.new()
var marker := MeshInstance3D.new()

# Caméra
var rig := CameraRig.new()
const SHADOW_LAYER := 2 ## couche des objets qui projettent une ombre en temps réel
var golfer := GolferBody.new()
var grass := GrassPatch.new() ## brins d'herbe 3D autour de la balle arrêtée ## le golfeur animé (visuel seulement)
var flyover_t := -1.0
var _fly_path := PackedVector2Array()
var _fly_len := PackedFloat32Array()
var _look := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _has_cam := false
var _cam_vel := Vector3.ZERO
var _look_vel := Vector3.ZERO
var _settle := 0.0
var _was_flying := false
var _was_putting := false
var _cup_cam := false
var _cup_dir := Vector2.ZERO
var _follow_dir := Vector2.RIGHT
var putt_high := false ## vue haute demandée (main.gd)
var _high_k := 0.0 ## 0 = vue basse, 1 = vue haute
var swing_view := false ## demandé par main.gd pendant l'élan d'un coup complet
var _swing_k := 0.0 ## 0 = vue d'adresse, 1 = vue d'élan (passage en douceur)
var _swing_from_pos := Vector3.ZERO
var _swing_from_look := Vector3.ZERO
var _swing_from_set := false


## Vrai quand la vue d'élan est posée (ou absente) : main.gd peut alors figer la 3D pendant la jauge.
func swing_settled() -> bool:
	return _swing_k == (1.0 if swing_view else 0.0) and (not Landscape.on or _rest_k == 1.0)
var _pin_out := 0.0 ## 0 : drapeau dans le trou ; 1 : retiré (au putting, comme les vrais golfeurs)
var _hole_p := Vector3.ZERO


func _ready() -> void:
	_make_environment()
	add_child(_hole)
	_terrain_mat.shader = preload("res://game/world/terrain.gdshader")
	_terrain_mat.set_shader_parameter("detail", _detail)
	_terrain_mat.set_shader_parameter("photo", _photo)
	_terrain_mat.set_shader_parameter("photo_n", _photo_n)
	_leaf_mat.shader = preload("res://game/world/foliage.gdshader")
	_leaf_mat.set_shader_parameter("atlas", preload("res://assets/arbres/feuillage.png"))
	_leaf_mat.set_shader_parameter("atlas_n", preload("res://assets/arbres/feuillage_n.png"))
	_water_mat.shader = preload("res://game/world/water.gdshader")
	_water_mat.set_shader_parameter("detail", _detail)
	_trail_mat.shader = preload("res://game/world/trail.gdshader")
	_make_props()
	add_child(golfer)
	golfer.visible = false
	add_child(grass)
	camera.fov = 52.0
	camera.near = 0.03
	camera.far = 3000.0
	add_child(camera)
	camera.current = true


func _make_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://game/world/sky.gdshader")
	sky_mat.set_shader_parameter("sky_tex", preload("res://assets/ciel/ciel.jpg"))
	_ciel_photo = sky_mat
	_ciel_dessin = ShaderMaterial.new()
	_ciel_dessin.shader = preload("res://game/world/sky_dessin.gdshader")
	_ciel_dessin.set_shader_parameter("nuages", preload("res://assets/ciel/nuages_dessin.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#9fb6cf")
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Les couleurs sont choisies telles qu'elles doivent apparaître : pas de courbe qui les délave
	# (essayé : AgX et Filmic jaunissent l'allée). Un peu de contraste donne du relief.
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.tonemap_exposure = 1.0
	_env.adjustment_enabled = true
	# Étalonnage « photo » : couleurs moins saturées (le vert fluo faisait jeu vidéo), un peu plus de
	# contraste pour garder du relief
	_env.adjustment_contrast = 1.14
	_env.adjustment_saturation = 0.88
	_env.adjustment_brightness = 1.0
	# Perspective aérienne : le loin se fond dans le bleu pâle de l'horizon
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_color = Color("#cfdbe6")
	_env.fog_light_energy = 1.0
	_env.fog_depth_begin = 45.0
	_env.fog_depth_end = 900.0
	_env.fog_depth_curve = 1.6
	_env.fog_density = 0.75
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	# Lumière pour les petits objets (balle, drapeau) ; le sol et les arbres ont leur propre éclairage
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff1d8")
	sun.light_energy = 1.3
	# Ombre en temps réel, seulement pour les objets proches qui bougent (golfeur, bâton, balle,
	# drapeau : couche 2). Les arbres et le relief ont déjà leur ombre précalculée dans le sol.
	sun.shadow_enabled = true
	sun.shadow_caster_mask = SHADOW_LAYER
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 22.0
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.4
	sun.shadow_opacity = 1.0
	add_child(sun)
	sun.look_at_from_position(Vector3(-0.7018, 0.4067, -0.5848), Vector3.ZERO)


func _make_props() -> void:
	ball = Props.make_ball(BALL_R)
	add_child(ball)
	ball_shadow = Props.make_ball_shadow()
	add_child(ball_shadow)
	mate_ball = Props.make_ball(BALL_R)
	(mate_ball.material_override as StandardMaterial3D).albedo_color = Color("#ff9a2e")
	(mate_ball.material_override as StandardMaterial3D).emission = Color(0.75, 0.3, 0.02)
	add_child(mate_ball)
	mate_shadow = Props.make_ball_shadow()
	add_child(mate_shadow)
	cup = Props.make_cup()
	(cup.material_override as StandardMaterial3D).render_priority = 10
	add_child(cup)
	cup3d = Props.make_cup_3d()
	add_child(cup3d)
	pin = Props.make_pin()
	add_child(pin)
	target_ring = Props.flat_decal(1.0, Props.radial([[0.0, Color(1, 1, 1, 0)], [0.78, Color(1, 1, 1, 0)],
		[0.84, Color(1, 0.82, 0.23, 0.9)], [0.94, Color(1, 0.82, 0.23, 0.9)], [1.0, Color(1, 0.82, 0.23, 0)]]))
	target_ring.material_override.no_depth_test = true
	target_ring.layers = RING_LAYER
	add_child(target_ring)
	var trail_mi := MeshInstance3D.new()
	trail_mi.mesh = trail_mesh
	trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail_mi)
	var pt := MeshInstance3D.new()
	pt.mesh = putt_trail
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pt)
	# Petit repère d'alignement devant la balle, au putting
	var bx := BoxMesh.new()
	bx.size = Vector3(0.008, 0.003, 1.0)
	marker.mesh = bx
	marker.material_override = Props.line_material(0.9)
	add_child(marker)


# ---------------------------------------------------------------- le trou

## Point 3D au-dessus du point (x, y) du parcours, posé sur le relief.
func p3(x: float, y: float, lift := 0.0) -> Vector3:
	return Vector3(x, course.height(x, y) + lift, y)


## Point 3D au-dessus du point (x, y) du green (coordonnées du green).
func gp3(x: float, y: float, lift := 0.0) -> Vector3:
	return p3(x + course.green_origin_x(), y + course.green_origin_y(), lift + _felt(x, y))


## Hauteur ajoutée à l'écran au point (x, y) du green (même calcul que le sommet dans terrain.gdshader).
func _felt(x: float, y: float) -> float:
	if relief_k <= 0.0 or green == null:
		return 0.0
	var m := 1.0 - smoothstep(0.0, 6.0, green.edge(x, y) * Green.EDGE_UNIT)
	return relief_k * (green.height(x, y) - _relief_ref) * m


## Force du relief pour ce putt, selon la pente moyenne entre la balle et le trou.
func _relief_gain(from: Vector2, to: Vector2) -> float:
	var s := 0.0
	for i in 9:
		var p := from.lerp(to, i / 8.0)
		var gr := green.gradient(p.x, p.y)
		s += Vector2(gr[0], gr[1]).length() / 9.0
	s = maxf(s, 0.001)
	return RELIEF_MAX * (1.0 - exp(-s / RELIEF_SOFT)) / s


## Point 3D posé sur le green TEL QU'IL EST DESSINÉ : sur les triangles de la maille, pas sur la courbe exacte.
## L'écart (quelques mm, triplé par le relief ressenti) se voyait au ras du trou et sous la balle.
func seen3(x: float, y: float, lift := 0.0) -> Vector3:
	var wx := x + course.green_origin_x()
	var wy := y + course.green_origin_y()
	const S := Terrain.GREEN_STEP
	var i := floorf(wx / S)
	var j := floorf(wy / S)
	var u := wx / S - i
	var v := wy / S - j
	var h10 := _vertex_h((i + 1.0) * S, j * S)
	var h01 := _vertex_h(i * S, (j + 1.0) * S)
	var h: float
	if u + v <= 1.0: # les deux triangles d'une case (Terrain._build_job)
		var h00 := _vertex_h(i * S, j * S)
		h = h00 + (h10 - h00) * u + (h01 - h00) * v
	else:
		var h11 := _vertex_h((i + 1.0) * S, (j + 1.0) * S)
		h = h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)
	return Vector3(wx, h + lift, wy)


func _vertex_h(wx: float, wy: float) -> float:
	return vis_height(wx, wy) + _felt(wx - course.green_origin_x(), wy - course.green_origin_y())


## Le haut de la coupe suit le gazon dessiné, tout autour : sinon le ciel se voyait par la fente, en croissant
## blanc au bord du trou (vidéo du 2 janv.).
func _fit_cup() -> void:
	var key := [course, ground, green, relief_k, _relief_ref]
	if key == _cup_key:
		return
	_cup_key = key
	var hx := course.hole_x - course.green_origin_x()
	var hy := course.hole_y - course.green_origin_y()
	var rim := PackedFloat32Array()
	for k in Props.CUP_SIDES:
		var a := TAU * k / Props.CUP_SIDES
		rim.append(seen3(hx + cos(a) * PuttSim.HOLE_R, hy + sin(a) * PuttSim.HOLE_R).y - _hole_p.y)
	(cup3d.material_override as ShaderMaterial).set_shader_parameter("rim", rim)


## Relief ressenti : en vue 3D de putting seulement. La hauteur de référence est à mi-chemin entre la balle et le trou.
func _update_relief(g: Node, putting: bool, moving: bool) -> void:
	if not (putting and g.view3d and green.real):
		relief_k = 0.0
	elif (not moving or relief_k <= 0.0) and not g.holed and g._drop < 0.0:
		var key := Vector4(g.ball_x, g.ball_y, green.hole_x, green.hole_y)
		if relief_k <= 0.0 or key != _relief_key:
			_relief_key = key
			_relief_ref = (green.height(g.ball_x, g.ball_y) + green.height(green.hole_x, green.hole_y)) * 0.5
			relief_k = _relief_gain(Vector2(g.ball_x, g.ball_y), Vector2(green.hole_x, green.hole_y))
	_terrain_mat.set_shader_parameter("relief_k", relief_k)
	_terrain_mat.set_shader_parameter("relief_ref", _relief_ref)
	_hole_p = seen3(course.hole_x - course.green_origin_x(), course.hole_y - course.green_origin_y())
	cup3d.position = _hole_p - Vector3(0, PuttSim.CUP_DEPTH * 0.5, 0)
	_fit_cup()


func vis_height(x: float, y: float) -> float:
	return ground.vis_height(x, y) if ground != null else course.height(x, y)


func set_green(g: Green, st: String) -> void:
	green = g
	_slope = _slope_maps(g)
	_green_pts.clear()
	for j in ceili(g.h) + 1:
		for i in ceili(g.w) + 1:
			if g.on_green(i, j):
				_green_pts.append(Vector2(i, j))
	set_style(st)


## (2 janv.) Diagnostic du sol, pour trouver sur le téléphone d'où viennent les traits de l'allée :
## 0 normal ; 1 sans l'image du sol lointain (calcul complet partout) ; 2 image du sol lointain partout ;
## 3 sans les tuiles allégées (tuiles fines partout) ; 4 tuiles allégées en rouge, fines en bleu.
var diag_sol := 0
const DIAG_SOL := ["Normal", "Sans image lointaine", "Image lointaine partout", "Sans tuiles allégées", "Couleurs des tuiles"]


func set_diag_sol(m: int) -> void:
	diag_sol = m
	_appliquer_diag_sol()


func _appliquer_diag_sol() -> void:
	if _terrain_mat == null:
		return
	_terrain_mat.set_shader_parameter("diag", diag_sol)
	if _cuisson_faite:
		_terrain_mat.set_shader_parameter("use_loin", diag_sol != 1)
	if _hole == null:
		return
	for ch in _hole.get_children():
		var mi := ch as MeshInstance3D
		if mi == null or mi.material_override != _terrain_mat:
			continue
		if not mi.has_meta("vr"):
			mi.set_meta("vr", Vector2(mi.visibility_range_begin, mi.visibility_range_end))
		var vr: Vector2 = mi.get_meta("vr")
		if diag_sol == 3:
			# Tuile allégée cachée, tuile fine à toutes les distances
			mi.visible = vr.x <= 0.0
			mi.visibility_range_end = 0.0
		else:
			mi.visible = true
			mi.visibility_range_begin = vr.x
			mi.visibility_range_end = vr.y


func set_style(st: String) -> void:
	style = st


func set_course(c: Course) -> void:
	course = c
	green = c.green
	if _slope.is_empty():
		_slope = _slope_maps(green)
	for n in _hole.get_children():
		n.queue_free()
	_ponds.clear()
	var m := c.map
	var tp := func(k: String, v: Variant) -> void:
		_terrain_mat.set_shader_parameter(k, v)
	var map_tex := ImageTexture.create_from_image(_precise(m.map))
	tp.call("map_tex", map_tex)
	# Au loin, la même carte en 8 bits avec mipmaps (banc 5 du 24 déc. : le sol coûtait 9 à 12 ms par image au
	# téléphone ; lire au loin la carte pleine résolution, 4 fois par pixel, débordait la mémoire de la carte graphique)
	var loin := m.map.duplicate() as Image
	loin.convert(Image.FORMAT_RGBA8)
	loin.generate_mipmaps()
	tp.call("map_loin", ImageTexture.create_from_image(loin))
	tp.call("map_origin", Vector2(m.mx0, m.my0))
	tp.call("map_size", Vector2(m.mnx, m.mny) * m.mres)
	tp.call("map_scale", m.mscale)
	tp.call("green_tex", ImageTexture.create_from_image(_precise(m.green_img)))
	tp.call("green_origin", Vector2(c.green_origin_x(), c.green_origin_y()))
	tp.call("green_size", Vector2(m.green_img.get_width(), m.green_img.get_height()) * m.green_res)
	tp.call("green_scale", m.green_scale)
	tp.call("collar_m", Green.COLLAR * Green.EDGE_UNIT)
	var sd: Dictionary = m.data.get("ombre", {})
	if not sd.is_empty():
		var shade := CourseMap.image(CourseMap.ROOT + m.course_name + "/" + sd.image)
		tp.call("shade_tex", ImageTexture.create_from_image(_with_mips(shade)))
		tp.call("shade_origin", Vector2(sd.x0, sd.y0))
		tp.call("shade_size", Vector2(sd.nx, sd.ny) * float(sd.res))
		grass.set_shade(_terrain_mat.get_shader_parameter("shade_tex"), Vector2(sd.x0, sd.y0), Vector2(sd.nx, sd.ny) * float(sd.res))
	_set_baked(c, tp)
	tp.call("tee", Vector2(c.tee_x, c.tee_y))
	tp.call("green_c", Vector2(c.green_cx, c.green_cy))
	tp.call("hole_pos", Vector2(c.hole_x, c.hole_y))
	tp.call("hole_r", PuttSim.HOLE_R)
	tp.call("axis_dir", Vector2(c.green_cx - c.tee_x, c.green_cy - c.tee_y).normalized())
	tp.call("slope_h", ImageTexture.create_from_image(_slope.height))
	tp.call("slope_shade", ImageTexture.create_from_image(_slope.shade))
	tp.call("n0", _slope.n0)
	tp.call("nb", _slope.nb)
	ground = Terrain.attach(_take_prefetch(c), c, _hole, _terrain_mat)
	Forest.build(c, ground, _hole, _leaf_mat, _vif)
	_make_water()
	Horizon.build(c, _hole, _vif)
	_add_tee_markers()
	var hp := p3(c.hole_x, c.hole_y)
	cup.position = hp + Vector3(0, 0.3, 0) # seulement en vue du dessus : au-dessus du sol en pente, sous la balle
	cup3d.position = hp - Vector3(0, PuttSim.CUP_DEPTH * 0.5, 0)
	pin.position = hp
	_hole_p = hp
	_pin_out = 0.0
	pin_point = hp
	rig.trees = c.trees()
	rig.hole = hp
	_fly_path = PackedVector2Array()
	_has_cam = false
	_cup_cam = false
	flyover_t = 0.0
	_cuire_sol(c)
	_photo_carte(c)


const RING_LAYER := 1 << 18 ## le rond du point visé : pas sur la photo de la carte
const PHOTO_H := 1536 ## hauteur de l'image de la carte (px) : environ 30 cm par pixel


## Photo du trou pour la carte : le vrai décor, rendu UNE fois sous l'écran de chargement. Ensuite, la carte n'est
## qu'une image : elle ne coûte rien pendant le jeu.
func _photo_carte(c: Course) -> void:
	if c.map == null or DisplayServer.get_name() == "headless":
		return
	for i in 2: # le sol lointain se cuit d'abord (_cuire_sol)
		await RenderingServer.frame_post_draw
	if c != course:
		return
	var fr := MiniMap.frame(c)
	var vp := SubViewport.new()
	vp.size = Vector2i(roundi(PHOTO_H * MiniMap.RATIO), PHOTO_H)
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = fr.span.y
	cam.cull_mask &= ~RING_LAYER
	var env := _env.duplicate() as Environment
	env.fog_enabled = false
	cam.environment = env
	var mid: Vector2 = fr.side * (fr.origin.x + fr.span.x * 0.5) + fr.ax * (fr.origin.y + fr.span.y * 0.5)
	vp.add_child(cam)
	_hole.add_child(vp)
	_look_down(cam, p3(mid.x, mid.y), Vector3(fr.ax.x, 0, fr.ax.y))
	await RenderingServer.frame_post_draw
	if c != course or not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	photo_ready.emit(c, ImageTexture.create_from_image(img))


## Caméra à la verticale au-dessus de c. Profondeur resserrée autour du sol : sur 3000 m, un téléphone dont la profondeur
## n'a que 16 bits ne distingue plus que 5 cm, et les jupes des tuiles du sol percent en lignes noires.
func _look_down(cam: Camera3D, c: Vector3, up: Vector3) -> void:
	cam.look_at_from_position(c + Vector3(0, 200, 0), c, up)
	cam.near = 60.0
	cam.far = 340.0


## Calque des tuiles du sol, pour la cuisson vue de dessus (rien d'autre n'y est dessiné).
const SOL_LAYER := 1 << 19
## Côté d'un pixel de l'image du sol lointain (m), et taille maximale de l'image.
const LOIN_RES := 0.25
const LOIN_MAX := 2048
var _cuisson_n := 0
var _cuisson_faite := false
const CUIRE_SOL := false


## Sol précalculé (24 déc., banc d'essai 5 : le sol coûtait 8 à 11 ms par image au téléphone) : le sol peint est
## rendu une fois vu de dessus dans une image ; au loin, le shader n'en fait qu'une lecture (terrain.gdshader).
func _cuire_sol(c: Course) -> void:
	_terrain_mat.set_shader_parameter("use_loin", false)
	_cuisson_faite = false
	# (2 janv.) Plus d'image du sol lointain : calculée par le téléphone, elle portait les doubles traits en travers
	# de l'allée (diagnostic du sol sur le téléphone : ils disparaissent sans elle, vidéos du 24 déc. au 2 janv.).
	# Le sol lointain est calculé en direct, allégé depuis le 28 déc. (carte des zones en une lecture au-delà de 22 m).
	if not CUIRE_SOL or c.map == null:
		return
	_cuisson_n += 1
	var n := _cuisson_n
	var org: Vector2 = _terrain_mat.get_shader_parameter("map_origin")
	var sz: Vector2 = _terrain_mat.get_shader_parameter("map_size")
	var res := maxf(LOIN_RES, maxf(sz.x, sz.y) / LOIN_MAX)
	var px := Vector2i(maxi(roundi(sz.x / res), 2), maxi(roundi(sz.y / res), 2))
	for ch in _hole.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).material_override == _terrain_mat:
			(ch as MeshInstance3D).layers |= SOL_LAYER
	var vp := SubViewport.new()
	vp.size = px
	vp.msaa_3d = Viewport.MSAA_DISABLED
	# (2 janv.) Fond transparent : un pixel que le sol ne couvre pas (fente entre deux tuiles) se repère et se
	# bouche après coup (fix_alpha_edges), au lieu de rester noir dans l'image du sol lointain
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = sz.y
	# (2 janv.) Profondeur resserrée autour du sol (caméra à 1500 m) : sur le téléphone, la profondeur est bien moins
	# précise que sur l'ordinateur ; sur 4000 m, les jupes sous les jointures des tuiles pouvaient passer devant
	# le sol dans cette image (les doubles traits en travers de l'allée, vus au loin et en vue du dessus)
	cam.near = 1500.0 - 400.0
	cam.far = 1500.0 + 400.0
	cam.cull_mask = SOL_LAYER
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	cam.environment = env
	# Vue de dessus : la droite de l'image vers +x, le bas de l'image vers +z (comme la carte du parcours)
	cam.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)),
		Vector3(org.x + sz.x * 0.5, 1500.0, org.y + sz.y * 0.5))
	vp.add_child(cam)
	_hole.add_child(vp)
	_terrain_mat.set_shader_parameter("cuisson", true)
	await RenderingServer.frame_post_draw
	_terrain_mat.set_shader_parameter("cuisson", false)
	if n != _cuisson_n or not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGBA8)
	img.fix_alpha_edges()
	img.generate_mipmaps()
	_terrain_mat.set_shader_parameter("sol_loin", ImageTexture.create_from_image(img))
	_cuisson_faite = true
	_terrain_mat.set_shader_parameter("use_loin", diag_sol != 1)
	_appliquer_diag_sol()


## Le sol du trou suivant, calculé en arrière-plan pendant qu'on joue (le chargement d'un trou à
## l'autre passait de longues secondes à construire le maillage du sol).
var _pf_thread: Thread
var _pf_key := ""
var _pf_result: Terrain


static func _course_key(c: Course) -> String:
	return "%s:%d:%.1f/%.1f" % [c.map.course_name if c.map != null else "", c.hole_number, c.tee_x, c.tee_y]


## Commence à calculer le sol de ce trou en arrière-plan (deux fils de calcul : le jeu reste fluide).
func prefetch(c: Course) -> void:
	if c == null or c.map == null:
		return
	var key := _course_key(c)
	if key == _pf_key:
		return
	_finish_prefetch()
	_pf_key = key
	_pf_result = null
	_pf_thread = Thread.new()
	_pf_thread.start(func() -> Terrain: return Terrain.prepare(c, 2), Thread.PRIORITY_LOW)


func _finish_prefetch() -> void:
	if _pf_thread != null:
		_pf_result = _pf_thread.wait_to_finish()
		_pf_thread = null


## Le sol préparé pour ce trou (attend la fin du calcul s'il tourne encore), sinon calculé tout de suite.
func _take_prefetch(c: Course) -> Terrain:
	var key := _course_key(c)
	# Le même trou recommencé (menu de pause) : le sol déjà calculé resservira tel quel
	if ground != null and ground.course != null and ground.course.map != null and _course_key(ground.course) == key \
			and ground.course.green_origin_x() == c.green_origin_x() and ground.course.green_origin_y() == c.green_origin_y():
		return ground
	if key == _pf_key:
		_finish_prefetch()
		var t := _pf_result
		_pf_key = ""
		_pf_result = null
		if t != null:
			return t
	return Terrain.prepare(c)


func _exit_tree() -> void:
	_finish_prefetch()


## Finition Blender du trou (assets/parcours/trou_NN/, faite par tools/blender/cuire_trou.py) : sol
## en textures photo et lumière précalculée. Sans elle, le sol est entièrement peint par le shader.
func _set_baked(c: Course, tp: Callable) -> void:
	var dir := CourseMap.baked_dir(c.map.course_name if c.map != null else "", c.hole_number)
	var meta_path := dir + "cuisson.json"
	if c.map == null or not FileAccess.file_exists(meta_path) or not ResourceLoader.exists(dir + "sol.png"):
		tp.call("use_baked", false)
		_set_style(false)
		return
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	tp.call("baked_tint", load(dir + "sol.png"))
	tp.call("baked_light", load(dir + "lumiere.png"))
	tp.call("baked_origin", Vector2(meta.x0, meta.y0))
	tp.call("baked_size", Vector2(meta.w, meta.h))
	tp.call("use_baked", true)
	_set_style(String(meta.get("style", "")) == "vif")


## Style « vif » : lumière chaude, halo autour des parties claires, couleurs franches, brume légère.
## Sinon, l'étalonnage « photo » de _make_environment.
func _set_style(vif: bool) -> void:
	_vif = vif
	grass.short_off = vif
	_terrain_mat.set_shader_parameter("vif", 1.0 if vif else 0.0)
	# Gazon peint (tools/blender/sol_dessin.py) à la place des scans photo
	_terrain_mat.set_shader_parameter("photo", load("res://assets/sol/dessin_sol.png") if vif else _photo)
	_terrain_mat.set_shader_parameter("photo_n", load("res://assets/sol/dessin_normales.png") if vif else _photo_n)
	_terrain_mat.set_shader_parameter("photo_m", 5.0 if vif else 2.0)
	_env.sky.sky_material = _ciel_dessin if vif else _ciel_photo
	_env.glow_enabled = vif
	_env.glow_intensity = 0.4
	_env.glow_strength = 1.0
	_env.glow_bloom = 0.12
	_env.glow_hdr_threshold = 0.85
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC if vif else Environment.TONE_MAPPER_LINEAR
	_env.tonemap_exposure = 1.04 if vif else 1.0
	_env.adjustment_contrast = 1.06 if vif else 1.14
	_env.adjustment_saturation = 1.06 if vif else 0.88
	_env.fog_light_color = Color("#c4dcf2") if vif else Color("#cfdbe6") # (28 déc.) brume du bleu de l'horizon : le loin recule
	_env.fog_depth_begin = 70.0 if vif else 45.0
	_env.fog_density = 0.6 if vif else 0.75
	# (28 déc.) Étalonnage du style dessin : une table de couleurs lue une fois par pixel dans la passe finale (déjà
	# faite pour le contraste) : ombres un peu bleutées, lumières chaudes, verts fluo ramenés vers le vert-jaune du gazon
	_env.adjustment_color_correction = _etalonnage() if vif else null


static var _lut: ImageTexture3D

## Table de couleurs 3D (17 niveaux par canal, valeurs de l'écran 0..1) de l'étalonnage du style dessin.
static func _etalonnage() -> ImageTexture3D:
	if _lut != null:
		return _lut
	const N := 17
	var images: Array[Image] = []
	for bi in N:
		var img := Image.create(N, N, false, Image.FORMAT_RGB8)
		for gi in N:
			for ri in N:
				var c := Vector3(ri, gi, bi) / float(N - 1)
				var l := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				# Ombres vers le bleu du ciel, lumières vers le soleil de fin d'après-midi
				var ombre := 1.0 - smoothstep(0.0, 0.55, l)
				var lumiere := smoothstep(0.45, 1.0, l)
				c *= Vector3(1.0, 1.0, 1.0).lerp(Vector3(0.90, 0.97, 1.12), ombre * 0.8)
				c *= Vector3(1.0, 1.0, 1.0).lerp(Vector3(1.06, 1.02, 0.90), lumiere * 0.8)
				# Vert fluo (vert franc, peu de rouge) : un peu de rouge, vers le vert-jaune d'un gazon au soleil
				var fluo := clampf((c.y - maxf(c.x, c.z)) * 2.2, 0.0, 1.0)
				c.x += 0.08 * fluo * l
				c.z -= 0.02 * fluo * l
				img.set_pixel(ri, gi, Color(clampf(c.x, 0.0, 1.0), clampf(c.y, 0.0, 1.0), clampf(c.z, 0.0, 1.0)))
		images.append(img)
	_lut = ImageTexture3D.new()
	_lut.create(Image.FORMAT_RGB8, N, N, N, false, images)
	return _lut


## Cartes de distance en demi-flottants : le filtre bilinéaire d'une image 8 bits rend souvent un
## résultat arrondi à 8 bits (1/8 m ici) et les contours deviennent des marches d'escalier.
static func _precise(img: Image) -> Image:
	var c := img.duplicate() as Image
	c.convert(Image.FORMAT_RGBAH)
	return c


static func _with_mips(img: Image) -> Image:
	var c := img.duplicate() as Image
	c.generate_mipmaps()
	return c


## Images du green pour lire les pentes au putting : altitudes (« 1 teinte = 1 po ») et ombrage
## (lumière du haut à gauche, relief exagéré). Même calcul que l'ancienne vue, sur le rectangle du green.
func _slope_maps(g: Green) -> Dictionary:
	const R := 10
	const BAND := 0.0254
	var pw := int(ceilf(g.w)) * R
	var ph := int(ceilf(g.h)) * R
	var hm := PackedFloat32Array()
	hm.resize(pw * ph)
	var lo := INF
	var hi := -INF
	for j in ph:
		for i in pw:
			var x := (i + 0.5) / R
			var y := (j + 0.5) / R
			var h := g.height(x, y)
			hm[j * pw + i] = h
			if g.on_green(x, y):
				lo = minf(lo, h)
				hi = maxf(hi, h)
	var light := Vector3(-1, -1, 1.1).normalized()
	var ex := 6.0 if g.real else 14.0
	var shade := PackedByteArray()
	shade.resize(pw * ph)
	for j in ph:
		for i in pw:
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, pw - 1)
			var ju := maxi(j - 1, 0)
			var jd := mini(j + 1, ph - 1)
			var gx := (hm[j * pw + ir] - hm[j * pw + il]) * R / float(ir - il)
			var gy := (hm[jd * pw + i] - hm[ju * pw + i]) * R / float(jd - ju)
			var n := Vector3(-gx * ex, -gy * ex, 1.0).normalized()
			var f := clampf(1.0 + 1.6 * (n.dot(light) - light.z), 0.45, 1.5)
			shade[j * pw + i] = roundi(f / 1.5 * 255.0)
	var himg := Image.create_from_data(pw, ph, false, Image.FORMAT_RF, hm.to_byte_array())
	himg.convert(Image.FORMAT_RH) # plusieurs téléphones ne savent pas lisser une texture à 32 bits
	var n0 := floorf(lo / BAND)
	return {
		"height": himg,
		"shade": Image.create_from_data(pw, ph, false, Image.FORMAT_L8, shade),
		"n0": n0,
		"nb": maxf(1.0, floorf(hi / BAND) - n0),
	}


## L'eau : une surface à la hauteur de l'eau (en pente le long d'un ruisseau, Terrain.water_h) ; le
## bord vient de la carte de l'eau.
func _make_water() -> void:
	var m := course.map
	_water_mat.set_shader_parameter("map_tex", ImageTexture.create_from_image(_precise(m.map)))
	_water_mat.set_shader_parameter("map_origin", Vector2(m.mx0, m.my0))
	_water_mat.set_shader_parameter("map_size", Vector2(m.mnx, m.mny) * m.mres)
	_water_mat.set_shader_parameter("map_scale", m.mscale)
	_water_mat.set_shader_parameter("vif", _vif)
	if _vif:
		BankProps.build(course, ground, _hole, _terrain_mat)
		Flore.build(course, _hole, _terrain_mat)
	for mesh in ground.water_meshes():
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _water_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hole.add_child(mi)
	_ponds = m.ponds


func _add_tee_markers() -> void:
	var c := course
	# Trou fini dans Blender : bornes, panneau, banc et massifs (game/world/tee_props.gd)
	# Autre tertre que les blancs : les objets restent aux blancs, et le tertre joué a ses bornes de couleur
	var tee: String = game.round_course.get("tee", "blancs") if game != null else "blancs"
	if _vif and TeeProps.build(c, ground, _hole, _terrain_mat) and c.tee_x == 0.0 and c.tee_y == 0.0:
		return
	for sx in [-3.0, 3.0]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11
		sm.height = 0.22
		mi.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = CourseCatalog.TEES.get(tee, CourseCatalog.TEES.blancs)[1]
		m.roughness = 0.35
		mi.material_override = m
		mi.position = p3(c.tee_x + sx, c.tee_y + 1.5, 0.1)
		_hole.add_child(mi)


func water_level() -> float:
	if game != null and game.play != null and ground != null:
		return ground.water_h(game.play.splash_x, game.play.splash_y)
	return 0.0


func apply_shadows() -> void:
	pass


func prewarm() -> void:
	pass


func end_prewarm() -> void:
	pass


## Gerbe d'eau quand la balle tombe dans l'étang.
func splash(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 60
	p.lifetime = 1.1
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 28.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.3
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.97, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	p.mesh = sm
	p.position = at
	add_child(p)
	p.emitting = true
	var ring := Props.flat_decal(1.0, Props.radial([[0.0, Color(1, 1, 1, 0)], [0.7, Color(1, 1, 1, 0)],
		[0.85, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0)]]))
	ring.position = at + Vector3(0, 0.03, 0)
	add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3(6, 1, 6), 1.2)
	tw.parallel().tween_property(ring.material_override, "albedo_color:a", 0.0, 1.2)
	tw.tween_callback(func():
		ring.queue_free()
		p.queue_free())


# ---------------------------------------------------------------- chaque image

func _putting(g: Node) -> bool:
	return g.putting_view()


func _process(delta: float) -> void:
	if course == null or game == null:
		return
	var g: Node = game
	var play: HolePlay = g.play
	var putting := _putting(g)
	# Les couronnes entre la caméra et la balle se replient (pas au survol). En vol aussi depuis le 2 janv. : sous un
	# arbre, les feuilles remplissaient l'image pendant le coup (vidéo du 2 janv., 1 min 40 et 4 min 16)
	var clear_view: bool = g.view3d and flyover_t < 0.0
	_degage = move_toward(_degage, 1.0 if clear_view else 0.0, delta / 0.4)
	# Jusqu'à 3 m devant la balle : une branche juste au-dessus d'elle bouchait aussi la vue
	var front := ball.position
	if rig.state == CameraRig.Shot.NONE:
		front += Vector3(cos(g.aim) * 3.0, 0.8, sin(g.aim) * 3.0)
	RenderingServer.global_shader_parameter_set("degage", Vector4(front.x, front.y, front.z, _degage))
	var holed: bool = g.holed
	var moving: bool = play.is_moving()
	# Lecture des pentes : seulement au putting (en vue du dessus, toujours en couleurs)
	var gm := 0
	if putting:
		gm = 1 if (style == "colors" or not g.view3d) else 2
	_terrain_mat.set_shader_parameter("green_mode", gm)
	if green != null:
		_update_relief(g, putting, moving)
	# ---- la balle
	var dist_cam := camera.global_position.distance_to(ball.position)
	var mate: PuttSim = g.mate
	mate_ball.visible = mate != null
	mate_shadow.visible = mate != null and mate.zc >= BALL_R - 0.001 and not mate.holed
	if mate != null:
		var mp := gp3(mate.x, mate.y, minf(mate.zc, BALL_R))
		Props.roll_ball(mate_ball, mate_ball.position, mp, BALL_R)
		mate_ball.position = mp
		mate_shadow.position = gp3(mate.x + 0.008, mate.y + 0.006, 0.004)
	# (28 déc.) Plan proche selon l'éloignement de la balle : 3 cm de près (putting, adresse), jusqu'à
	# 40 cm quand la caméra suit le vol de loin. Sur le téléphone, la profondeur sur 24 bits avec un plan
	# proche à 3 cm ne distingue plus que 3 cm à 120 m : les jupes des tuiles, 3 cm sous le sol, perçaient
	# en pointillés (le double trait en travers de l'allée, vidéos du 24 au 27 déc.).
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		camera.near = clampf(dist_cam * 0.012, 0.03, 0.4)
	var bs := 1.0
	var bp: Vector3
	var shadow_s := 0.0 ## 0 : ombre de la vue du green
	var shadow_basis := Basis()
	var on_green_ball: bool = play.putt != null or g._drop >= 0.0 or holed or (putting and not moving)
	if on_green_ball:
		# Au putting (et dans la coupe), la balle suit les coordonnées du green ; ball_z < 0 dans le trou
		if not g.view3d:
			var px_per_m := get_viewport().get_visible_rect().size.y / maxf(camera.size, 0.01)
			bs = maxf(1.0, 6.5 / (BALL_R * px_per_m)) # même rapport balle / trou qu'en vrai (0,4)
		var bz: float = minf(g.ball_z, 0.0)
		bp = seen3(g.ball_x, g.ball_y, BALL_R * bs + bz)
		if not g.view3d:
			bp.y += 0.8 # vue du dessus : jamais cachée par le trou, dessiné plus grand que nature
		ball_shadow.visible = not holed and bz > -0.001
		ball_shadow.position = seen3(g.ball_x + 0.008, g.ball_y + 0.006, 0.004)
		if play.putt != null and (moving or g._drop >= 0.0):
			# La vraie rotation de la physique : la balle glisse d'abord, puis roule, et tourne sur le bord du trou
			var ps: PuttSim = play.putt
			var v3 := Vector3(ps.vx, ps.vy, ps.vz).length()
			var gone := ball.position.distance_to(bp) / bs
			if v3 > 0.01 and gone < 1.0:
				var w := ps.spin() * (gone / v3)
				Props.spin_ball(ball, Vector3(w.x, w.z, w.y) * -1.0)
		Props.shade_ball(ball, -bz)
	else:
		Props.shade_ball(ball, 0.0, 2.75) # de loin, elle ressort bien blanche
		var ground := course.height(play.x, play.y)
		# Pendant l'élan (_hold), le vol a commencé dans la physique mais la balle n'est pas encore
		# frappée : ball_z n'est pas encore à jour (0, hauteur absolue). Sans ce test, là où le sol est
		# sous l'altitude 0 (dès le 2e coup, souvent), la balle flottait au-dessus du sol pendant l'élan.
		var bz: float = g.ball_z if (play.flight != null and moving and g._hold <= 0.0) else ground
		# Balle grossie avec la distance (comme dans les jeux de golf) : on la suit au vol et on la voit
		# rebondir et rouler même de loin
		if g.view3d:
			# De près, elle a sa vraie taille (le trou et le poteau aussi) ; près du trou, on y revient plus tôt
			bs = clampf(dist_cam / 10.0, 1.0, 14.0) # (vidéo du 2 janv. : au ÷ 16, un chip n'était qu'un point de 9 pixels)
			var near_hole := 1.0 - smoothstep(1.5, 5.0, play.distance_to_hole())
			bs = lerpf(bs, 1.0, near_hole * (1.0 - smoothstep(12.0, 25.0, dist_cam)))
		else:
			bs = clampf(dist_cam / 25.0, 1.5, 40.0)
		# Le creux affiché des bunkers : la balle au sol (ou qui y descend) s'y pose
		var dip: float = self.ground.sand_dip(play.x, play.y) if self.ground != null else 0.0
		var near_g := 1.0 - clampf((bz - ground) / 1.5, 0.0, 1.0)
		var in_cup: bool = moving and play.flight != null and play.flight.in_cup # elle peut descendre sous le gazon
		bp = Vector3(play.x, (bz if in_cup else maxf(bz, ground)) - dip * near_g + BALL_R * bs, play.y)
		ball_shadow.visible = not holed
		# L'ombre grossit comme la balle et se couche sur la pente : sans elle, un rebond vu de loin ressemblait
		# à une balle qui glisse sur l'allée (vidéo du 24 déc.)
		var sg := course.gradient(play.x, play.y)
		var up := Vector3(-sg[0], 1.0, -sg[1]).normalized()
		var side := Vector3.RIGHT.slide(up).normalized()
		shadow_s = bs * (1.0 + 0.8 * smoothstep(0.02, 0.25, bz - ground) + 0.15 * clampf(bz - ground, 0.0, 3.0))
		shadow_basis = Basis(side, up, side.cross(up))
		ball_shadow.position = Vector3(play.x + 0.01, ground - dip, play.y + 0.008) + up * 0.004 * bs
		if moving and bz <= ground + 0.05:
			var fl: FlightSim = play.flight
			if fl != null and fl.phase == FlightSim.Phase.ROLL:
				# La balle tourne selon son effet, pas selon son déplacement : on voit le rétro-effet
				# (elle glisse vers l'avant en tournant vers l'arrière, puis revient)
				var q := Vector3(fl.qx, 0.0, fl.qy) * delta
				Props.roll_ball(ball, ball.position, ball.position + q, BALL_R * bs)
			else:
				Props.roll_ball(ball, ball.position, bp, BALL_R * bs)
	if not moving and not holed and g._drop < 0.0 and g._green_timer < 0.0:
		Props.aim_ball(ball, Vector3(cos(g.aim), 0.0, sin(g.aim)))
	ball.scale = Vector3.ONE * bs
	ball.position = bp
	if cup3d.visible and on_green_ball:
		# La coupe reçoit l'ombre de la balle
		(cup3d.material_override as ShaderMaterial).set_shader_parameter("ball", cup3d.to_local(bp))
	ball_shadow.basis = shadow_basis.scaled(Vector3.ONE * shadow_s) if shadow_s > 0.0 else Basis().scaled(Vector3.ONE * minf(bs, 1.5))
	ball.visible = (not holed or g.view3d) and not g.in_splash()
	if g.in_splash(): # la balle est au fond de l'eau
		ball_shadow.visible = false
	if _vif and not moving:
		Flore.degager(bp) # l'herbe s'écarte de la balle
	cup.visible = not g.view3d
	if not g.view3d:
		var px := get_viewport().get_visible_rect().size.y / maxf(camera.size, 0.01)
		cup.scale = Vector3.ONE * maxf(1.0, 16.0 / (PuttSim.HOLE_R * px))
	# Le drapeau : on le retire du trou quand on putte (il monte doucement et disparaît), il reste
	# planté pour les approches et les chips, et il revient pour le trou suivant
	# (la caméra de putting est basse : à l'adresse, le drapeau reste planté pour qu'on voie le trou)
	# (dropping : la balle d'un putt est en train de tomber au fond du trou)
	var dropping: bool = g._drop >= 0.0 and play.putt != null
	var want_out := 1.0 if putting and g.view3d and (g.is_rolling() or holed or dropping or mate != null or play.distance_to_hole() < PIN_OUT_M) else 0.0
	_pin_out = move_toward(_pin_out, want_out, get_process_delta_time() * (1.2 if want_out > _pin_out else 3.0))
	var e := _pin_out * _pin_out * (3.0 - 2.0 * _pin_out)
	pin.position = _hole_p + Vector3(0, e * 2.6, 0)
	pin.visible = _pin_out < 0.98 and not (holed and putting)
	cup_mark.clear()
	if mate == null and putting and g.view3d and not moving and not holed and not dropping and want_out > 0.0 and not g.menu.visible:
		for i in 25:
			var ca := TAU * i / 24.0
			cup_mark.append(gp3(green.hole_x + cos(ca) * PuttSim.HOLE_R * 1.25, green.hole_y + sin(ca) * PuttSim.HOLE_R * 1.25, 0.003))
	_update_golfer(g, play, putting, moving, holed or (g._drop >= 0.0 and play.putt == null))
	# ---- aides : point visé, drapeau lointain
	var bx: float = play.x
	var by: float = play.y
	target_ring.visible = not moving and not holed and g._drop < 0.0 and g.full_shot() and not g._awaiting and not g.menu.visible \
		and flyover_t < 0.0 # le rond du point visé traversait l'écran pendant le survol
	aim_shown = target_ring.visible
	pin_text = Fmt.yards(Course.dist(bx, by, course.hole_x, course.hole_y))
	pin_shown = (not holed and (not g.view3d or Course.dist(bx, by, course.hole_x, course.hole_y) > 25.0)) \
		and not g.menu.visible and not putting
	marker.visible = mate == null and putting and not moving and not holed and not dropping
	if marker.visible and not g.view3d: # vue du dessus : la visée jusqu'à la hauteur du trou
		var far := play.distance_to_hole()
		var w3 := maxf(1.0, camera.size * 0.0035 / 0.008)
		var m := gp3(g.ball_x + cos(g.aim) * far * 0.5, g.ball_y + sin(g.aim) * far * 0.5, 0.0)
		m.y = maxf(ball.position.y, _hole_p.y) + 0.1
		marker.look_at_from_position(m, m + Vector3(cos(g.aim), 0, sin(g.aim)))
		marker.scale = Vector3(w3, 1, far)
	elif marker.visible:
		var a := gp3(g.ball_x + cos(g.aim) * 0.06, g.ball_y + sin(g.aim) * 0.06, 0.004)
		var b := gp3(g.ball_x + cos(g.aim) * 0.4, g.ball_y + sin(g.aim) * 0.4, 0.004)
		marker.scale = Vector3(1, 1, a.distance_to(b))
		marker.look_at_from_position((a + b) * 0.5, b)
	# ---- traînées
	var pts: PackedVector3Array = g.flight_trail
	# La trace montre seulement le vol : elle s'arrête au premier impact et s'efface vite, pour
	# qu'on voie la balle elle-même rebondir, mordre et rouler
	var landed: bool = play.flight != null and play.flight.bounces > 0
	if moving and play.flight != null and play.putt == null and not pts.is_empty() and not landed:
		pts = pts.duplicate()
		var head := Vector3(play.x, play.flight.z, play.y)
		if head.distance_to(pts[-1]) > 0.02:
			pts.append(head)
	# La trace s'efface en 2,5 s quand la balle s'arrête (elle restait plantée dans le ciel)
	_trail_fade = 1.0 if moving and not landed else maxf(_trail_fade - delta / 0.7, 0.0)
	_update_trail(pts if _trail_fade > 0.0 else PackedVector3Array())
	# La trace du putt s'efface dès que la balle tombe dans le trou
	_putt_fade = maxf(_putt_fade - delta / 0.4, 0.0) if holed or dropping or (moving and play.putt != null and g.ball_z < -BALL_R) else 1.0
	_update_putt_trail(g.trail, play.putt != null and moving, Vector2(g.ball_x, g.ball_y), _putt_fade)
	_aim_dir_set = false
	if not g.in_splash(): # le plouf : la caméra reste sur les ronds dans l'eau
		_update_camera(g, delta * g.shot_speed(), putting)
		if Landscape.on:
			_lens(g, delta, LAND_ZOOM, LAND_BALL)
		elif GameUI.split_on:
			_lens(g, delta, SPLIT_ZOOM, SPLIT_BALL)
	if not _aim_dir_set:
		_aim_dir = Vector3(cos(g.aim), 0, sin(g.aim))
		_aim_dir_vel = Vector3.ZERO
	# Après la caméra : le point visé avance au même rythme qu'elle
	if target_ring.visible:
		var carry: float = g.aim_carry()
		var tx := bx + _aim_dir.x * carry
		var ty := by + _aim_dir.z * carry
		target_ring.position = p3(tx, ty, 0.05)
		var s := clampf(carry * 0.035, 0.8, 9.0)
		target_ring.scale = Vector3(s, 1, s)
		aim_point = p3(tx, ty)
		# À portée du drapeau, la distance visée est la sienne : on ne l'écrit pas deux fois
		aim_text = Fmt.yards(carry) if carry < play.distance_to_hole() - 1.0 else ""
		aim_water = g.landing_water

## Le golfeur : en vue 3D, à côté de la balle pour les coups hors du green. Il reste à sa place
## (fin d'élan tenue) pendant le vol, puis revient à l'adresse à côté de la balle arrêtée.
func _update_golfer(g: Node, play: HolePlay, putting: bool, moving: bool, holed: bool) -> void:
	var show: bool = g.view3d and not putting and not holed and flyover_t < 0.0 and play.putt == null
	grass.visible = false
	if show and not moving and course != null:
		grass.place(play.x, play.y, course.surface_at(play.x, play.y), vis_height, course.surface_at,
			course.map.paille if course.map != null else Callable())
	if not show:
		golfer.visible = false
		return
	if not moving and not golfer.is_swinging() and not g.in_splash():
		golfer.set_club(g.club)
		golfer.place(Vector3(play.x, vis_height(play.x, play.y), play.y), g.aim)
		golfer.address()
	golfer.visible = true


func _update_trail(points: PackedVector3Array) -> void:
	trail_mesh.clear_surfaces()
	if points.size() < 2:
		return
	var cam := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var n := points.size()
	var first := 0
	while first < n - 1 and (points[first] - cam).dot(fwd) < 3.0:
		first += 1
	if n - first < 2:
		return
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_mat)
	for i in range(first, n):
		var p := points[i] + Vector3(0, 0.05, 0)
		var dir := (points[mini(i + 1, n - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := dir.cross(cam - p)
		side = side.normalized() if side.length() > 0.05 * p.distance_to(cam) else Vector3(-dir.z, 0, dir.x).normalized()
		var t := float(i) / float(n - 1)
		var w := clampf(p.distance_to(cam) * 0.0032, 0.05, 1.0) * (0.5 + 0.5 * t)
		# Fin et discret, et transparent sur ses derniers mètres : la balle reste bien visible devant.
		# Près de la caméra, la trace s'efface aussi : sinon elle barre l'écran d'un gros trait
		var to_head := points[n - 1].distance_to(points[i])
		var near_head := smoothstep(0.5, 6.0, to_head)
		var near := smoothstep(6.0, 22.0, p.distance_to(cam))
		var col := Color(1, 1, 1, (0.08 + 0.55 * t * t) * _trail_fade * near_head * near)
		trail_mesh.surface_set_color(col)
		trail_mesh.surface_set_uv(Vector2(0, t))
		trail_mesh.surface_add_vertex(p - side * w)
		trail_mesh.surface_set_color(col)
		trail_mesh.surface_set_uv(Vector2(1, t))
		trail_mesh.surface_add_vertex(p + side * w)
	trail_mesh.surface_end()


## Trace du putt sur le gazon : jamais dessinée au-dessus du trou.
func _update_putt_trail(trail: PackedVector2Array, rolling: bool, ball_at: Vector2, fade: float) -> void:
	putt_trail.clear_surfaces()
	var pts := trail.duplicate()
	if rolling:
		pts.append(ball_at)
	if pts.size() < 2 or fade <= 0.0:
		return
	var c := Vector2(course.hole_x - course.green_origin_x(), course.hole_y - course.green_origin_y())
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		out.append_array(outside_hole(pts[i], pts[i + 1], c, PuttSim.HOLE_R + 0.004))
	if out.is_empty():
		return
	putt_trail.surface_begin(Mesh.PRIMITIVE_LINES, Props.line_material(0.6 * fade))
	for p in out:
		putt_trail.surface_add_vertex(gp3(p.x, p.y, 0.006))
	putt_trail.surface_end()


## Les morceaux du segment a-b (0, 1 ou 2 paires de points) hors du cercle de centre c et de rayon r.
static func outside_hole(a: Vector2, b: Vector2, c: Vector2, r: float) -> PackedVector2Array:
	var d := b - a
	var f := a - c
	var qa := d.length_squared()
	var qb := f.dot(d)
	var disc := qb * qb - qa * (f.length_squared() - r * r)
	if qa < 1e-12 or disc <= 0.0:
		return PackedVector2Array([a, b]) if f.length_squared() >= r * r else PackedVector2Array()
	var t0 := (-qb - sqrt(disc)) / qa
	var t1 := (-qb + sqrt(disc)) / qa
	if t0 >= 1.0 or t1 <= 0.0:
		return PackedVector2Array([a, b])
	var out := PackedVector2Array()
	if t0 > 0.0:
		out.append_array([a, a + d * t0])
	if t1 < 1.0:
		out.append_array([a + d * t1, b])
	return out


# ---------------------------------------------------------------- caméra

func _update_camera(g: Node, delta: float, putting: bool) -> void:
	var play: HolePlay = g.play
	if not g.view3d or putting:
		_swing_k = 0.0 # pas de vue d'élan au putting ni en vue du dessus
		_swing_from_set = false
	if not g.view3d:
		_top_camera(g, putting)
		return
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.far = 3000.0
	_env.fog_enabled = true
	if putting:
		_putt_camera(g, delta)
		_was_putting = true
		return
	if _was_putting:
		_was_putting = false
		_has_cam = false
	if flyover_t >= 0.0:
		if play.is_moving() or play.on_green_area():
			flyover_t = -1.0
		else:
			flyover_t += delta
			if flyover_t < FLYOVER_S:
				_flyover_camera(flyover_t / FLYOVER_S, delta)
				return
			flyover_t = -1.0
			_has_cam = true
	var moving: bool = play.is_moving() and g._hold <= 0.0
	var pos: Vector3
	var look: Vector3
	var ballp := ball.position
	# Chip ou coup complet dans le trou : la caméra du coup reste là pendant que la balle tombe
	var flying: bool = play.flight != null and (moving or play.holed)
	if _was_flying and not flying and not play.holed and play.penalty == "" and g._awaiting:
		_settle = SETTLE_S
	_was_flying = flying
	if _settle > 0.0:
		_settle -= delta
		if g._awaiting and play.flight != null and rig.state != CameraRig.Shot.NONE:
			flying = true
		else:
			_settle = 0.0
	if flying and rig.state == CameraRig.Shot.NONE:
		rig.launch(ballp, play.flight.launch_speed, _cam_pos)
	elif not flying and rig.state != CameraRig.Shot.NONE:
		rig.stop()
	if flying:
		_swing_k = 0.0 # la balle est partie : la caméra de vol prend le relais (depuis la vue d'élan)
		_swing_from_set = false
		var tgt: Array = rig.target(play.flight, ballp, g.shot_aim, vis_height, delta)
		pos = tgt[0]
		look = tgt[1]
	else:
		rig.relax_fov(delta)
		var d := Vector3(cos(g.aim), 0, sin(g.aim))
		# Près du green (chip, approche) : un peu plus haut, et on regarde le drapeau plutôt que 22 m devant
		var to_hole := Course.dist(play.x, play.y, course.hole_x, course.hole_y)
		var near := 1.0 - smoothstep(25.0, 60.0, to_hole)
		var ahead := lerpf(22.0, clampf(to_hole * 0.8, 6.0, 22.0), near)
		# Avec le golfeur à côté de la balle, la caméra recule et monte un peu pour le voir en entier
		var gk := 1.0 if golfer.visible else 0.0
		# Style vif : caméra un peu plus haute et regard plongeant : en portrait, le ciel prenait la moitié de
		# l'écran (vidéo du 19 déc.) ; l'allée et le green occupent maintenant le centre
		var vk := 1.0 if _vif else 0.0
		# 7,2 m de recul (5,5 avant le 26 déc.) : la balle et les pieds étaient cachés par les commandes du bas
		# Chip long (20 m) : plus loin et plus bas que pour un chip court, sinon le drapeau passait derrière le bandeau du haut
		var far := smoothstep(5.0, 14.0, to_hole)
		var chip_up := lerpf(CHIP_UP, 2.7, far)
		var addr_back := lerpf(lerpf(ADDR_BACK, lerpf(ADDR_BACK_GOLFER, 7.2, vk), gk), 3.6 + gk * 1.8 + far, near)
		var addr_up := lerpf(lerpf(ADDR_UP, lerpf(ADDR_UP_GOLFER, 2.5, vk), gk), chip_up, near)
		pos = ballp - d * addr_back + Vector3(0, addr_up, 0)
		pos.y = maxf(pos.y, vis_height(pos.x, pos.z) + 1.5)
		pos = rig.clear_address(ballp, pos)
		var hole_y := course.height(course.hole_x, course.hole_y)
		# Drapeau plus bas que la balle (coup en descente) : on ne plonge pas le regard, sinon le golfeur
		# remonte dans l'image et cache le drapeau
		var look_y := lerpf(ballp.y - lerpf(ADDR_DROP, 6.6, vk), lerpf(ballp.y, maxf(hole_y, ballp.y - 0.5), 0.7) - 1.2, near)
		# Un tronc a décalé la caméra : le regard passe entre la balle et la cible, pour garder les deux à l'image
		var vd := _view_dir(pos, ballp, d)
		look = pos + vd * (addr_back + ahead)
		look.y = look_y
		if near > 0.0:
			# Le golfeur et la balle restent au-dessus des commandes du bas
			var cp := _chip_pitch(pos, ballp, Vector3(course.hole_x, hole_y, course.hole_y))
			look = look.lerp(pos + (vd * cos(cp) - Vector3(0, sin(cp), 0)) * (addr_back + ahead), near)
		if golfer.visible:
			# On se décale un peu vers le golfeur (il se tient plus loin de la balle avec le bois 1)
			var feet := golfer.position + golfer.basis * Vector3(-0.3, 0.0, 0.0)
			var lat := feet - ballp
			lat -= d * lat.dot(d)
			lat.y = 0.0
			pos += lat * 0.2
			look += lat * 0.2
			# Coup court (chip, approche) : le golfeur est tout près de la balle et cachait le drapeau.
			# La caméra s'écarte du côté opposé au golfeur et monte un peu : il passe sur le côté de l'image.
			if near > 0.0 and lat.length() > 0.01:
				pos += lat.normalized() * 0.6 * near
		# Vue haute près du green (même bouton qu'au putting) : au-dessus de la balle, tout le green devant soi
		_high_k = move_toward(_high_k, 1.0 if putt_high and near > 0.0 else 0.0, delta / PUTT_HIGH_S)
		if _high_k > 0.0:
			var hp := ballp - d * (3.0 + to_hole * 0.2) + Vector3(0, 4.5 + to_hole * 0.35, 0)
			var ht := ballp + d * to_hole * 0.55
			ht.y = lerpf(ballp.y, hole_y, 0.5)
			if not rig.inside_tree(hp):
				var he := _high_k * _high_k * (3.0 - 2.0 * _high_k)
				pos = pos.lerp(hp, he)
				look = look.lerp(ht, he)
		_swing_k = move_toward(_swing_k, 1.0 if swing_view else 0.0, delta / SWING_S)
		if _swing_k > 0.0:
			# Vue d'élan : plus loin et plus haut, on voit la balle, la visée et la zone d'arrivée.
			# Le passage se fait sans ressort (position calculée), pour que l'image soit posée quand
			# la 3D se fige pendant la jauge.
			var back := lerpf(SWING_BACK, 5.5 + far, near)
			var sp := ballp - d * back + Vector3(0, lerpf(SWING_UP, chip_up + 0.2, near), 0)
			sp.y = maxf(sp.y, vis_height(sp.x, sp.z) + 1.8)
			sp = rig.clear_address(ballp, sp)
			# Le regard : un peu au-dessus de la balle, pour qu'elle reste visible juste au-dessus des
			# commandes du bas, et qu'on voie l'allée loin devant
			var flat := Vector2(ballp.x - sp.x, ballp.z - sp.z).length()
			var pitch := atan2(sp.y - ballp.y, maxf(flat, 0.1)) - deg_to_rad(SWING_TILT)
			var sd := _view_dir(sp, ballp, d)
			var sl := sp + (sd * cos(pitch) - Vector3(0, sin(pitch), 0)) * 40.0
			var e := _swing_k * _swing_k * (3.0 - 2.0 * _swing_k)
			var from_pos := _swing_from_pos if _swing_from_set else pos
			var from_look := _swing_from_look if _swing_from_set else look
			_cam_pos = from_pos.lerp(sp, e)
			_look = from_look.lerp(sl, e)
			_cam_vel = Vector3.ZERO
			_look_vel = Vector3.ZERO
			camera.position = _cam_pos
			camera.fov = rig.fov
			camera.look_at(_look)
			return
		# Hors de la vue d'élan : on retient d'où partir la prochaine fois
		_swing_from_pos = _cam_pos
		_swing_from_look = _look
		_swing_from_set = _has_cam
	if not _has_cam:
		_cam_pos = pos
		_look = look
		_cam_vel = Vector3.ZERO
		_look_vel = Vector3.ZERO
		_has_cam = true
	elif delta > 0.0:
		var st := rig.smooth_time(delta)
		var a: Array = CameraRig.smooth_damp(_cam_pos, pos, _cam_vel, st, delta)
		_cam_pos = a[0]
		_cam_vel = a[1]
		var b: Array = CameraRig.smooth_damp(_look, look, _look_vel, st, delta)
		_look = b[0]
		_look_vel = b[1]
		if not flying:
			var c: Array = CameraRig.smooth_damp(_aim_dir, Vector3(cos(g.aim), 0, sin(g.aim)), _aim_dir_vel, st, delta)
			_aim_dir = c[0]
			_aim_dir_vel = c[1]
			_aim_dir_set = true
	camera.position = _cam_pos + rig.shake_offset(Time.get_ticks_msec() / 1000.0)
	camera.fov = rig.fov
	camera.look_at(_look)


## Écran à l'horizontale : l'angle de vue est en hauteur, et l'image est deux fois moins haute. Sans correction, le
## golfeur serait minuscule et la vue très large (trois fois plus d'arbres) : on resserre l'angle. À l'adresse et pendant
## l'élan, on relève aussi le regard pour poser la balle à la même place, au-dessus de la jauge.
const LAND_ZOOM := 0.68 ## 52 degrés en hauteur deviennent 37
const LAND_BALL := 0.40 ## place de la balle sous le centre (1 = bas de l'écran)
## Écran partagé (verticale) : même correction. La zone 3D fait 58 % de la hauteur : 52 degrés en deviennent 36
## (le golfeur reste grand, et l'image plus large ne fait pas entrer trop d'arbres de plus), et la
## balle se pose dans le bas de l'image, puisque rien ne la cache plus.
const SPLIT_ZOOM := 0.66
const SPLIT_BALL := 0.66
var _rest_k := 0.0 ## 1 = balle au repos (regard relevé), 0 = caméra de vol, du roulement ou du survol


func _lens(g: Node, delta: float, zoom: float, place: float) -> void:
	if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		_rest_k = 1.0
		return
	var half := tan(deg_to_rad(camera.fov) * 0.5) * zoom
	camera.fov = rad_to_deg(atan(half)) * 2.0
	if g.mate != null:
		return # la vue du partenaire cadre déjà sa balle : ne pas la tourner vers celle du joueur
	var rest: bool = flyover_t < 0.0 and rig.state == CameraRig.Shot.NONE and not g.is_rolling() and not g.holed and not _cup_cam
	_rest_k = move_toward(_rest_k, 1.0 if rest else 0.0, delta / 0.6)
	if _rest_k <= 0.0:
		return
	var to_ball := ball.position - camera.position
	var dep := atan2(-to_ball.y, Vector2(to_ball.x, to_ball.z).length())
	var fwd := -camera.basis.z
	var pitch := asin(clampf(-fwd.y, -1.0, 1.0))
	var e := _rest_k * _rest_k * (3.0 - 2.0 * _rest_k)
	camera.rotate_object_local(Vector3.RIGHT, (pitch - (dep - atan(place * half))) * e)


## Direction du regard (à plat) : celle de la visée ; à mi-chemin entre la balle et la visée si la caméra a dû se décaler.
func _view_dir(pos: Vector3, ballp: Vector3, d: Vector3) -> Vector3:
	var to_ball := Vector3(ballp.x - pos.x, 0.0, ballp.z - pos.z).normalized()
	return (to_ball + d).normalized() if to_ball != Vector3.ZERO else d


## Chip : angle du regard sous l'horizon. La balle est au centre de l’écran, ou jusqu’à 2,5 degrés dessous quand il faut remonter le
## regard pour garder le trou sous le bandeau du haut.
func _chip_pitch(pos: Vector3, ballp: Vector3, hole: Vector3) -> float:
	var b := atan2(pos.y - ballp.y, Vector2(ballp.x - pos.x, ballp.z - pos.z).length())
	var h := atan2(pos.y - hole.y, Vector2(hole.x - pos.x, hole.z - pos.z).length())
	return b - clampf(b - h - deg_to_rad(15.0), deg_to_rad(0.0), deg_to_rad(2.5))


## Putting : accroupi derrière la balle ; pendant le roulement, la caméra suit la balle d'un peu
## plus haut ; près du trou, elle passe de l'autre côté de la coupe et regarde la balle tomber.
func _putt_camera(g: Node, delta: float) -> void:
	var rolling: bool = g.is_rolling()
	var holed: bool = g.holed
	camera.fov = 46.0
	if g.mate != null:
		_mate_camera(g)
		return
	var fx: float = g.start_x if rolling else g.ball_x
	var fy: float = g.start_y if rolling else g.ball_y
	var a: float = g.shot_aim if rolling else g.aim
	var dx := cos(a)
	var dy := sin(a)
	# À l'adresse : accroupi derrière la balle, l'œil bas dans l'axe balle-visée, le regard vers le
	# trou : le green penche sous les yeux comme quand on lit un putt (la balle reste en bas de l'image)
	var cam_target := gp3(fx - dx * PUTT_EYE_BACK, fy - dy * PUTT_EYE_BACK, PUTT_EYE_UP)
	var ahead := clampf(Vector2(green.hole_x - fx, green.hole_y - fy).length(), 2.5, 12.0)
	var target := gp3(g.ball_x, g.ball_y) if rolling or holed else gp3(fx + dx * ahead, fy + dy * ahead, 0.02)
	if not rolling and not holed:
		# Œil bas : le regard plonge juste assez pour que la balle reste au-dessus des commandes du bas
		# (PUTT_BALL_DEG sous le centre de l'image) ; le trou et la pente remontent dans l'image
		var bp := gp3(fx, fy)
		var dep := atan2(cam_target.y - bp.y, Vector2(bp.x - cam_target.x, bp.z - cam_target.z).length())
		var pitch := dep - deg_to_rad(PUTT_BALL_DEG)
		target = cam_target + (Vector3(dx, 0.0, dy) * cos(pitch) - Vector3(0.0, sin(pitch), 0.0)) * (ahead + PUTT_EYE_BACK)
		_high_k = move_toward(_high_k, 1.0 if putt_high else 0.0, delta / PUTT_HIGH_S)
		if _high_k > 0.0:
			# Vue haute : le recul et la hauteur suivent la longueur du putt, pour garder la balle et le trou à l'écran
			var L := Vector2(green.hole_x - fx, green.hole_y - fy).length()
			var back := clampf(2.1 + L * 0.3, 2.4, 7.0)
			var up := clampf(1.4 + L * 0.12, 1.6, 2.8)
			var hp := gp3(fx - dx * back, fy - dy * back)
			hp.y = maxf(hp.y, bp.y) + up
			var hd := atan2(hp.y - bp.y, back) - deg_to_rad(PUTT_BALL_DEG + 1.0)
			var ht := hp + (Vector3(dx, 0.0, dy) * cos(hd) - Vector3(0.0, sin(hd), 0.0)) * (back + L)
			var e := _high_k * _high_k * (3.0 - 2.0 * _high_k)
			cam_target = cam_target.lerp(hp, e)
			target = target.lerp(ht, e)
	var to_hole := Vector2(green.hole_x - g.ball_x, green.hole_y - g.ball_y)
	if not rolling and not holed and g._drop < 0.0:
		_cup_cam = false
	elif not _cup_cam and rolling and g.play.putt != null and to_hole.length() < CUP_CAM_DIST:
		# Seulement si la balle va vraiment passer près du trou ; une balle qui meurt courte garde la caméra qui la suit
		if g.hole_pass() < CUP_CAM_NEAR:
			_cup_cam = true
			_cup_dir = Vector2(g.play.putt.vx, g.play.putt.vy).normalized()
	if rolling and not _cup_cam and g.play.putt != null:
		var v := Vector2(g.play.putt.vx, g.play.putt.vy)
		if v.length() > 0.02:
			_follow_dir = _follow_dir.lerp(v.normalized(), 1.0 - pow(0.9, delta * 60.0)).normalized()
		cam_target = gp3(g.ball_x - _follow_dir.x * 2.2, g.ball_y - _follow_dir.y * 2.2, 1.0)
		target = gp3(g.ball_x + _follow_dir.x * 0.6, g.ball_y + _follow_dir.y * 0.6)
	elif not rolling:
		_follow_dir = Vector2(dx, dy)
	if _cup_cam:
		# On reste derrière la balle et on dézoome avec l'écart : la balle et le trou sont toujours tous les deux à l'image,
		# même quand elle passe tout droit (avant le 28 déc., la caméra fixait le trou et la balle sortait de l'écran)
		var hole2 := Vector2(green.hole_x, green.hole_y)
		var ball2 := Vector2(g.ball_x, g.ball_y)
		var sep := hole2.distance_to(ball2)
		var rear := ball2 if (hole2 - ball2).dot(_cup_dir) > 0.0 else hole2
		var cam2 := rear - _cup_dir * (1.35 + 0.55 * sep)
		var mid2 := (hole2 + ball2) * 0.5
		cam_target = gp3(cam2.x, cam2.y, 0.85 + 0.35 * sep)
		target = gp3(mid2.x, mid2.y)
	if not _has_cam:
		_look = target
		_cam_pos = cam_target
		_has_cam = true
	else:
		var k := 0.08 if rolling else 0.35
		if _cup_cam:
			k = 0.12
		_look = _look.lerp(target, 1.0 - pow(1.0 - k, delta * 60.0))
		_cam_pos = _cam_pos.lerp(cam_target, 1.0 - pow(1.0 - 0.1, delta * 60.0)) if rolling or _cup_cam else cam_target
	camera.position = _cam_pos
	camera.look_at(_look)


## Putt du partenaire : on le regarde de derrière sa balle, sans bouger, pour voir de quel côté elle tourne.
func _mate_camera(g: Node) -> void:
	var from: Vector2 = g.mate_from
	var hole2 := Vector2(green.hole_x, green.hole_y)
	var u := (hole2 - from).normalized()
	var L := hole2.distance_to(from)
	var c := from - u * (2.4 + L * 0.2)
	var t := from.lerp(hole2, 0.35)
	_cam_pos = gp3(c.x, c.y, 1.0 + L * 0.08)
	_look = gp3(t.x, t.y)
	_has_cam = true
	camera.position = _cam_pos
	camera.look_at(_look)


func _flyover_camera(t: float, delta: float) -> void:
	var c := course
	var e := t * t * (3.0 - 2.0 * t)
	if _fly_path.size() < 2:
		_build_fly_path()
	var total := _fly_len[_fly_len.size() - 1]
	var s0 := minf(35.0, total * 0.15)
	var p := _fly_at(lerpf(s0, total, e))
	var down := smoothstep(0.86, 1.0, t)
	var lift := lerpf(38.0, 24.0, smoothstep(0.0, 0.8, t)) * (1.0 - down) + 2.5 * down
	var pos := Vector3(p.x, vis_height(p.x, p.y) + lift, p.y)
	var flag := p3(c.hole_x, c.hole_y)
	var g: Node = game
	var d := Vector3(cos(g.aim), 0, sin(g.aim))
	var ballp := ball.position
	var addr_look := Vector3(ballp.x + d.x * 22.0, ballp.y - ADDR_DROP, ballp.z + d.z * 22.0)
	var look := flag.lerp(addr_look, smoothstep(0.55, 1.0, t))
	var addr := ballp - d * ADDR_BACK + Vector3(0, ADDR_UP, 0)
	pos = pos.lerp(addr, down)
	if delta > 0.0 and flyover_t > delta * 1.5:
		_cam_vel = (pos - _cam_pos) / delta
		_look_vel = (look - _look) / delta
	_cam_pos = pos
	_look = look
	camera.fov = 52.0
	camera.position = pos
	camera.look_at(look)


func _build_fly_path() -> void:
	var c := course
	var pts := PackedVector2Array()
	var axe: Array = c.map.data.get("axe", [])
	if axe.size() >= 2:
		for q in axe:
			pts.append(Vector2(q[0], q[1]))
	else:
		pts.append(Vector2(c.tee_x, c.tee_y))
		pts.append(Vector2(c.green_cx, c.green_cy))
	pts.reverse()
	var res := PackedVector2Array([pts[0]])
	var carry := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var L := a.distance_to(b)
		var s := 4.0 - carry
		while s <= L:
			res.append(a.lerp(b, s / L))
			s += 4.0
		carry = L - (s - 4.0)
	res.append(pts[pts.size() - 1])
	for pass_i in 6:
		var sm := res.duplicate()
		for i in range(1, res.size() - 1):
			sm[i] = res[i - 1] * 0.25 + res[i] * 0.5 + res[i + 1] * 0.25
		res = sm
	_fly_path = res
	_fly_len = PackedFloat32Array([0.0])
	for i in range(1, res.size()):
		_fly_len.append(_fly_len[i - 1] + res[i - 1].distance_to(res[i]))


func _fly_at(dist: float) -> Vector2:
	for i in range(1, _fly_path.size()):
		if _fly_len[i] >= dist:
			var seg := _fly_len[i] - _fly_len[i - 1]
			return _fly_path[i - 1].lerp(_fly_path[i], (dist - _fly_len[i - 1]) / maxf(seg, 0.001))
	return _fly_path[_fly_path.size() - 1]


func skip_flyover() -> void:
	if flyover_t < 0.0:
		return
	flyover_t = -1.0
	_has_cam = false


func _input(event: InputEvent) -> void:
	if flyover_t >= 0.0 and (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		skip_flyover()


## Vue du dessus : au putting, tout le green (et la balle si elle est sur le collet) ; sinon de la balle
## au drapeau, le drapeau en haut de l'écran.
var map_open := false ## carte plein écran (game/map_screen.gd)
var map_zoom := 1.0
var map_pan := Vector2.ZERO ## déplacement de la carte (m, repère du trou)
var map_up := Vector2.DOWN ## direction du haut de l'écran
var map_size := 100.0 ## hauteur de l'image (m) sans zoom


func _top_camera(g: Node, putting: bool) -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_env.fog_enabled = false
	var play: HolePlay = g.play
	var vs := get_viewport().get_visible_rect().size
	var aspect := vs.x / maxf(1.0, vs.y)
	if putting:
		var px: float = g.start_x if g.is_rolling() else g.ball_x
		var py: float = g.start_y if g.is_rolling() else g.ball_y
		# Tournée comme le joueur : la balle en bas, le trou en haut (comme la petite carte, game/green_map.gd)
		var ball2 := Vector2(px, py)
		var hole2 := Vector2(green.hole_x, green.hole_y)
		var dir := (hole2 - ball2).normalized() if hole2.distance_to(ball2) > 0.05 else Vector2.UP
		var right := Vector2(-dir.y, dir.x)
		var lo := Vector2(INF, INF)
		var hi := -lo
		for p: Vector2 in _green_pts + PackedVector2Array([ball2, hole2]):
			var q := Vector2(p.dot(right), p.dot(dir))
			lo = lo.min(q)
			hi = hi.max(q)
		lo -= Vector2.ONE
		hi += Vector2.ONE
		var free := 0.74 if GameUI.split_on else 1.0 # sous la barre du haut et la légende
		camera.size = maxf((hi.y - lo.y) / free, (hi.x - lo.x) / aspect)
		var mid2 := right * (lo.x + hi.x) * 0.5 + dir * (lo.y + hi.y) * 0.5
		if GameUI.split_on:
			mid2 += dir * camera.size * 0.05
		elif Landscape.on: # la jauge cache le bas de l'image
			camera.size *= 1.34
			mid2 -= dir * camera.size * 0.115
		_look_down(camera, gp3(mid2.x, mid2.y), Vector3(dir.x, 0, dir.y))
	else:
		var h := play.hole_world()
		var from := Vector2(play.last_x, play.last_y) if play.is_moving() else Vector2(play.x, play.y)
		var dir := (h - from).normalized()
		if dir.length() < 0.5:
			dir = Vector2(0, 1)
		var span := from.distance_to(h)
		camera.size = maxf(span * 1.3 + 22.0, 28.0)
		var mid := (from + h) * 0.5
		var c := Vector3(mid.x, course.height(mid.x, mid.y), mid.y)
		var up := Vector3(dir.x, 0, dir.y)
		if Landscape.on: # le trou de gauche à droite, entre les deux colonnes de commandes
			up = Vector3(dir.y, 0, -dir.x)
			camera.size = maxf((span * 1.15 + 14.0) / (aspect * 0.6), 28.0)
			c += up * -camera.size * 0.1
		if map_open:
			# Carte plein écran : le trou entre le titre du haut et la fiche du bas, puis le zoom et le déplacement du joueur
			if not Landscape.on:
				camera.size = maxf((span + 24.0) / 0.60, 60.0)
				c -= up * camera.size * 0.06
			map_up = Vector2(up.x, up.z)
			map_size = camera.size
			camera.size /= map_zoom
			c += Vector3(map_pan.x, 0, map_pan.y)
		_look_down(camera, c, up)
	_has_cam = false


## Point du parcours (x, y) sous un point de l'écran, en vue du dessus.
func screen_to_course(pos: Vector2) -> Vector2:
	var p := camera.project_position(pos, 200.0)
	return Vector2(p.x, p.z)


## Point du green (coordonnées du green) sous un point de l'écran, en vue du dessus.
func screen_to_green(pos: Vector2) -> Vector2:
	var p := camera.project_position(pos, 200.0)
	return Vector2(p.x - course.green_origin_x(), p.z - course.green_origin_y())
