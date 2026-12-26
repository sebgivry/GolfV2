class_name WindDial
extends Control
## Le vent, comme dans les jeux de golf récents : un cadran rond en haut à droite.
## La flèche est tournée par rapport à ta visée (vers le haut = le vent pousse vers ta cible,
## vers le bas = il souffle de face). La force est écrite au centre, en km/h.

const INK := Color("#ffffff")
const DIM := Color("#b9d2ff")

var speed_kmh := 0.0
var rel := 0.0 ## direction du vent par rapport à la visée (rad), 0 = vers la cible


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(150, 150)


func set_wind(wx: float, wy: float, aim: float) -> void:
	speed_kmh = Vector2(wx, wy).length() * 3.6
	rel = wrapf(atan2(wy, wx) - aim, -PI, PI)
	queue_redraw()


## Couleur selon la force : calme (blanc), modéré (jaune), fort (orange).
static func strength_color(kmh: float) -> Color:
	if kmh < 10.0:
		return Color("#e6efff")
	if kmh < 20.0:
		return Color("#ffc935")
	return Color("#ff8a5c")


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 3.0
	var disc := MenuStyle.ui_tex("rond_verre")
	if disc != null: # disque en relief (image Blender)
		draw_texture_rect(disc, Rect2(c - Vector2(r, r) * 1.2, Vector2(r, r) * 2.4), false, Color(1, 1, 1, 0.94))
	else:
		draw_circle(c + Vector2(0, 3), r, Color(0, 0, 0, 0.25))
		draw_circle(c, r, Color(0.03, 0.07, 0.16, 0.72))
		draw_arc(c, r, 0.0, TAU, 64, Color(1, 1, 1, 0.28), 2.0, true)
	# Repères : la cible en haut (petit triangle)
	var top := c + Vector2(0, -r + 4)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-7, 0), top + Vector2(7, 0), top + Vector2(0, 9)]), Color(1, 1, 1, 0.5))
	var col := strength_color(speed_kmh)
	var font := MenuStyle.font("titre")
	if speed_kmh >= 1.0:
		# Flèche : 0 = vers la cible = vers le haut de l'écran ; + = vers la droite
		var dir := Vector2(sin(rel), -cos(rel))
		var tip := c + dir * (r - 12.0)
		var tail := c - dir * (r - 16.0)
		var side := Vector2(-dir.y, dir.x)
		draw_line(tail, tip - dir * 14.0, Color(col, 0.9), 7.0, true)
		draw_colored_polygon(PackedVector2Array([tip, tip - dir * 26.0 + side * 15.0, tip - dir * 26.0 - side * 15.0]), col)
		var txt := "%d" % roundi(speed_kmh)
		draw_circle(c, r * 0.42, Color(0.03, 0.07, 0.16, 0.92))
		draw_string(font, c + Vector2(-r, 12), txt, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 42, INK)
		draw_string(MenuStyle.font("gras"), c + Vector2(-r, 32), "km/h", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 16, DIM)
	else:
		draw_string(font, c + Vector2(-r, 10), "Calme", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 26, INK)
