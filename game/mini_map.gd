class_name MiniMap
extends Control
## Carte du trou, sous trois formes : la petite carte sur le terrain (plein écran et horizontale), la grande du panneau
## pendant le vol (big), et la bande du panneau pendant qu'on règle le coup (wide : la balle à gauche, le drapeau à droite).
## L'image est une photo du vrai trou vu du dessus (GolfWorld.photo_ready) ; d'ici là, un plan peint. On y voit la balle,
## la visée jusqu'à la portée du bâton et le drapeau. Purement visuel. La toucher ouvre la carte plein écran (tapped).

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
var wide := false
var _tex: Texture2D
var _axe := PackedVector2Array() ## ligne du trou, pour cadrer les coudes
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


## Le cadre du trou : tourné, le départ en bas et le green en haut. Le même pour le plan peint et pour la photo.
static func frame(c: Course) -> Dictionary:
	var tee := Vector2(c.tee_x, c.tee_y)
	var grn := Vector2(c.green_cx, c.green_cy)
	var ax := (grn - tee).normalized() if grn.distance_to(tee) > 1.0 else Vector2(0, 1)
	var side := Vector2(-ax.y, ax.x) # la droite du joueur qui regarde le green (comme camera_rig.gd)
	var lo := tee.dot(ax) - 40.0
	var hi := grn.dot(ax) + 70.0
	var span := Vector2((hi - lo) * RATIO, hi - lo)
	return {"ax": ax, "side": side, "span": span, "origin": Vector2(tee.lerp(grn, 0.5).dot(side) - span.x * 0.5, lo)}


func set_photo(tex: Texture2D) -> void:
	_tex = tex
	queue_redraw()


## Nouveau trou : l'image des surfaces est refaite une fois.
func set_course(c: Course) -> void:
	var fr := frame(c)
	_ax = fr.ax
	_side = fr.side
	_span = fr.span
	_origin = fr.origin
	_axe.clear()
	if c.map != null:
		for q in c.map.data.get("axe", []):
			_axe.append(Vector2(q[0], q[1]))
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
	_axe = m._axe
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


## Bande : la balle à gauche, le drapeau à droite, le trou couché. Recalculé avant chaque dessin.
var _wr := Vector2.RIGHT ## direction de la droite de la bande (repère du trou)
var _wc := Vector2.ZERO ## centre (repère du trou)
var _ws := 1.0 ## pixels par mètre


func _frame_wide() -> void:
	_wr = (_hole - _ball).normalized() if _hole.distance_to(_ball) > 1.0 else _ax
	var down := Vector2(-_wr.y, _wr.x)
	var far := _ball.distance_to(_hole)
	var lo := 0.0 # écart du coude de chaque côté de la ligne balle-drapeau
	var hi := 0.0
	for p in _axe:
		var t := (p - _ball).dot(_wr)
		if t > 0.0 and t < far:
			lo = minf(lo, (p - _ball).dot(down))
			hi = maxf(hi, (p - _ball).dot(down))
	_ws = minf((size.x - 170.0) / maxf(far, 45.0), (size.y - 70.0) / maxf(hi - lo + 6.0, 16.0 if far < 70.0 else 26.0))
	_wc = _ball + _wr * far * 0.5 + down * ((lo + hi) * 0.5 - 14.0 / _ws) # le drapeau dépasse vers le haut
	# Près du bord de la photo, la bande glisse vers l'intérieur, tant que la balle et le drapeau restent visibles
	var out := Vector2.ZERO
	for k in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		var q := _local(_from_wide(k)) - _origin
		var d := q.clamp(Vector2.ZERO, _span) - q
		out = Vector2(d.x if absf(d.x) > absf(out.x) else out.x, d.y if absf(d.y) > absf(out.y) else out.y)
	var g := _world(out)
	var spare := Vector2(size.x * 0.5 - 60.0 - far * _ws * 0.5, size.y * 0.5 - 60.0 - absf(lo + hi) * 0.5 * _ws).max(Vector2.ZERO) / _ws
	_wc += _wr * clampf(g.dot(_wr), -spare.x, spare.x) + down * clampf(g.dot(down), -spare.y, spare.y)


## Pixel de la bande -> point du trou.
func _from_wide(px: Vector2) -> Vector2:
	var d := (px - size * 0.5) / _ws
	return _wc + _wr * d.x + Vector2(-_wr.y, _wr.x) * d.y


## La bande ne montre que ce que la photo couvre ; au-delà, un vert sombre uni.
func _draw_wide(pts: PackedVector2Array) -> void:
	draw_colored_polygon(pts, Color("#1c4a22"))
	var photo := PackedVector2Array()
	for k in [Vector2.ZERO, Vector2(_span.x, 0), _span, Vector2(0, _span.y)]:
		photo.append(_to_px(_world(_origin + k)))
	for part in Geometry2D.intersect_polygons(pts, photo):
		var shape := PackedVector2Array() # sans les points confondus, que le moteur refuse
		var uvs := PackedVector2Array()
		for p in part:
			if shape.is_empty() or (p.distance_to(shape[-1]) > 1.0 and p.distance_to(shape[0]) > 1.0):
				shape.append(p)
				uvs.append(_uv(_from_wide(p)))
		if shape.size() >= 3:
			draw_colored_polygon(shape, Color.WHITE, uvs, _tex)


func _uv(p: Vector2) -> Vector2:
	var q := _local(p)
	return Vector2((q.x - _origin.x) / _span.x, 1.0 - (q.y - _origin.y) / _span.y)


## Point du trou -> pixel du contrôle.
func _to_px(p: Vector2) -> Vector2:
	if wide:
		var d := p - _wc
		return size * 0.5 + Vector2(d.dot(_wr), d.dot(Vector2(-_wr.y, _wr.x))) * _ws
	var q := _local(p)
	var inner := size - Vector2(PAD, PAD) * 2.0
	return Vector2(PAD + (q.x - _origin.x) / _span.x * inner.x, PAD + inner.y - (q.y - _origin.y) / _span.y * inner.y)


func _draw() -> void:
	if _tex == null or size.x < RADIUS * 2.0 or size.y < RADIUS * 2.0:
		return
	if wide:
		_frame_wide()
	# Le plan aux coins ronds : un polygone texturé (un masque coûterait une copie de l'écran à la carte graphique)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for c in 4:
		var corner := Vector2(size.x - RADIUS if c in [0, 1] else RADIUS, RADIUS if c in [0, 3] else size.y - RADIUS)
		for n in 9:
			var p := corner + Vector2.from_angle(PI * 0.5 * (c - 1 + n / 8.0)) * RADIUS
			pts.append(p)
			uvs.append(p / size)
	if wide:
		_draw_wide(pts)
	else:
		draw_colored_polygon(pts, Color.WHITE, uvs, _tex)
	var k := 1.8 if big else (1.6 if wide else 1.0)
	var b := _to_px(_ball)
	var h := _to_px(_hole)
	# Visée : trait jaune jusqu'à la portée du bâton, rond d'arrivée
	if _reach > 1.0:
		var e := _to_px(_ball + Vector2(cos(_aim), sin(_aim)) * _reach)
		draw_line(b, e, Color(0, 0, 0, 0.35), 6.0 * k, true)
		draw_line(b, e, Color("#ffd23a"), 3.5 * k, true)
		draw_arc(e, 7.0 * k, 0.0, TAU, 20, AimMarks.WATER if _wet else Color("#ffd23a"), 3.0 * k, true)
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
