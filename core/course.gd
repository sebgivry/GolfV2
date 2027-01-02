class_name Course
extends RefCounted
## Un trou complet : départ, allée, rough, gros rough, fosses de sable, eau, collet et green
## (le green est un objet Green, comme au putting). Deux sortes de trous :
##   - un trou généré à partir d'un numéro (from_seed);
##   - un trou d'un vrai parcours (from_map, CourseMap, data/<parcours>/).
##
## Coordonnées en mètres : x vers la droite, y vers l'avant (du départ vers le green), altitude h.
## Comme Green, ce fichier n'affiche rien : il pourra tourner sur un serveur.
## Les formules des surfaces sont copiées dans game/course.gdshader : si on en change une ici,
## il faut changer l'autre aussi.

enum Surface { TEE, FAIRWAY, ROUGH, DEEP_ROUGH, SAND, FRINGE, GREEN, WATER }
const SURFACE_NAMES := ["départ", "allée", "rough", "gros rough", "sable", "collet", "green", "eau"]

## Freinage au roulement, en multiple du freinage du green (Stimp). Une allée roule comme un green
## à 4 ou 5 pieds au Stimpmeter : environ deux fois plus de freinage qu'un green à 10.
## Dans l'herbe haute et le sable, l'essentiel du freinage vient de ROLL_DRAG (il grandit avec la vitesse) :
## la balle s'arrête aussi vite qu'avant, mais une balle lente suit la pente. Elle redescend toute seule
## au-delà d'environ 35 % de pente dans le rough, 60 % dans le gros rough et 28 % dans le sable.
const ROLL_DECEL := [2.2, 2.2, 4.5, 8.0, 3.6, 3.2, 1.0, 40.0]
## Rebond : part de la vitesse verticale gardée (multiplie le modèle de base, mesuré sur un green).
## Une allée tondue court sur un sol ferme rebondit un peu plus qu'un green arrosé.
## (Vidéo du 24 déc. : à 1,7, un coup de départ montait à près de 2 m au premier rebond en avançant à peine.)
const BOUNCE := [1.35, 1.35, 0.6, 0.35, 0.08, 1.2, 1.0, 0.0]
## Frottement de glissement balle-gazon (Penner : environ 0,4 sur un green).
const GRIP := [0.42, 0.42, 0.55, 0.65, 0.9, 0.42, 0.45, 1.0]
## Le gazon s'enfonce à l'impact : part de la vitesse le long du sol gardée à chaque rebond.
const TURF_KEEP := [0.88, 0.88, 0.5, 0.3, 0.1, 0.85, 0.9, 0.0]
## Freinage supplémentaire au roulement qui grandit avec la vitesse (herbe), par seconde.
const ROLL_DRAG := [0.14, 0.14, 1.6, 3.0, 4.0, 0.25, 0.0, 2.0]
## Cratère creusé à l'impact (Penner) : la balle qui plonge fort « rentre » dans un sol mou et
## ressort freinée, voire vers l'arrière. 1 = green réceptif; une allée est bien plus
## ferme : la balle y garde sa vitesse vers l'avant au premier rebond au lieu de s'arrêter net et de flotter.
const CRATER := [0.25, 0.25, 0.5, 0.4, 1.4, 0.8, 1.0, 0.0]
## Part de l'effet qui « mord » encore au sol : dans le rough, l'herbe entre la balle et le sol
## empêche l'effet d'agir (pas de recul possible); sur un green, tout l'effet agit.
const SPIN_BITE := [0.55, 0.55, 0.25, 0.1, 0.15, 0.7, 0.92, 0.0]
## Le gazon freine la rotation de la balle qui glisse (par seconde) : le recul reste de quelques mètres.
const SPIN_DAMP := [5.0, 5.0, 8.0, 10.0, 12.0, 5.0, 6.0, 12.0]

const GREEN_HALF := Vector2(Green.W / 2.0, Green.H / 2.0)
const MAX_BUNKERS := 6
const PARS := [4, 4, 3, 5, 4, 4, 3, 4, 5, 4, 3, 4, 5, 4, 4, 3, 4, 5]
const OB_SIDE := 85.0 ## hors limites à plus de 85 m du centre de l'allée
## Vrai parcours : rough jusqu'à 12 m de l'allée, gros rough au-delà.
const MAP_ROUGH := 12.0
const ROUGH_R := 6.0 ## rayon des coins du rough devant le départ (m)
const ROUGH_K := 8.0 ## raccord en courbe entre les formes du rough (m)

## Si on y met le nom d'un dossier de data/ (ex. "longchamp"), from_seed(n) donne le trou n de ce
## vrai parcours (tests). Le jeu passe plutôt par CourseCatalog.make_hole.
static var layout := ""

var seed_value := 0
var hole_number := 0 ## n° du trou sur un vrai parcours (1 à 18), 0 pour un trou généré
var map: CourseMap = null ## vrai parcours : surfaces, relief, limites
var _trees: TreeField = null
var green_half := GREEN_HALF ## demi-taille du rectangle du green
var par := 4
var length := 360.0 ## distance du départ au centre du green (m)
var green: Green
var green_cx := 0.0 ## centre du green
var green_cy := 0.0
var hole_x := 0.0
var hole_y := 0.0
var tee_x := 0.0
var tee_y := 0.0
var wind_x := 0.0 ## vent à 10 m de hauteur (m/s), vers où il souffle
var wind_y := 0.0

# Allée : centre x = dog · lissage(y) + wig · sin(y · 0,012 + ph), demi-largeur = hw0 + 4 · sin(y · 0,02 + ph2)
var dog := 0.0
var wig := 0.0
var ph := 0.0
var ph2 := 0.0
var hw0 := 15.0
var fw_start := 40.0 ## l'allée commence à cette distance du départ
# Relief général : inclinaison + collines
var slope_x := 0.0
var slope_y := 0.0
var _hx := PackedFloat64Array()
var _hy := PackedFloat64Array()
var _hinv := PackedFloat64Array()
var _ha := PackedFloat64Array()
var _base_green := 0.0
# Fosses de sable : ellipses (cx, cy, rx, ry, angle)
var bunkers: Array[PackedFloat64Array] = []
## Obstacle d'eau : ellipse (cx, cy, rx, ry, angle). Vide = pas d'eau sur ce trou.
var water := PackedFloat64Array()


## Change la position du drapeau (0 = position d'origine du trou). Voir Green.place_pin.
func set_pin(pin_seed: int) -> void:
	if pin_seed != 0:
		green.place_pin(pin_seed)
	hole_x = green_cx - green_half.x + green.hole_x
	hole_y = green_cy - green_half.y + green.hole_y


static func from_seed(p_seed: int) -> Course:
	if layout != "" and CourseMap.has_course(layout):
		return from_map(layout, p_seed)
	var c := Course.new()
	c._build(p_seed)
	return c


## Le trou n (1 à 18) d'un vrai parcours. Le relief du green est toujours le même pour ce trou;
## le vent vient de round_seed (0 : celui du trou). Le drapeau est celui d'OpenStreetMap :
## set_pin(pin_seed) en tire un autre.
static func from_map(p_layout: String, p_hole: int, round_seed := 0, tee := "blancs") -> Course:
	var n := CourseMap.hole_count(p_layout)
	var m := CourseMap.load_hole(p_layout, posmod(p_hole - 1, n) + 1)
	var c := Course.new()
	var p_seed := round_seed if round_seed != 0 else m.hole
	c.seed_value = p_seed
	c.map = m
	c.hole_number = m.hole
	var at := CourseMap.tee_pos(p_layout, m.hole, tee)
	if at != Vector2.ZERO:
		m.add_tee(at)
		c.tee_x = at.x
		c.tee_y = at.y
	c.par = m.par
	c.length = m.length
	c.hw0 = 16.0
	c.wig = 0.0
	c.dog = 0.0
	c.green = Green.from_map(p_layout.hash() % 100000 * 100 + m.hole, m)
	c.green_half = Vector2(m.green_w / 2.0, m.green_h / 2.0)
	c.green_cx = m.green_cx
	c.green_cy = m.green_cy
	c.hole_x = c.green_origin_x() + c.green.hole_x
	c.hole_y = c.green_origin_y() + c.green.hole_y
	var r := Mulberry32.new(p_seed * 7919 + 13)
	var ws := r.next() * 7.0
	var wa := r.next() * TAU
	c.wind_x = cos(wa) * ws
	c.wind_y = sin(wa) * ws
	c._base_green = m.green_ref if c.green.real else m.base_height(c.green_cx, c.green_cy)
	return c


## Terrain plat, sans vent, tout en allée (mesures et tests).
static func flat() -> Course:
	var c := Course.new()
	c.par = 4
	c.length = 600.0
	c.hw0 = 60.0
	c.fw_start = -50.0
	c.green = Green.flat(10.0)
	c.green_cx = 0.0
	c.green_cy = 2000.0 # le green est très loin
	c.hole_x = 0.0
	c.hole_y = 2000.0
	c._trees = TreeField.new() # aucun arbre
	return c


func _build(p_seed: int) -> void:
	seed_value = p_seed
	var r := Mulberry32.new(p_seed * 7919 + 13)
	# Normales d'un parcours de 18 trous (normale 72); le trou n° = numéro modulo 18
	par = PARS[posmod(p_seed - 1, 18)]
	var p := r.next()
	if par == 3:
		length = 135.0 + p * 60.0
	elif par == 4:
		length = 300.0 + p * 110.0
	else:
		length = 440.0 + p * 70.0
	dog = (r.next() - 0.5) * (10.0 if par == 3 else 60.0)
	wig = r.next() * 6.0
	ph = r.next() * TAU
	ph2 = r.next() * TAU
	hw0 = 13.0 + r.next() * 5.0
	fw_start = length * 0.85 if par == 3 else 35.0 + r.next() * 25.0
	slope_x = (r.next() - 0.5) * 0.02
	slope_y = (r.next() - 0.5) * 0.015
	for i in 7:
		_hx.append((r.next() - 0.5) * 140.0)
		_hy.append(r.next() * length)
		var s := 25.0 + r.next() * 35.0
		_hinv.append(1.0 / (s * s))
		_ha.append((r.next() - 0.5) * 7.0)
	var ws := r.next() * 8.0
	var wa := r.next() * TAU
	wind_x = cos(wa) * ws
	wind_y = sin(wa) * ws
	green = Green.from_seed(p_seed)
	green_cx = center_x(length)
	green_cy = length
	hole_x = green_cx - GREEN_HALF.x + green.hole_x
	hole_y = green_cy - GREEN_HALF.y + green.hole_y
	tee_x = 0.0
	tee_y = 0.0
	_base_green = _base(green_cx, green_cy)
	# Fosses : quelques-unes dans la zone d'atterrissage, d'autres autour du green
	var nb := 1 + int(r.next() * 3.0)
	if par != 3:
		for i in nb:
			var by := clampf(220.0 + r.next() * 50.0, 0.0, length - 60.0)
			var side := -1.0 if r.next() < 0.5 else 1.0
			var bx := center_x(by) + side * (half_width(by) + (r.next() - 0.7) * 10.0)
			bunkers.append(PackedFloat64Array([bx, by, 6.0 + r.next() * 6.0, 4.0 + r.next() * 4.0, r.next() * PI]))
	var ng := 1 + int(r.next() * 3.0)
	for i in ng:
		var a := (r.next() - 0.5) * 3.6 # 0 = devant le green, ±1,6 = sur les côtés
		var d := 16.0 + r.next() * 3.0
		bunkers.append(PackedFloat64Array([green_cx + sin(a) * d * 0.85, green_cy - cos(a) * d,
			5.0 + r.next() * 3.0, 2.5 + r.next() * 1.5, a]))
	while bunkers.size() > MAX_BUNKERS:
		bunkers.pop_back()
	_add_water(p_seed)


## L'eau a son propre tirage au hasard : le reste du trou ne change pas.
## Normale 3 : souvent un étang à traverser devant le green. Sinon, parfois un étang au bord de l'allée.
func _add_water(p_seed: int) -> void:
	var r := Mulberry32.new(p_seed * 4801 + 29)
	var roll := r.next()
	if par == 3:
		if roll < 0.55:
			water = PackedFloat64Array([green_cx + (r.next() - 0.5) * 6.0, green_cy - 30.0 - r.next() * 6.0,
				15.0 + r.next() * 6.0, 7.0 + r.next() * 3.0, (r.next() - 0.5) * 0.3])
	elif roll < 0.6:
		var wy := length * (0.32 + r.next() * 0.34)
		var side := -1.0 if r.next() < 0.5 else 1.0
		var rx := 10.0 + r.next() * 6.0
		water = PackedFloat64Array([center_x(wy) + side * (half_width(wy) + 6.0 + rx), wy,
			rx, 22.0 + r.next() * 16.0, (r.next() - 0.5) * 0.4])
	if water.is_empty():
		return
	# Pas de fosse dans l'eau
	var keep: Array[PackedFloat64Array] = []
	for b in bunkers:
		if water_q(b[0], b[1]) > 2.2:
			keep.append(b)
	bunkers = keep


## Valeur < 1 dans l'eau (INF s'il n'y a pas d'eau).
func water_q(x: float, y: float) -> float:
	if map != null:
		return 1.0 + map.sdf(CourseMap.Ch.WATER, x, y) / 8.0
	if water.is_empty():
		return INF
	var dx := x - water[0]
	var dy := y - water[1]
	var c := cos(water[4])
	var s := sin(water[4])
	var u := (dx * c + dy * s) / water[2]
	var v := (-dx * s + dy * c) / water[3]
	return sqrt(u * u + v * v)


## Où déposer la balle après l'eau : on recule depuis le point d'entrée vers l'endroit
## d'où le coup est parti, jusqu'à 3 m hors de l'eau.
func water_drop(wx: float, wy: float, from_x: float, from_y: float) -> Vector2:
	var d := Vector2(from_x - wx, from_y - wy)
	var n := d.length()
	if n < 1e-6:
		return Vector2(from_x, from_y)
	d /= n
	var p := Vector2(wx, wy)
	var i := 0
	while water_q(p.x, p.y) < 1.0 and i < 400:
		p += d * 0.5
		i += 1
	p += d * 3.0
	if out_of_bounds(p.x, p.y) or water_q(p.x, p.y) < 1.0:
		return Vector2(from_x, from_y)
	# Sur la ligne, en reculant (jamais au-delà du coup précédent) : on préfère une place hors
	# du gros rough, comme un golfeur qui choisit son point de dépôt (règle « en arrière sur la ligne »).
	if surface_at(p.x, p.y) == Surface.DEEP_ROUGH:
		var back := minf(40.0, Vector2(from_x - p.x, from_y - p.y).length())
		var t := 1.0
		while t <= back:
			var q := p + d * t
			var sf := surface_at(q.x, q.y)
			if (sf == Surface.FAIRWAY or sf == Surface.ROUGH) and not out_of_bounds(q.x, q.y) and water_q(q.x, q.y) >= 1.0:
				return q
			t += 1.0
	return p


# ---------------------------------------------------------------- forme du trou

func center_x(y: float) -> float:
	var t := clampf((y - length * 0.35) / (length * 0.4), 0.0, 1.0)
	return dog * t * t * (3.0 - 2.0 * t) + wig * sin(y * 0.012 + ph) - wig * sin(ph)


func half_width(y: float) -> float:
	return hw0 + 4.0 * sin(y * 0.02 + ph2)


func in_green_rect(x: float, y: float) -> bool:
	return absf(x - green_cx) < green_half.x and absf(y - green_cy) < green_half.y


func to_green(x: float, y: float) -> Vector2:
	return Vector2(x - green_cx + green_half.x, y - green_cy + green_half.y)


func green_origin_x() -> float:
	return green_cx - green_half.x


func green_origin_y() -> float:
	return green_cy - green_half.y


## Valeur < 1 à l'intérieur de la fosse n° i.
func _bunker_q(i: int, x: float, y: float) -> float:
	var b := bunkers[i]
	var dx := x - b[0]
	var dy := y - b[1]
	var c := cos(b[4])
	var s := sin(b[4])
	var u := (dx * c + dy * s) / b[2]
	var v := (-dx * s + dy * c) / b[3]
	return u * u + v * v


func surface_at(x: float, y: float) -> Surface:
	if map != null:
		return _map_surface(x, y)
	if in_green_rect(x, y):
		var g := to_green(x, y)
		match green.surface_at(g.x, g.y):
			Green.Surface.GREEN:
				return Surface.GREEN
			Green.Surface.FRINGE:
				return Surface.FRINGE
	else:
		if water_q(x, y) < 1.0:
			return Surface.WATER
		for i in bunkers.size():
			if _bunker_q(i, x, y) < 1.0:
				return Surface.SAND
	if absf(x - tee_x) < 4.0 and absf(y - tee_y) < 6.0:
		return Surface.TEE
	var off := absf(x - center_x(y))
	var hw := half_width(y)
	# Allée aux bouts arrondis : elle commence à fw_start et finit juste avant le centre du green
	var t := maxf(maxf(fw_start - y, y - (length - 4.0)), 0.0) / 12.0
	var q := off / hw
	if q * q + t * t < 1.0:
		return Surface.FAIRWAY
	var dg := Vector2((x - green_cx) / 1.4, y - green_cy).length()
	if off < hw + 14.0 or dg < 30.0 or (y < fw_start and y > -8.0 and absf(x - tee_x) < 16.0):
		return Surface.ROUGH
	return Surface.DEEP_ROUGH


## Vrai parcours : surfaces lues dans la carte (mêmes règles que game/course.gdshader).
func _map_surface(x: float, y: float) -> Surface:
	if in_green_rect(x, y):
		var g := to_green(x, y)
		match green.surface_at(g.x, g.y):
			Green.Surface.GREEN:
				return Surface.GREEN
			Green.Surface.FRINGE:
				return Surface.FRINGE
	if map.sdf(CourseMap.Ch.WATER, x, y) < 0.0:
		return Surface.WATER
	if map.sdf(CourseMap.Ch.SAND, x, y) < 0.0:
		return Surface.SAND
	if absf(x - tee_x) < 4.0 and absf(y - tee_y) < 6.0:
		return Surface.TEE
	if map.sdf(CourseMap.Ch.OTHER_GREEN, x, y) < 0.0:
		return Surface.FRINGE # un autre green : on le traite comme un collet
	var fw := map.sdf(CourseMap.Ch.FAIRWAY, x, y)
	if fw < 0.0:
		return Surface.FAIRWAY
	if rough_sd(fw, x, y) < 0.0:
		return Surface.ROUGH
	return Surface.DEEP_ROUGH


## Limite rough / gros rough (< 0 : rough), la même que celle dessinée (game/world/terrain.gdshader) : une
## bande autour de l'allée, une ellipse autour du green et le devant du départ, raccordés en courbes
## (jamais d'angle : les coupes d'un vrai parcours sont toujours arrondies).
func rough_sd(fw: float, x: float, y: float) -> float:
	var dg := Vector2((x - green_cx) / 1.4, y - green_cy).length() - 30.0
	var q := Vector2(absf(x - tee_x), absf(y - 26.0)) - Vector2(16.0 - ROUGH_R, 34.0 - ROUGH_R)
	var tb := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - ROUGH_R
	return smin(smin(fw - MAP_ROUGH, dg, ROUGH_K), tb, ROUGH_K)


static func smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


func out_of_bounds(x: float, y: float) -> bool:
	if map != null:
		return not map.in_bounds(x, y) or absf(x) > 158.0 or y < map.my0 + 2.0 or y > map.my0 + map.mny * map.mres - 2.0
	return absf(x - center_x(y)) > OB_SIDE or y < -40.0 or y > length + 60.0


# ---------------------------------------------------------------- relief

func _base(x: float, y: float) -> float:
	if map != null:
		return map.base_height(x, y)
	var h := slope_x * x + slope_y * y
	for i in _ha.size():
		var dx := x - _hx[i]
		var dy := y - _hy[i]
		h += _ha[i] * exp(-(dx * dx + dy * dy) * 0.5 * _hinv[i])
	return h


## Poids du green dans le relief : 1 sur tout le rectangle du green, puis 0 à 8 m de là.
func _green_weight(x: float, y: float) -> float:
	var dr := maxf(maxf(absf(x - green_cx) - green_half.x, absf(y - green_cy) - green_half.y), 0.0)
	var t := clampf(dr / 8.0, 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


func height(x: float, y: float) -> float:
	var w := _green_weight(x, y)
	var h := (1.0 - w) * _base(x, y) + w * _base_green
	if w > 0.0:
		var g := to_green(x, y)
		h += w * green.height(g.x, g.y)
	if map != null:
		var s := map.sdf(CourseMap.Ch.SAND, x, y)
		if s < 0.0 and not (w > 0.0 and _on_putting_surface(x, y)):
			# la fosse (déjà dans le relief LiDAR) est un peu creusée, avec une face plus raide sous la lèvre
			h -= 0.2 * smoothstep(0.0, 0.9, -s) + 0.1 * smoothstep(0.9, 3.0, -s)
		return h
	if w >= 1.0:
		return h # sur le rectangle du green : exactement le relief du putting
	for i in bunkers.size():
		var q := _bunker_q(i, x, y)
		if q < 1.0:
			h -= 0.45 * (1.0 - q) * (1.0 - q) # la fosse est creusée
	return h


## Pente (dh/dx, dh/dy). Sur le green, exactement la même que celle du putting.
func gradient(x: float, y: float) -> PackedFloat64Array:
	if in_green_rect(x, y) and (map == null or _on_putting_surface(x, y)):
		var g := to_green(x, y)
		return green.gradient(g.x, g.y)
	var e := 0.05
	return PackedFloat64Array([(height(x + e, y) - height(x - e, y)) / (2.0 * e),
		(height(x, y + e) - height(x, y - e)) / (2.0 * e)])


## Pente que suit une balle qui ROULE. Comme gradient(), plus le creux dessiné des fosses : la balle descend
## la face qu'on voit à l'écran.
func roll_gradient(x: float, y: float) -> PackedFloat64Array:
	var g := gradient(x, y)
	if map == null or map.sdf(CourseMap.Ch.SAND, x, y) >= 0.05:
		return g
	var e := 0.05
	g[0] -= (sand_dip(x + e, y) - sand_dip(x - e, y)) / (2.0 * e)
	g[1] -= (sand_dip(x, y + e) - sand_dip(x, y - e)) / (2.0 * e)
	return g


## Creux des fosses ajouté au relief à l'affichage (game/world/terrain.gd) : la face descend nettement
## sous la berge, comme dans les jeux, au lieu des 40 cm du relevé. Depuis le 21 déc., une marche franche
## dès le bord (16 cm sur 60 cm : la lèvre se voit comme une berge, pas comme du sable peint sur l'herbe),
## puis la pente douce jusqu'au fond. L'altitude de la balle (height) ne le compte pas : golf_world l'y pose.
const SAND_DIP := 0.46
const SAND_LIP := 0.16


func sand_dip(x: float, y: float) -> float:
	if map == null:
		return 0.0
	var s := map.sdf(CourseMap.Ch.SAND, x, y)
	if s >= 0.0:
		return 0.0
	return SAND_LIP * smoothstep(0.0, -0.6, s) + (SAND_DIP - SAND_LIP) * smoothstep(-0.4, -2.6, s)


## Sur le green ou son collet (là où le relief est exactement celui du putting).
func _on_putting_surface(x: float, y: float) -> bool:
	if not in_green_rect(x, y):
		return false
	var g := to_green(x, y)
	return green.surface_at(g.x, g.y) != Green.Surface.ROUGH


## Freinage au roulement au point (x, y).
func decel(x: float, y: float) -> float:
	return green.green_decel() * ROLL_DECEL[surface_at(x, y)]


## Freinage au roulement qui dépend de la vitesse (m/s² par m/s).
func roll_drag(x: float, y: float) -> float:
	return ROLL_DRAG[surface_at(x, y)]


## Vent à une hauteur z au-dessus du sol (plus faible près du sol).
func wind_factor(z: float) -> float:
	return pow(clampf(z, 0.3, 60.0) / 10.0, 0.16)


## Distance (m) en ligne droite entre deux points.
## Les arbres du trou pour la physique (construits une fois, à la première demande).
func trees() -> TreeField:
	if _trees == null:
		_trees = TreeField.for_course(self)
	return _trees


static func dist(ax: float, ay: float, bx: float, by: float) -> float:
	return sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by))
