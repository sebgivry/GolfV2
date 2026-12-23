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
## Arbres du style dessin seulement (tools/blender/arbres.py, mêmes cinq premiers rôles) :
const BUISSON := 5
const ERABLE := 6
const FEUILLU_B := 7
const DESSIN := "res://assets/parcours/objets/arbres.glb"
## Proche : vrai maillage jusqu'à LOD0 ; de LOD0 à LOD1, fondu vers l'image lointaine.
const LOD0 := 120.0
const LOD1 := 140.0
## Arbres du style dessin (volumes pleins) : chaque maillage glisse vers la forme du suivant avant la bascule
const TOON_LOD0 := 55.0
const TOON_LOD1 := 185.0
const BUISSON_LOD0 := 32.0
const BUISSON_LOD1 := 85.0


## Niveau de détail des arbres : 1 = normal (utilisé partout depuis le 21 déc.). DETAIL_HAUTE ne sert plus
## qu'au banc d'essai (passe « détails Haute ») : trop lourd en jeu. Pris en compte au chargement du trou suivant.
const DETAIL_HAUTE := 2.0 # banc d'essai 3 (19 déc.) : 1,5 tenait 60 images/s sans retard, on pousse
static var detail := 1.0


## Haute : fleurs et touffes visibles 1,6 fois plus loin, herbe 3D sur un plus grand rayon.
static func flore_reach() -> float:
	return 1.6 if detail > 1.0 else 1.0


static func grass_radius() -> float:
	return 8.0 if detail > 1.0 else 5.0


static func set_detail(d: float) -> void:
	if not is_equal_approx(d, detail):
		detail = d
		_toon.clear()


static var _models: Array = []
static var _toon: Array = [] ## arbres du style dessin, modelés dans Blender
static var far_mat: ShaderMaterial
static var views := 8


class Model:
	var name: String
	var height: float
	var frame: float
	var crown_c: Vector3
	var crown_r: Vector3
	var mesh: ArrayMesh
	var far: Array ## style dessin : tableaux du maillage lointain (sommets, normales, couleurs, indices)
	var mid: ArrayMesh ## style dessin : maillage de moyenne distance
	var lod0: float ## style dessin : distances de bascule, de près à moyen, de moyen à lointain (m)
	var lod1: float


static func models() -> Array:
	if _models.is_empty():
		far_mat = _load(PATH, _models)
	return _models


## Arbres du style dessin : un maillage plein de près, un très léger de loin.
static func toon_models() -> Array:
	if _toon.is_empty():
		_load_dessin()
	return _toon


static func count() -> int:
	return models().size()


static func get_model(i: int, toon := false) -> Model:
	return toon_models()[i] if toon else models()[i]


static func far_material() -> ShaderMaterial:
	models()
	return far_mat


static func _load_dessin() -> void:
	var scene := (load(DESSIN) as PackedScene).instantiate()
	for nom: String in ["feuillu", "tremble", "sapin_a", "sapin_b", "sapin_c", "buisson", "erable", "feuillu_b"]:
		var m := Model.new()
		m.name = nom
		m.lod0 = (BUISSON_LOD0 if nom == "buisson" else TOON_LOD0) * detail
		m.lod1 = (BUISSON_LOD1 if nom == "buisson" else TOON_LOD1) * detail
		var a := (scene.get_node(nom + "_pres") as MeshInstance3D).mesh.surface_get_arrays(0)
		m.far = (scene.get_node(nom + "_loin") as MeshInstance3D).mesh.surface_get_arrays(0)
		# Couronne : boîte du feuillage (UV.x = 1)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for i in vs.size():
			if uv[i].x > 0.5 and uv[i].x < 1.5: # sans les petites feuilles détachées (2)
				lo = lo.min(vs[i])
				hi = hi.max(vs[i])
		m.height = hi.y
		m.frame = hi.y
		m.crown_c = (lo + hi) * 0.5
		m.crown_r = (hi - lo) * 0.5
		# Un seul maillage, le proche (sans les petites feuilles détachées), jusqu'à l'image lointaine : plus de bascule
		# vers le maillage moyen à 55 m. Ses bouquets plus grossiers et ses feuilles repliées faisaient « apparaître
		# et disparaître des bouquets selon la distance » (vidéos des 20 et 21 déc.). L'image lointaine est prise de ce
		# même maillage (tools/rendu/imposteurs.gd).
		m.lod0 = m.lod1
		m.mesh = _dessin(m, _sans_petites(a), 0.0, m.lod1)
		(m.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("vers_image", true)
		_toon.append(m)
	scene.free()


## Éclat de fin de glissement, par modèle : [près -> moyen, moyen -> loin]. Rapport de luminosité (linéaire) entre le maillage
## suivant juste après la bascule et le maillage glissé juste avant (tools/rendu/lod_seul.gd, 21 déc.). Les sapins
## glissés foncent (aiguilles repliées) : sans ce rattrapage, ils s'éclaircissaient d'un coup à 55 m et à 185 m.
## À remesurer si tools/blender/arbres.py change.
const ECLAT := {
	"sapin_a": [1.50, 1.38], "sapin_b": [1.41, 1.22], "sapin_c": [1.38, 1.40],
	"tremble": [1.05, 1.12], "buisson": [1.0, 1.065],
}


## Un maillage d'arbre sans ses petites feuilles détachées (UV.x = 2), que le shader ne montre plus.
static func _sans_petites(a: Array) -> Array:
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var garde := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if uv[idx[t]].x < 1.5 and uv[idx[t + 1]].x < 1.5 and uv[idx[t + 2]].x < 1.5:
			garde.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var b := a.duplicate()
	b[Mesh.ARRAY_INDEX] = garde
	return b


static var _image_mat: ShaderMaterial
static var _image_frames := {}


## Images des arbres stylisés vus de loin (tools/rendu/imposteurs.gd) : par modèle, [hauteur du centre,
## côté de l'image vue de côté, côté vue d'en haut] dans le repère du modèle.
static func image_frames() -> Dictionary:
	if _image_frames.is_empty():
		_image_frames = JSON.parse_string(FileAccess.get_file_as_string("res://assets/parcours/objets/arbres_images.json"))
	return _image_frames


static var _sprite_mat: ShaderMaterial
static var _sprite_frames := {}


## Images lisses des arbres (tools/rendu/arbres_sprites.py) : par modèle, [centre en hauteur, côté].
static func sprite_frames() -> Dictionary:
	if _sprite_frames.is_empty():
		_sprite_frames = JSON.parse_string(FileAccess.get_file_as_string("res://assets/parcours/objets/arbres_sprites.json"))
	return _sprite_frames


## Matériau des arbres du style dessin depuis le 23 déc. : une image lisse à toutes les distances.
static func sprite_material() -> ShaderMaterial:
	if _sprite_mat == null:
		_sprite_mat = ShaderMaterial.new()
		_sprite_mat.shader = preload("res://game/world/tree_sprite.gdshader")
		_sprite_mat.set_shader_parameter("atlas", load("res://assets/parcours/objets/arbres_sprites.png"))
		_sprite_mat.set_shader_parameter("atlas_n", load("res://assets/parcours/objets/arbres_sprites_n.png"))
	return _sprite_mat


## Correction de couleur des images lointaines, par modèle et hauteur de regard (8 x 4), mesurée par
## tools/rendu/bascule.gd ; 1 partout si le fichier manque.
static func image_corrections() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(32)
	out.fill(Vector3.ONE)
	var f := FileAccess.open("res://assets/parcours/objets/arbres_images_corr.json", FileAccess.READ)
	if f == null:
		return out
	var d: Variant = JSON.parse_string(f.get_as_text())
	if d is Array:
		for i in mini((d as Array).size(), 32):
			var c: Array = d[i]
			out[i] = Vector3(c[0], c[1], c[2])
	return out


static func image_material() -> ShaderMaterial:
	if _image_mat == null:
		_image_mat = ShaderMaterial.new()
		_image_mat.shader = preload("res://game/world/tree_image.gdshader")
		_image_mat.set_shader_parameter("atlas", load("res://assets/parcours/objets/arbres_images.png"))
		_image_mat.set_shader_parameter("atlas_n", load("res://assets/parcours/objets/arbres_images_n.png"))
		_image_mat.set_shader_parameter("buisson", float(BUISSON))
		_image_mat.set_shader_parameter("corr", image_corrections())
	# Distances de bascule (elles suivent le niveau de détail)
	_image_mat.set_shader_parameter("lod_arbre", TOON_LOD1 * detail)
	_image_mat.set_shader_parameter("lod_buisson", BUISSON_LOD1 * detail)
	return _image_mat


static func _dessin(m: Model, a: Array, d0: float, d1: float, eclat := 1.0) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		arr[k] = a[k]
	# Cibles du fondu (arbres.py) : écart + occlusion, puis normale et couleur sur 8 bits
	var n: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	arr[Mesh.ARRAY_CUSTOM0] = a[Mesh.ARRAY_CUSTOM0]
	var c1: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
	var c2: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM2]
	var b1 := PackedByteArray()
	var b2 := PackedByteArray()
	b1.resize(n * 4)
	b2.resize(n * 4)
	for i in n * 4:
		b1.encode_s8(i, roundi(clampf(c1[i], -1.0, 1.0) * 127.0))
		b2[i] = roundi(clampf(c2[i], 0.0, 1.0) * 255.0)
	arr[Mesh.ARRAY_CUSTOM1] = b1
	arr[Mesh.ARRAY_CUSTOM2] = b2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_SNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/tree_dessin.gdshader")
	var grain := "sapin" if m.name.begins_with("sapin") else ("feuillu" if m.name == "buisson" else m.name)
	mat.set_shader_parameter("feuilles", load("res://assets/parcours/objets/grain_%s.png" % grain))
	if m.name == "tremble":
		mat.set_shader_parameter("teinte2", Vector3(0.035, 0.028, 0.024))
		mat.set_shader_parameter("pied", 0.0)
	mat.set_shader_parameter("lod0", d0)
	mat.set_shader_parameter("lod1", d1)
	mat.set_shader_parameter("eclat", eclat)
	mat.set_shader_parameter("height", m.height)
	mat.set_shader_parameter("crown_c", m.crown_c)
	mat.set_shader_parameter("crown_r", m.crown_r)
	mesh.surface_set_material(0, mat)
	return mesh


static func _load(dir: String, into: Array) -> ShaderMaterial:
	var l0 := LOD0
	var l1 := LOD1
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
