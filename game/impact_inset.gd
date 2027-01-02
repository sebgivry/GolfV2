class_name ImpactInset
extends Control
## Encadré dans le coin pendant le vol, comme sur un simulateur :
##   - à gauche, vu du dessus : la cible (en haut), le path du bâton (flèche) et la face;
##   - à droite : où la balle a touché la face du bâton;
##   - en dessous : ton tracé du doigt par-dessus la ligne demandée (vert = bon, rouge = raté).

const BG := Color(0.03, 0.09, 0.06, 0.82)
const INK := Color("#f3efe2")
const PATH_C := Color("#5ec8f2")
const FACE_C := Color("#e8c547")
const BALL := Color.WHITE
const FLIGHT_C := Color("#ffffff")
const GOOD := Color("#5fd16e")

var face_deg := 0.0
var path_deg := 0.0
var strike := 0.0
var strike_v := 0.0
var quality := 1.0 ## fidélité du tracé
var contact := 1.0 ## qualité du contact : point d'impact + tracé (FlightSim.contact)
var expert := false
var line := PackedInt32Array()
var trace := PackedInt32Array()
var tol := 40.0 ## largeur du couloir permis (unités du tracé)
var fault := ""
var report := {} ## bilan du coup (vide pendant le vol)
var spin := {} ## effet du coup (FlightSim.spin_summary), quand la balle s'est arrêtée
var spin_ctl := 0 ## réglage de l'effet choisi (-2 à +2)
var shot_style := 0
var has_content := false ## une analyse de coup est prête (bouton « Détails » de la carte)
static var details_open := false ## le joueur veut voir l'analyse à chaque coup (garde son choix)
var report_title := ""
var club := 7 ## bâton du coup (index de Clubs.LIST) : décide de la forme de la face
var _box := StyleBoxFlat.new()
const STRIKE_R := SwingTrace.STRIKE_RANGE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_box.bg_color = BG
	_box.border_color = Color(INK, 0.25)
	_box.set_border_width_all(2)
	_box.set_corner_radius_all(16)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 16)


func show_shot(p_face_deg: float, sw: Dictionary, p_expert: bool, p_line := PackedInt32Array(),
		p_trace := PackedInt32Array(), p_tol := 40.0, p_club := 7) -> void:
	club = p_club
	line = p_line
	trace = p_trace
	tol = p_tol
	fault = sw.get("fault", "")
	face_deg = p_face_deg
	path_deg = sw.path_deg
	strike = sw.strike
	strike_v = sw.strike_v
	quality = sw.quality
	contact = FlightSim.contact(sw)
	expert = p_expert
	report = {}
	spin = {}
	has_content = true
	_resize()
	visible = details_open
	queue_redraw()
	# Apparaît en fondu plutôt que d'un coup
	modulate.a = 0.0
	create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(self, "modulate:a", 1.0, 0.3)


## Plus d'analyse (coup suivant, nouveau trou).
func clear() -> void:
	visible = false
	has_content = false


## Effet du coup (FlightSim.spin_summary), quand la balle s'est arrêtée.
func set_spin(d: Dictionary, shot: Shot) -> void:
	spin = d
	spin_ctl = shot.spin_ctl
	shot_style = shot.style
	_resize()
	queue_redraw()


## Bilan du coup (ShotReport.breakdown), quand la balle s'est arrêtée.
func set_report(r: Dictionary, p_title: String) -> void:
	report = r
	report_title = p_title
	_resize()
	queue_redraw()


const PANEL := 270.0
const TRACE_H := 220.0
const REPORT_H := 224.0
const SPIN_H := 250.0


func _resize() -> void:
	size = Vector2(PANEL * (2.0 if expert else 1.0) + 12.0 * (1.0 if expert else 0.0), PANEL + 30.0)
	if line.size() == 4:
		size.y += 12.0 + TRACE_H
	if not spin.is_empty():
		size.x = PANEL * 2.0 + 12.0
		size.y += 12.0 + SPIN_H
	if not report.is_empty():
		size.x = PANEL * 2.0 + 12.0
		size.y += 12.0 + REPORT_H
	position = Vector2(get_parent().size.x - size.x - 16.0, 16.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var panel := 270.0
	var h := panel + 30.0
	_draw_top_view(Rect2(0, 0, panel, h), font)
	if expert:
		_draw_face(Rect2(panel + 12.0, 0, panel, h), font)
	var y := h + 12.0
	if line.size() == 4:
		_draw_trace(Rect2(0, y, panel * 2.0 + 12.0, TRACE_H), font)
		y += TRACE_H + 12.0
	if not spin.is_empty():
		_draw_spin(Rect2(0, y, panel * 2.0 + 12.0, SPIN_H), font)
		y += SPIN_H + 12.0
	if not report.is_empty():
		_draw_report(Rect2(0, y, panel * 2.0 + 12.0, REPORT_H), font)


## L'effet, comme sur un radar de frappe : rétro-effet et effet de côté au départ (et d'où ils
## viennent : bâton, lie, point d'impact, réglages), puis l'atterrissage et ce que la balle a fait au sol.
func _draw_spin(r: Rect2, font: Font) -> void:
	draw_style_box(_box, r)
	var x0 := r.position.x + 14.0
	var x1 := r.end.x - 14.0
	var y := r.position.y + 30.0
	draw_string(font, Vector2(x0, y), "Effet", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(INK, 0.75))
	draw_string(font, Vector2(x0, y), "Normal au %s : %s tr/min" % [Clubs.LIST[club].short, _rpm(spin.get("club_rpm", 0.0))],
		HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0, 20, Color(INK, 0.6))
	# La balle vue de côté (le coup part vers la droite) : la flèche tourne dans le sens de l'effet
	var back: float = spin.get("back_rpm", 0.0)
	var side: float = spin.get("side_rpm", 0.0)
	var bc := Vector2(x0 + 44.0, y + 56.0)
	draw_circle(bc + Vector2(2, 3), 30.0, Color(0, 0, 0, 0.35))
	draw_circle(bc, 30.0, BALL)
	draw_arc(bc, 30.0, 0.0, TAU, 32, Color(0, 0, 0, 0.3), 1.5, true)
	var k := clampf(absf(back) / 10000.0, 0.15, 1.0)
	var a0 := -PI * 0.9
	var a1 := a0 + PI * 1.3 * k
	var rc := 40.0
	var col := PATH_C if back >= 0.0 else FACE_C
	if back >= 0.0: # rétro : le haut de la balle tourne vers l'arrière (sens antihoraire à l'écran)
		draw_arc(bc, rc, -a0, -a1, 24, col, 4.0, true)
		var tip := bc + Vector2(cos(-a1), sin(-a1)) * rc
		_arrow_head(tip, Vector2(sin(-a1), -cos(-a1)), 9.0, col)
	else:
		draw_arc(bc, rc, a0, a1, 24, col, 4.0, true)
		var tip2 := bc + Vector2(cos(a1), sin(a1)) * rc
		_arrow_head(tip2, Vector2(-sin(a1), cos(a1)), 9.0, col)
	var tx := x0 + 104.0
	draw_string(font, Vector2(tx, y + 44.0), "%s tr/min" % _rpm(absf(back)), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, INK)
	draw_string(font, Vector2(tx, y + 72.0), "rétro-effet" if back >= 0.0 else "coulé", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col)
	var side_txt := "aucun" if absf(side) < 50.0 else "%s %s" % [_rpm(absf(side)), "→ droite" if side > 0.0 else "← gauche"]
	draw_string(font, Vector2(x0, y + 44.0), side_txt, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0, 26, INK)
	draw_string(font, Vector2(x0, y + 72.0), "effet de côté" + (" (tr/min)" if absf(side) >= 50.0 else ""), HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0, 20, Color(INK, 0.6))
	# D'où vient l'effet
	y += 110.0
	var parts: Array[String] = []
	var lie_k: float = spin.get("lie_k", 1.0)
	if lie_k < 0.99:
		parts.append("lie %s" % _pct(lie_k))
	var imp: float = spin.get("impact_k", 1.0)
	if absf(imp - 1.0) >= 0.01:
		parts.append("impact %s %s" % [_impact_where(), _pct(imp)])
	var rest: float = float(spin.get("rpm", 0.0)) / maxf(float(spin.get("club_rpm", 1.0)) * lie_k * imp, 1.0)
	if absf(rest - 1.0) >= 0.01:
		var why: String = "réglage" if shot_style == Shot.Style.FULL else Shot.STYLE_NAMES[shot_style].to_lower()
		if spin_ctl != 0 and shot_style != Shot.Style.FULL:
			why += " + réglage"
		parts.append("%s %s" % [why, _pct(rest)])
	var src := "Effet du bâton, sans changement" if parts.is_empty() else "Changé par : " + ", ".join(parts)
	draw_string(font, Vector2(x0, y), src, HORIZONTAL_ALIGNMENT_LEFT, x1 - x0, 20, Color(INK, 0.85))
	y += 32.0
	draw_string(font, Vector2(x0, y), "Départ %s° · sommet %s" % [Fmt.comma("%.1f" % float(spin.get("launch_deg", 0.0))),
		Fmt.feet(float(spin.get("apex", 0.0)))], HORIZONTAL_ALIGNMENT_LEFT, x1 - x0, 20, Color(INK, 0.85))
	# À l'atterrissage, puis au sol
	y += 32.0
	var ls: int = spin.get("land_surf", -1)
	if ls < 0:
		draw_string(font, Vector2(x0, y), "La balle n'a pas touché le sol", HORIZONTAL_ALIGNMENT_LEFT, x1 - x0, 21, FACE_C)
		return
	var land := "Arrivée sur %s : %d° · %s tr/min" % [Course.SURFACE_NAMES[ls], roundi(float(spin.get("land_angle", 0.0))), _rpm(float(spin.get("land_rpm", 0.0)))]
	draw_string(font, Vector2(x0, y), land, HORIZONTAL_ALIGNMENT_LEFT, x1 - x0, 20, Color(INK, 0.85))
	y += 32.0
	draw_string(font, Vector2(x0, y), ground_note(spin), HORIZONTAL_ALIGNMENT_LEFT, x1 - x0, 23, FACE_C)


## Ce que la balle a fait au sol, en une phrase (rebonds, roulé, recul).
static func ground_note(d: Dictionary) -> String:
	var roll: float = float(d.get("total", 0.0)) - float(d.get("carry", 0.0))
	var back: float = d.get("back", 0.0)
	var n: int = d.get("bounces", 0)
	var hops := "" if n <= 1 else ("%d rebonds, " % n)
	if back >= 0.5:
		return "%sla balle mord et recule de %s" % [hops, Fmt.feet(back) if back < 10.0 else Fmt.yards(back)]
	if absf(roll) < 1.0:
		return "%sla balle s'arrête net" % hops
	return "%spuis roule %s" % [hops, Fmt.yards(roll)] if roll >= 9.0 else "%spuis roule %s" % [hops, Fmt.feet(roll)]


func _impact_where() -> String:
	if absf(strike_v) >= absf(strike):
		return "haut" if strike_v > 0.0 else "bas"
	return "pointe" if strike > 0.0 else "talon"


static func _pct(k: float) -> String:
	var p := roundi((k - 1.0) * 100.0)
	return ("+%d %%" % p) if p > 0 else ("−%d %%" % -p)


static func _rpm(v: float) -> String:
	var n := roundi(v / 50.0) * 50
	return MenuStyle.thousands(n) if n >= 1000 else str(n)


## Bilan : vol prévu, puis ce que le lie, la précision et le terrain ont changé, puis le vol réel.
func _draw_report(r: Rect2, font: Font) -> void:
	draw_style_box(_box, r)
	var x0 := r.position.x + 14.0
	var x1 := r.end.x - 14.0
	var y := r.position.y + 30.0
	draw_string(font, Vector2(x0, y), "Bilan du coup", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(INK, 0.75))
	y += 34.0
	var rows := [[report_title, Fmt.yards(report.base), INK],
		["Lie (%s)" % report.get("lie_name", ""), _delta(report.lie), _dcol(report.lie)],
		["Précision : tracé, contact, 3e touche", _delta(report.precision), _dcol(report.precision)],
		["Vent", _delta(report.get("wind", 0.0)), _dcol(report.get("wind", 0.0))],
		["Pente, altitude, arbres" if report.get("trees", false) else "Pente, altitude", _delta(report.get("ground", report.terrain)), _dcol(report.get("ground", report.terrain))]]
	for row in rows:
		draw_string(font, Vector2(x0, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, x1 - x0 - 110.0, 21, Color(INK, 0.9))
		draw_string(font, Vector2(x0, y), row[1], HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0, 21, row[2])
		y += 28.0
	draw_line(Vector2(x0, y - 18.0), Vector2(x1, y - 18.0), Color(INK, 0.3), 1.0)
	draw_string(font, Vector2(x0, y + 4.0), "Vol réel", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, FACE_C)
	draw_string(font, Vector2(x0, y + 4.0), Fmt.yards(report.carry), HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0, 23, FACE_C)


static func _delta(m: float) -> String:
	var v := roundi(m / 0.9144)
	if v == 0:
		return "0 v"
	return "%+d v" % v


static func _dcol(m: float) -> Color:
	if absf(m) < 0.9144:
		return Color(INK, 0.7)
	return GOOD if m > 0.0 else Color("#ff7a5c")


## Le tracé du doigt, rejoué : la ligne demandée, son couloir, et ton tracé coloré selon la qualité.
func _draw_trace(r: Rect2, font: Font) -> void:
	draw_style_box(_box, r)
	draw_string(font, r.position + Vector2(12, 26), "Ton tracé", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(INK, 0.8))
	# La ligne occupe une zone carrée de 1000 unités : on cadre sur la ligne et le tracé
	var pts := PackedVector2Array()
	var lo := Vector2(minf(line[0], line[2]), minf(line[1], line[3]))
	var hi := Vector2(maxf(line[0], line[2]), maxf(line[1], line[3]))
	for i in range(0, trace.size(), 3):
		var p := Vector2(trace[i], trace[i + 1])
		pts.append(p)
		lo = lo.min(p)
		hi = hi.max(p)
	lo -= Vector2(tol, tol) * 1.5
	hi += Vector2(tol, tol) * 1.5
	var area := Rect2(r.position + Vector2(12, 36), r.size - Vector2(24, 48))
	var k := minf(area.size.x / maxf(hi.x - lo.x, 1.0), area.size.y / maxf(hi.y - lo.y, 1.0))
	var off := area.position + (area.size - (hi - lo) * k) * 0.5
	var to := func(v: Vector2) -> Vector2: return off + (v - lo) * k
	var a: Vector2 = to.call(Vector2(line[0], line[1]))
	var b: Vector2 = to.call(Vector2(line[2], line[3]))
	draw_line(a, b, Color(INK, 0.15), tol * 2.0 * k)
	draw_line(a, b, Color(INK, 0.8), 3.0)
	draw_circle(a, 7.0, Color("#5fd16e"))
	draw_arc(b, STRIKE_R * 0.3 * k, 0.0, TAU, 32, Color("#5fd16e", 0.9), 2.0)
	if pts.size() >= 2:
		var screen := PackedVector2Array()
		for p in pts:
			screen.append(to.call(p))
		var col := Color("#5fd16e").lerp(Color("#e4483b"), 1.0 - quality)
		draw_polyline(screen, col, 4.0, true)
		draw_circle(screen[-1], 6.0, col)
	var tip := SwingTrace.fault_tip(fault)
	var label := "%s · tracé %d %%" % [SwingTrace.grade_name(quality), roundi(quality * 100.0)]
	if tip != "":
		label += " · " + tip
	draw_string(font, r.position + Vector2(130, 26), label, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 142, 20, INK)


## Vu du dessus : la cible est en haut. Les angles sont exagérés ×3 pour bien les voir.
## On voit la tête du bâton à l'impact (sa face), la flèche du path, et la courbe de balle qui en
## découle : elle part surtout selon la face et tourne selon l'écart entre la face et le path.
func _draw_top_view(r: Rect2, font: Font) -> void:
	draw_style_box(_box, r)
	# Une note d'impact décentré prend une ligne sous le titre : la vue descend d'autant
	var top := 62.0 if off_center_note(club, strike) != "" else 40.0
	var area := Rect2(r.position + Vector2(10, top), r.size - Vector2(20, 60.0 + top))
	# Fond : allée tondue en bandes, coins arrondis par l'encadré
	var bands := 6
	for i in bands:
		var bx := area.position.x + area.size.x * i / bands
		var col := Color("#2f6b3a") if i % 2 == 0 else Color("#367a42")
		draw_rect(Rect2(bx, area.position.y, area.size.x / bands + 0.5, area.size.y), Color(col, 0.55))
	var c := Vector2(area.get_center().x, area.end.y - area.size.y * 0.34)
	var len := area.size.y * 0.52
	var flag := Vector2(c.x, area.position.y + 18.0)
	# Ligne de visée vers le drapeau
	draw_dashed_line(c, flag, Color(INK, 0.45), 2.0, 7.0)
	_draw_flag(flag)
	# Courbe de balle (départ ≈ face, effet = face - path)
	var start := deg_to_rad(clampf((0.78 * face_deg + 0.22 * path_deg) * 3.0, -40.0, 40.0))
	var bend := clampf((face_deg - path_deg - gear_deg(club, strike)) * 3.0, -45.0, 45.0)
	var sdir := Vector2(sin(start), -cos(start))
	var pts := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var p := c + sdir * len * 0.92 * t
		p.x += bend * 1.6 * t * t
		pts.append(p)
	_tapered(pts, Color(FLIGHT_C, 0.1), Color(FLIGHT_C, 0.9), 2.0, 6.0)
	var e := pts[-1]
	_arrow_head(e, (e - pts[-3]).normalized(), 13.0, Color(FLIGHT_C, 0.95))
	# La tête du bâton vue du dessus, tournée selon la face, juste derrière la balle
	var fa := deg_to_rad(clampf(face_deg * 3.0, -60.0, 60.0))
	_draw_head_top(c + Vector2(0, 13.0), fa)
	# Path : la tête arrive de l'arrière et repart vers l'avant, flèche effilée
	var pa := deg_to_rad(clampf(path_deg * 3.0, -60.0, 60.0))
	var pdir := Vector2(sin(pa), -cos(pa))
	var pp := PackedVector2Array()
	for i in 13:
		pp.append(c + pdir * lerpf(-len * 0.62, len * 0.34, i / 12.0))
	_tapered(pp, Color(PATH_C, 0.0), Color(PATH_C, 0.9), 3.0, 10.0)
	_arrow_head(pp[-1], pdir, 18.0, PATH_C)
	# La balle, avec son ombre
	draw_circle(c + Vector2(2, 3), 9.0, Color(0, 0, 0, 0.3))
	draw_circle(c, 9.0, BALL)
	draw_circle(c + Vector2(-3, -3), 3.0, Color(1, 1, 1, 0.9))
	var x0 := r.position.x + 14.0
	draw_string(font, Vector2(x0, r.position.y + 29.0), "Vu du dessus", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(INK, 0.75))
	var bottom := r.end.y - 12.0
	_legend(font, Vector2(x0, bottom - 38.0), FACE_C, "Face %s" % _deg(face_deg, "ouverte", "fermée"))
	_legend(font, Vector2(x0, bottom - 12.0), PATH_C, "Path %s" % _deg(path_deg, "int.-ext.", "ext.-int."))
	var shape := ball_shape(face_deg, path_deg, gear_deg(club, strike))
	draw_string(font, Vector2(r.position.x, r.position.y + 29.0), shape, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 14.0, 21, FLIGHT_C)
	var note := off_center_note(club, strike)
	if note != "":
		draw_string(font, Vector2(r.position.x, r.position.y + 53.0), note, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 14.0, 18, Color("#f0c24b"))


## Effet d'engrenage exprimé en degrés de « face - path » équivalents : un impact sur la pointe
## d'un bois donne du draw (valeur > 0 retirée de face - path), sur le talon du fade. Fers : presque rien.
static func gear_deg(p_club: int, p_strike: float) -> float:
	return FlightSim.gear_factor(p_club) * p_strike / (2.5 * deg_to_rad(1.0))


## Petite note quand l'impact décentré change la courbe de la balle.
static func off_center_note(p_club: int, p_strike: float) -> String:
	if absf(p_strike) < 0.3:
		return ""
	var toe := p_strike > 0.0
	if FlightSim.gear_factor(p_club) >= 0.1:
		return "Pointe : draw (engrenage)" if toe else "Talon : fade (engrenage)"
	return "Pointe : part un peu à droite" if toe else "Talon : part un peu à gauche"


## Le nom de la courbe de balle (droitier) : départ selon la face, effet selon face - path.
static func ball_shape(face: float, path: float, gear := 0.0) -> String:
	var spin := face - path - gear
	var startd := 0.78 * face + 0.22 * path
	var name := "Droite"
	if spin > 4.0:
		name = "Slice"
	elif spin > 1.0:
		name = "Fade"
	elif spin < -4.0:
		name = "Crochet"
	elif spin < -1.0:
		name = "Draw"
	if absf(startd) > 2.5 and absf(spin) <= 1.0:
		name = "Poussée" if startd > 0.0 else "Tirée"
	return name


func _legend(font: Font, p: Vector2, col: Color, text: String) -> void:
	draw_rect(Rect2(p + Vector2(0, -12), Vector2(16, 8)), col)
	draw_string(font, p + Vector2(24, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, INK)


## Petit drapeau : mât et fanion.
func _draw_flag(p: Vector2) -> void:
	draw_circle(p + Vector2(0, 2), 5.0, Color(0, 0, 0, 0.35))
	draw_line(p, p + Vector2(0, -26), Color(INK, 0.95), 2.0, true)
	draw_colored_polygon(PackedVector2Array([p + Vector2(1, -26), p + Vector2(17, -20), p + Vector2(1, -14)]), Color("#e4483b"))


## Trait effilé le long d'une suite de points : fin et pâle au début, épais et vif au bout.
func _tapered(pts: PackedVector2Array, c0: Color, c1: Color, w0: float, w1: float) -> void:
	var n := pts.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var cols := PackedColorArray()
	for i in n:
		var t := float(i) / (n - 1)
		var d := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-d.y, d.x) * lerpf(w0, w1, t) * 0.5
		left.append(pts[i] + nrm)
		right.append(pts[i] - nrm)
	for i in n - 1:
		var t0 := float(i) / (n - 1)
		var t1 := float(i + 1) / (n - 1)
		var a := c0.lerp(c1, t0)
		var b := c0.lerp(c1, t1)
		draw_polygon(PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]]),
			PackedColorArray([a, b, b, a]))


## Pointe de flèche pleine, légèrement creusée à l'arrière, avec un liseré sombre.
func _arrow_head(tip: Vector2, d: Vector2, s: float, col: Color) -> void:
	var side := Vector2(-d.y, d.x)
	var poly := PackedVector2Array([tip + d * s * 0.35, tip - d * s * 0.75 + side * s * 0.62,
		tip - d * s * 0.42, tip - d * s * 0.75 - side * s * 0.62])
	var outline := poly.duplicate()
	outline.append(poly[0])
	draw_polyline(outline, Color(0, 0, 0, 0.45), 3.0, true)
	draw_colored_polygon(poly, col)


## La tête vue du dessus à l'impact (talon vers la droite, comme le golfeur), tournée de l'angle a.
func _draw_head_top(p: Vector2, a: float) -> void:
	var fam := Clubs.family(club)
	var w := 58.0
	var d := 8.0 # profondeur (derrière la face)
	var round_back := fam in ["driver", "bois", "hybride"]
	if round_back:
		d = {"driver": 34.0, "bois": 26.0, "hybride": 18.0}[fam]
		w = {"driver": 64.0, "bois": 56.0, "hybride": 52.0}[fam]
	var poly := PackedVector2Array()
	if round_back:
		for i in 19: # face droite devant (y = 0), dos arrondi derrière (y > 0)
			var t := PI * i / 18.0
			poly.append(Vector2(cos(t) * w * 0.5, sin(t) * d))
	else:
		poly = PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5 - 2, d), Vector2(-w * 0.5 + 4, d * 0.8)])
	var rot := Transform2D(a, p)
	var shp := PackedVector2Array()
	for v in poly:
		shp.append(rot * v)
	var body := Color("#1b1d22") if round_back else Color("#c8cdd4")
	draw_colored_polygon(shp, Color(body, 0.95))
	# Le col du bâton, côté talon (droite)
	draw_circle(rot * Vector2(w * 0.5 - 4.0, 3.0), 4.5, Color("#8a9099"))
	# La face : trait doré bien visible
	draw_line(rot * Vector2(-w * 0.5, 0), rot * Vector2(w * 0.5, 0), FACE_C, 5.0, true)


## La face vue de face, depuis la cible (talon à droite, pointe à gauche), dessinée selon le bâton.
func _draw_face(r: Rect2, font: Font) -> void:
	draw_style_box(_box, r)
	var fam := Clubs.family(club)
	var c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.52)
	var fw := r.size.x * 0.74
	var fh: float = {"driver": 0.50, "bois": 0.36, "hybride": 0.38, "fer": 0.44, "cocheur": 0.56, "putter": 0.22}[fam] * fw
	_draw_head_front(c, fw, fh, fam, r)
	# Zone idéale : cercle pointillé vert
	draw_arc(c, fh * 0.17, 0.0, TAU, 32, Color(GOOD, 0.85), 2.0, true)
	draw_circle(c, fh * 0.17, Color(GOOD, 0.14))
	# Marque de la balle : la pointe est à gauche dans cette vue
	var hit := c + Vector2(-strike * fw * 0.42, -strike_v * fh * 0.42)
	draw_circle(hit + Vector2(2, 3), 12.0, Color(0, 0, 0, 0.4))
	draw_circle(hit, 11.0, BALL)
	draw_arc(hit, 11.0, 0.0, TAU, 24, Color(0, 0, 0, 0.35), 1.5, true)
	draw_circle(hit + Vector2(-3.5, -3.5), 3.5, Color(1, 1, 1, 0.95))
	var x0 := r.position.x + 14.0
	var cname: String = Clubs.LIST[club].name
	# Nom long (« Cocheur de sable ») : on laisse tomber « Impact » pour ne pas chevaucher
	if font.get_string_size(cname, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x < r.size.x - 120.0:
		draw_string(font, Vector2(x0, r.position.y + 29.0), "Impact", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(INK, 0.75))
	draw_string(font, Vector2(r.position.x, r.position.y + 29.0), cname,
		HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 14.0, 21, FACE_C)
	var lab_y := c.y + fh * 0.5 + 26.0
	draw_string(font, Vector2(c.x - fw * 0.5, lab_y), "pointe", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(INK, 0.55))
	draw_string(font, Vector2(c.x, lab_y), "talon", HORIZONTAL_ALIGNMENT_RIGHT, fw * 0.5, 20, Color(INK, 0.55))
	draw_string(font, Vector2(x0, r.end.y - 14.0), "Contact %d %%" % roundi(contact * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, INK)


## La tête vue de face, dessinée comme une vraie : manche et col (avec sa bague noire), ombre, corps
## en dégradé, biseau, semelle, zone de frappe avec ses rainures, et un reflet de lumière.
func _draw_head_front(c: Vector2, fw: float, fh: float, fam: String, r: Rect2) -> void:
	var wood := fam in ["driver", "bois", "hybride"]
	var outline := face_outline(fam)
	var poly := PackedVector2Array()
	for v in outline:
		poly.append(c + Vector2(v.x * fw, -v.y * fh))
	var bb := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		bb = bb.expand(q)
	# Manche et col : du talon (à droite) vers le haut, incliné selon la lie
	var up := Vector2(0.42, -1.0).normalized()
	var side := Vector2(-up.y, up.x)
	var hosel := c + (Vector2(fw * 0.44, -fh * 0.28) if wood else Vector2(fw * 0.43, fh * 0.10))
	var hl := fh * (0.55 if wood else 0.75)
	var top := hosel + up * hl
	var shaft_end := hosel + up * r.size.y * 0.42
	var shaft_c := Color("#2b2d33") if wood else Color("#b9c0c8")
	draw_line(top, shaft_end, shaft_c, 6.0, true)
	draw_line(top + side * 1.5, shaft_end + side * 1.5, Color(1, 1, 1, 0.25), 1.5, true)
	# Col effilé (plus large en bas), en métal
	var w0 := fh * (0.16 if wood else 0.11)
	var w1 := 5.0
	var neck := PackedVector2Array([hosel - side * w0, hosel + side * w0, top + side * w1, top - side * w1])
	draw_polygon(neck, PackedColorArray([Color("#6f767f"), Color("#d6dbe1"), Color("#e9edf1"), Color("#7d848d")]))
	# Bague noire entre le col et le manche
	draw_line(top - up * 2.0, top + up * 7.0, Color("#111214"), 8.5, true)
	# Ombre portée de la tête
	var shadow := PackedVector2Array()
	for q in poly:
		shadow.append(q + Vector2(4, 6))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
	if wood:
		# Le dessus (couronne) noir verni dépasse au-dessus de la face
		var crown := PackedVector2Array()
		for v in outline:
			crown.append(c + Vector2(v.x * fw * 1.03, -(v.y * (1.22 if v.y > 0.0 else 1.04) + 0.025) * fh))
		draw_colored_polygon(crown, Color("#121317"))
		_clip_fill(crown, Rect2(bb.position.x, bb.position.y - fh * 0.2, bb.size.x, fh * 0.16), Color(1, 1, 1, 0.10))
	# Corps : dégradé vertical (lumière du haut), métal clair pour un fer, gris anthracite pour un bois
	var top_c := Color("#e4e8ec") if not wood else Color("#9aa1aa")
	var bot_c := Color("#7a818a") if not wood else Color("#4a5058")
	var cols := PackedColorArray()
	for q in poly:
		cols.append(bot_c.lerp(top_c, clampf(1.0 - (q.y - bb.position.y) / maxf(bb.size.y, 1.0), 0.0, 1.0)))
	draw_polygon(poly, cols)
	# Semelle : bande plus sombre en bas (fers et cocheurs), le bord d'attaque bien net
	if not wood:
		_clip_fill(poly, Rect2(bb.position.x, bb.end.y - fh * 0.13, bb.size.x, fh * 0.13), Color(0.25, 0.27, 0.3, 0.35))
		draw_line(Vector2(bb.position.x + fw * 0.1, bb.end.y - fh * 0.13), Vector2(bb.end.x - fw * 0.08, bb.end.y - fh * 0.13), Color(1, 1, 1, 0.35), 1.5)
	# Zone de frappe : légèrement différente (insert d'un bois, face polie d'un fer)
	var inner := Geometry2D.offset_polygon(poly, -fh * (0.12 if wood else 0.09))
	if not inner.is_empty():
		var ip: PackedVector2Array = inner[0]
		if wood:
			draw_colored_polygon(ip, Color("#6d7680", 0.55))
		else:
			draw_colored_polygon(ip, Color("#f2f4f6", 0.18))
		# Rainures (coupées au bord de la zone de frappe) : plus serrées et nombreuses sur un cocheur
		var n: int = {"driver": 5, "bois": 6, "hybride": 7, "fer": 11, "cocheur": 15, "putter": 0}[fam]
		var y0 := bb.position.y + fh * (0.22 if wood else 0.2)
		var y1 := bb.end.y - fh * (0.22 if wood else 0.2)
		var xl := c.x - fw * (0.30 if wood else 0.27)
		var xr := c.x + fw * (0.30 if wood else 0.25)
		for i in n:
			var y := lerpf(y0, y1, (i + 0.5) / n)
			var seg := PackedVector2Array([Vector2(xl, y), Vector2(xr, y)])
			for piece in Geometry2D.intersect_polyline_with_polygon(seg, ip):
				var pc: PackedVector2Array = piece
				draw_line(pc[0], pc[-1], Color(0.12, 0.14, 0.17, 0.30 if wood else 0.55), 1.0 if wood else 2.0, true)
				if not wood:
					draw_line(pc[0] + Vector2(0, 1.5), pc[-1] + Vector2(0, 1.5), Color(1, 1, 1, 0.25), 1.0)
	# Reflet : une bande de lumière en diagonale
	var band := PackedVector2Array([bb.position + Vector2(bb.size.x * 0.18, 0), bb.position + Vector2(bb.size.x * 0.34, 0),
		Vector2(bb.position.x + bb.size.x * 0.20, bb.end.y), Vector2(bb.position.x + bb.size.x * 0.04, bb.end.y)])
	for piece in Geometry2D.intersect_polygons(band, poly):
		draw_colored_polygon(piece, Color(1, 1, 1, 0.13))
	# Biseau : contour sombre et liseré clair juste à l'intérieur
	var ring := poly.duplicate()
	ring.append(poly[0])
	draw_polyline(ring, Color(0.1, 0.11, 0.13, 0.9), 2.5, true)
	var bev := Geometry2D.offset_polygon(poly, -2.5)
	if not bev.is_empty():
		var bp: PackedVector2Array = bev[0]
		bp.append(bp[0])
		draw_polyline(bp, Color(1, 1, 1, 0.35), 1.2, true)


## Remplit la partie d'un polygone qui tombe dans un rectangle.
func _clip_fill(poly: PackedVector2Array, rect: Rect2, col: Color) -> void:
	var rp := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for piece in Geometry2D.intersect_polygons(poly, rp):
		draw_colored_polygon(piece, col)


## Contour de la face (vue de la cible, talon à droite), dans un carré -0.5..0.5.
static func face_outline(fam: String) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match fam:
		"driver", "bois", "hybride":
			# Bas presque plat, haut bombé plus haut vers la pointe (à gauche)
			var n := 28
			for i in n:
				var t := TAU * i / n
				var x := cos(t) * 0.5
				var y := sin(t) * 0.5
				var e := 0.75 if y < 0.0 else 1.0 # le bas est plus plat
				y = signf(y) * pow(absf(sin(t)), e) * 0.5
				if y > 0.0:
					y *= 1.0 - 0.18 * (x + 0.5) # plus bas côté talon
				if fam == "hybride":
					x *= 1.0 - 0.08 * (y + 0.5)
				pts.append(Vector2(x, y))
		"putter":
			pts = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
		_:
			# Lame : talon bas à droite, ligne du haut qui monte vers une pointe arrondie (à gauche)
			var wedge := fam == "cocheur"
			var top := 0.5 if wedge else 0.4
			pts.append(Vector2(0.47, -0.5))
			pts.append(Vector2(0.5, -0.4))
			pts.append(Vector2(0.48, -0.22))
			pts.append(Vector2(0.4, -0.16 if not wedge else -0.1))
			var cy := -0.1
			for i in 15:
				var t := deg_to_rad(lerpf(80.0, 230.0, i / 14.0))
				pts.append(Vector2(-0.18 + 0.32 * cos(t), cy + (top - cy) * sin(t) if sin(t) > 0.0 else cy + 0.4 * sin(t)))
			pts.append(Vector2(-0.3, -0.5))
	return pts


static func _deg(d: float, pos: String, neg: String) -> String:
	if absf(d) < 0.25:
		return "0°"
	return "%s° %s" % [Fmt.comma("%.1f" % absf(d)), pos if d > 0.0 else neg]
