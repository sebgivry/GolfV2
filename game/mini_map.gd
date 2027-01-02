class_name MiniMap
extends Control
## Mini-carte du trou, en haut à gauche pendant les coups (vidéo du 19 déc. : le ciel prenait la place).
## Le trou est tourné pour que le départ soit en bas et le green en haut. On y voit les surfaces, les arbres,
## la balle, la visée jusqu'à la portée du bâton et le drapeau. Purement visuel : rien n'est modifié.
## La toucher ouvre la vue du dessus (signal tapped).

signal tapped

const COLS := {
	Course.Surface.TEE: Color("#8fdc5e"),
	Course.Surface.FAIRWAY: Color("#74c94b"),
	Course.Surface.ROUGH: Color("#3f9a37"),
	Course.Surface.DEEP_ROUGH: Color("#2c7a2e"),
	Course.Surface.SAND: Color("#f2dfa0"),
	Course.Surface.FRINGE: Color("#8ad866"),
	Course.Surface.GREEN: Color("#a6ec7e"),
	Course.Surface.WATER: Color("#3f95dc"),
}
const PX := 2.0 ## mètres par pixel de l'image (2 m : quelques centièmes de seconde au chargement du trou)
const RADIUS := 30.0
const RATIO := 190.0 / 330.0 ## largeur / hauteur, la même pour la petite et la grande carte
const PAD := 0.0 ## bord intérieur (px)

var big := false ## grande carte du panneau (game/shot_panel.gd) : pas de bouton « agrandir », repères plus gros
var _tex: ImageTexture
var _origin := Vector2.ZERO ## coin de l'image, en mètres (repère tourné)
var _ax := Vector2.UP ## axe départ -> green (repère du trou)
var _side := Vector2.RIGHT
var _span := Vector2.ONE ## taille couverte (m) : largeur, longueur
var _ball := Vector2.ZERO
var _aim := 0.0
var _reach := 0.0
var _wet := false ## de l'eau à l'arrivée
var _hole := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		tapped.emit()


## Nouveau trou : l'image des surfaces est refaite une fois.
func set_course(c: Course) -> void:
	var tee := Vector2(c.tee_x, c.tee_y)
	var grn := Vector2(c.green_cx, c.green_cy)
	_ax = (grn - tee).normalized() if grn.distance_to(tee) > 1.0 else Vector2(0, 1)
	_side = Vector2(-_ax.y, _ax.x) # la droite du joueur qui regarde le green (comme camera_rig.gd)
	var lo := tee.dot(_ax) - 25.0
	var hi := grn.dot(_ax) + 35.0
	# Largeur : la forme de la carte (la longueur décide de l'échelle)
	var sz := size if size.y > 0.0 else custom_minimum_size
	var asp := (sz.x - PAD * 2.0) / maxf(sz.y - PAD * 2.0, 1.0)
	_span = Vector2((hi - lo) * asp, hi - lo)
	var mid := tee.lerp(grn, 0.5).dot(_side)
	_origin = Vector2(mid - _span.x * 0.5, lo)
	var w := maxi(int(_span.x / PX), 8)
	var h := maxi(int(_span.y / PX), 8)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for j in h:
		for i in w:
			var p := _world(Vector2(_origin.x + (i + 0.5) * PX, _origin.y + (h - j - 0.5) * PX))
			img.set_pixel(i, j, COLS.get(c.surface_at(p.x, p.y), Color("#2c7a2e")))
	# Les arbres : des ronds sombres, comme vus d'avion
	var tf := c.trees()
	for k in tf.size():
		var q := _local(Vector2(tf.tx[k], tf.ty[k]))
		var r := maxf(tf.tr[k] / PX, 1.0)
		var ci := Vector2((q.x - _origin.x) / PX, h - (q.y - _origin.y) / PX)
		for dj in range(-ceili(r), ceili(r) + 1):
			for di in range(-ceili(r), ceili(r) + 1):
				var x := int(ci.x) + di
				var y := int(ci.y) + dj
				if x >= 0 and y >= 0 and x < w and y < h and di * di + dj * dj <= r * r:
					img.set_pixel(x, y, Color("#1d5a26").lerp(Color("#2f7a33"), float(dj < 0) * 0.5))
	_tex = ImageTexture.create_from_image(img)
	_hole = Vector2(c.hole_x, c.hole_y)
	queue_redraw()


## Grande carte : le même plan que la petite, sans le recalculer.
func share(m: MiniMap) -> void:
	_tex = m._tex
	_origin = m._origin
	_ax = m._ax
	_side = m._side
	_span = m._span
	_hole = m._hole
	queue_redraw()


## Balle, visée (rad, repère du trou) et distance visée (m) ; wet : de l'eau à l'arrivée (LandingPreview).
func set_state(ball: Vector2, aim: float, reach: float, hole: Vector2, wet := false) -> void:
	if ball == _ball and aim == _aim and reach == _reach and hole == _hole and wet == _wet:
		return
	_ball = ball
	_aim = aim
	_reach = reach
	_hole = hole
	_wet = wet
	queue_redraw()


func _local(p: Vector2) -> Vector2:
	return Vector2(p.dot(_side), p.dot(_ax))


func _world(q: Vector2) -> Vector2:
	return _side * q.x + _ax * q.y


## Point du trou -> pixel du contrôle.
func _to_px(p: Vector2) -> Vector2:
	var q := _local(p)
	var inner := size - Vector2(PAD, PAD) * 2.0
	return Vector2(PAD + (q.x - _origin.x) / _span.x * inner.x, PAD + inner.y - (q.y - _origin.y) / _span.y * inner.y)


func _draw() -> void:
	if _tex == null:
		return
	# Le plan aux coins ronds : un polygone texturé (un masque coûterait une copie de l'écran à la carte graphique)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for c in 4:
		var corner := Vector2(size.x - RADIUS if c in [0, 1] else RADIUS, RADIUS if c in [0, 3] else size.y - RADIUS)
		for n in 9:
			var p := corner + Vector2.from_angle(PI * 0.5 * (c - 1 + n / 8.0)) * RADIUS
			pts.append(p)
			uvs.append(p / size)
	draw_colored_polygon(pts, Color.WHITE, uvs, _tex)
	var k := 1.8 if big else 1.0
	var b := _to_px(_ball)
	var h := _to_px(_hole)
	# Visée : trait jaune jusqu'à la portée du bâton, rond d'arrivée
	if _reach > 1.0:
		var e := _to_px(_ball + Vector2(cos(_aim), sin(_aim)) * _reach)
		draw_line(b, e, Color(0, 0, 0, 0.35), 6.0, true)
		draw_line(b, e, Color("#ffd23a"), 3.5, true)
		draw_arc(e, 7.0, 0.0, TAU, 20, AimMarks.WATER if _wet else Color("#ffd23a"), 3.0, true)
	# Drapeau
	draw_line(h, h + Vector2(0, -26) * k, Color.WHITE, 3.0 * k, true)
	draw_colored_polygon(PackedVector2Array([h + Vector2(1, -26) * k, h + Vector2(17, -21) * k, h + Vector2(1, -16) * k]), Color("#e8382f"))
	draw_circle(h, 3.5, Color(0.05, 0.05, 0.05))
	# Balle
	draw_circle(b, 8.0 * k, Color(0, 0, 0, 0.4))
	draw_circle(b, 6.5 * k, Color.WHITE)
	if big:
		return
	# Coin : « agrandir »
	var c := Vector2(size.x - 28.0, size.y - 28.0)
	draw_circle(c, 20.0, Color(MenuStyle.NIGHT, 0.62), true, -1.0, true)
	draw_texture_rect(MenuStyle.icon_tex("agrandir"), Rect2(c - Vector2(11, 11), Vector2(22, 22)), false, Color.WHITE)
