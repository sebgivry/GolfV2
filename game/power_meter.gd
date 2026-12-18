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

## Deux touchers à moins de 0,12 s : le même toucher compté deux fois par l'écran, on l'ignore.
const MIN_GAP_US := 120_000
## La jauge a tourné toute seule au bout : un toucher dans les 0,3 s qui suivent est la 2e touche
## donnée un peu tard (force maximale), pas la 3e. Sans ça, le coup partait aussitôt.
const AUTO_TOP_GRACE_US := 300_000


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 150 if slim else 160)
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
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	# La barre : une piste arrondie. La ligne d'impact (0 %) à gauche, 100 % à droite.
	var pad := 26.0
	var zero := pad + 54.0
	var span := w - pad - zero
	var y0 := 58.0
	var y1 := y0 + 44.0
	var bh := y1 - y0
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.10)
	track.set_corner_radius_all(int(bh * 0.5))
	draw_style_box(track, Rect2(pad, y0, w - 2.0 * pad, bh))
	# Zone permise après la ligne (à gauche de la ligne d'impact) : hachurée, plus étroite pour un coup difficile
	var late_w := minf(span * float(over_us) / down_us * maxf(_top, 0.35), zero - pad)
	var lx := zero - late_w
	var k := lx
	while k < zero:
		draw_line(Vector2(k, y1 - 4), Vector2(minf(k + 10.0, zero), y0 + 4), Color(1, 1, 1, 0.13), 2.0)
		k += 9.0
	# Bande où la force compte pour 100 %
	if snap < 1.0:
		var gold := StyleBoxFlat.new()
		gold.bg_color = Color("#e8c547", 0.38)
		gold.corner_radius_top_right = int(bh * 0.5)
		gold.corner_radius_bottom_right = int(bh * 0.5)
		draw_style_box(gold, Rect2(zero + snap * span, y0, (1.0 - snap) * span, bh))
	# Repères 25 / 50 / 75 / 100 %
	for q in [0.25, 0.5, 0.75, 1.0]:
		var tx: float = zero + q * span - (3.0 if q == 1.0 else 0.0)
		draw_line(Vector2(tx, y1 - 10), Vector2(tx, y1), Color(1, 1, 1, 0.45), 2.0)
		var lab: String = tick_text.call(q)
		if lab == "":
			lab = "%d %%" % roundi(q * 100.0)
		var lw := 120.0
		var ax := HORIZONTAL_ALIGNMENT_CENTER
		var px := tx - lw * 0.5
		if q == 1.0:
			ax = HORIZONTAL_ALIGNMENT_RIGHT
			px = tx - lw + 3.0
		draw_string(font, Vector2(px, y1 + 30), lab, ax, lw, 20, Color(1, 1, 1, 0.62))
	if target_lv > 0.0 and target_lv < 1.0: # force conseillée pour arriver au drapeau
		var gx := zero + target_lv * span
		draw_rect(Rect2(gx - 2, y0 - 4, 4, bh + 8), Color("#7dff9a", 0.9))
	var text := idle_text if idle_text != "" else "Touche FRAPPER pour commencer"
	var value := ""
	var lv_now := 0.0
	if phase != Phase.IDLE:
		lv_now = _level(Time.get_ticks_usec())
		var x := zero + clampf(lv_now, -1.0, 1.0) * span
		var end := x if phase == Phase.UP else zero + _top * span
		_fill(Rect2(zero, y0 + 6, maxf(end - zero, 0.0), bh - 12), span, 1.0 if phase == Phase.UP else 0.5)
		if phase == Phase.DOWN: # retour : le curseur revient vers la ligne
			_fill(Rect2(zero, y0 + 6, maxf(x - zero, 0.0), bh - 12), span, 1.0)
		# Curseur
		draw_rect(Rect2(x - 4, y0 - 8, 8, bh + 16), Color.WHITE)
		draw_rect(Rect2(x - 4, y0 - 8, 8, bh + 16), Color(0, 0, 0, 0.35), false, 1.5)
		text = phase_names[phase]
		value = text_for_level.call(lv_now if phase == Phase.UP else _top)
	elif _hit: # la jauge reste arrêtée là où tu as frappé
		_fill(Rect2(zero, y0 + 6, _top * span, bh - 12), span, 0.45)
		var hx := zero + _hit_lv * span
		draw_rect(Rect2(hx - 4, y0 - 8, 8, bh + 16), Color("#e8c547"))
	# Ligne d'impact : bien marquée (c'est là que se fait la 3e touche)
	var hot := phase == Phase.DOWN
	draw_rect(Rect2(zero - 3, y0 - 10, 6, bh + 20), Color("#ffc935") if hot else INK)
	draw_colored_polygon(PackedVector2Array([Vector2(zero - 10, y0 - 18), Vector2(zero + 10, y0 - 18), Vector2(zero, y0 - 8)]), Color("#ffc935") if hot else INK)
	# Textes : l'étape à gauche, la valeur à droite
	if value == "":
		draw_string(font, Vector2(pad, 38), text, HORIZONTAL_ALIGNMENT_CENTER, w - 2.0 * pad, 24, Color(INK, 0.8))
	else:
		draw_string(font, Vector2(pad, 40), text, HORIZONTAL_ALIGNMENT_LEFT, w * 0.4, 26, Color("#ffc935"))
		draw_string(font, Vector2(w * 0.3, 42), value, HORIZONTAL_ALIGNMENT_RIGHT, w * 0.7 - pad, 34, INK)


## Remplissage en dégradé : jaune au début, orange puis rouge vers 100 %.
func _fill(r: Rect2, span: float, alpha: float) -> void:
	if r.size.x <= 0.5:
		return
	var steps := 24
	for i in steps:
		var x0 := r.position.x + r.size.x * i / steps
		var x1 := r.position.x + r.size.x * (i + 1) / steps
		var t := clampf((x0 - r.position.x) / span, 0.0, 1.0)
		var c := HOT.lerp(RED, t)
		c.a = alpha
		draw_rect(Rect2(x0, r.position.y, x1 - x0 + 0.5, r.size.y), c)
