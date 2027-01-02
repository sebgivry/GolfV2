class_name Green
extends RefCounted
## Le green : une surface d'altitude h(x, y), générée à partir d'un numéro (seed).
## Même numéro = même green pour tout le monde.
##
## IMPORTANT : ce fichier ne dépend de rien d'affichage (pas de Node, pas de caméra).
## Il pourra tourner tel quel sur un serveur Godot « headless » pour rejouer les coups.
## Toutes les valeurs sont des float 64 bits (on évite Vector2, qui est en 32 bits).
## Unités : mètres et secondes. x va vers la droite, y vers le bas de la carte.

const W := 20.0 ## largeur de la zone de jeu (m)
const H := 26.0 ## hauteur de la zone de jeu (m)
const FT := 0.3048 ## 1 pied en mètres
const STIMP_V0 := 1.83 ## vitesse de sortie du Stimpmeter (m/s)

## Types de surface. Plus tard : rough, sable, gros rough...
enum Surface { GREEN, FRINGE, ROUGH }
## Freinage de chaque surface, en multiple du freinage du green.
const SURFACE_DECEL := {
	Surface.GREEN: 1.0,
	Surface.FRINGE: 3.5, # le collet (frange) freine beaucoup plus
	Surface.ROUGH: 7.0, # au-delà du collet : rough
}
const COLLAR := 0.12 ## largeur du collet, en unités du contour (environ 1,1 m)
const EDGE_UNIT := 9.0 ## vrai green : 1 unité du contour = 9 m (le collet fait donc 1,08 m)

var seed_value := 0
var stimp := 10.0 ## vitesse du green, en pieds
var hole_x := W / 2.0
var hole_y := H / 2.0
var start_x := W / 2.0
var start_y := H - 4.0
## Taille de la zone du green (m). W x H pour un green généré; plus grand pour un vrai green.
var w := W
var h := H
## Vrai green (CourseMap) : son contour remplace la formule.
var outline: CourseMap = null
## Vraies pentes (LiDAR) : l'altitude vient de outline au lieu des bosses générées.
var real := false
## Pente maximale à l'endroit du trou (règle des greens : 2 %, 3 % sur un vrai green)
var pin_slope := 0.02

# Inclinaison générale + bosses et creux (gaussiennes)
var tx := 0.0
var ty := 0.0
var k := 1.0 ## facteur qui limite la pente maximale
var p1 := 0.0 ## forme du contour du green
var p2 := 0.0
var _bx := PackedFloat64Array()
var _by := PackedFloat64Array()
var _inv_s2 := PackedFloat64Array() ## 1 / s²
var _amp := PackedFloat64Array()


## Crée le green correspondant à un numéro.
static func from_seed(p_seed: int) -> Green:
	var g := Green.new()
	g._build(p_seed)
	return g


## Vrai green (parcours réel) : contour et drapeau du parcours, relief généré à partir du numéro.
static func from_map(p_seed: int, m: CourseMap) -> Green:
	var g := Green.new()
	g.w = m.green_w
	g.h = m.green_h
	g.outline = m
	g.real = not m.gs.is_empty()
	if g.real:
		g.pin_slope = 0.03
	g._build(p_seed)
	g.hole_x = m.pin.x
	g.hole_y = m.pin.y
	var gr := g.gradient(g.hole_x, g.hole_y)
	var sl := sqrt(gr[0] * gr[0] + gr[1] * gr[1])
	if g.real:
		# Vraies pentes : on ne touche pas au green; le drapeau va sur une zone assez plate
		if sl > g.pin_slope or not m.pins.is_empty():
			g.place_pin(0)
	elif sl > 0.02:
		g.k *= 0.02 / sl # green généré : on l'adoucit au besoin
	return g


## Nouvelle position du drapeau, tirée de pin_seed (une par ronde; la même pour tous en tournoi).
## Mêmes règles que la position de départ : à 6 pi ou plus du bord, pente de moins de 2 %
## (3 % sur un vrai green).
## Le relief du green ne change pas.
## Quand le parcours a ses endroits de drapeau (CourseMap.pins), on choisit parmi eux.
func place_pin(pin_seed: int) -> void:
	var r := Mulberry32.new(pin_seed * 7 + seed_value * 13 + 1)
	if outline != null and not outline.pins.is_empty(): # seulement aux endroits prévus pour ce green
		var q := outline.pins[0 if pin_seed == 0 else int(r.next() * outline.pins.size()) % outline.pins.size()]
		hole_x = q.x
		hole_y = q.y
		return
	for t in 800:
		var hx := 2.0 + r.next() * (w - 4.0)
		var hy := 2.0 + r.next() * (h - 4.0)
		var g := gradient(hx, hy)
		if inside_by(hx, hy, PIN_MARGIN) and sqrt(g[0] * g[0] + g[1] * g[1]) < pin_slope:
			hole_x = hx
			hole_y = hy
			return
	# Aucune place assez plate : on garde la position d'origine


## Green parfaitement plat (pour les tests).
static func flat(p_stimp: float) -> Green:
	var g := Green.new()
	g.stimp = p_stimp
	g.hole_x = W / 2.0
	g.hole_y = 4.0
	g.start_x = W / 2.0
	g.start_y = H - 4.0
	return g


## Altitude (m) au point (x, y).
func height(x: float, y: float) -> float:
	if real:
		return outline.green_relief(x, y)[0]
	var z := tx * x + ty * y
	for i in _amp.size():
		var dx := x - _bx[i]
		var dy := y - _by[i]
		z += _amp[i] * exp(-(dx * dx + dy * dy) * 0.5 * _inv_s2[i])
	return z * k


## Pente (dh/dx, dh/dy) au point (x, y), calculée exactement. 0,02 = 2 %.
func gradient(x: float, y: float) -> PackedFloat64Array:
	if real:
		var r := outline.green_relief(x, y)
		return PackedFloat64Array([r[1], r[2]])
	var gx := tx
	var gy := ty
	for i in _amp.size():
		var dx := x - _bx[i]
		var dy := y - _by[i]
		var e := _amp[i] * exp(-(dx * dx + dy * dy) * 0.5 * _inv_s2[i]) * _inv_s2[i]
		gx -= e * dx
		gy -= e * dy
	return PackedFloat64Array([gx * k, gy * k])


## Distance au bord du green (négative dedans), en unités du contour.
func edge(x: float, y: float) -> float:
	if outline != null:
		return outline.green_sdf(x, y) / EDGE_UNIT
	var dx := (x - w / 2.0) / (w / 2.0 - 1.0)
	var dy := (y - h / 2.0) / (h / 2.0 - 1.0)
	var a := atan2(dy, dx)
	var r := 1.0 + 0.07 * sin(3.0 * a + p1) + 0.05 * sin(5.0 * a + p2)
	return sqrt(dx * dx + dy * dy) - r * 0.97


func on_green(x: float, y: float) -> bool:
	return edge(x, y) < 0.0


## Règle : le trou doit être à au moins 6 pi (1,83 m) du bord du green.
const PIN_MARGIN := 6.0 * 0.3048


## Le point est-il sur le green, à au moins m mètres du bord ?
func inside_by(x: float, y: float, m: float) -> bool:
	if not on_green(x, y):
		return false
	for i in 24:
		var a := TAU * i / 24.0
		for f in [0.5, 1.0]:
			if not on_green(x + cos(a) * m * f, y + sin(a) * m * f):
				return false
	return true


func surface_at(x: float, y: float) -> Surface:
	var e := edge(x, y)
	if e < 0.0:
		return Surface.GREEN
	return Surface.FRINGE if e < COLLAR else Surface.ROUGH


## Freinage du gazon sur le green (m/s²), tiré du Stimpmeter : v0² / (2 · distance).
func green_decel() -> float:
	return STIMP_V0 * STIMP_V0 / (2.0 * stimp * FT)


## Freinage au point (x, y) selon la surface.
func decel(x: float, y: float) -> float:
	return green_decel() * SURFACE_DECEL[surface_at(x, y)]


func _build(p_seed: int) -> void:
	seed_value = p_seed
	var r := Mulberry32.new(p_seed)
	tx = (r.next() - 0.5) * 0.016
	ty = (r.next() - 0.5) * 0.016
	k = 1.0
	p1 = r.next() * 6.0
	p2 = r.next() * 6.0
	# Plusieurs bosses et creux = pentes dans tous les sens
	var n := 6 + int(floor(r.next() * 4.0))
	n = roundi(n * w * h / (W * H)) # un grand green a plus de bosses
	for i in n:
		var bx := 1.0 + r.next() * (w - 2.0)
		var by := 1.0 + r.next() * (h - 2.0)
		var s := 2.0 + r.next() * 3.5
		var sgn := -1.0 if r.next() < 0.5 else 1.0
		var amp := sgn * (0.08 + r.next() * 0.2)
		_bx.append(bx)
		_by.append(by)
		_inv_s2.append(1.0 / (s * s))
		_amp.append(amp)
	# On limite la pente maximale sur le green à 4,5 % (comme un vrai green)
	var max_slope := 0.045 if real else 0.0
	var x := 0.0
	while x < w and not real:
		var y := 0.0
		while y < h:
			if on_green(x, y):
				var g := gradient(x, y)
				max_slope = maxf(max_slope, sqrt(g[0] * g[0] + g[1] * g[1]))
			y += 0.5
		x += 0.5
	k = minf(1.0, 0.045 / max_slope) * (0.75 + r.next() * 0.25)
	stimp = round((9.5 + r.next() * 3.0) * 2.0) / 2.0
	# Trou : sur une zone de moins de 2 % de pente
	var found := false
	for t in 500:
		var hx := 2.0 + r.next() * (w - 4.0)
		var hy := 2.0 + r.next() * (h - 4.0)
		var g := gradient(hx, hy)
		if inside_by(hx, hy, PIN_MARGIN) and sqrt(g[0] * g[0] + g[1] * g[1]) < pin_slope:
			hole_x = hx
			hole_y = hy
			found = true
			break
	if not found:
		hole_x = w / 2.0
		hole_y = h / 2.0
	# Balle : entre 2,5 et 14 m du trou
	found = false
	for t in 500:
		var d := 2.5 + r.next() * 11.5
		var a := r.next() * TAU
		var bx := hole_x + cos(a) * d
		var by := hole_y + sin(a) * d
		if bx > 1.0 and bx < w - 1.0 and by > 1.0 and by < h - 1.0 and on_green(bx, by):
			start_x = bx
			start_y = by
			found = true
			break
	if not found:
		start_x = hole_x
		start_y = minf(h - 2.0, hole_y + 5.0)
