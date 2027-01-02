class_name GreenMap
extends Control
## Carte du green vue du dessus, avec les pentes en couleurs (bleu = bas, rouge = haut), affichée pendant qu'on putte :
## la vue 3D derrière la balle reste à l'écran (demande du 2 janv.). Orientée comme le joueur : la balle en bas, le trou
## en haut. Elle montre le relief, la balle et la visée ; ni la ligne à prendre ni la force : lire le green fait partie
## du jeu. Purement visuel. La toucher ouvre la grande vue du dessus (tapped).

signal tapped

const EDGE_PX := 4 ## points par mètre pour le bord du green
const MIN_SPAN := 0.10 ## écart de hauteur minimal entre le bleu et le rouge (m) : un green plat reste uni

var _green: Green
var _mat := ShaderMaterial.new()
var _marks := Control.new()
var _ball := Vector2.ZERO
var _from := Vector2.ZERO ## la balle au départ du putt : le cadre ne bouge pas pendant qu'elle roule
var _hole := Vector2.ZERO
var _aim := 0.0
var _moving := false
var _up := Vector2.UP
var _center := Vector2.ZERO
var _scale := 50.0


func _init() -> void:
	_mat.shader = preload("res://game/green_map.gdshader")
	clip_contents = true
	var bg := ColorRect.new()
	bg.material = _mat
	for c: Control in [bg, _marks]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_marks.draw.connect(_draw_marks)
	resized.connect(_reframe)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		tapped.emit()


## Nouveau green. heights : l'image des altitudes déjà calculée pour la vue du dessus (GolfWorld._slope_maps).
func set_green(g: Green, heights: Image) -> void:
	_green = g
	var w := int(ceilf(g.w))
	var h := int(ceilf(g.h))
	var e := PackedFloat32Array()
	e.resize(w * h * EDGE_PX * EDGE_PX)
	for j in h * EDGE_PX:
		for i in w * EDGE_PX:
			e[j * w * EDGE_PX + i] = g.edge((i + 0.5) / EDGE_PX, (j + 0.5) / EDGE_PX)
	var img := Image.create_from_data(w * EDGE_PX, h * EDGE_PX, false, Image.FORMAT_RF, e.to_byte_array())
	img.convert(Image.FORMAT_RH)
	_mat.set_shader_parameter("edges", ImageTexture.create_from_image(img))
	_mat.set_shader_parameter("heights", ImageTexture.create_from_image(heights))
	_mat.set_shader_parameter("green_size", Vector2(w, h))
	_from = Vector2.INF


## Balle, trou (m, repère du green) et visée (rad).
func set_state(ball: Vector2, hole: Vector2, aim: float, moving: bool) -> void:
	if ball == _ball and hole == _hole and aim == _aim and moving == _moving and _from != Vector2.INF:
		return
	_ball = ball
	_aim = aim
	_moving = moving
	if hole != _hole or _from == Vector2.INF or (not moving and ball != _from):
		_hole = hole
		_from = ball
		_reframe()
	_marks.queue_redraw()


func _reframe() -> void:
	if _green == null or _from == Vector2.INF or size.x < 40.0 or size.y < 40.0:
		return
	var far := _from.distance_to(_hole)
	_up = (_hole - _from) / far if far > 0.05 else Vector2.UP
	_center = (_from + _hole) * 0.5
	_scale = (size.y - 96.0) / maxf(far, 2.5)
	# Les couleurs s'étalent sur ce qu'on voit du green
	var lo := INF
	var hi := -INF
	for j in 17:
		for i in 17:
			var p := _to_green(Vector2(size.x * i / 16.0, size.y * j / 16.0))
			if _green.on_green(p.x, p.y):
				var h := _green.height(p.x, p.y)
				lo = minf(lo, h)
				hi = maxf(hi, h)
	if lo == INF:
		lo = 0.0
		hi = 0.0
	var span := maxf(hi - lo, MIN_SPAN)
	_mat.set_shader_parameter("lo", (lo + hi - span) * 0.5)
	_mat.set_shader_parameter("span", span)
	_mat.set_shader_parameter("center", _center)
	_mat.set_shader_parameter("up", _up)
	_mat.set_shader_parameter("scale", _scale)
	_mat.set_shader_parameter("px", size)
	_marks.queue_redraw()


func _to_green(p: Vector2) -> Vector2:
	var d := (p - size * 0.5) / _scale
	return _center + Vector2(-_up.y, _up.x) * d.x - _up * d.y


func _to_px(p: Vector2) -> Vector2:
	var d := p - _center
	return size * 0.5 + Vector2(d.dot(Vector2(-_up.y, _up.x)), -d.dot(_up)) * _scale


func _draw_marks() -> void:
	if _green == null or _from == Vector2.INF:
		return
	var b := _to_px(_ball)
	var h := _to_px(_hole)
	if not _moving:
		var e := _to_px(_ball + Vector2.from_angle(_aim) * _ball.distance_to(_hole))
		_marks.draw_line(b, e, Color(0, 0, 0, 0.4), 7.0, true)
		_marks.draw_line(b, e, Color.WHITE, 3.5, true)
	_marks.draw_circle(h, 9.0, Color.WHITE, true, -1.0, true)
	_marks.draw_circle(h, 6.5, Color(0.05, 0.05, 0.05), true, -1.0, true)
	_marks.draw_line(h, h + Vector2(0, -36), Color.WHITE, 4.0, true)
	_marks.draw_colored_polygon(PackedVector2Array([h + Vector2(1, -36), h + Vector2(24, -28), h + Vector2(1, -20)]), Color("#e8382f"))
	_marks.draw_circle(b, 12.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	_marks.draw_circle(b, 9.5, Color.WHITE, true, -1.0, true)
	# Légende : bas et haut
	var f := MenuStyle.font("gras")
	var y := size.y - 20.0
	_marks.draw_rect(Rect2(14, y - 23, 156, 32), Color(MenuStyle.NIGHT, 0.62))
	_marks.draw_circle(Vector2(30, y - 7), 7.0, Color8(42, 91, 215), true, -1.0, true)
	_marks.draw_string(f, Vector2(42, y), "bas", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)
	_marks.draw_circle(Vector2(100, y - 7), 7.0, Color8(224, 57, 62), true, -1.0, true)
	_marks.draw_string(f, Vector2(112, y), "haut", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)
	var c := Vector2(size.x - 28.0, size.y - 28.0)
	_marks.draw_circle(c, 20.0, Color(MenuStyle.NIGHT, 0.62), true, -1.0, true)
	_marks.draw_texture_rect(MenuStyle.icon_tex("agrandir"), Rect2(c - Vector2(11, 11), Vector2(22, 22)), false, Color.WHITE)
