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
## Arbres stylisés seulement (assets/arbres_stylises/, mêmes cinq premiers rôles) :
const BUISSON := 5
const ERABLE := 6
const FEUILLU_B := 7
const TOON_PATH := "res://assets/arbres_stylises/"
## Proche : vrai maillage jusqu'à LOD0 ; de LOD0 à LOD1, fondu vers l'image lointaine.
const LOD0 := 120.0
const LOD1 := 140.0
## Arbres stylisés : mêmes distances (le feuillage en cartes coûte cher au départ : 38 FPS mesurés)
const TOON_LOD0 := 120.0
const TOON_LOD1 := 140.0


static func lod1(toon: bool) -> float:
	return TOON_LOD1 if toon else LOD1

static var _models: Array = []
static var _toon: Array = [] ## arbres stylisés (allure « dessin ») : modèles Quaternius (CC0)
static var far_mat: ShaderMaterial
static var toon_far_mat: ShaderMaterial
static var views := 8


class Model:
	var name: String
	var height: float
	var frame: float
	var crown_c: Vector3
	var crown_r: Vector3
	var mesh: ArrayMesh


static func models() -> Array:
	if _models.is_empty():
		far_mat = _load(PATH, _models)
	return _models


## Arbres stylisés : même format, même rendu (bois, cartes de feuillage, images lointaines).
static func toon_models() -> Array:
	if _toon.is_empty():
		toon_far_mat = _load(TOON_PATH, _toon)
	return _toon


static func count() -> int:
	return models().size()


static func get_model(i: int, toon := false) -> Model:
	return toon_models()[i] if toon else models()[i]


static func far_material(toon: bool) -> ShaderMaterial:
	if toon:
		toon_models()
		return toon_far_mat
	models()
	return far_mat


static func _load(dir: String, into: Array) -> ShaderMaterial:
	var l0 := TOON_LOD0 if dir == TOON_PATH else LOD0
	var l1 := TOON_LOD1 if dir == TOON_PATH else LOD1
	var txt := FileAccess.get_file_as_string(dir + "modeles.json")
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
		wm.set_shader_parameter("bark", load(dir + "ecorce_%s.jpg" % m.name))
		wm.set_shader_parameter("height", m.height)
		wm.set_shader_parameter("crown_base", m.crown_c.y - m.crown_r.y)
		wm.set_shader_parameter("lod0", l0)
		wm.set_shader_parameter("lod1", l1)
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
		lm.set_shader_parameter("atlas", load(dir + "feuilles_%s.png" % m.name))
		lm.set_shader_parameter("atlas_n", load(dir + "feuilles_%s_n.png" % m.name))
		lm.set_shader_parameter("height", m.height)
		lm.set_shader_parameter("lod0", l0)
		lm.set_shader_parameter("lod1", l1)
		lm.set_shader_parameter("painted", dir == TOON_PATH)
		mesh.surface_set_material(1, lm)
		m.mesh = mesh
		into.append(m)
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://game/world/tree_far.gdshader")
	fm.set_shader_parameter("atlas", load(dir + "loin.png"))
	fm.set_shader_parameter("atlas_n", load(dir + "loin_n.png"))
	fm.set_shader_parameter("rows", float(vs.size()))
	fm.set_shader_parameter("views", float(views))
	fm.set_shader_parameter("lod0", l0)
	fm.set_shader_parameter("lod1", l1)
	fm.set_shader_parameter("painted", dir == TOON_PATH)
	return fm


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
