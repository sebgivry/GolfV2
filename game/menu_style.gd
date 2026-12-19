class_name MenuStyle
extends RefCounted
## Le style des menus de GolfPro (accueil, nouvelle ronde, pause, carrière, réglages, aide, carte de
## pointage, bilan, écran de chargement), d'après les conventions des jeux de golf mobiles populaires :
## gros titres condensés en italique, cartes sombres arrondies, boutons « en relief » (bord du bas plus
## foncé), un bouton principal vert, une barre d'onglets en bas et des interrupteurs pour les réglages.
## Les icônes sont dessinées (aucune image ni police d'icônes à fournir).

const NIGHT := Color("#06122b") ## fond le plus sombre
const CARD := Color(0.055, 0.11, 0.24, 0.94) ## carte
const CARD_HI := Color(0.09, 0.17, 0.34, 0.96) ## carte en relief (ligne choisie, tuile)
const LINE := Color(1, 1, 1, 0.10)
const INK := Color("#ffffff")
const DIM := Color("#a8badb")
const FAINT := Color(1, 1, 1, 0.45)
const GOLD := Color("#ffc935")
const GOLD_EDGE := Color("#c98a0c")
const GREEN := Color("#3ccb5f")
const GREEN_EDGE := Color("#1f8a3d")
const BLUE := Color("#2f7ff5")
const BLUE_EDGE := Color("#1b4fae")
const GLASS := Color(1, 1, 1, 0.09)
const GLASS_EDGE := Color(1, 1, 1, 0.04)
const RED := Color("#ef4b3f")
const NAVY := Color("#0b1a3a") ## texte sur fond doré

## Couleurs des scores (convention des cartes de pointage) : aigle, oiselet, normale, boguey, double+
const SCORE_COLORS := [Color("#f5b91c"), Color("#ef4b3f"), Color(1, 1, 1, 0), Color("#2f7ff5"), Color("#1b3f8f")]

static var _fonts := {}


## Polices (Barlow, SIL OFL) : "titre" (condensée extra-grasse italique), "titre2", "texte", "gras".
static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var path: String = {
			"titre": "res://assets/police/BarlowCondensed-ExtraBoldItalic.ttf",
			"titre2": "res://assets/police/BarlowCondensed-BoldItalic.ttf",
			"texte": "res://assets/police/Barlow-Medium.ttf",
			"demi": "res://assets/police/Barlow-SemiBold.ttf",
			"gras": "res://assets/police/Barlow-Bold.ttf",
		}[kind]
		_fonts[kind] = load(path)
	return _fonts[kind]


static func label(parent: Control, text: String, size_px: int, color: Color, kind := "texte") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(l)
	return l


## Grand titre condensé, avec une ombre portée.
static func title(parent: Control, text: String, size_px: int, color := INK) -> Label:
	var l := label(parent, text, size_px, color, "titre")
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 4)
	return l


static func box(bg: Color, radius: int, border := Color(0, 0, 0, 0), bw := 0, pad := 28) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing_size = 1.2
	return sb


## Carte sombre (le contenu va dans la colonne rendue).
static func card(parent: Control, pad := 32, bg := CARD) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_box(pad, bg.a))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	return v


# ---------------------------------------------------------------- habillages en relief (Blender)
# Images rendues par tools/interface/rendu_boutons.py (assets/ui/). Chaque forme a sa géométrie :
# [pixels par unité, rayon des coins (u), épaisseur visible du rebord (u), marge autour (u)].
const _SKIN := {
	"bouton": [60.0, 0.5, 0.13, 0.17], "bouton_p": [40.0, 0.5, 0.13, 0.17], "rond": [60.0, 0.75, 0.1, 0.17],
	"disque": [110.0, 1.0, 0.1, 0.17], "panneau": [60.0, 0.55, 0.06, 0.13],
}
static var _tex := {}


## Image de l'interface (assets/ui/<nom>.png), ou null si elle n'existe pas.
static func ui_tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := "res://assets/ui/%s.png" % name
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]


## Habillage en relief, étiré en 9 tranches. shape : "bouton", "bouton_p" (petit), "rond", "disque",
## "panneau". color : "vert", "or", "bleu", "rouge", "verre", "blanc" (panneau : "", "clair", "blanc").
## down : la version enfoncée (le dessus descend sur le rebord). Null si l'image manque.
static func skin(shape: String, color := "verre", down := false, alpha := 1.0) -> StyleBox:
	var name := ""
	match shape:
		"bouton":
			name = "bouton_%s%s" % [color, "_bas" if down else ""]
		"bouton_p":
			name = "bouton_%s%s_p" % [color, "_bas" if down else ""]
		"rond":
			name = "rond_%s%s" % [color, "_bas" if down else ""]
		"disque":
			name = "disque_or%s" % ("_bas" if down else "")
		"panneau":
			name = "panneau" + ("_" + color if color != "" and color != "verre" else "")
	var tex := ui_tex(name)
	if tex == null:
		return null
	var g: Array = _SKIN[shape]
	var ppu: float = g[0]
	var r: float = g[1] * ppu
	var lip: float = g[2] * ppu
	var pad: float = g[3] * ppu
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	var w := tex.get_width()
	var h := tex.get_height()
	var side := minf(pad + r + 2.0, w * 0.5 - 1.0)
	sb.texture_margin_left = side
	sb.texture_margin_right = side
	sb.texture_margin_top = minf(pad + r + 2.0, h * 0.5 - 1.0)
	sb.texture_margin_bottom = minf(pad + r + 2.0, h * 0.5 - 1.0)
	if shape == "rond" or shape == "disque": # image entière, étirée d'un bloc (reste ronde sur un carré)
		sb.texture_margin_left = 0
		sb.texture_margin_right = 0
		sb.texture_margin_top = 0
		sb.texture_margin_bottom = 0
	# La marge transparente déborde du contrôle : le bouton visible remplit exactement son rectangle
	sb.expand_margin_left = pad
	sb.expand_margin_right = pad
	sb.expand_margin_top = pad
	sb.expand_margin_bottom = maxf(pad - lip, 0.0)
	var shift := lip * 0.6 if down else 0.0
	sb.content_margin_left = maxf(r * 0.6, 14.0)
	sb.content_margin_right = maxf(r * 0.6, 14.0)
	sb.content_margin_top = 4.0 + shift
	sb.content_margin_bottom = lip + 4.0 - shift
	sb.modulate_color = Color(1, 1, 1, alpha)
	return sb


## Nom de la couleur d'habillage la plus proche d'une couleur de bouton.
static func skin_color(bg: Color) -> String:
	if bg.a < 0.5 or bg.v < 0.45:
		return "verre"
	if bg.s < 0.2:
		return "blanc" if bg.v > 0.8 else "verre"
	var hh := bg.h
	if hh < 0.05 or hh > 0.93:
		return "rouge"
	if hh < 0.2:
		return "or"
	if hh < 0.5:
		return "vert"
	return "bleu"


## Habille un bouton en relief (normal, enfoncé, désactivé). shape vide : déduite de sa taille.
static func skin_button(b: Button, color: String, shape := "", alpha := 1.0) -> bool:
	if shape == "":
		var m := b.custom_minimum_size
		if m.x > 0.0 and absf(m.x - m.y) < 4.0:
			shape = "rond"
		else:
			shape = "bouton" if m.y >= 100.0 else "bouton_p"
	var up := skin(shape, color, false, alpha)
	var dn := skin(shape, color, true, alpha)
	if up == null or dn == null:
		return false
	for s in ["normal", "hover", "disabled"]:
		b.add_theme_stylebox_override(s, up)
	b.add_theme_stylebox_override("pressed", up if b.toggle_mode else dn)
	b.add_theme_stylebox_override("hover_pressed", up if b.toggle_mode else dn)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return true


## Style « en relief » d'un bouton : habillage rendu dans Blender (sinon bord du bas plus foncé,
## qui s'aplatit quand on appuie).
static func bevel(b: Button, bg: Color, edge: Color, radius := 30, depth := 10) -> void:
	if skin_button(b, skin_color(bg)):
		return
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if s == "focus":
			b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
			continue
		var down: bool = s in ["pressed", "hover_pressed"] and not b.toggle_mode
		var sb := box(bg.darkened(0.08) if down else bg, radius, edge, 0, 0)
		sb.border_width_bottom = int(depth * 0.35) if down else depth
		sb.expand_margin_top = -depth * 0.65 if down else 0.0
		sb.content_margin_top = depth * 0.65 if down else 0.0
		if bg.a > 0.5:
			sb.shadow_color = Color(0, 0, 0, 0.3)
			sb.shadow_size = 10 if not down else 4
			sb.shadow_offset = Vector2(0, 6 if not down else 2)
		b.add_theme_stylebox_override(s, sb)


## Panneau en relief (habillage Blender), avec la marge intérieure pad.
static func panel_box(pad := 28, alpha := 0.96, color := "") -> StyleBox:
	var sb := skin("panneau", color, false, alpha)
	if sb == null:
		var f := box(CARD, 34, Color(1, 1, 1, 0.08), 2, pad)
		f.shadow_color = Color(0, 0, 0, 0.35)
		f.shadow_size = 16
		f.shadow_offset = Vector2(0, 8)
		return f
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad + 4
	return sb


## Gros bouton à une ou deux lignes (« JOUER » / « Ronde de 18 trous »).
static func big_button(parent: Control, text: String, sub: String, bg: Color, edge: Color, fg := INK,
		height := 168, size_px := 64) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	bevel(b, bg, edge, 34, 12)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_bottom = -12
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -6)
	b.add_child(v)
	var th := HBoxContainer.new()
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_theme_constant_override("separation", 14)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(th)
	if text in ["JOUER", "COMMENCER", "REPRENDRE", "CONTINUER"] and ui_tex("icone_balle") != null:
		var ic := Icon.new("balle", INK, size_px * 1.15)
		ic.name = "IconeJouer"
		th.add_child(ic)
	var t := title(th, text, size_px, fg)
	t.name = "Titre"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if fg == NAVY:
		t.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.25))
		t.add_theme_constant_override("shadow_offset_y", 2)
	else:
		raised_text(t, edge.darkened(0.35), 10)
	var d := label(v, sub, 26, Color(fg, 0.92), "demi")
	d.name = "Detail"
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.visible = sub != ""
	if fg != NAVY:
		raised_text(d, edge.darkened(0.35), 6)
	# Le texte descend avec le dessus du bouton quand on appuie
	b.button_down.connect(func(): v.offset_top = 7; v.offset_bottom = -5)
	b.button_up.connect(func(): v.offset_top = 0; v.offset_bottom = -12)
	if b.get_theme_stylebox("normal") is StyleBoxTexture:
		if parent != null:
			parent.add_child(b)
		return b
	# Reflet en haut du bouton (aspect brillant)
	var gloss := Panel.new()
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	gloss.offset_left = 10
	gloss.offset_right = -10
	gloss.offset_top = 6
	gloss.offset_bottom = height * 0.38
	var gs := box(Color(1, 1, 1, 0.13), 26, Color(0, 0, 0, 0), 0, 0)
	gs.corner_radius_bottom_left = 60
	gs.corner_radius_bottom_right = 60
	gloss.add_theme_stylebox_override("panel", gs)
	b.add_child(gloss)
	b.move_child(gloss, 0)
	if parent != null:
		parent.add_child(b)
	return b


## Texte « en relief » : contour foncé et ombre portée sous les lettres.
static func raised_text(l: Label, outline: Color, size_px := 8) -> void:
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", size_px)
	l.add_theme_color_override("font_shadow_color", Color(outline.darkened(0.4), 0.8))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(3, size_px / 2))
	l.add_theme_constant_override("shadow_outline_size", size_px)


static func set_big_text(b: Button, text: String, sub: String) -> void:
	(b.find_child("Titre", true, false) as Label).text = text
	var d := b.find_child("Detail", true, false) as Label
	d.text = sub
	d.visible = sub != ""


## Pastille (« 18 TROUS »).
static func chip(parent: Control, text: String, bg := Color(1, 1, 1, 0.12), fg := INK) -> Label:
	var l := label(parent, text, 23, fg, "gras")
	var sb := box(bg, 16, Color(0, 0, 0, 0), 0, 0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	l.add_theme_stylebox_override("normal", sb)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Image aux coins arrondis (le Panel arrondi sert de masque).
static func rounded_image(parent: Control, tex: Texture2D, size: Vector2, radius := 24) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = size
	p.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", box(Color(0.1, 0.3, 0.12), radius))
	var tr := TextureRect.new()
	tr.name = "Image"
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tr)
	if parent != null:
		parent.add_child(p)
	return p


## Plan illustré d'un trou (fait par tools/menu/plans_trous.py), ou null.
static func hole_plan(n: int) -> Texture2D:
	var path := "res://assets/menu/trou_%02d.jpg" % n
	return load(path) if ResourceLoader.exists(path) else null


## Nombre avec une espace pour les milliers (6 029).
static func thousands(n: int) -> String:
	return str(n) if n < 1000 else "%d %03d" % [n / 1000, n % 1000]


## Score par rapport à la normale (« Pair », « +3 », « −2 »).
static func diff_text(d: int) -> String:
	return "Pair" if d == 0 else ("+%d" % d if d > 0 else "−%d" % -d)


static func diff_color(d: int) -> Color:
	return INK if d == 0 else (Color("#ff7a6e") if d < 0 else Color("#7fb2ff"))


# ---------------------------------------------------------------- icônes dessinées

## Icône dessinée : "accueil", "carriere", "aide", "reglages", "drapeau", "carte", "recommencer",
## "retour", "jouer", "quitter", "golfeur", "trophee", "pause".
class Icon extends Control:
	var kind := "drapeau"
	var color := Color.WHITE

	func _init(p_kind := "drapeau", p_color := Color.WHITE, side := 56.0) -> void:
		kind = p_kind
		color = p_color
		custom_minimum_size = Vector2(side, side)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_color(c: Color) -> void:
		color = c
		queue_redraw()

	const TEX3D := {"accueil": "accueil", "carriere": "trophee", "trophee": "trophee", "aide": "aide",
		"reglages": "reglages", "drapeau": "drapeau", "carte": "carte", "golfeur": "golfeur", "jouer": "jouer",
		"sac": "sac", "balle": "balle"}

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := (size - Vector2(s, s)) * 0.5
		# Icône 3D rendue dans Blender (tools/interface/rendu_icones.py), un peu plus grande que la case
		var tex: Texture2D = MenuStyle.ui_tex("icone_" + TEX3D[kind]) if TEX3D.has(kind) else null
		if tex != null:
			var big := s * 1.18
			var tint := Color.WHITE
			if color.s < 0.3 and color.v < 0.95: # icône éteinte (onglet pas choisi)
				tint = Color(0.62, 0.68, 0.8, 0.85)
			draw_texture_rect(tex, Rect2(o + Vector2(s - big, s - big) * 0.5, Vector2(big, big)), false, tint)
			return
		var w := maxf(2.0, s * 0.09)
		var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
		match kind:
			"accueil":
				draw_colored_polygon(PackedVector2Array([P.call(0.5, 0.1), P.call(0.92, 0.48), P.call(0.08, 0.48)]), color)
				draw_rect(Rect2(P.call(0.2, 0.46), Vector2(0.6, 0.44) * s), color)
				draw_rect(Rect2(P.call(0.42, 0.62), Vector2(0.16, 0.28) * s), Color(0, 0, 0, 0.55))
			"carriere", "trophee":
				draw_colored_polygon(PackedVector2Array([P.call(0.24, 0.12), P.call(0.76, 0.12), P.call(0.7, 0.42),
					P.call(0.5, 0.58), P.call(0.3, 0.42)]), color)
				draw_arc(P.call(0.24, 0.28), s * 0.12, PI * 0.5, PI * 1.5, 12, color, w * 0.8)
				draw_arc(P.call(0.76, 0.28), s * 0.12, -PI * 0.5, PI * 0.5, 12, color, w * 0.8)
				draw_rect(Rect2(P.call(0.45, 0.56), Vector2(0.1, 0.18) * s), color)
				draw_rect(Rect2(P.call(0.28, 0.74), Vector2(0.44, 0.14) * s), color)
			"aide":
				draw_arc(P.call(0.5, 0.5), s * 0.4, 0, TAU, 32, color, w)
				var f := MenuStyle.font("gras")
				var fs := int(s * 0.56)
				var tw := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(f, P.call(0.5, 0.7) - Vector2(tw * 0.5, 0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
			"reglages":
				var c: Vector2 = P.call(0.5, 0.5)
				for i in 8:
					var a := TAU * i / 8.0
					var d := Vector2(cos(a), sin(a))
					var t := Vector2(-d.y, d.x)
					draw_colored_polygon(PackedVector2Array([c + d * s * 0.26 + t * s * 0.08, c + d * s * 0.44 + t * s * 0.06,
						c + d * s * 0.44 - t * s * 0.06, c + d * s * 0.26 - t * s * 0.08]), color)
				draw_circle(c, s * 0.3, color)
				draw_circle(c, s * 0.12, Color(0, 0, 0, 0.6))
			"drapeau":
				draw_line(P.call(0.3, 0.1), P.call(0.3, 0.9), color, w)
				draw_colored_polygon(PackedVector2Array([P.call(0.3, 0.1), P.call(0.82, 0.27), P.call(0.3, 0.44)]), color)
				draw_circle(P.call(0.3, 0.9), s * 0.08, color)
			"carte":
				for i in 3:
					for j in 3:
						draw_rect(Rect2(P.call(0.12 + i * 0.27, 0.12 + j * 0.27), Vector2(0.22, 0.22) * s), color)
			"recommencer":
				draw_arc(P.call(0.5, 0.52), s * 0.32, -PI * 0.15, PI * 1.45, 28, color, w)
				var tip: Vector2 = P.call(0.5, 0.52) + Vector2(cos(-PI * 0.15), sin(-PI * 0.15)) * s * 0.32
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.16, -0.12) * s, tip + Vector2(0.12, -0.1) * s,
					tip + Vector2(0.02, 0.16) * s]), color)
			"retour":
				draw_polyline(PackedVector2Array([P.call(0.62, 0.18), P.call(0.3, 0.5), P.call(0.62, 0.82)]), color, w * 1.3, true)
			"jouer":
				draw_colored_polygon(PackedVector2Array([P.call(0.28, 0.14), P.call(0.86, 0.5), P.call(0.28, 0.86)]), color)
			"pause":
				draw_rect(Rect2(P.call(0.24, 0.16), Vector2(0.18, 0.68) * s), color)
				draw_rect(Rect2(P.call(0.58, 0.16), Vector2(0.18, 0.68) * s), color)
			"quitter":
				draw_polyline(PackedVector2Array([P.call(0.5, 0.14), P.call(0.16, 0.14), P.call(0.16, 0.86), P.call(0.5, 0.86)]), color, w, true)
				draw_line(P.call(0.36, 0.5), P.call(0.86, 0.5), color, w)
				draw_polyline(PackedVector2Array([P.call(0.68, 0.3), P.call(0.88, 0.5), P.call(0.68, 0.7)]), color, w, true)
			"golfeur":
				draw_circle(P.call(0.5, 0.3), s * 0.17, color)
				var body := PackedVector2Array()
				for i in 17:
					var a := PI + PI * i / 16.0
					body.append(P.call(0.5, 0.95) + Vector2(cos(a) * 0.34, sin(a) * 0.4) * s)
				draw_colored_polygon(body, color)


## Interrupteur (réglages) : pastille qui glisse à droite quand c'est oui.
class Switch extends Control:
	var on := false
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(104, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_on(v: bool, animate := true) -> void:
		on = v
		if not animate or not is_inside_tree():
			_t = 1.0 if on else 0.0
			queue_redraw()
			return
		var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(x: float):
			_t = x
			queue_redraw(), _t, 1.0 if on else 0.0, 0.16)

	func _draw() -> void:
		var r := size.y * 0.5
		var track := Color(1, 1, 1, 0.18).lerp(MenuStyle.GREEN, _t)
		var sb := StyleBoxFlat.new()
		sb.bg_color = track
		sb.set_corner_radius_all(int(r))
		sb.anti_aliasing_size = 1.2
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var x := lerpf(r, size.x - r, _t)
		draw_circle(Vector2(x, r + 2), r - 5, Color(0, 0, 0, 0.25))
		draw_circle(Vector2(x, r), r - 6, Color.WHITE)
