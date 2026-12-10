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
	custom_minimum_size = Vector2(0, 84 if slim else 120)
	_box.bg_color = Color(0.03, 0.07, 0.16, 0.6) if slim else BG
	_box.border_color = Color(1, 1, 1, 0.35)
	_box.set_border_width_all(2)
	_box.set_corner_radius_all(18)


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


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var zero := 70.0
	var span := w - 24.0 - zero
	var y0 := 40.0 if slim else 52.0
	var y1 := h - (12.0 if slim else 20.0)
	draw_rect(Rect2(24, y0, w - 48, y1 - y0), Color(INK, 0.08))
	# Zone permise après la ligne : plus étroite pour un coup puissant
	var late_w := span * float(over_us) / down_us * _top
	draw_rect(Rect2(zero - late_w, y0, late_w, y1 - y0), Color(INK, 0.06))
	if snap < 1.0: # bande où la force compte pour 100 %
		draw_rect(Rect2(zero + snap * span, y0, (1.0 - snap) * span, y1 - y0), Color("#e8c547", 0.35))
	draw_rect(Rect2(zero - 2, y0 - 8, 4, y1 - y0 + 16), INK) # ligne d'impact
	if target_lv > 0.0 and target_lv < 1.0: # force conseillée pour arriver au drapeau
		var tx := zero + target_lv * span
		draw_rect(Rect2(tx - 2, y0 - 4, 4, y1 - y0 + 8), Color("#7dff9a", 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(tx - 9, y0 - 12), Vector2(tx + 9, y0 - 12), Vector2(tx, y0 - 2)]), Color("#7dff9a"))
	var font := get_theme_default_font()
	var text := idle_text if idle_text != "" else "Touche FRAPPER pour commencer"
	var text_size := 22 if slim else 26
	var text_color := Color(INK, 0.7)
	if phase != Phase.IDLE:
		var lv := _level(Time.get_ticks_usec())
		var x := zero + lv * span
		var end := x if phase == Phase.UP else zero + _top * span
		_fill(Rect2(zero, y0 + 8, end - zero, y1 - y0 - 16), span, 1.0 if phase == Phase.UP else 0.45)
		draw_rect(Rect2(x - 3, y0 - 3, 6, y1 - y0 + 6), Color.WHITE)
		text = text_for_level.call(lv if phase == Phase.UP else _top)
		text_size = 28 if slim else 34
		text_color = INK
	elif _hit: # la jauge reste arrêtée là où tu as frappé
		_fill(Rect2(zero, y0 + 8, _top * span, y1 - y0 - 16), span, 0.45)
		var hx := zero + _hit_lv * span
		draw_rect(Rect2(hx - 3, y0 - 3, 6, y1 - y0 + 6), Color("#e8c547"))
	draw_string(font, Vector2(0, 28.0 if slim else 40.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, text_size, text_color)


## Remplissage en dégradé : jaune au début, orange puis rouge vers 100 %.
func _fill(r: Rect2, span: float, alpha: float) -> void:
	var steps := 24
	for i in steps:
		var x0 := r.position.x + r.size.x * i / steps
		var x1 := r.position.x + r.size.x * (i + 1) / steps
		var t := clampf((x0 - r.position.x) / span, 0.0, 1.0)
		var c := HOT.lerp(RED, t)
		c.a = alpha
		draw_rect(Rect2(x0, r.position.y, x1 - x0 + 0.5, r.size.y), c)
