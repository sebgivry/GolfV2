class_name MapScreen
extends Control
## La carte plein écran : le vrai trou vu du dessus (caméra de GolfWorld), ouverte en touchant la carte du panneau.
## Un toucher vise à cet endroit, un doigt déplace, deux doigts zooment. En bas : ce qu'on vise, ce qui restera, et le
## bâton, qui se change sans quitter la carte. main.gd remplit la fiche et applique la visée.

signal aimed(px: Vector2) ## toucher : viser là (point de cet écran)
signal moved ## zoom ou déplacement : la carte est à redessiner
signal closed

const ZOOM_MAX := 7.0
const TAP_PX := 22.0 ## au-delà, le doigt déplace la carte au lieu de viser

var world: GolfWorld
var marks: AimMarks
var title: Label
var sub: Label
var top_bar: Control
var card: PanelContainer
var b_close: Button
var b_prev: Button
var b_next: Button
var b_in: Button
var b_out: Button
var b_play: Button
var _cells := {} ## nom -> valeur
var _club: Label
var _warn: Label
var _touch := {} ## doigt -> position
var _start := Vector2.ZERO
var _dragging := false
var _pinched := false
var _line := PackedVector2Array()


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.name = "Marges"
	add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	# En haut : le trou et la croix
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	top_bar = top
	var tp := PanelContainer.new()
	tp.theme_type_variation = "SetupBar"
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tp)
	var tv := HBoxContainer.new()
	tp.add_child(tv)
	title = MenuStyle.label(tv, "", 36, MenuStyle.INK, "gras")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub = MenuStyle.label(tv, "", 28, MenuStyle.DIM, "demi")
	b_close = _round(top, "fermer")
	b_close.pressed.connect(func(): closed.emit())
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	# Zoom, à droite, sous le pouce
	var z := VBoxContainer.new()
	z.add_theme_constant_override("separation", 14)
	z.size_flags_horizontal = Control.SIZE_SHRINK_END
	z.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(z)
	b_in = _round(z, "")
	b_in.text = "+"
	b_out = _round(z, "")
	b_out.text = "−"
	for b: Button in [b_in, b_out]:
		b.add_theme_font_size_override("font_size", 60)
	b_in.pressed.connect(func(): zoom_at(size * 0.5, 1.6))
	b_out.pressed.connect(func(): zoom_at(size * 0.5, 1.0 / 1.6))
	# En bas : la fiche du coup
	card = PanelContainer.new()
	card.theme_type_variation = "ResultCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	_warn = MenuStyle.label(v, "", 30, AimMarks.WATER, "gras")
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	for e in [["vise", "Tu vises à"], ["reste", "Il restera"], ["drapeau", "Au drapeau"]]:
		var c := VBoxContainer.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", -8)
		row.add_child(c)
		MenuStyle.label(c, e[1], 26, MenuStyle.DIM, "demi").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var l := MenuStyle.label(c, "", 64, MenuStyle.GOLD if e[0] == "vise" else MenuStyle.INK, "titre")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cells[e[0]] = l
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 12)
	v.add_child(br)
	b_prev = _arrow(br, "retour")
	_club = MenuStyle.label(br, "", 34, MenuStyle.INK, "gras")
	_club.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_club.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b_next = _arrow(br, "suivant")
	b_play = Button.new()
	b_play.text = "Jouer"
	b_play.focus_mode = Control.FOCUS_NONE
	b_play.theme_type_variation = "NextButton"
	b_play.custom_minimum_size = Vector2(330, 120)
	b_play.add_theme_font_override("font", MenuStyle.font("titre"))
	b_play.add_theme_font_size_override("font_size", 48)
	b_play.pressed.connect(func(): closed.emit())
	MenuStyle.press_scale(b_play)
	br.add_child(b_play)


func _round(parent: Control, icon: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(110, 110)
	MenuStyle.skin_button(b, "hud", "rond")
	if icon != "":
		MenuStyle.button_icon(b, icon, 48)
	parent.add_child(b)
	return b


func _arrow(parent: Control, icon: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(110, 120)
	b.theme_type_variation = "SheetButton"
	MenuStyle.button_icon(b, icon, 48)
	parent.add_child(b)
	return b


func open(insets: Vector2, side: float) -> void:
	var m := get_node("Marges") as MarginContainer
	m.add_theme_constant_override("margin_top", int(insets.x) + 16)
	m.add_theme_constant_override("margin_bottom", int(insets.y) + 24)
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, int(side))
	card.custom_minimum_size.x = 0.0
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if Landscape.on else Control.SIZE_FILL
	_touch.clear()
	_dragging = false
	_pinched = false
	world.map_zoom = 1.0
	world.map_pan = Vector2.ZERO
	visible = true


func set_info(p_title: String, p_sub: String, club: String, aim: String, left: String, flag: String, warn: String) -> void:
	title.text = p_title
	sub.text = p_sub
	_club.text = club
	_cells.vise.text = aim
	_cells.reste.text = left
	_cells.drapeau.text = flag
	_warn.text = warn
	_warn.visible = warn != ""


# ---------------------------------------------------------------- gestes

## Mètres par unité de l'interface, au zoom actuel.
func _mpp() -> float:
	return world.map_size / world.map_zoom / maxf(size.y, 1.0)


## Déplacement à l'écran -> déplacement au sol.
func _ground(d: Vector2) -> Vector2:
	var right := Vector2(-world.map_up.y, world.map_up.x)
	return right * d.x - world.map_up * d.y


## Zoome en gardant sous le doigt le même point du trou.
func zoom_at(px: Vector2, k: float) -> void:
	var before := _mpp()
	world.map_zoom = clampf(world.map_zoom * k, 1.0, ZOOM_MAX)
	_pan(_ground(px - size * 0.5) * (before - _mpp()))


func _pan(d: Vector2) -> void:
	# À 1x, la carte est entière : rien à déplacer. Ensuite, le centre reste sur le trou.
	var lim := world.map_size * 0.5 * (1.0 - 1.0 / world.map_zoom)
	world.map_pan = (world.map_pan + d).limit_length(lim)
	moved.emit()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event() # le même doigt, déjà compté comme toucher
		return
	var st := e as InputEventScreenTouch
	var sd := e as InputEventScreenDrag
	var mb := e as InputEventMouseButton
	var mm := e as InputEventMouseMotion
	if st != null:
		_press(st.index, st.position, st.pressed)
	elif sd != null:
		_drag(sd.index, sd.position)
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_press(0, mb.position, mb.pressed)
	elif mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_at(mb.position, 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
	elif mm != null and _touch.has(0):
		_drag(0, mm.position)
	accept_event()


func _press(i: int, p: Vector2, down: bool) -> void:
	if down:
		_touch[i] = p
		if _touch.size() == 1:
			_start = p
			_dragging = false
			_pinched = false
		else:
			_pinched = true
		return
	if not _touch.has(i):
		return
	_touch.erase(i)
	if _touch.is_empty() and not _dragging and not _pinched:
		aimed.emit(p)


func _drag(i: int, p: Vector2) -> void:
	if not _touch.has(i):
		return
	var was: Vector2 = _touch[i]
	if _touch.size() == 1:
		if not _pinched and not _dragging and p.distance_to(_start) < TAP_PX:
			return
		_dragging = true
		_touch[i] = p
		_pan(-_ground(p - was) * _mpp())
		return
	var other := Vector2.ZERO
	for k in _touch:
		if k != i:
			other = _touch[k]
	_touch[i] = p
	var mid0 := (was + other) * 0.5
	var mid1 := (p + other) * 0.5
	_pan(-_ground(mid1 - mid0) * _mpp())
	zoom_at(mid1, maxf(p.distance_to(other), 20.0) / maxf(was.distance_to(other), 20.0))


# ---------------------------------------------------------------- la ligne de visée

func _process(_delta: float) -> void:
	if not visible or world == null or world.course == null:
		return
	var a: Variant = marks._to_screen(world.ball.position)
	var b: Variant = marks._to_screen(world.aim_point) if world.aim_shown else null
	var h: Variant = marks._to_screen(world.pin_point)
	var line := PackedVector2Array([a, b, h]) if a != null and b != null and h != null else PackedVector2Array()
	if line != _line:
		_line = line
		queue_redraw()


func _draw() -> void:
	if _line.size() < 3:
		return
	draw_line(_line[0], _line[1], Color(0, 0, 0, 0.45), 11.0, true)
	draw_line(_line[0], _line[1], AimMarks.AIM, 6.0, true)
	if _line[1].distance_to(_line[2]) > 30.0:
		draw_dashed_line(_line[1], _line[2], Color(1, 1, 1, 0.85), 4.0, 18.0, true, true)
	draw_circle(_line[0], 15.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(_line[0], 11.0, Color.WHITE, true, -1.0, true)
