class_name AimMarks
extends Control
## Repères de visée dessinés par-dessus la vue 3D (purement visuels), comme dans les grands jeux de golf :
## une flèche blanche qui pointe vers le bas sur le point visé, et un drapeau rouge visible de loin,
## planté sur le trou, avec sa distance. Dessinés à la pleine résolution de l'écran, ils gardent la même
## taille à toute distance et ne passent ni derrière les arbres ni dans la brume.

const POLE := 170.0 ## hauteur du drapeau lointain (unités de l'interface) : dépasse toujours la flèche
const FLAG := Vector2(66, 44)
const PIN_M := 2.2 ## hauteur du vrai drapeau (Props.make_pin)
const INK := Color(0.04, 0.09, 0.16, 0.9)
const RED := Color("#e8382f")
const WATER := Color("#ff8a3c") ## alerte : la balle peut finir dans l'eau

var world: GolfWorld
var view: SubViewportContainer
var _state := []
var _pill := StyleBoxFlat.new()
var _alert := StyleBoxFlat.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.bg_color = INK
	_pill.set_corner_radius_all(21)
	_alert.bg_color = WATER
	_alert.set_corner_radius_all(23)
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
		s.append(world.aim_water)
		var roll := PackedVector2Array()
		if world.aim_shown:
			for p in world.roll_points:
				var q: Variant = _to_screen(p)
				if q == null:
					roll.clear()
					break
				roll.append(q)
		s.append(roll)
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
		_draw_roll(_state[6], _state[5] != LandingPreview.Water.NONE)
		_draw_arrow(_state[3], _state[4], _state[5])


## Le roulement prévu, du point de chute au point d'arrêt : un trait et un point au bout (orange s'il y a de l'eau).
func _draw_roll(pts: PackedVector2Array, wet: bool) -> void:
	if pts.size() < 2:
		return
	var c := WATER if wet else Color.WHITE
	var end := pts[pts.size() - 1]
	if pts[0].distance_to(end) > 5.0:
		draw_polyline(pts, INK, 12.0, true)
		draw_polyline(pts, c, 6.0, true)
	draw_circle(end, 12.0, INK, true, -1.0, true)
	draw_circle(end, 8.0, c, true, -1.0, true)


## real_h : hauteur à l'écran du vrai drapeau. De près, il se voit bien : on ne garde que la distance au-dessus.
func _draw_flag(foot: Vector2, real_h: float, text: String) -> void:
	var near := real_h >= POLE * 0.5
	var top := foot - Vector2(0, real_h if near else POLE)
	if not near:
		var cloth := PackedVector2Array([top, top + Vector2(FLAG.x, FLAG.y * 0.5), top + Vector2(0, FLAG.y)])
		draw_line(foot, top, INK, 11.0, true)
		draw_polyline(cloth, INK, 8.0, true)
		draw_circle(foot, 6.5, INK, true, -1.0, true)
		draw_colored_polygon(cloth, RED)
		draw_line(foot, top, Color.WHITE, 5.0, true)
	_draw_text(top - Vector2(0, 16), text, 44)


func _draw_arrow(tip: Vector2, text: String, water: int) -> void:
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(-27, -30), Vector2(-11, -30), Vector2(-11, -58),
		Vector2(11, -58), Vector2(11, -30), Vector2(27, -30)])
	for i in pts.size():
		pts[i] += tip
	var edge := pts.duplicate()
	edge.append_array([pts[0], pts[1]])
	draw_polyline(edge, INK, 9.0, true)
	draw_colored_polygon(pts, Color.WHITE)
	if text != "":
		# Distance dans une pastille : elle reste lisible devant le mât quand on vise droit au drapeau
		var w := MenuStyle.font("gras").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x + 28.0
		draw_style_box(_pill, Rect2(tip + Vector2(-w * 0.5, -110), Vector2(w, 42)))
		_draw_text(tip - Vector2(0, 78), text, 32, 0)
	if water != LandingPreview.Water.NONE:
		var t := "Eau à l'arrivée" if water == LandingPreview.Water.IN else "Eau tout près"
		var ww := MenuStyle.font("gras").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 34.0
		var y := -110.0 if text != "" else -62.0
		draw_style_box(_alert, Rect2(tip + Vector2(-ww * 0.5, y - 52.0), Vector2(ww, 46)))
		var f := MenuStyle.font("gras")
		draw_string(f, tip + Vector2(-ww * 0.5 + 17.0, y - 17.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("#2a1200"))


## Texte centré, base posée sur p.
func _draw_text(p: Vector2, text: String, px: int, outline := 10) -> void:
	var f := MenuStyle.font("gras")
	var o := p - Vector2(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0)
	if outline > 0:
		draw_string_outline(f, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, INK)
	draw_string(f, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
