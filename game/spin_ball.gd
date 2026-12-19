class_name SpinBall
extends Control
## L'effet, réglé sur la balle : on glisse un point sur la balle, là où le bâton va la frapper.
##   - en bas de la balle = rétro-effet (elle s'arrête ou revient);
##   - en haut = coulé (elle roule plus);
##   - à gauche = courbe vers la gauche (draw); à droite = vers la droite (fade).
## Le point se place sur une grille de 5 × 5 positions (-2 à +2), les mêmes valeurs entières que le
## serveur rejoue : rien d'analogique n'entre dans la physique.

signal changed(spin: int, side: int)

const INK := Color("#f3efe2")
const DOT := Color("#e4483b")

var spin := 0 ## +2 = rétro maximal (point en bas), -2 = coulé maximal (point en haut)
var side := 0 ## -2 = draw (point à gauche), +2 = fade (point à droite)
var enabled := true
var on_values: Callable ## appelé à chaque changement (aperçu de la trajectoire)


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO and anchor_right == 0.0:
		custom_minimum_size = Vector2(220, 220)


func set_values(p_spin: int, p_side: int) -> void:
	spin = p_spin
	side = p_side
	queue_redraw()
	if on_values.is_valid():
		on_values.call(spin, side)


func _radius() -> float:
	return maxf(minf(size.x, size.y) * 0.5 - 8.0, 4.0)


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	var pos := Vector2.INF
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		pos = mb.position
	var mm := event as InputEventMouseMotion
	if mm != null and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		pos = mm.position
	if pos == Vector2.INF:
		return
	accept_event()
	var r := _radius()
	var v := (pos - size * 0.5) / (r * 0.8)
	if v.length() > 1.0:
		v = v.normalized()
	var sd := clampi(roundi(v.x * 2.0), -2, 2)
	var sp := clampi(roundi(v.y * 2.0), -2, 2)
	if sd != side or sp != spin:
		side = sd
		spin = sp
		changed.emit(spin, side)
		queue_redraw()
		if on_values.is_valid():
			on_values.call(spin, side)


func _draw() -> void:
	var c := size * 0.5
	var r := _radius()
	var tex := MenuStyle.ui_tex("balle_effet")
	if tex != null and r > 18.0:
		_draw_3d(c, r, tex)
		return
	# Balle : ombre, dégradé simple, alvéoles
	draw_circle(c + Vector2(4, 6), r, Color(0, 0, 0, 0.35))
	draw_circle(c, r, Color("#e9ecef"))
	draw_circle(c + Vector2(-r * 0.12, -r * 0.12), r * 0.86, Color("#f7f8f9"))
	draw_circle(c + Vector2(-r * 0.3, -r * 0.32), r * 0.3, Color(1, 1, 1, 0.9))
	for i in (5 if r > 60.0 else 0):
		for j in 5:
			var p := c + Vector2(i - 2, j - 2) * r * 0.4
			if (p - c).length() < r * 0.9:
				draw_circle(p, 3.0, Color(0.6, 0.63, 0.67, 0.55))
	draw_arc(c, r, 0.0, TAU, 48, Color(0.45, 0.48, 0.52), 2.0, true)
	# Repères : centre, axes
	draw_line(c - Vector2(r * 0.85, 0), c + Vector2(r * 0.85, 0), Color(0.4, 0.43, 0.47, 0.35), 1.5)
	draw_line(c - Vector2(0, r * 0.85), c + Vector2(0, r * 0.85), Color(0.4, 0.43, 0.47, 0.35), 1.5)
	# Le point d'impact choisi
	var dot := c + Vector2(side, spin) * 0.5 * r * 0.8
	var dr := maxf(5.0, r * 0.12)
	draw_circle(dot + Vector2(1, 2), dr + 1.0, Color(0, 0, 0, 0.3))
	draw_circle(dot, dr, DOT)
	draw_circle(dot, dr * 0.35, Color.WHITE)


## La balle rendue dans Blender (alvéoles, reflets), avec la grille des 5 × 5 points d'impact,
## une flèche qui montre le sens de rotation, et le point choisi.
func _draw_3d(c: Vector2, r: float, tex: Texture2D) -> void:
	draw_circle(c + Vector2(6, 10), r * 0.98, Color(0, 0, 0, 0.35))
	draw_texture_rect(tex, Rect2(c - Vector2(r, r) * 1.03, Vector2(r, r) * 2.06), false)
	# Repères : axes et points de la grille
	var ax := Color(0.25, 0.32, 0.45, 0.35)
	draw_line(c - Vector2(r * 0.86, 0), c + Vector2(r * 0.86, 0), ax, 2.0, true)
	draw_line(c - Vector2(0, r * 0.86), c + Vector2(0, r * 0.86), ax, 2.0, true)
	draw_arc(c, r * 0.8, 0.0, TAU, 64, Color(0.25, 0.32, 0.45, 0.25), 2.0, true)
	for i in (5 if r > 60.0 else 0):
		for j in 5:
			var p := c + Vector2(i - 2, j - 2) * 0.5 * r * 0.8
			if (p - c).length() <= r * 0.82:
				draw_circle(p, maxf(3.0, r * 0.022), Color(0.25, 0.32, 0.45, 0.45))
	var dot := c + (Vector2(side, spin) * 0.5).limit_length(1.0) * r * 0.8
	# Flèche de rotation : du centre vers le point (le bâton frappe là, la balle tourne dans l'autre sens)
	if (side != 0 or spin != 0) and r > 60.0:
		var d := (dot - c).normalized()
		var a0 := atan2(d.y, d.x)
		var col := Color("#2f7ff5")
		var rr := r * 1.12
		var sweep := 0.9
		var sgn := 1.0
		draw_arc(c, rr, a0 - sweep * sgn, a0 + sweep * sgn, 32, col, maxf(5.0, r * 0.045), true)
		var tip := c + Vector2(cos(a0 - sweep), sin(a0 - sweep)) * rr
		var tan := Vector2(sin(a0 - sweep), -cos(a0 - sweep))
		var nrm := (tip - c).normalized()
		var hs := maxf(12.0, r * 0.1)
		draw_colored_polygon(PackedVector2Array([tip + tan * hs * 1.4, tip + nrm * hs * 0.8, tip - nrm * hs * 0.8]), col)
	var dr := maxf(7.0, r * 0.11)
	if r <= 60.0:
		dr = maxf(5.0, r * 0.16)
	draw_circle(dot, dr * 1.9, Color(DOT, 0.22))
	draw_circle(dot + Vector2(1, 3), dr + 2.0, Color(0, 0, 0, 0.35))
	draw_circle(dot, dr + 2.0, Color.WHITE)
	draw_circle(dot, dr, DOT)
	draw_circle(dot - Vector2(dr, dr) * 0.3, dr * 0.32, Color(1, 1, 1, 0.8))


## Effets tout faits (nom, rétro, côté), pour ne pas avoir à viser le point sur la balle.
const PRESETS := [["Aucun", 0, 0], ["Rétro", 2, 0], ["Coulé", -2, 0], ["Draw", 0, -2], ["Fade", 0, 2], ["Rétro + fade", 1, 1]]


## Résumé court (sous la petite balle) : « Rétro 2 », « Draw 1 », « Coulé 1 · fade 2 »...
static func short(p_spin: int, p_side: int) -> String:
	var parts: Array[String] = []
	if p_spin > 0:
		parts.append("Rétro %d" % p_spin)
	elif p_spin < 0:
		parts.append("Coulé %d" % -p_spin)
	if p_side < 0:
		parts.append("Draw %d" % -p_side)
	elif p_side > 0:
		parts.append("Fade %d" % p_side)
	return " · ".join(parts) if not parts.is_empty() else "Aucun"


## Texte qui décrit le réglage, pour l'afficher à côté de la balle.
static func describe(p_spin: int, p_side: int) -> String:
	var a := "Effet normal"
	if p_spin > 0:
		a = "Rétro +%d" % p_spin
	elif p_spin < 0:
		a = "Coulé %d" % -p_spin
	var b := "droit"
	if p_side < 0:
		b = "draw %d" % -p_side
	elif p_side > 0:
		b = "fade %d" % p_side
	return "%s · %s" % [a, b]
