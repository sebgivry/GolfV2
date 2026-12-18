class_name TreeField
extends RefCounted
## Les arbres pour la physique : un tronc (cylindre) et une couronne (ellipsoïde pour un feuillu,
## cône pour un conifère). DÉTERMINISTE : la même liste d'arbres que l'affichage, tirée des données
## du trou, et le hasard des branches vient d'un hachage entier de la position (même résultat partout).
##
## Dans le feuillage, la balle est freinée (elle perd de la vitesse et de l'effet à chaque mètre) et
## dérive un peu; de temps en temps elle accroche une branche, qui la ralentit fort et la dévie.
## Sur un tronc, elle rebondit. Elle n'est jamais bloquée net : un arbre ralentit, il n'arrête pas.

const CELL := 16.0 ## taille d'une case de la grille de recherche (m)
## Perte de vitesse par mètre de feuillage traversé (exp(-k·d)) : feuillu, conifère (plus dense).
const LEAF_K := 0.11
const NEEDLE_K := 0.17
const BRANCH_P := 0.09 ## chance par mètre d'accrocher une branche
const BRANCH_KEEP := 0.55 ## vitesse gardée après une branche (moyenne)
const TRUNK_E := 0.3 ## restitution sur un tronc
const BRANCH_DEFLECT := 0.22 ## déviation latérale maximale sur une branche (≈ 12°)

## Chaque arbre : x, y, z du pied, hauteur, rayon de la couronne, conifère (1) ou feuillu (0)
var tx := PackedFloat64Array()
var ty := PackedFloat64Array()
var tz := PackedFloat64Array()
var th := PackedFloat64Array()
var tr := PackedFloat64Array()
var tc := PackedByteArray()
var max_h := 0.0
var _grid := {} ## Vector2i -> PackedInt32Array


func add(x: float, y: float, z: float, h: float, r: float, conifer: bool) -> void:
	var i := tx.size()
	tx.append(x)
	ty.append(y)
	tz.append(z)
	th.append(h)
	tr.append(r)
	tc.append(1 if conifer else 0)
	max_h = maxf(max_h, h)
	# L'arbre est rangé dans toutes les cases que sa couronne touche
	var r2 := r + 0.5
	for gx in range(floori((x - r2) / CELL), floori((x + r2) / CELL) + 1):
		for gy in range(floori((y - r2) / CELL), floori((y + r2) / CELL) + 1):
			var k := Vector2i(gx, gy)
			if not _grid.has(k):
				_grid[k] = PackedInt32Array()
			var a: PackedInt32Array = _grid[k]
			a.append(i)
			_grid[k] = a


func size() -> int:
	return tx.size()


## Les arbres proches du point (x, y).
func near(x: float, y: float) -> PackedInt32Array:
	return _grid.get(Vector2i(floori(x / CELL), floori(y / CELL)), PackedInt32Array())


## Rayon du tronc (m) et hauteur où commence la couronne.
func trunk_r(i: int) -> float:
	return 0.12 + 0.011 * th[i]


func crown_base(i: int) -> float:
	return th[i] * (0.12 if tc[i] == 1 else 0.3)


## Rayon de la couronne à la hauteur zr au-dessus du pied (0 hors de la couronne).
func crown_radius_at(i: int, zr: float) -> float:
	var h := th[i]
	var b := crown_base(i)
	if zr < b or zr > h:
		return 0.0
	if tc[i] == 1:
		# Conifère : cône, large en bas, pointu en haut
		return tr[i] * (h - zr) / (h - b)
	# Feuillu : ellipsoïde entre la base de la couronne et la cime
	var c := (b + h) * 0.5
	var a := (h - b) * 0.5
	var u := (zr - c) / a
	return tr[i] * sqrt(maxf(0.0, 1.0 - u * u))


## Hachage entier → [0, 1) : le « hasard » des branches, le même sur tous les appareils.
static func hash01(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) & 0x7FFFFFFF
	h = (h * 1274126177) & 0x7FFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## Construit les arbres d'un trou, les mêmes que ceux qu'on voit.
static func for_course(c: Course) -> TreeField:
	var f := TreeField.new()
	if c.map != null:
		for t in c.map.trees():
			var x: float = t[0]
			var y: float = t[1]
			var h: float
			var r: float
			if t.size() > 4:
				h = t[4]
				r = t[5]
			else:
				var tint := fmod(absf(x * 12.9898 + y * 78.233) * 0.137, 1.0)
				h = (10.0 + 9.0 * tint) * float(t[3])
				r = h * (0.28 + 0.06 * tint)
			f.add(x, y, c.height(x, y), h, r, int(t[2]) == 0)
		return f
	for t in generated(c):
		var x: float = t[0]
		var y: float = t[1]
		# Les arbres posés sur les collines du décor (hors du terrain de jeu) restent du décor
		var off := absf(x - c.center_x(y))
		var e := maxf(off - (Course.OB_SIDE - 8.0), maxf((y - (c.length + 40.0)) * 1.3, (-30.0 - y) * 1.3))
		if e < 6.0:
			f.add(x, y, c.height(x, y), t[2], t[3], t[4])
	return f


## Arbres d'un trou généré : [x, y, hauteur, rayon de couronne, conifère, teinte]. L'affichage en
## retire ceux qui tomberaient dans l'étang du décor (hors limites, donc sans effet sur le jeu).
static func generated(c: Course) -> Array:
	var r := Mulberry32.new(c.seed_value * 31 + 5)
	var out := []
	for i in 420:
		var y := -50.0 + r.next() * (c.length + 120.0)
		var side := -1.0 if r.next() < 0.5 else 1.0
		var off := c.half_width(y) + 32.0 + r.next() * 120.0
		var x := c.center_x(y) + side * off
		if Course.dist(x, y, c.green_cx, c.green_cy) < 40.0 or Course.dist(x, y, c.tee_x, c.tee_y) < 25.0:
			continue
		if c.water_q(x, y) < 1.45: # pas d'arbre dans l'eau
			continue
		var hgt := 9.0 + r.next() * 12.0
		out.append([x, y, hgt, 3.0 + r.next() * 3.0, r.next() < 0.45, r.next()])
	# Rideau d'arbres derrière le green
	for i in 30:
		var a := (r.next() - 0.5) * 2.6
		var d := 48.0 + r.next() * 35.0
		out.append([c.green_cx + sin(a) * d, c.green_cy + cos(a) * d, 10.0 + r.next() * 10.0, 3.0 + r.next() * 3.0, r.next() < 0.45, r.next()])
	return out
