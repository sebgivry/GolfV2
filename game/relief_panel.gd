class_name ReliefPanel
extends PanelContainer
## Balle à l'eau : le joueur choisit d'où il joue (core/relief.gd). Trois cartes, chacune avec un petit schéma, la
## distance qui restera au drapeau et le sol où la balle sera posée. Toucher une carte y pose la balle : la vue 3D
## derrière montre le vrai coup à jouer. Rien n'est décidé avant « Jouer d'ici ».

signal picked(kind: int)
signal confirmed

const NAMES := {Relief.REPLAY: "Rejouer", Relief.LATERAL: "Drop latéral", Relief.LINE: "Ligne du drapeau"}
const DETAILS := {Relief.REPLAY: "du même endroit", Relief.LATERAL: "au bord de l'eau", Relief.LINE: "derrière l'eau"}

var _cards := {} ## choix -> {b, name, dist, lie, art}
var _count: Label
var _go: Button
var _tw: Tween


func _init() -> void:
	theme_type_variation = "ResultCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	offset_bottom = -24
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := MenuStyle.title(head, "Dans l'eau", 54)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count = MenuStyle.chip(head, "", MenuStyle.GLASS, MenuStyle.INK)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	for kind: int in Relief.KINDS:
		_make_card(row, kind)
	_go = Button.new()
	_go.text = "Jouer d'ici"
	_go.focus_mode = Control.FOCUS_NONE
	_go.theme_type_variation = "NextButton"
	_go.custom_minimum_size = Vector2(0, 116)
	_go.add_theme_font_override("font", MenuStyle.font("titre"))
	_go.add_theme_font_size_override("font_size", 48)
	MenuStyle.press_scale(_go)
	_go.pressed.connect(func(): confirmed.emit())
	v.add_child(_go)


## Écran partagé : les cartes remplissent le panneau du bas, sans cadre autour.
func fill(on: bool) -> void:
	theme_type_variation = "PlainPanel" if on else "ResultCard"
	(_go.get_parent().get_child(1) as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	_go.custom_minimum_size.y = 150.0 if on else 116.0


func _make_card(row: Control, kind: int) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 404)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	row.add_child(b)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 12
	v.offset_bottom = -12
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var art := Art.new()
	art.kind = kind
	art.custom_minimum_size = Vector2(0, 150)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)
	var c := {"b": b, "art": art}
	c.name = MenuStyle.label(v, NAMES[kind], 36, MenuStyle.INK, "titre")
	c.detail = MenuStyle.label(v, DETAILS[kind], 23, MenuStyle.DIM, "demi")
	c.dist = MenuStyle.title(v, "", 60, MenuStyle.INK)
	c.lie = MenuStyle.label(v, "", 24, MenuStyle.INK, "demi")
	for k in ["name", "detail", "dist", "lie"]:
		c[k].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.press_scale(b)
	b.pressed.connect(func(): picked.emit(kind))
	_cards[kind] = c


## options : choix -> {dist, lie} (absent : impossible ici). stroke : numéro du prochain coup, pénalité comprise.
func open(options: Dictionary, stroke: int, selected: int) -> void:
	_count.text = "+1 coup de pénalité · %de coup" % stroke
	for kind: int in _cards:
		var c: Dictionary = _cards[kind]
		var ok := options.has(kind)
		c.b.disabled = not ok
		c.b.modulate.a = 1.0 if ok else 0.4
		c.dist.text = options[kind].dist if ok else "—"
		c.lie.text = options[kind].lie if ok else "Impossible ici"
	select(selected)
	visible = true
	modulate.a = 0.0
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, 0.25)


func select(kind: int) -> void:
	for k: int in _cards:
		var on := k == kind
		var b: Button = _cards[k].b
		var sb := MenuStyle.box(MenuStyle.CARD_HI if on else MenuStyle.GLASS, 26, MenuStyle.GOLD if on else MenuStyle.LINE, 5 if on else 2, 0)
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			b.add_theme_stylebox_override(s, sb)
		(_cards[k].dist as Label).add_theme_color_override("font_color", MenuStyle.GOLD if on else MenuStyle.INK)


func close() -> void:
	visible = false


## Schéma vu du dessus : le drapeau en haut, l'eau au milieu, d'où la balle est venue en bas, et la balle posée.
class Art extends Control:
	var kind := Relief.REPLAY

	const WATER := Color("#3f95dc") ## mêmes couleurs que la mini-carte
	const GRASS := Color("#3f9a37")
	const FAIRWAY := Color("#74c94b")
	const GREEN := Color("#a6ec7e")
	const DARK := Color(0.02, 0.06, 0.14)

	func _draw() -> void:
		var w := minf(size.x, 250.0)
		var o := Vector2((size.x - w) * 0.5, 0.0)
		var h := size.y - 6.0
		var at := func(x: float, y: float) -> Vector2: return o + Vector2(x * w, y * h)
		draw_style_box(MenuStyle.box(GRASS, 18, Color(0, 0, 0, 0), 0, 0), Rect2(o, Vector2(w, h)))
		# Allée en biais, green au bout à droite, étang en travers
		_blob(at.call(0.3, 0.84), Vector2(0.2 * w, 0.13 * h), FAIRWAY)
		_blob(at.call(0.76, 0.2), Vector2(0.15 * w, 0.14 * h), GREEN)
		_blob(at.call(0.54, 0.45), Vector2(0.24 * w, 0.18 * h), WATER.lightened(0.45))
		_blob(at.call(0.54, 0.45), Vector2(0.225 * w, 0.16 * h), WATER)
		var flag: Vector2 = at.call(0.76, 0.2)
		var tee: Vector2 = at.call(0.24, 0.86)
		var plouf: Vector2 = at.call(0.52, 0.45)
		var spot := tee
		if kind != Relief.REPLAY:
			_dashes(tee, plouf, Color(1, 1, 1, 0.55), 3.0)
		match kind:
			Relief.REPLAY:
				# Retour en arc de l'eau jusqu'au point de départ
				var mid: Vector2 = at.call(0.14, 0.38)
				var pts := PackedVector2Array()
				for i in 25:
					var t := i / 24.0
					pts.append(plouf.lerp(mid, t).lerp(mid.lerp(tee - Vector2(3, 16), t), t))
				draw_polyline(pts, Color.WHITE, 5.0, true)
				_head(pts[24], (pts[24] - pts[21]).normalized())
			Relief.LATERAL:
				var edge: Vector2 = at.call(0.4, 0.6)
				spot = at.call(0.2, 0.52)
				draw_line(edge, spot + (edge - spot).normalized() * 20.0, Color.WHITE, 5.0, true)
				_head(spot + (edge - spot).normalized() * 14.0, (spot - edge).normalized())
			Relief.LINE:
				var edge: Vector2 = at.call(0.46, 0.6)
				var d := (edge - flag).normalized()
				spot = edge + d * (h * 0.27)
				_dashes(flag, spot, MenuStyle.GOLD, 5.0)
		# Le plouf : deux ronds dans l'eau
		draw_arc(plouf, 5.0, 0.0, TAU, 20, Color.WHITE, 2.5, true)
		draw_arc(plouf, 11.0, 0.0, TAU, 24, Color(1, 1, 1, 0.55), 2.0, true)
		draw_line(flag, flag - Vector2(0, 26), Color.WHITE, 3.0, true)
		draw_colored_polygon(PackedVector2Array([flag + Vector2(1, -26), flag + Vector2(18, -20), flag + Vector2(1, -14)]), MenuStyle.RED)
		draw_circle(spot, 11.0, Color(DARK, 0.5), true, -1.0, true)
		draw_circle(spot, 8.5, Color.WHITE, true, -1.0, true)

	func _blob(c: Vector2, r: Vector2, color: Color) -> void:
		var pts := PackedVector2Array()
		for i in 40:
			var a := TAU * i / 40.0
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * (1.0 + 0.07 * sin(a * 3.0 + 0.6)))
		draw_colored_polygon(pts, color)
		pts.append(pts[0])
		draw_polyline(pts, color, 1.5, true)

	func _dashes(a: Vector2, b: Vector2, color: Color, width: float) -> void:
		draw_dashed_line(a, b, color, width, 9.0, true, true)

	func _head(tip: Vector2, d: Vector2) -> void:
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([tip + d * 9.0, tip - d * 5.0 + n * 9.0, tip - d * 5.0 - n * 9.0]), Color.WHITE)
