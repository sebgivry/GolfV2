class_name GrassPatch
extends MultiMeshInstance3D
## Herbe en 3D autour de la balle arrêtée et du golfeur (purement visuel), sur 5 m. Chaque brin suit la
## surface où il pousse : ras sur l'allée et le départ (1 à 2 cm), quelques centimètres dans le rough,
## une dizaine dans le gros rough, où la balle s'enfonce à moitié ; rien sur le green, le sable, l'eau.
## Les brins sont plus serrés près de la balle et raccourcissent vers le bord : le sol peint prend le relais.
## Couleurs : celles de la palette du sol (game/world/look.gdshaderinc), pour que l'herbe se fonde dedans.

const RADIUS := 5.0 ## m (Haute : TreeModels.grass_radius(), même densité)
const COUNT := 4500 ## brins sur RADIUS (26 déc. : 9000 → 4500, un peu plus larges ; dans le rough, ces milliers de fins triangles coûtaient
## cher à la carte graphique du téléphone, et leur pose, au moment où la caméra arrive sur la balle, faisait un à-coup)
## Hauteur des brins (m) et couleur (sRGB, comme look.gdshaderinc) selon la surface
const LIE := {
	Course.Surface.TEE: [0.012, Color(0.330, 0.483, 0.213)],
	Course.Surface.FAIRWAY: [0.014, Color(0.330, 0.483, 0.213)],
	Course.Surface.FRINGE: [0.018, Color(0.315, 0.471, 0.206)],
	Course.Surface.ROUGH: [0.050, Color(0.275, 0.405, 0.190)],
	Course.Surface.DEEP_ROUGH: [0.11, Color(0.255, 0.375, 0.178)],
}

const AIGUILLES := Color(0.44, 0.30, 0.18)

var _key := Vector3(INF, INF, INF)
var short_off := false ## style « dessin » : pas de brins sur l'herbe rase (allée, départ, collet), gazon lisse
var _mat := ShaderMaterial.new()
var _local: Array[Vector3] = [] ## position (x, z) et rotation de chaque brin, tirées une fois
var _radius := 0.0


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shader = preload("res://game/world/grass_blade.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _blade_mesh()
	multimesh = mm
	material_override = _mat
	_layout(RADIUS)
	visible = false


## Tire la position des brins sur le rayon voulu (même densité qu'à 5 m).
func _layout(radius: float) -> void:
	_radius = radius
	_key = Vector3(INF, INF, INF)
	var count := int(COUNT * (radius / RADIUS) * (radius / RADIUS))
	multimesh.instance_count = count
	_local.clear()
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7
	for i in count:
		# Plus serré près de la balle (là où l'œil regarde), plus clairsemé au bord
		var r := radius * pow(rnd.randf(), 1.6)
		var a := rnd.randf() * TAU
		_local.append(Vector3(cos(a) * r, rnd.randf() * TAU, sin(a) * r))


## Un brin : deux triangles effilés, pliés au milieu pour avoir du volume vu de face comme de côté.
func _blade_mesh() -> ArrayMesh:
	var w := 0.01
	var v := PackedVector3Array([
		Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(0.0, 1.0, 0.002),
		Vector3(0, 0, -w), Vector3(0, 0, w), Vector3(0.002, 1.0, 0.0),
	])
	var uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	# Sans couleur de sommet, COLOR vaudrait 0 dans le shader : les brins sortaient noirs
	var white := PackedColorArray()
	white.resize(v.size())
	white.fill(Color.WHITE)
	arr[Mesh.ARRAY_COLOR] = white
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Carte « ombre » du parcours (ombre des arbres, occlusion) : l'herbe s'éteint sous les arbres, comme le sol.
func set_shade(tex: Texture2D, origin: Vector2, size: Vector2) -> void:
	_mat.set_shader_parameter("shade_tex", tex)
	_mat.set_shader_parameter("shade_origin", origin)
	_mat.set_shader_parameter("shade_size", size)


## Pose l'herbe autour de la balle. surface : Course.Surface du lie; height : Callable(x, y) -> hauteur;
## surface_at : Callable(x, y) -> Course.Surface (sinon, la surface du lie partout).
func place(x: float, y: float, surface: int, height: Callable, surface_at := Callable(), paille := Callable()) -> void:
	if not LIE.has(surface) and not surface_at.is_valid():
		visible = false
		return
	visible = true
	if not is_equal_approx(TreeModels.grass_radius(), _radius):
		_layout(TreeModels.grass_radius())
	var key := Vector3(x, y, float(surface) + (100.0 if short_off else 0.0))
	if key.is_equal_approx(_key):
		return
	_key = key
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 11
	var mm := multimesh
	# Seuls les brins visibles sont écrits, en tête de liste : le reste n'est pas dessiné du tout
	var n := 0
	for i in _local.size():
		var l: Vector3 = _local[i]
		var px := x + l.x
		var py := y + l.z
		var s := surface_at.call(px, py) as int if surface_at.is_valid() else surface
		var h_rand := rnd.randf_range(0.55, 1.35)
		var lean_axis := Vector3(rnd.randf_range(-1, 1), 0, rnd.randf_range(-1, 1)).normalized()
		var lean_a := rnd.randf_range(0.0, 0.55)
		var wide := rnd.randf_range(0.8, 1.6) * (1.9 if short_off else 1.0) * 1.4
		var t := rnd.randf_range(0.80, 1.15)
		var tg := rnd.randf_range(0.94, 1.06)
		var tb := rnd.randf_range(0.85, 1.0)
		var phase := rnd.randf()
		if not LIE.has(s):
			continue
		var lie: Array = LIE[s]
		var r := Vector2(l.x, l.z).length() / _radius
		# Herbe rase (allée, départ, collet) : invisible au-delà de 2,5 m, on ne la dessine pas
		if lie[0] < 0.03 and (r > 0.5 or short_off):
			continue
		var h: float = lie[0] * h_rand * (1.0 - r * r)
		var aiguille := paille.is_valid() and float(paille.call(px, py)) > 0.5
		if aiguille: # sous les pins : des aiguilles sèches, fines et couchées
			h *= 0.9
			wide *= 0.3
			lean_a = 0.9 + lean_a
		var b := Basis(lean_axis, lean_a) * Basis(Vector3.UP, l.y) * Basis.from_scale(Vector3(wide, maxf(h, 0.001), 1.0))
		mm.set_instance_transform(n, Transform3D(b, Vector3(px, height.call(px, py) - 0.004, py)))
		var c: Color = lie[1]
		if short_off:
			c = c * Color(0.86, 0.95, 0.80)
		if aiguille:
			c = AIGUILLES
		mm.set_instance_color(n, Color(c.r * t, c.g * t * tg, c.b * t * tb, phase))
		n += 1
	mm.visible_instance_count = n
