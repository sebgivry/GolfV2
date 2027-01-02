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
## Arbres du sud (arbres_sud.glb, même script) : chargés seulement si un trou en a
const PIN := 8
const PIN_B := 9
const AZALEE := 10
const NOMS := ["feuillu", "tremble", "sapin_a", "sapin_b", "sapin_c", "buisson", "erable", "feuillu_b"]
const NOMS_SUD := ["pin", "pin_b", "azalee"]
const DESSIN_SUD := "res://assets/parcours/objets/arbres_sud.glb"
const DESSIN := "res://assets/parcours/objets/arbres.glb"
## Proche : vrai maillage jusqu'à LOD0 ; de LOD0 à LOD1, fondu vers l'image lointaine.
const LOD0 := 120.0
const LOD1 := 140.0
## Arbres du style dessin (volumes pleins) : chaque maillage glisse vers la forme du suivant avant la bascule
const TOON_LOD0 := 55.0
const TOON_LOD1 := 185.0
const BUISSON_LOD0 := 32.0
const BUISSON_LOD1 := 85.0
## Arbres du style dessin : un seul maillage, jusqu'à cette distance (au-delà de tout le décor)
const UNIQUE := 100000.0


## Niveau de détail des arbres : 1 = normal (utilisé partout depuis le 21 déc.). DETAIL_HAUTE ne sert plus
## qu'au banc d'essai (passe « détails Haute ») : trop lourd en jeu. Pris en compte au chargement du trou suivant.
const DETAIL_HAUTE := 2.0 # banc d'essai 3 (19 déc.) : 1,5 tenait 60 images/s sans retard, on pousse
static var detail := 1.0


## Haute : fleurs et touffes visibles 1,6 fois plus loin, herbe 3D sur un plus grand rayon.
static func flore_reach() -> float:
	return 1.6 if detail > 1.0 else 1.0


static func grass_radius() -> float:
	return 8.0 if detail > 1.0 else 5.0


## Arbres légers (réglage d'essai, 23 déc.) : le maillage moyen au lieu du proche, partout. Au trou suivant.
static var legers := false


static func set_legers(on: bool) -> void:
	if on != legers:
		legers = on
		_toon.clear()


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
	var cartes: ArrayMesh ## style dessin : grappes de feuilles dessinées sur les bouquets (tree_cartes.gdshader)
	var cartes_dessus: ArrayMesh ## les mêmes, seulement celles tournées vers le haut (arbres du fond de la forêt)
	var lod0: float ## style dessin : distances de bascule, de près à moyen, de moyen à lointain (m)
	var lod1: float


static func models() -> Array:
	if _models.is_empty():
		far_mat = _load(PATH, _models)
	return _models


## Arbres du style dessin : un maillage plein de près, un très léger de loin.
static func toon_models() -> Array:
	if _toon.is_empty():
		_load_dessin(DESSIN, NOMS)
	return _toon


static func count() -> int:
	return models().size()


static func get_model(i: int, toon := false) -> Model:
	if not toon:
		return models()[i if i < PIN else SAPIN_A]
	toon_models()
	if i >= PIN and _toon.size() <= PIN:
		_load_dessin(DESSIN_SUD, NOMS_SUD)
	return _toon[i]


static func far_material() -> ShaderMaterial:
	models()
	return far_mat


static func _load_dessin(fichier: String, noms: Array) -> void:
	var scene := (load(fichier) as PackedScene).instantiate()
	for nom: String in noms:
		var m := Model.new()
		m.name = nom
		m.lod0 = (BUISSON_LOD0 if nom in ["buisson", "azalee"] else TOON_LOD0) * detail
		m.lod1 = (BUISSON_LOD1 if nom in ["buisson", "azalee"] else TOON_LOD1) * detail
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
		# Depuis le 23 déc. (soir) : un seul maillage par arbre, à toutes les distances, sans image lointaine ni bascule.
		# C'est le maillage proche (bouquets ronds), sans feuilles détachées : plein et opaque, avec une normale de boule
		# parfaite à chaque pixel (_centres_bouquets) et sans grain de feuilles : lisse, sans facettes ni scintillement.
		# ARBRE=moyen (essai) : le maillage moyen, 3 fois plus léger, mais aux contours de boules anguleux.
		# Les images (tree_image, tree_sprite) coûtaient trop cher en remplissage sur le GPU du téléphone.
		m.lod1 = UNIQUE
		m.lod0 = m.lod1
		var moyen := (scene.get_node(nom + ("_moyen" if legers or nom.begins_with("sapin") else "_loin")) as MeshInstance3D).mesh.surface_get_arrays(0)
		moyen = _sans_petites(moyen)
		if not legers and not nom.begins_with("sapin") and not nom in ["buisson", "azalee"]:
			# Cœur léger (bouquets du maillage lointain), tronc et branches du maillage moyen
			var bois := _sans_petites((scene.get_node(nom + "_moyen") as MeshInstance3D).mesh.surface_get_arrays(0))
			moyen = _fusion(_garde(bois, false), _garde(moyen, true))
		if not nom.begins_with("sapin"):
			moyen[Mesh.ARRAY_CUSTOM0] = _centres_bouquets(moyen)
			# Feuillage dessiné (24 déc.) : grappes de feuilles sur les bouquets du maillage proche
			if not legers:
				var boules := []
				_centres_bouquets(a, boules)
				m.cartes = _cartes(m, boules, 1.0 if nom in ["tremble", "buisson", "azalee"] else 0.0)
				m.cartes_dessus = _cartes(m, boules, 1.0 if nom in ["tremble", "buisson", "azalee"] else 0.0, true)
		m.mesh = _dessin(m, moyen, 0.0, m.lod1)
		(m.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("boules", not nom.begins_with("sapin"))
		(m.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("grain_max", 0.7 if nom.begins_with("sapin") else 0.0)
		(m.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("sapin", nom.begins_with("sapin"))
		if m.cartes != null:
			(m.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("retrait", 0.82)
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


## Centre de chaque bouquet (boule) du feuillage, par sommet (CUSTOM0 : x, y, z, 1 ; 0 hors des bouquets) : le
## shader en tire une normale de boule parfaite à chaque pixel. L'ombrage ne dépend plus des facettes du maillage
## (plus de triangles visibles), même avec des boules simples. Bouquet = morceau d'un seul tenant du maillage
## (sommets soudés par position) ; centre = sphère la plus proche de ses sommets (moindres carrés).
static func _centres_bouquets(a: Array, boules: Array = []) -> PackedFloat32Array:
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var n := vs.size()
	var parent := [] # Array (référence) : les lambdas ci-dessous le modifient
	parent.resize(n)
	for i in n:
		parent[i] = i
	var trouve := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	var unir := func(x: int, y: int) -> void:
		var rx: int = trouve.call(x)
		var ry: int = trouve.call(y)
		if rx != ry:
			parent[rx] = ry
	# Soudure des sommets à la même place (coutures d'UV)
	var vus := {}
	for i in n:
		var cle := Vector3i((vs[i] * 1000.0).round())
		if vus.has(cle):
			unir.call(i, vus[cle])
		else:
			vus[cle] = i
	for t in range(0, idx.size(), 3):
		unir.call(idx[t], idx[t + 1])
		unir.call(idx[t], idx[t + 2])
	var groupes := {}
	for i in n:
		if uv[i].x > 0.5 and uv[i].x < 1.5:
			var r: int = trouve.call(i)
			if not groupes.has(r):
				groupes[r] = []
			(groupes[r] as Array).append(i)
	var out := PackedFloat32Array()
	out.resize(n * 4)
	out.fill(0.0)
	for r in groupes:
		var g := PackedInt32Array(groupes[r])
		if g.size() < 8:
			continue
		var c := _sphere(vs, g)
		if c.w <= 0.0:
			continue
		# Pour les grappes de feuilles : centre, rayon, couleur moyenne (occlusion dans a)
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var moy := Color(0, 0, 0, 0)
		for i in g:
			moy += cols[i]
		boules.append([Vector3(c.x, c.y, c.z), c.w, moy / g.size()])
		for i in g:
			out[i * 4] = c.x
			out[i * 4 + 1] = c.y
			out[i * 4 + 2] = c.z
			out[i * 4 + 3] = 1.0
	return out


## Les triangles du feuillage (feuillage = true, UV.x = 1) ou du bois (UV.x = 0) d'un maillage.
static func _garde(a: Array, feuillage: bool) -> Array:
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var garde := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if (uv[idx[t]].x > 0.5) == feuillage:
			garde.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var b := a.duplicate()
	b[Mesh.ARRAY_INDEX] = garde
	return b


## Deux maillages de même format en un seul.
static func _fusion(a: Array, b: Array) -> Array:
	var out := a.duplicate(true)
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k in Mesh.ARRAY_MAX:
		if k == Mesh.ARRAY_INDEX or a[k] == null or b[k] == null:
			continue
		out[k] = a[k] + b[k]
	var idx: PackedInt32Array = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	for i in (b[Mesh.ARRAY_INDEX] as PackedInt32Array):
		idx.append(i + n)
	out[Mesh.ARRAY_INDEX] = idx
	return out


## Grappes de feuilles posées en couronne sur les bouquets (un quad par grappe, tourné vers la caméra par le shader).
## Une grappe par direction (répartie sur la boule), sauf vers le bas et dans un bouquet voisin (cachée).
static func _cartes(m: Model, boules: Array, sorte: float, dessus := false) -> ArrayMesh:
	const N := 14
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var rnd := RandomNumberGenerator.new()
	rnd.seed = hash(m.name)
	for b: Array in boules:
		var c: Vector3 = b[0]
		var r: float = b[1]
		# Le cœur sombre (grande boule) et les tout petits morceaux n'en portent pas
		if r > m.crown_r.length() * 0.6 or r < 0.15:
			continue
		for k in N:
			# Points de Fibonacci sur la sphère, tournés au hasard
			var y := 1.0 - 2.0 * (k + 0.5) / N
			var rr := sqrt(maxf(0.0, 1.0 - y * y))
			var phi := k * 2.39996 + rnd.randf() * TAU
			var d := Vector3(cos(phi) * rr, y, sin(phi) * rr)
			if d.y < (0.15 if dessus else -0.55):
				continue
			var p := c + d * r * 0.92
			var cache := false
			for o: Array in boules:
				if o != b and p.distance_to(o[0]) < float(o[1]) * 0.80:
					cache = true
					break
			if cache:
				continue
			var base := vs.size()
			var cote := r * rnd.randf_range(1.25, 1.55)
			var ang := rnd.randf() * TAU
			var cl: Color = b[2]
			for q in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				vs.append(p)
				uv.append(q)
				uv2.append(Vector2(cote, ang))
				c0.append_array([c.x, c.y, c.z, sorte])
				col.append(cl)
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	if vs.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	# Boîte : les grappes débordent des centres
	var box := mesh.get_aabb().grow(boules.reduce(func(acc: float, x: Array) -> float: return maxf(acc, x[1]), 0.0))
	mesh.custom_aabb = box
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/tree_cartes.gdshader")
	mat.set_shader_parameter("crown_r", m.crown_r)
	mat.set_shader_parameter("grappe", load("res://assets/parcours/objets/grappe_feuilles.png"))
	mat.set_shader_parameter("crown_c", m.crown_c)
	mat.set_shader_parameter("height", m.height)
	mesh.surface_set_material(0, mat)
	return mesh


## Sphère la plus proche des points (moindres carrés) : x, y, z = centre, w = rayon (0 si le calcul échoue).
static func _sphere(vs: PackedVector3Array, g: PackedInt32Array) -> Vector4:
	# |p|² = 2 c·p + k : système normal 4 x 4, résolu par élimination de Gauss
	var m := []
	for r in 4:
		m.append([0.0, 0.0, 0.0, 0.0, 0.0])
	var moy := Vector3.ZERO
	for i in g:
		moy += vs[i]
	moy /= g.size()
	for i in g:
		var p := vs[i] - moy
		var row := [2.0 * p.x, 2.0 * p.y, 2.0 * p.z, 1.0]
		var b := p.length_squared()
		for r in 4:
			for c in 4:
				m[r][c] += row[r] * row[c]
			m[r][4] += row[r] * b
	for col in 4:
		var piv := col
		for r in range(col + 1, 4):
			if absf(m[r][col]) > absf(m[piv][col]):
				piv = r
		if absf(m[piv][col]) < 1e-9:
			return Vector4.ZERO
		var tmp: Array = m[col]
		m[col] = m[piv]
		m[piv] = tmp
		for r in 4:
			if r != col:
				var f: float = m[r][col] / m[col][col]
				for c in range(col, 5):
					m[r][c] -= f * m[col][c]
	var cx: float = m[0][4] / m[0][0]
	var cy: float = m[1][4] / m[1][1]
	var cz: float = m[2][4] / m[2][2]
	var k: float = m[3][4] / m[3][3]
	var rr := k + cx * cx + cy * cy + cz * cz
	if rr <= 0.0:
		return Vector4.ZERO
	return Vector4(cx + moy.x, cy + moy.y, cz + moy.z, sqrt(rr))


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
	var grain := "sapin" if m.name.begins_with("sapin") else ("feuillu" if m.name in ["buisson", "pin", "pin_b", "azalee"] else m.name)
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
