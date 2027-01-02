class_name CourseMap
extends RefCounted
## Un vrai trou, lu dans data/<parcours>/ (fabriqué par tools/longchamp/build_longchamp.py).
##
## Repère du trou, comme Course : départ en (0, 0), y vers le centre du green, x de côté.
## Les surfaces sont des distances signées (en m, négatives dedans) rangées dans une image :
##   R = allée, V = sable, B = eau, A = autres greens. On les lit en bilinéaire : le shader
##   (game/course.gdshader) lit LA MÊME image avec le même filtre, donc mêmes bords.
## Comme Course, ce fichier n'affiche rien : il pourra tourner sur un serveur.

enum Ch { FAIRWAY, SAND, WATER, OTHER_GREEN }

const ROOT := "res://data/"

static var _courses := {} ## nom -> données du fichier course.json

var course_name := ""
var hole := 1
var par := 4
var length := 300.0
var yards := 0
var data := {}
## Carte des surfaces
var map: Image
var map_bytes := PackedByteArray()
var mx0 := 0.0
var my0 := 0.0
var mres := 0.5
var mnx := 0
var mny := 0
var mscale := 8.0
## Relief (m), grille régulière
var hx0 := 0.0
var hy0 := 0.0
var hstep := 10.0
var hnx := 0
var hny := 0
var hs := PackedFloat64Array()
## Limites du club (hors limites au-delà)
var bounds := PackedVector2Array()
var ponds: Array[PackedVector2Array] = []
## Green : rectangle, contour et drapeau (coordonnées du green)
var green_cx := 0.0
var green_cy := 0.0
var green_w := 20.0
var green_h := 26.0
var green_img: Image
var green_res := 0.125
var green_scale := 16.0
var _paille: Image = null
var _paille_lue := false
var pin := Vector2.ZERO
var pins := PackedVector2Array() ## endroits permis pour le drapeau (vide : partout où c'est assez plat)
## Vraie altitude du green (LiDAR), relative à green_ref, grille de gres m sur le rectangle du green.
## Vide : le relief du green est généré.
var gs := PackedFloat64Array()
var gres := 0.5
var gnx := 0
var gny := 0
var green_ref := 0.0


static func has_course(p_name: String) -> bool:
	return FileAccess.file_exists(ROOT + p_name + "/course.json")


## Dossier du sol cuit d'un trou (sol.png, lumiere.png, cuisson.json). Longchamp, le premier terrain, garde sa place.
static func baked_dir(p_name: String, n: int) -> String:
	return "res://assets/parcours/" + ("" if p_name == "longchamp" else p_name + "/") + "trou_%02d/" % n


static func course_data(p_name: String) -> Dictionary:
	if not _courses.has(p_name):
		var txt := FileAccess.get_file_as_string(ROOT + p_name + "/course.json")
		var d = JSON.parse_string(txt)
		_courses[p_name] = d if d is Dictionary else {}
	return _courses[p_name]


static func hole_count(p_name: String) -> int:
	var d := course_data(p_name)
	return d.get("trous", []).size()


static func load_hole(p_name: String, n: int) -> CourseMap:
	var d := course_data(p_name)
	var holes: Array = d.get("trous", [])
	if holes.is_empty():
		return null
	var m := CourseMap.new()
	m.course_name = p_name
	m._load(holes[posmod(n - 1, holes.size())])
	m.pins = pin_places(p_name, m.hole)
	return m


## Endroits permis pour le drapeau du trou n (repère du green), ou rien : le jeu les tire alors au hasard sur les zones
## plates. data/<parcours>/fanions.json (tools/parcours/fanions.gd).
static var _pins := {}


static func pin_places(p_name: String, n: int) -> PackedVector2Array:
	if not _pins.has(p_name):
		var path := ROOT + p_name + "/fanions.json"
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_pins[p_name] = d if d is Dictionary else {}
	var out := PackedVector2Array()
	for q in _pins[p_name].get(str(n), []):
		out.append(Vector2(q[0], q[1]))
	return out


## Où est ce tertre de départ sur le trou n (repère du trou ; les blancs sont en (0, 0)). Les places viennent de
## data/<parcours>/departs.json (tools/parcours/departs.gd).
static var _tees := {}


static func tee_pos(p_name: String, n: int, tee: String) -> Vector2:
	if tee == "" or tee == "blancs":
		return Vector2.ZERO
	if not _tees.has(p_name):
		var path := ROOT + p_name + "/departs.json"
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_tees[p_name] = d if d is Dictionary else {}
	var at: Array = _tees[p_name].get(tee, [])
	return Vector2(at[n - 1][0], at[n - 1][1]) if n >= 1 and n <= at.size() else Vector2.ZERO


## Longueur (verges) du trou n de ce tertre : celle de la carte du club pour les blancs, corrigée de l'écart mesuré
## sur le terrain pour les autres.
static func tee_yards(p_name: String, n: int, tee: String) -> int:
	var holes: Array = course_data(p_name).get("trous", [])
	if n < 1 or n > holes.size():
		return 0
	var h: Dictionary = holes[n - 1]
	var p := tee_pos(p_name, n, tee)
	if p == Vector2.ZERO:
		return int(h.verges_blanc)
	# On mesure vers l'allée à 170 m (normales 4 et 5), ou vers le green
	var ahead := Vector2(h.green.cx, h.green.cy)
	if int(h.normale) > 3:
		for q in h.get("axe", []):
			if Vector2(q[0], q[1]).length() > 170.0:
				ahead = Vector2(q[0], q[1])
				break
	return int(h.verges_blanc) + roundi((p.distance_to(ahead) - ahead.length()) / 0.9144)


## Autre tertre que les blancs : le sol y est aplani comme un vrai tertre, et le tertre blanc reste tondu.
## Tout le reste (physique, dessin, ombres) lit ces mêmes cartes.
func add_tee(p: Vector2) -> void:
	var mean := 0.0
	for k in 9:
		mean += base_height(p.x + (k % 3 - 1) * 3.0, p.y + (k / 3 - 1) * 5.0) / 9.0
	const FALL := 7.0
	for j in range(maxi(int((p.y - 7.0 - FALL - hy0) / hstep), 0), mini(int((p.y + 7.0 + FALL - hy0) / hstep) + 2, hny)):
		for i in range(maxi(int((p.x - 5.0 - FALL - hx0) / hstep), 0), mini(int((p.x + 5.0 + FALL - hx0) / hstep) + 2, hnx)):
			var d := Vector2(maxf(absf(hx0 + i * hstep - p.x) - 5.0, 0.0), maxf(absf(hy0 + j * hstep - p.y) - 7.0, 0.0)).length()
			hs[j * hnx + i] = lerpf(mean, hs[j * hnx + i], smoothstep(0.0, FALL, d))
	for j in range(maxi(int((-16.0 - my0) / mres), 0), mini(int((16.0 - my0) / mres), mny)):
		for i in range(maxi(int((-16.0 - mx0) / mres), 0), mini(int((16.0 - mx0) / mres), mnx)):
			var q := Vector2(absf(mx0 + (i + 0.5) * mres) - 3.4, absf(my0 + (j + 0.5) * mres) - 5.4)
			var sd := q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - 0.6
			var k := (j * mnx + i) * 4 + Ch.FAIRWAY
			map_bytes[k] = mini(map_bytes[k], clampi(roundi(sd * mscale + 128.0), 0, 255))
	map = Image.create_from_data(mnx, mny, false, map.get_format(), map_bytes)


## Part du sol couverte d'aiguilles de pin en (x, y), de 0 à 1 (tools/parcours/paille.py ; visuel seulement).
func paille(x: float, y: float) -> float:
	if not _paille_lue:
		_paille_lue = true
		var path := ROOT + course_name + "/trou_%02d_paille.bin" % hole
		if FileAccess.file_exists(path):
			_paille = image(path)
	if _paille == null:
		return 0.0
	var i := floori(x - mx0)
	var j := floori(y - my0)
	return _paille.get_pixel(i, j).r if i >= 0 and j >= 0 and i < _paille.get_width() and j < _paille.get_height() else 0.0


static func image(path: String) -> Image:
	var img := Image.new()
	var err := img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	return img if err == OK else null


## Contour du green arrondi (demande du 19 déc. : « lissé en rondeur, jamais en carré ») : les relevés
## donnent des polygones aux coins pointus. La carte de distance est lissée (réduite puis agrandie en
## bicubique) : les bords droits ne bougent pas (une distance y varie en ligne droite), les coins
## s'arrondissent sur environ ROUND_PX pixels (1 m à 12,5 cm le pixel). Le jeu et le dessin lisent la même carte.
## Depuis le 24 déc. : 16 pixels (2 m) en réductions par moitiés ; à 8 pixels en une seule réduction, le contour
## gardait ses segments droits (« des angles de 20 degrés », vidéo du 24 déc.).
const ROUND_PX := 16


static func rounded_sdf(img: Image, k: int) -> Image:
	if img == null or k <= 1:
		return img
	var w := img.get_width()
	var h := img.get_height()
	# Réduction par moitiés successives (chaque pixel est la moyenne de 4 : un vrai flou, sans repliement),
	# puis agrandissement bicubique : le contour devient une courbe continue
	var r := img.duplicate() as Image
	var s := 1
	while s < k:
		r.resize(maxi(r.get_width() / 2, 2), maxi(r.get_height() / 2, 2), Image.INTERPOLATE_BILINEAR)
		s *= 2
	r.resize(w, h, Image.INTERPOLATE_CUBIC)
	return r


func _load(h: Dictionary) -> void:
	data = h
	var dir := ROOT + course_name + "/"
	hole = int(h.trou)
	par = int(h.normale)
	length = float(h.longueur)
	yards = int(h.verges_blanc)
	var c: Dictionary = h.carte
	map = image(dir + c.image)
	map_bytes = map.get_data()
	mx0 = c.x0
	my0 = c.y0
	mres = c.res
	mnx = int(c.nx)
	mny = int(c.ny)
	mscale = c.echelle
	var r: Dictionary = h.relief
	hx0 = r.x0
	hy0 = r.y0
	hstep = r.pas
	hnx = int(r.nx)
	hny = int(r.ny)
	if r.has("image"):
		# relief au cm : R = octet fort, V = octet faible, au-dessus de r.min
		var b := image(dir + r.image).get_data()
		var st := b.size() / (hnx * hny)
		var lo: float = r.min
		hs.resize(hnx * hny)
		for i in hs.size():
			hs[i] = lo + (b[i * st] * 256 + b[i * st + 1]) * 0.01
	else:
		hs = PackedFloat64Array(r.h)
	for p in h.limites:
		bounds.append(Vector2(p[0], p[1]))
	for pond in h.eau:
		var pv := PackedVector2Array()
		for p in pond:
			pv.append(Vector2(p[0], p[1]))
		ponds.append(pv)
	var g: Dictionary = h.green
	green_cx = g.cx
	green_cy = g.cy
	green_w = g.w
	green_h = g.h
	green_res = g.res
	green_scale = g.echelle
	green_img = rounded_sdf(image(dir + g.image), ROUND_PX)
	pin = Vector2(g.drapeau[0], g.drapeau[1])
	if g.has("pente"):
		var p: Dictionary = g.pente
		gres = p.res
		gnx = int(p.nx)
		gny = int(p.ny)
		green_ref = p.ref
		var b := image(dir + p.image).get_data()
		var st := b.size() / (gnx * gny)
		gs.resize(gnx * gny)
		for i in gs.size():
			gs[i] = (b[i * st] * 256 + b[i * st + 1] - 32768) * 0.001


## Distance signée (m) à la surface ch, lue en bilinéaire (comme le shader).
func sdf(ch: int, x: float, y: float) -> float:
	var u := (x - mx0) / mres - 0.5
	var v := (y - my0) / mres - 0.5
	if u < 0.0 or v < 0.0 or u > mnx - 1.0 or v > mny - 1.0:
		return 16.0 if ch != Ch.WATER else 16.0
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var i1 := mini(i + 1, mnx - 1)
	var j1 := mini(j + 1, mny - 1)
	var a := map_bytes[(j * mnx + i) * 4 + ch]
	var b := map_bytes[(j * mnx + i1) * 4 + ch]
	var c := map_bytes[(j1 * mnx + i) * 4 + ch]
	var d := map_bytes[(j1 * mnx + i1) * 4 + ch]
	var val := (a * (1.0 - fu) + b * fu) * (1.0 - fv) + (c * (1.0 - fu) + d * fu) * fv
	return (val - 128.0) / mscale


## Relief naturel (m), interpolé en douceur (Catmull-Rom) : pentes continues.
func base_height(x: float, y: float) -> float:
	var u := clampf((x - hx0) / hstep, 0.0, hnx - 1.001)
	var v := clampf((y - hy0) / hstep, 0.0, hny - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var rows := PackedFloat64Array()
	rows.resize(4)
	for k in 4:
		var jj := clampi(j - 1 + k, 0, hny - 1)
		var p := PackedFloat64Array()
		p.resize(4)
		for l in 4:
			p[l] = hs[jj * hnx + clampi(i - 1 + l, 0, hnx - 1)]
		rows[k] = _cr(p[0], p[1], p[2], p[3], fu)
	return _cr(rows[0], rows[1], rows[2], rows[3], fv)


## Vraie altitude du green (m, relative à green_ref) en coordonnées du green, et sa pente.
## Catmull-Rom : pentes continues, donc la balle roule sans à-coups. Renvoie [h, dh/dx, dh/dy].
func green_relief(gx: float, gy: float) -> PackedFloat64Array:
	var u := clampf(gx / gres, 0.0, gnx - 1.001)
	var v := clampf(gy / gres, 0.0, gny - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var r := PackedFloat64Array()
	r.resize(4)
	var rd := PackedFloat64Array()
	rd.resize(4)
	for k in 4:
		var o := clampi(j - 1 + k, 0, gny - 1) * gnx
		var p0 := gs[o + clampi(i - 1, 0, gnx - 1)]
		var p1 := gs[o + i]
		var p2 := gs[o + mini(i + 1, gnx - 1)]
		var p3 := gs[o + mini(i + 2, gnx - 1)]
		r[k] = _cr(p0, p1, p2, p3, fu)
		rd[k] = _crd(p0, p1, p2, p3, fu)
	return PackedFloat64Array([_cr(r[0], r[1], r[2], r[3], fv),
		_cr(rd[0], rd[1], rd[2], rd[3], fv) / gres, _crd(r[0], r[1], r[2], r[3], fv) / gres])


## Dérivée de _cr selon t.
static func _crd(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return 0.5 * (p2 - p0 + t * (2.0 * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) + 3.0 * t * (3.0 * (p1 - p2) + p3 - p0)))


static func _cr(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return p1 + 0.5 * t * (p2 - p0 + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3 + t * (3.0 * (p1 - p2) + p3 - p0)))


func in_bounds(x: float, y: float) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(x, y), bounds)


## Distance signée (m) au bord du green, en coordonnées du green (0..w, 0..h), en bilinéaire.
func green_sdf(gx: float, gy: float) -> float:
	var nx := green_img.get_width()
	var ny := green_img.get_height()
	var u := clampf(gx / green_res - 0.5, 0.0, nx - 1.001)
	var v := clampf(gy / green_res - 0.5, 0.0, ny - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var a := green_img.get_pixel(i, j).r8
	var b := green_img.get_pixel(i + 1, j).r8
	var c := green_img.get_pixel(i, j + 1).r8
	var d := green_img.get_pixel(i + 1, j + 1).r8
	var val := (a * (1.0 - fu) + b * fu) * (1.0 - fv) + (c * (1.0 - fu) + d * fu) * fv
	return (val - 128.0) / green_scale


## Arbres : [x, y, espèce 0..3, taille 0,75..1,25]
func trees() -> Array:
	return data.get("arbres", [])
