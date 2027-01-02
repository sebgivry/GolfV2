class_name AimMarks
extends Control
## Repères de visée dessinés par-dessus la vue 3D (purement visuels), comme dans les grands jeux de golf :
## un drapeau rouge visible de loin, planté sur le trou, avec sa distance au-dessus, et le point visé en jaune, SOUS
## son point de chute (flèche vers le haut, distance en dessous). L'un au-dessus, l'autre en dessous : ils ne se
## cachent jamais, même quand on vise droit au drapeau (vidéo du 26 déc.). Dessinés à la pleine résolution de l'écran, ils gardent la même
## taille à toute distance et ne passent ni derrière les arbres ni dans la brume.

const POLE := 170.0 ## hauteur du drapeau lointain (unités de l'interface) : dépasse toujours la flèche
const FLAG := Vector2(66, 44)
const PIN_M := 2.2 ## hauteur du vrai drapeau (Props.make_pin)
const INK := Color(0.035, 0.07, 0.078, 0.88)
const RED := Color("#e8382f")
const AIM := Color("#ffd23a") ## le point visé, comme sur la mini-carte
const WATER := Color("#ff8a3c") ## alerte : la balle peut finir dans l'eau

var world: GolfWorld
var view: SubViewportContainer
var ui: GameUI ## pour garder le drapeau lisible sous le bandeau, les boutons, le compteur et la mini-carte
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
		var ring := PackedVector2Array()
		for p in world.cup_mark:
			var q: Variant = _to_screen(p)
			if q == null:
				ring.clear()
				break
			ring.append(q)
		s.append(ring)
		s.append(_label_top())
		s.append(_map_line())
		_fade_minimap(s)
	if s != _state:
		_state = s
		queue_redraw()


## Carte plein écran : balle, point visé et trou à l'écran (vide ailleurs).
func _map_line() -> PackedVector2Array:
	var out := PackedVector2Array()
	if ui == null or not ui.map_screen.visible or not world.aim_shown:
		return out
	for p in [world.ball.position, world.aim_point, world.pin_point]:
		var q: Variant = _to_screen(p)
		if q == null:
			return PackedVector2Array()
		out.append(q)
	return out


## La ligne du coup, sous le drapeau et les distances : elle ne barre jamais un chiffre.
func _draw_map_line(l: PackedVector2Array) -> void:
	draw_line(l[0], l[1], Color(0, 0, 0, 0.45), 11.0, true)
	draw_line(l[0], l[1], AIM, 6.0, true)
	if l[1].distance_to(l[2]) > 30.0:
		draw_dashed_line(l[1], l[2], Color(1, 1, 1, 0.85), 4.0, 18.0, true, true)
	draw_circle(l[0], 15.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(l[0], 11.0, Color.WHITE, true, -1.0, true)


## Bas du bandeau et des textes du haut : la distance du drapeau ne s'écrit jamais dessous.
func _label_top() -> float:
	if ui == null or (Landscape.on and not ui.map_screen.visible): # à l'horizontale, ces textes sont dans le coin gauche, loin du drapeau
		return 0.0
	if ui.map_screen.visible:
		return ui.map_screen.top_bar.get_global_rect().end.y
	var c: Control = ui.fps_label if ui.fps_label.is_visible_in_tree() else (ui.b_view if ui.b_view.is_visible_in_tree() else ui.b_hole)
	return c.get_global_rect().end.y if c.is_visible_in_tree() else 0.0


## La mini-carte s'efface quand le drapeau passe derrière elle.
func _fade_minimap(s: Array) -> void:
	if ui == null:
		return
	var hit := false
	if s[0] != null and ui.minimap.is_visible_in_tree():
		var r := Rect2(s[0] - Vector2(20, POLE), Vector2(FLAG.x + 20, POLE)).abs()
		hit = r.intersects(ui.minimap.get_global_rect().grow(10))
	ui.minimap.modulate.a = 0.25 if hit else 1.0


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
	if _state[8].size() == 3:
		_draw_map_line(_state[8])
	if _state[6].size() > 2:
		draw_polyline(_state[6], Color(1, 1, 1, 0.9), 3.0, true) # le trou, sans son drapeau, se voyait mal de loin
	if _state[0] != null:
		_draw_flag(_state[0], _state[1], _state[2], _state[7])
	if _state[3] != null:
		_draw_arrow(_state[3], _state[4], _state[5])


## real_h : hauteur à l'écran du vrai drapeau. De près, il se voit bien : on ne garde que la distance au-dessus.
func _draw_flag(foot: Vector2, real_h: float, text: String, haut: float) -> void:
	var near := real_h >= POLE * 0.5
	var top := foot - Vector2(0, real_h if near else POLE)
	if not near:
		var cloth := PackedVector2Array([top, top + Vector2(FLAG.x, FLAG.y * 0.5), top + Vector2(0, FLAG.y)])
		draw_line(foot, top, INK, 11.0, true)
		draw_polyline(cloth, INK, 8.0, true)
		draw_circle(foot, 6.5, INK, true, -1.0, true)
		draw_colored_polygon(cloth, RED)
		draw_line(foot, top, Color.WHITE, 5.0, true)
	if top.y - 60.0 >= haut:
		_draw_text(top - Vector2(0, 16), text, 44)
	else: # pas de place au-dessus : à droite du drapeau, sous les textes du haut
		_draw_text(Vector2(top.x + (0.0 if near else FLAG.x) + 72.0, clampf(top.y + 38.0, haut + 46.0, maxf(foot.y, haut + 46.0))), text, 44)


func _draw_arrow(tip: Vector2, text: String, water: int) -> void:
	var wet := water != LandingPreview.Water.NONE
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(30, 34), Vector2(12, 34), Vector2(12, 58),
		Vector2(-12, 58), Vector2(-12, 34), Vector2(-30, 34)])
	for i in pts.size():
		pts[i] += tip + Vector2(0, 10)
	var edge := pts.duplicate()
	edge.append_array([pts[0], pts[1]])
	draw_polyline(edge, INK, 10.0, true)
	draw_colored_polygon(pts, WATER if wet else AIM)
	var y := 78.0
	if text != "":
		y += _draw_pill(tip + Vector2(0, y), text, 38, _pill, AIM) + 6.0
	if wet:
		_draw_pill(tip + Vector2(0, y), "Eau à l'arrivée" if water == LandingPreview.Water.IN else "Eau tout près", 34, _alert, Color("#2a1200"))


## Pastille centrée sous le point p; renvoie sa hauteur.
func _draw_pill(p: Vector2, text: String, px: int, box: StyleBox, col: Color) -> float:
	var f := MenuStyle.font("gras")
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var h := px * 1.32
	draw_style_box(box, Rect2(p - Vector2(w * 0.5 + 18.0, 0), Vector2(w + 36.0, h)))
	draw_string(f, p + Vector2(-w * 0.5, h * 0.5 + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return h


## Texte centré, base posée sur p.
func _draw_text(p: Vector2, text: String, px: int, outline := 10) -> void:
	var f := MenuStyle.font("gras")
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var o := Vector2(p.x - tw * 0.5, p.y)
	if p.x > 0.0 and p.x < size.x: # drapeau tout au bord : sa distance reste lisible
		o.x = clampf(o.x, 14.0, maxf(size.x - tw - 14.0, 14.0))
	if outline > 0:
		draw_string_outline(f, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, INK)
	draw_string(f, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
