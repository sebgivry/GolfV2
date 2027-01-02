class_name WindDial
extends Control
## Le vent, en haut à droite : une flèche et sa force.
## La flèche est tournée par rapport à ta visée (vers le haut = le vent pousse vers ta cible,
## vers le bas = il souffle de face). La force est écrite à côté, en km/h.

const INK := Color("#ffffff")
const DIM := MenuStyle.DIM

var _tile := MenuStyle.skin("bouton", "hud")
var speed_kmh := 0.0
var rel := 0.0 ## direction du vent par rapport à la visée (rad), 0 = vers la cible


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(172, 124)


func set_wind(wx: float, wy: float, aim: float) -> void:
	speed_kmh = Vector2(wx, wy).length() * 3.6
	rel = wrapf(atan2(wy, wx) - aim, -PI, PI)
	queue_redraw()


## Couleur selon la force : calme (blanc), modéré (jaune), fort (orange).
static func strength_color(kmh: float) -> Color:
	if kmh < 10.0:
		return Color.WHITE
	if kmh < 20.0:
		return MenuStyle.GOLD
	return Color("#ff8a5c")


func _draw() -> void:
	draw_style_box(_tile, Rect2(Vector2.ZERO, size))
	var font := MenuStyle.font("titre")
	if speed_kmh < 1.0:
		draw_string(font, Vector2(0, size.y * 0.5 + 13), "Calme", HORIZONTAL_ALIGNMENT_CENTER, size.x, 38, INK)
		return
	# À gauche, la flèche seule : vers le haut = vers la cible, vers la droite = la balle dérive à droite
	var col := strength_color(speed_kmh)
	var c := Vector2(54.0, size.y * 0.5)
	var dir := Vector2(sin(rel), -cos(rel))
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([c + dir * 36.0, c - dir * 30.0 + side * 25.0, c - dir * 15.0, c - dir * 30.0 - side * 25.0]), col)
	# À droite, la force
	var x := 92.0
	var w := size.x - x - 14.0
	draw_string(font, Vector2(x, size.y * 0.5 + 14), "%d" % roundi(speed_kmh), HORIZONTAL_ALIGNMENT_CENTER, w, 58, INK)
	draw_string(MenuStyle.font("demi"), Vector2(x, size.y * 0.5 + 42), "km/h", HORIZONTAL_ALIGNMENT_CENTER, w, 22, DIM)
