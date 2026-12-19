class_name PowerMeter
extends Control
## Jauge horizontale à 3 touches.
##   1re touche : la jauge monte.
##   2e touche  : fixe la force. La jauge redescend.
##   3e touche  : au moment exact où elle repasse la ligne.
##   Trop tôt = balle tirée à gauche, trop tard = poussée à droite.
##   Sans 3e touche, la jauge s'arrête au bout de la zone permise : le coup part, très en retard.
##
## L'heure de chaque toucher est lue dès que Godot reçoit l'événement (Time.get_ticks_usec),
## jamais à partir de l'image affichée : la précision ne dépend pas des images par seconde.

signal started
signal power_set(level: float)
signal struck(up_us: int, down_us: int)


enum Phase { IDLE, UP, DOWN }

const BG := Color(0.03, 0.07, 0.18, 0.9)
const INK := Color("#ffffff")
const RED := Color("#ff5a36")
const HOT := Color("#ffc935")

var phase := Phase.IDLE
var start_blocked: Callable = func() -> bool: return false ## vrai : un toucher ne lance pas l'élan
var enabled := true
var mode_ft := 50
## Texte affiché pour un niveau de jauge (0 à 1). Par défaut : distance de putt en pieds.
var text_for_level: Callable = func(lv: float) -> String: return Fmt.feet(mode_ft * Shot.FT * lv)
## Temps permis après la ligne (plus court pour un coup puissant).
var over_us := Shot.OVER_US
## Temps de retour jusqu'à la ligne (plus court pour un coup difficile).
var down_us := Shot.DOWN_US
var idle_text := "" ## texte quand la jauge attend (vide = texte normal)
var slim := false ## jauge fine (nouvelle interface) : moins haute, texte plus petit
var target_lv := -1.0 ## force conseillée pour le drapeau (repère), -1 = aucune
var snap := 1.0 ## au-dessus de ce niveau, la force compte pour 100 % (bande dorée)
var _hit := false ## montrer où la 3e touche a été faite, jusqu'au prochain coup
var _hit_lv := 0.0
var _t1 := 0
var _t2 := 0
var _top := 0.0
var _box := StyleBoxFlat.new()
var _last_tap := 0 ## heure du dernier toucher accepté (µs)
var _auto_at := -1 ## heure où la jauge a tourné toute seule au bout (µs), -1 = non
var _panel: StyleBox ## fond en relief (habillage Blender)
var _verdict := "" ## « PARFAIT ! », « BIEN », « TÔT », « TARD » : affiché un moment après la 3e touche
var _verdict_col := Color.WHITE
var _verdict_at := 0 ## heure du verdict (µs)
## Écart (ms) jugé « parfait » puis « bien » pour la 3e touche (affichage seulement : la physique ne
## connaît que l'écart exact).
const PERFECT_MS := 15
const GOOD_MS := 50
const VERDICT_US := 1_600_000

## Deux touchers à moins de 0,12 s : le même toucher compté deux fois par l'écran, on l'ignore.
const MIN_GAP_US := 120_000
## La jauge a tourné toute seule au bout : un toucher dans les 0,3 s qui suivent est la 2e touche
## donnée un peu tard (force maximale), pas la 3e. Sans ça, le coup partait aussitôt.
const AUTO_TOP_GRACE_US := 300_000


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 200 if slim else 186)
	_panel = MenuStyle.panel_box(0, 0.9)
	_box.bg_color = Color(0.03, 0.07, 0.16, 0.66) if slim else BG
	_box.border_color = Color(1, 1, 1, 0.22)
	_box.set_border_width_all(2)
	_box.set_corner_radius_all(26)
	_box.shadow_color = Color(0, 0, 0, 0.25)
	_box.shadow_size = 6
	_box.shadow_offset = Vector2(0, 3)


## Efface la marque de la dernière frappe.
func clear_hit() -> void:
	_hit = false
	queue_redraw()


func cancel() -> void:
	phase = Phase.IDLE
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	tap(Time.get_ticks_usec()) # heure du toucher, lue tout de suite


## Un toucher (sur la zone de frappe), à l'heure now (µs).
func tap(now: int) -> void:
	if not enabled:
		return
	if phase == Phase.IDLE and start_blocked.call():
		return # un réglage est ouvert (effet, bâton...) : on ne part pas un élan par mégarde
	if _last_tap != 0 and now - _last_tap < MIN_GAP_US and phase != Phase.IDLE:
		return
	if phase == Phase.DOWN and _auto_at >= 0 and now - _auto_at < AUTO_TOP_GRACE_US:
		_auto_at = -1
		return
	_last_tap = now
	_auto_at = -1
	match phase:
		Phase.IDLE:
			_hit = false
			_t1 = now
			phase = Phase.UP
			started.emit()
		Phase.UP:
			# Le toucher peut arriver juste après le bout de la jauge, avant que _process ne l'ait vu :
			# on le ramène au maximum permis (sinon le coup était refusé et il fallait le refaire)
			_t2 = mini(now, _t1 + Shot.UP_US - 1)
			_top = float(_t2 - _t1) / Shot.UP_US
			phase = Phase.DOWN
			power_set.emit(_top)
		Phase.DOWN:
			_strike(mini(now - _t2, down_us + over_us)) # même chose au bout de la zone permise
	queue_redraw()


func _level(now: int) -> float:
	if phase == Phase.UP:
		return float(now - _t1) / Shot.UP_US
	return _top * (1.0 - float(now - _t2) / down_us) # devient négatif sous la ligne


func _process(_delta: float) -> void:
	if phase == Phase.IDLE:
		if _verdict != "":
			if Time.get_ticks_usec() - _verdict_at > VERDICT_US:
				_verdict = ""
			queue_redraw()
		return
	var now := Time.get_ticks_usec()
	if phase == Phase.UP and _level(now) >= 1.0:
		# Au bout de la jauge : force maximale, et la jauge redescend toute seule
		_t2 = _t1 + Shot.UP_US - 1
		_top = float(_t2 - _t1) / Shot.UP_US
		phase = Phase.DOWN
		_auto_at = now
		power_set.emit(_top)
	elif phase == Phase.DOWN and now - _t2 - down_us >= over_us:
		_strike(down_us + over_us) # la jauge s'arrête au bout : le coup part, en retard au maximum
	queue_redraw()


func _strike(d_us: int) -> void:
	phase = Phase.IDLE
	_hit = true
	_hit_lv = _top * (1.0 - float(d_us) / down_us)
	var late_ms := roundi((d_us - down_us) / 1000.0)
	if absi(late_ms) <= PERFECT_MS:
		_verdict = "PARFAIT !"
		_verdict_col = Color("#5dff7a")
	elif absi(late_ms) <= GOOD_MS:
		_verdict = "BIEN"
		_verdict_col = HOT
	else:
		_verdict = ("TÔT" if late_ms < 0 else "TARD") + "  %d ms" % absi(late_ms)
		_verdict_col = Color("#ff8a5c")
	_verdict_at = Time.get_ticks_usec()
	struck.emit(_t2 - _t1, d_us)
	queue_redraw()


## Repères sous la jauge (25, 50, 75 et 100 %) : texte pour un niveau (vide = pas de repères).
## Coup complet : la distance de vol; putt : la distance sur un green plat.
var tick_text: Callable = func(_lv: float) -> String: return ""
## Texte d'étape à gauche au-dessus de la jauge (vide = rien) et valeur à droite.
var phase_names := ["", "Force", "Précision"]


func _draw() -> void:
	var w := size.x
	var h := size.y
	if _panel != null:
		draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	else:
		draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var font := MenuStyle.font("gras")
	var big := MenuStyle.font("titre")
	var now := Time.get_ticks_usec()
	# La barre : un tube creusé. La ligne d'impact (0 %) à gauche, 100 % à droite.
	var pad := 28.0
	var zero := pad + 58.0
	var span := w - pad - zero - 6.0
	var y0 := 70.0
	var bh := 46.0
	var y1 := y0 + bh
	var tube := Rect2(pad, y0, w - 2.0 * pad, bh)
	_round_rect(tube.grow(4.0), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.45)) # creux
	_round_rect(tube, Color(0.02, 0.05, 0.12), Color(0.10, 0.17, 0.32)) # fond, plus clair en bas
	# Zone permise après la ligne (à gauche de la ligne d'impact) : hachurée, plus étroite pour un coup difficile
	var late_w := minf(span * float(over_us) / down_us * maxf(_top, 0.35), zero - pad)
	var lx := zero - late_w
	var k := lx
	while k < zero - 2.0:
		draw_line(Vector2(k, y1 - 6), Vector2(minf(k + 12.0, zero), y0 + 6), Color(1, 1, 1, 0.10), 3.0)
		k += 11.0
	# Bande où la force compte pour 100 % : dorée, marquée MAX
	if snap < 1.0:
		var gx := zero + snap * span
		_round_rect(Rect2(gx, y0 + 4, zero + span - gx + 2.0, bh - 8), Color("#ffd94a", 0.35), Color("#ffb020", 0.35), 10.0)
	# Repères 25 / 50 / 75 / 100 % et leur distance
	for q in [0.25, 0.5, 0.75, 1.0]:
		var tx: float = zero + q * span
		draw_line(Vector2(tx, y1 - 12), Vector2(tx, y1 - 2), Color(1, 1, 1, 0.5), 2.0)
		var lab: String = tick_text.call(q)
		if lab == "":
			lab = "%d %%" % roundi(q * 100.0)
		var lw := 130.0
		var ax := HORIZONTAL_ALIGNMENT_CENTER
		var px := tx - lw * 0.5
		if q == 1.0:
			ax = HORIZONTAL_ALIGNMENT_RIGHT
			px = tx - lw + 6.0
		draw_string(font, Vector2(px, y1 + 34), lab, ax, lw, 22, Color(1, 1, 1, 0.72))
	if target_lv > 0.0 and target_lv < 1.0: # force conseillée pour arriver au drapeau
		var gx2 := zero + target_lv * span
		draw_rect(Rect2(gx2 - 2, y0 - 4, 4, bh + 8), Color("#7dff9a", 0.9))
	var text := idle_text if idle_text != "" else "Touche FRAPPER pour commencer"
	var value := ""
	var lv_now := 0.0
	var hot := phase == Phase.DOWN
	# Zone de précision autour de la ligne : verte, elle brille pendant le retour
	var zw := maxf(span * maxf(_top, 0.3) * PERFECT_MS * 1000.0 / down_us, 6.0)
	var glow := 0.55 + 0.45 * sin(now / 90000.0) if hot else 0.35
	_round_rect(Rect2(zero - zw, y0 + 3, zw * 2.0, bh - 6), Color("#5dff7a", 0.55 * glow), Color("#1fbf4a", 0.55 * glow), 6.0)
	if phase != Phase.IDLE:
		lv_now = _level(now)
		var x := zero + clampf(lv_now, -1.0, 1.0) * span
		var end := x if phase == Phase.UP else zero + _top * span
		_fill(Rect2(zero, y0 + 5, maxf(end - zero, 0.0), bh - 10), span, 1.0 if phase == Phase.UP else 0.45)
		if phase == Phase.DOWN: # retour : le curseur revient vers la ligne
			_fill(Rect2(zero, y0 + 5, maxf(x - zero, 0.0), bh - 10), span, 1.0)
		_needle(x, y0, y1, Color.WHITE)
		text = phase_names[phase]
		value = text_for_level.call(lv_now if phase == Phase.UP else _top)
	elif _hit: # la jauge reste arrêtée là où tu as frappé
		_fill(Rect2(zero, y0 + 5, _top * span, bh - 10), span, 0.45)
		_needle(zero + _hit_lv * span, y0, y1, Color("#ffd94a"))
	# Ligne d'impact : bien marquée (c'est là que se fait la 3e touche)
	var lc := Color("#5dff7a") if hot else INK
	draw_rect(Rect2(zero - 3, y0 - 10, 6, bh + 20), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(zero - 2, y0 - 9, 4, bh + 18), lc)
	draw_colored_polygon(PackedVector2Array([Vector2(zero - 12, y0 - 22), Vector2(zero + 12, y0 - 22), Vector2(zero, y0 - 8)]), lc)
	# Textes : l'étape à gauche, la valeur en gros à droite
	if _verdict != "":
		var age := float(now - _verdict_at) / VERDICT_US
		var a := clampf(3.0 - age * 3.0, 0.0, 1.0)
		var sc := 1.0 + maxf(0.0, 0.25 - age) * 1.2 # petit « pop » au début
		var fs := int(46 * sc)
		var vc := Color(_verdict_col, a)
		var tw := big.get_string_size(_verdict, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(w * 0.5 - tw * 0.5, 52)
		draw_string_outline(big, pos, _verdict, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0.02, 0.05, 0.12, a))
		draw_string(big, pos, _verdict, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, vc)
	elif value == "":
		draw_string(font, Vector2(pad, 46), text, HORIZONTAL_ALIGNMENT_CENTER, w - 2.0 * pad, 26, Color(INK, 0.88))
	else:
		draw_string(font, Vector2(pad + 6, 48), text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w * 0.4, 26, Color("#5dff7a") if hot else HOT)
		draw_string_outline(big, Vector2(w * 0.3, 54), value, HORIZONTAL_ALIGNMENT_RIGHT, w * 0.7 - pad - 6, 44, 8, Color(0.02, 0.05, 0.12))
		draw_string(big, Vector2(w * 0.3, 54), value, HORIZONTAL_ALIGNMENT_RIGHT, w * 0.7 - pad - 6, 44, INK)


## Curseur : une aiguille claire avec deux pointes, sur un halo.
func _needle(x: float, y0: float, y1: float, col: Color) -> void:
	draw_circle(Vector2(x, (y0 + y1) * 0.5), (y1 - y0) * 0.62, Color(col, 0.16))
	draw_rect(Rect2(x - 5, y0 - 10, 10, y1 - y0 + 20), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(x - 3.5, y0 - 9, 7, y1 - y0 + 18), col)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 11, y0 - 20), Vector2(x + 11, y0 - 20), Vector2(x, y0 - 6)]), col)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 11, y1 + 20), Vector2(x, y1 + 6), Vector2(x + 11, y1 + 20)]), col)


## Rectangle aux bouts arrondis, dégradé de haut (top) en bas (bottom).
func _round_rect(r: Rect2, top: Color, bottom: Color, radius := -1.0) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var rad := minf(r.size.y * 0.5 if radius < 0.0 else radius, r.size.x * 0.5)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var corners := [[r.position + Vector2(r.size.x - rad, rad), -PI * 0.5], [r.end - Vector2(rad, rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5], [r.position + Vector2(rad, rad), PI]]
	for c in corners:
		for i in 7:
			var a: float = c[1] + PI * 0.5 * i / 6.0
			var p: Vector2 = c[0] + Vector2(cos(a), sin(a)) * rad
			if pts.is_empty() or (pts[pts.size() - 1] - p).length_squared() > 0.01:
				pts.append(p)
				cols.append(top.lerp(bottom, (p.y - r.position.y) / r.size.y))
	if pts.size() > 2 and (pts[0] - pts[pts.size() - 1]).length_squared() <= 0.01:
		pts.remove_at(pts.size() - 1)
		cols.remove_at(cols.size() - 1)
	if pts.size() >= 3:
		draw_polygon(pts, cols)


## Remplissage en dégradé, bouts arrondis : jaune au début, orange puis rouge vers 100 %, avec un reflet.
func _fill(r: Rect2, span: float, alpha: float) -> void:
	if r.size.x <= 1.0:
		return
	var rad := minf(r.size.y * 0.5, r.size.x * 0.5)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var corners := [[r.position + Vector2(r.size.x - rad, rad), -PI * 0.5], [r.end - Vector2(rad, rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5], [r.position + Vector2(rad, rad), PI]]
	for c in corners:
		for i in 7:
			var a: float = c[1] + PI * 0.5 * i / 6.0
			var p: Vector2 = c[0] + Vector2(cos(a), sin(a)) * rad
			if not pts.is_empty() and (pts[pts.size() - 1] - p).length_squared() <= 0.01:
				continue
			pts.append(p)
			var t := clampf((p.x - r.position.x) / span, 0.0, 1.0)
			var col := HOT.lerp(RED, t).lerp(Color("#b8321c"), clampf((p.y - r.position.y) / r.size.y - 0.5, 0.0, 0.5))
			col.a = alpha
			cols.append(col)
	if pts.size() > 2 and (pts[0] - pts[pts.size() - 1]).length_squared() <= 0.01:
		pts.remove_at(pts.size() - 1)
		cols.remove_at(cols.size() - 1)
	if pts.size() >= 3:
		draw_polygon(pts, cols)
	# Reflet en haut du remplissage (aspect de tube brillant)
	_round_rect(Rect2(r.position.x + 4, r.position.y + 3, r.size.x - 8, r.size.y * 0.36), Color(1, 1, 1, 0.55 * alpha),
		Color(1, 1, 1, 0.08 * alpha))
