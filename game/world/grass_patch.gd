class_name GrassPatch
extends MultiMeshInstance3D
## Brins d'herbe en 3D autour de la balle arrêtée (purement visuel). Leur hauteur suit le lie : rien
## sur l'allée et le départ (tondus ras), quelques centimètres dans le rough, une dizaine dans le gros rough, où la balle
## s'enfonce à moitié. Le sol peint prend le relais au bord de la touffe : les brins y raccourcissent.

const RADIUS := 1.6 ## m
const COUNT := 1300

var _key := Vector3(INF, INF, INF)
var _mat := ShaderMaterial.new()
var _local: Array[Vector3] = [] ## position (x, z) et rotation de chaque brin, tirées une fois


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shader = preload("res://game/world/grass_blade.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _blade_mesh()
	mm.instance_count = COUNT
	multimesh = mm
	material_override = _mat
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7
	for i in COUNT:
		# Plus serré près de la balle (là où l'œil regarde), plus clairsemé au bord
		var r := RADIUS * pow(rnd.randf(), 0.75)
		var a := rnd.randf() * TAU
		_local.append(Vector3(cos(a) * r, rnd.randf() * TAU, sin(a) * r))
	visible = false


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


## Pose la touffe autour de la balle. surface : Course.Surface du lie; height : Callable(x, y) -> hauteur.
func place(x: float, y: float, surface: int, height: Callable) -> void:
	var tall := 0.0
	var col := Color(0.30, 0.48, 0.18)
	match surface:
		Course.Surface.ROUGH:
			tall = 0.045
			col = Color(0.30, 0.48, 0.18)
		Course.Surface.DEEP_ROUGH:
			tall = 0.11
			col = Color(0.22, 0.37, 0.14)
		Course.Surface.FRINGE:
			tall = 0.018
			col = Color(0.38, 0.60, 0.22)
	if tall <= 0.0:
		visible = false
		return
	visible = true
	var key := Vector3(x, y, float(surface))
	if key.is_equal_approx(_key):
		return
	_key = key
	_mat.set_shader_parameter("base_col", Vector3(col.r, col.g, col.b))
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 11
	var mm := multimesh
	for i in COUNT:
		var l: Vector3 = _local[i]
		var px := x + l.x
		var py := y + l.z
		var r := Vector2(l.x, l.z).length() / RADIUS
		var h := tall * rnd.randf_range(0.55, 1.35) * (1.0 - r * r)
		var lean := Basis(Vector3(rnd.randf_range(-1, 1), 0, rnd.randf_range(-1, 1)).normalized(), rnd.randf_range(0.0, 0.5))
		# Échelle dans le repère du brin (largeur, hauteur), puis rotation et inclinaison
		var b := lean * Basis(Vector3.UP, l.y) * Basis.from_scale(Vector3(rnd.randf_range(0.8, 1.6), maxf(h, 0.001), 1.0))
		mm.set_instance_transform(i, Transform3D(b, Vector3(px, height.call(px, py) - 0.004, py)))
		var t := rnd.randf_range(0.82, 1.15)
		mm.set_instance_color(i, Color(t, t * rnd.randf_range(0.95, 1.05), t * rnd.randf_range(0.85, 1.0), rnd.randf()))
