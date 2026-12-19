class_name TreeModels
extends RefCounted
## Les arbres du jeu, tirés de vrais modèles 3D (Poly Haven, CC0) par tools/arbres/ : pour chacun, le
## bois allégé et une centaine de cartes de feuillage (assets/arbres/modeles.json, feuilles_*.png),
## et ses images lointaines vues de 8 côtés (loin.png, loin_n.png : une rangée par arbre).
## Chargés une fois ; chaque arbre a son maillage (2 surfaces : bois, feuillage) et ses matériaux.

const PATH := "res://assets/arbres/"
const FEUILLU := 0
const TREMBLE := 1
const SAPIN_A := 2
const SAPIN_B := 3
const SAPIN_C := 4
const BUISSON := 5 ## arbres stylisés seulement
## Proche : vrai maillage jusqu'à LOD0 ; de LOD0 à LOD1, fondu vers l'image lointaine.
const LOD0 := 120.0
const LOD1 := 140.0

static var _models: Array = []
static var _toon: Array = [] ## arbres stylisés (allure « dessin », assets/arbres_stylises/)
const TOON_PATH := "res://assets/arbres_stylises/modeles.json"
const TOON_LOD0 := 150.0
const TOON_LOD1 := 175.0
static var far_mat: ShaderMaterial
static var views := 8


class Model:
	var name: String
	var height: float
	var frame: float
	var crown_c: Vector3
	var crown_r: Vector3
	var mesh: ArrayMesh
	var far_mesh: ArrayMesh ## arbres stylisés : maillage lointain (sinon image lointaine, far_mat)


static func models() -> Array:
	if _models.is_empty():
		_load()
	return _models


static func count() -> int:
	return models().size()


static func get_model(i: int, toon := false) -> Model:
	return toon_models()[i] if toon else models()[i]


## Les arbres stylisés : un volume plein par arbre, proche et lointain (tree_toon.gdshader).
static func toon_models() -> Array:
	if _toon.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TOON_PATH))
		var shader := preload("res://game/world/tree_toon.gdshader")
		for v: Dictionary in data["variants"]:
			var m := Model.new()
			m.name = v["name"]
			m.height = v["height"]
			m.frame = v["frame"]
			m.crown_c = _v3(v["crown_c"], 0)
			m.crown_r = _v3(v["crown_r"], 0)
			m.mesh = _toon_mesh(v["near"], shader, m.height, false)
			m.far_mesh = _toon_mesh(v["far"], shader, m.height, true)
			_toon.append(m)
	return _toon


static func _toon_mesh(d: Dictionary, shader: Shader, h: float, far: bool) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _pv3(d["v"])
	arr[Mesh.ARRAY_NORMAL] = _pv3(d["n"])
	var cc: Array = d["c"]
	var cols := PackedColorArray()
	cols.resize(cc.size() / 2)
	for k in cols.size():
		cols[k] = Color(cc[k * 2], cc[k * 2 + 1], 0.0)
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(d["i"])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("height", h)
	mat.set_shader_parameter("far_lod", far)
	mat.set_shader_parameter("lod0", TOON_LOD0)
	mat.set_shader_parameter("lod1", TOON_LOD1)
	mesh.surface_set_material(0, mat)
	return mesh


static func _load() -> void:
	var txt := FileAccess.get_file_as_string(PATH + "modeles.json")
	var data: Dictionary = JSON.parse_string(txt)
	views = int(data.get("far_views", 8))
	var vs: Array = data["variants"]
	var leaf_shader := preload("res://game/world/tree_leaf.gdshader")
	var wood_shader := preload("res://game/world/tree_wood.gdshader")
	for i in vs.size():
		var v: Dictionary = vs[i]
		var m := Model.new()
		m.name = v["name"]
		m.height = v["height"]
		m.frame = v["frame"]
		m.crown_c = _v3(v["crown_c"], 0)
		m.crown_r = _v3(v["crown_r"], 0)
		var mesh := ArrayMesh.new()
		# Bois
		var w: Dictionary = v["wood"]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _pv3(w["v"])
		arr[Mesh.ARRAY_NORMAL] = _pv3(w["n"])
		arr[Mesh.ARRAY_TEX_UV] = _pv2(w["uv"], true)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var wm := ShaderMaterial.new()
		wm.shader = wood_shader
		wm.set_shader_parameter("bark", load(PATH + "ecorce_%s.jpg" % m.name))
		wm.set_shader_parameter("height", m.height)
		wm.set_shader_parameter("crown_base", m.crown_c.y - m.crown_r.y)
		wm.set_shader_parameter("lod0", LOD0)
		wm.set_shader_parameter("lod1", LOD1)
		mesh.surface_set_material(0, wm)
		# Feuillage : cartes
		var c: Dictionary = v["cards"]
		var arr2 := []
		arr2.resize(Mesh.ARRAY_MAX)
		arr2[Mesh.ARRAY_VERTEX] = _pv3(c["v"])
		arr2[Mesh.ARRAY_NORMAL] = _pv3(c["n"])
		var t := _pv3(c["t"])
		var tang := PackedFloat32Array()
		tang.resize(t.size() * 4)
		for k in t.size():
			tang[k * 4] = t[k].x
			tang[k * 4 + 1] = t[k].y
			tang[k * 4 + 2] = t[k].z
			tang[k * 4 + 3] = 1.0
		arr2[Mesh.ARRAY_TANGENT] = tang
		arr2[Mesh.ARRAY_TEX_UV] = _pv2(c["uv"], false)
		# Couleur : direction depuis le centre de la couronne (0..1) ; alpha : profondeur (0 au cœur, 1 au bord)
		var cc: Array = c["c"]
		var cols := PackedColorArray()
		cols.resize(cc.size() / 4)
		for k in cols.size():
			cols[k] = Color(cc[k * 4] * 0.5 + 0.5, cc[k * 4 + 1] * 0.5 + 0.5, cc[k * 4 + 2] * 0.5 + 0.5,
				clampf(cc[k * 4 + 3], 0.0, 1.0))
		arr2[Mesh.ARRAY_COLOR] = cols
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
		var lm := ShaderMaterial.new()
		lm.shader = leaf_shader
		lm.set_shader_parameter("atlas", load(PATH + "feuilles_%s.png" % m.name))
		lm.set_shader_parameter("atlas_n", load(PATH + "feuilles_%s_n.png" % m.name))
		lm.set_shader_parameter("height", m.height)
		lm.set_shader_parameter("lod0", LOD0)
		lm.set_shader_parameter("lod1", LOD1)
		mesh.surface_set_material(1, lm)
		m.mesh = mesh
		_models.append(m)
	far_mat = ShaderMaterial.new()
	far_mat.shader = preload("res://game/world/tree_far.gdshader")
	far_mat.set_shader_parameter("atlas", load(PATH + "loin.png"))
	far_mat.set_shader_parameter("atlas_n", load(PATH + "loin_n.png"))
	far_mat.set_shader_parameter("rows", float(vs.size()))
	far_mat.set_shader_parameter("views", float(views))
	far_mat.set_shader_parameter("lod0", LOD0)
	far_mat.set_shader_parameter("lod1", LOD1)


static func _v3(a: Array, i: int) -> Vector3:
	return Vector3(a[i], a[i + 1], a[i + 2])


static func _pv3(a: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size() / 3)
	for k in out.size():
		out[k] = Vector3(a[k * 3], a[k * 3 + 1], a[k * 3 + 2])
	return out


static func _pv2(a: Array, flip: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(a.size() / 2)
	for k in out.size():
		out[k] = Vector2(a[k * 2], (1.0 - a[k * 2 + 1]) if flip else a[k * 2 + 1])
	return out
