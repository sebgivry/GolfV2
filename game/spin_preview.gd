class_name SpinPreview
extends Control
## Aperçu de l'effet choisi, à côté de la balle : la courbe vue du dessus (draw, fade) et le
## roulement vu de côté (rétro, coulé). Dessin indicatif seulement : la physique ne change pas.

var spin := 0
var side := 0


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(300, 380)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(p_spin: int, p_side: int) -> void:
	spin = p_spin
	side = p_side
	queue_redraw()


func _box(r: Rect2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.03, 0.09, 0.45)
	sb.set_corner_radius_all(22)
	sb.border_color = Color(1, 1, 1, 0.1)
	sb.set_border_width_all(2)
	draw_style_box(sb, r)


func _draw() -> void:
	var w := size.x
	var hh := (size.y - 66.0) * 0.5
	var font := MenuStyle.font("gras")
	var gold := Color("#ffc935")
	var path_col := Color.WHITE
	# --- Vue du dessus : la courbe
	var r1 := Rect2(0, 0, w, hh)
	_box(r1)
	draw_string(font, Vector2(16, 30), "VUE DU DESSUS", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.6))
	var x0 := w * 0.5
	var yb := hh - 22.0
	var yt := 52.0
	# ligne de visée
	var y := yt
	while y < yb:
		draw_line(Vector2(x0, y), Vector2(x0, minf(y + 10.0, yb)), Color(1, 1, 1, 0.3), 2.0)
		y += 18.0
	draw_circle(Vector2(x0, yt - 6), 6.0, Color(1, 1, 1, 0.5))
	var bend := float(side) * w * 0.11 # fade : vers la droite
	var pts := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var off := bend * (t * t * 1.6 - t * 0.6) # part un peu à l'opposé, puis tourne
		pts.append(Vector2(x0 + off, lerpf(yb, yt, t)))
	draw_polyline(pts, Color(0, 0, 0, 0.35), 9.0, true)
	draw_polyline(pts, gold if side != 0 else path_col, 5.0, true)
	draw_circle(pts[pts.size() - 1], 9.0, Color.WHITE)
	var curve := "droite" if side == 0 else ("draw %d · courbe à gauche" % -side if side < 0 else "fade %d · courbe à droite" % side)
	_caption(Vector2(0, r1.end.y + 0), w, "Trajectoire : " + curve)
	# --- Vue de côté : vol, rebond et roulement
	var top2 := hh + 36.0
	var r2 := Rect2(0, top2, w, hh)
	_box(r2)
	draw_string(font, Vector2(16, top2 + 30), "VUE DE CÔTÉ", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.6))
	var gy := r2.end.y - 26.0
	draw_line(Vector2(14, gy), Vector2(w - 14, gy), Color("#5dbb4a"), 5.0)
	var xs := 26.0
	var land := w * (0.55 if spin <= 0 else 0.62)
	var apex := gy - r2.size.y * (0.5 + 0.08 * maxf(spin, 0))
	var arc := PackedVector2Array()
	for i in 21:
		var t := i / 20.0
		var x := lerpf(xs, land, t)
		var yy := gy - 4.0 * t * (1.0 - t) * (gy - apex) * (1.0 + 0.25 * t)
		arc.append(Vector2(x, minf(yy, gy)))
	draw_polyline(arc, Color(0, 0, 0, 0.35), 8.0, true)
	draw_polyline(arc, path_col, 4.0, true)
	# Après l'atterrissage : rétro = s'arrête ou revient, coulé = roule loin
	var roll := w * (0.1 - 0.05 * spin) if spin <= 0 else -w * 0.035 * (spin - 1)
	var bx := land + w * 0.07
	var hop := PackedVector2Array()
	for i in 11:
		var t := i / 10.0
		hop.append(Vector2(lerpf(land, bx, t), gy - 4.0 * t * (1.0 - t) * 18.0))
	draw_polyline(hop, path_col, 3.0, true)
	var end_x := clampf(bx + roll, 30.0, w - 24.0)
	var col := gold if spin != 0 else path_col
	draw_line(Vector2(bx, gy - 6), Vector2(end_x, gy - 6), col, 4.0)
	if absf(end_x - bx) > 8.0:
		var dirx := signf(end_x - bx)
		draw_colored_polygon(PackedVector2Array([Vector2(end_x + dirx * 12, gy - 6), Vector2(end_x, gy - 14), Vector2(end_x, gy + 2)]), col)
	draw_circle(Vector2(end_x, gy - 9), 8.0, Color.WHITE)
	var rl := "normal"
	if spin > 0:
		rl = "rétro %d · s'arrête vite%s" % [spin, ", revient" if spin >= 2 else ""]
	elif spin < 0:
		rl = "coulé %d · roule plus loin" % -spin
	_caption(Vector2(0, r2.end.y), w, "Roulement : " + rl)


func _caption(at: Vector2, w: float, text: String) -> void:
	draw_string(MenuStyle.font("demi"), at + Vector2(0, 26), text, HORIZONTAL_ALIGNMENT_CENTER, w, 21, Color(1, 1, 1, 0.85))
