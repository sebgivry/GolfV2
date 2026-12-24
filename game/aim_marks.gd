class_name AimMarks
extends Control
## Repères de visée dessinés par-dessus la vue 3D (purement visuels), comme dans les grands jeux de golf :
## une flèche blanche qui pointe vers le bas sur le point visé, et un drapeau rouge visible de loin,
## planté sur le trou, avec sa distance. Dessinés à la pleine résolution de l'écran, ils gardent la même
## taille à toute distance et ne passent ni derrière les arbres ni dans la brume.

const POLE := 156.0 ## hauteur du drapeau lointain (unités de l'interface) : dépasse toujours la flèche
const FLAG := Vector2(66, 44)
const PIN_M := 2.2 ## hauteur du vrai drapeau (Props.make_pin)
const INK := Color(0.04, 0.09, 0.16, 0.9)
const RED := Color("#e8382f")

var world: GolfWorld
var view: SubViewportContainer
var _state := []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 10 # après le monde : la caméra est déjà à sa place pour cette image


func _process(_delta: float) -> void:
	var s := []
	if world != null and world.camera != null:
		if world.pin_shown:
			var foot: Variant = _to_screen(world.pin_point)
			var top: Variant = _to_screen(world.pin_point + Vector3(0, PIN_M, 0))
			if foot != null and top != null:
				s.append_array([foot, maxf(foot.y - top.y, 0.0), world.pin_text])
			else:
				s.append_array([null, 0.0, ""])
		else:
			s.append_array([null, 0.0, ""])
		s.append(_to_screen(world.aim_point) if world.aim_shown else null)
		s.append(world.aim_text)
	if s != _state:
		_state = s
		queue_redraw()


## Point 3D -> point de l'interface (null si le point est derrière la caméra).
func _to_screen(p: Vector3) -> Variant:
	var cam := world.camera
	if cam.is_position_behind(p):
		return null
	var px := cam.unproject_position(p) / Vector2(view.get_child(0).size) * view.size
	return view.get_transform() * px


func _draw() -> void:
	if _state.is_empty():
		return
	if _state[0] != null:
		_draw_flag(_state[0], _state[1], _state[2])
	if _state[3] != null:
		_draw_arrow(_state[3], _state[4])


## real_h : hauteur à l'écran du vrai drapeau. De près, il se voit bien : le repère s'efface en douceur et
## seule la distance reste au-dessus.
func _draw_flag(foot: Vector2, real_h: float, text: String) -> void:
	var near := smoothstep(POLE * 0.5, POLE * 0.85, real_h)
	var h := lerpf(POLE, maxf(real_h, POLE * 0.5), near)
	var top := foot - Vector2(0, h)
	var a := 1.0 - near
	if a > 0.0:
		var ink := Color(INK, INK.a * a)
		var cloth := PackedVector2Array([top, top + Vector2(FLAG.x, FLAG.y * 0.5), top + Vector2(0, FLAG.y)])
		draw_line(foot, top, ink, 11.0, true)
		draw_polyline(PackedVector2Array([cloth[0], cloth[1], cloth[2]]), ink, 8.0, true)
		draw_circle(foot, 6.5, ink, true, -1.0, true)
		draw_colored_polygon(cloth, Color(RED, a))
		draw_line(foot, top, Color(1, 1, 1, a), 5.0, true)
	_draw_text(top - Vector2(0, 16), text, 44)


func _draw_arrow(tip: Vector2, text: String) -> void:
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(-27, -30), Vector2(-11, -30), Vector2(-11, -58),
		Vector2(11, -58), Vector2(11, -30), Vector2(27, -30)])
	for i in pts.size():
		pts[i] += tip
	var edge := pts.duplicate()
	edge.append_array([pts[0], pts[1]])
	draw_polyline(edge, INK, 9.0, true)
	draw_colored_polygon(pts, Color.WHITE)
	if text != "":
		_draw_text(tip - Vector2(0, 70), text, 32)


## Texte centré, base posée sur p.
func _draw_text(p: Vector2, text: String, px: int) -> void:
	var f := MenuStyle.font("gras")
	var o := p - Vector2(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0)
	draw_string_outline(f, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 10, INK)
	draw_string(f, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
