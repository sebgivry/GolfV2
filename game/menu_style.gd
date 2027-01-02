class_name MenuStyle
extends RefCounted
## Le style de toute l'interface de GolfPro (menus et écran de jeu), refait le 28 déc. 2026 : surfaces sombres et
## plates, un peu transparentes, coins ronds, aucun faux relief ni contour de texte. Une seule couleur d'accent,
## l'or : elle marque le bouton principal et le choix actif, jamais une décoration. Le blanc porte l'information,
## le gris-vert porte les légendes. Icônes au trait (Lucide, licence ISC, assets/icones/).

const NIGHT := Color("#081113") ## fond le plus sombre
const CARD := Color(0.047, 0.086, 0.094, 0.90) ## carte
const CARD_HI := Color(1, 1, 1, 0.10) ## surface posée sur une carte (tuile, bouton secondaire)
const HUD_BG := Color(0.035, 0.07, 0.078, 0.74) ## surfaces de l'écran de jeu : le terrain se devine derrière
const LINE := Color(1, 1, 1, 0.09)
const INK := Color("#ffffff")
const DIM := Color("#b4c3c2")
const FAINT := Color(1, 1, 1, 0.45)
const GOLD := Color("#ffce3a")
const GOLD_EDGE := Color("#e0a91c") ## l'or quand on appuie
const GREEN := Color("#4fd67a")
const GREEN_EDGE := Color("#2c9a52")
const BLUE := Color("#5aa9ff")
const BLUE_EDGE := Color("#2f78cc")
const GLASS := Color(1, 1, 1, 0.09)
const GLASS_EDGE := Color(1, 1, 1, 0.04)
const RED := Color("#ff5a4a")
const NAVY := Color("#10191a") ## texte sur fond doré

## Couleurs des scores (convention des cartes de pointage) : aigle, oiselet, normale, boguey, double+
const SCORE_COLORS := [Color("#f5b91c"), Color("#ef4b3f"), Color(1, 1, 1, 0), Color("#2f7ff5"), Color("#1b3f8f")]

static var _fonts := {}


## Polices (Barlow, SIL OFL) : "titre" (condensée grasse : titres et chiffres), "logo" (italique), "texte", "demi", "gras".
## Les signes absents de Barlow (▲, ▼…) viennent de la police de secours de Godot.
static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var path: String = {
			"titre": "res://assets/police/BarlowCondensed-Bold.ttf",
			"logo": "res://assets/police/BarlowCondensed-ExtraBoldItalic.ttf",
			"texte": "res://assets/police/Barlow-Medium.ttf",
			"demi": "res://assets/police/Barlow-SemiBold.ttf",
			"gras": "res://assets/police/Barlow-Bold.ttf",
		}[kind]
		var f: FontFile = load(path)
		f.fallbacks = [ThemeDB.fallback_font]
		_fonts[kind] = f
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


## Grand titre condensé, avec une ombre douce (lisible même posé sur le terrain).
static func title(parent: Control, text: String, size_px: int, color := INK) -> Label:
	var l := label(parent, text, size_px, color, "titre")
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.28))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


## Le nom du jeu.
static func logo(parent: Control, size_px: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", int(size_px * 0.03))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	for part in [["GOLF", INK], ["PRO", GOLD]]:
		var l := title(h, part[0], size_px, part[1])
		l.add_theme_font_override("font", font("logo"))
	return h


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


# ---------------------------------------------------------------- surfaces

static var _tex := {}


## Image de l'interface (assets/ui/<nom>.png), ou null si elle n'existe pas.
static func ui_tex(name: String) -> Texture2D:
	return _image("res://assets/ui/%s.png" % name)


## Icône au trait blanc (assets/icones/<nom>.png), ou null.
static func icon_tex(name: String) -> Texture2D:
	return _image("res://assets/icones/%s.png" % name)


static func _image(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


const _RADIUS := {"bouton": 34, "bouton_p": 26, "rond": 999, "disque": 999, "panneau": 38}


## Surface plate. shape : "bouton", "bouton_p" (petit), "rond", "disque" ou "panneau". color : "or" (action
## principale, choix actif), "vert" (même chose), "bleu" ou "verre" (secondaire), "rouge", "blanc", "hud" (écran de
## jeu), et pour un panneau "" ou "clair". down : bouton enfoncé.
static func skin(shape: String, color := "verre", down := false, alpha := 1.0) -> StyleBox:
	var c := CARD_HI
	match color:
		"or", "vert":
			c = GOLD_EDGE if down else GOLD
		"rouge":
			c = RED.darkened(0.15) if down else RED
		"blanc":
			c = INK.darkened(0.12) if down else INK
		"hud":
			c = Color(HUD_BG.lightened(0.16), 0.86) if down else HUD_BG
		"bleu", "clair":
			c = Color(1, 1, 1, 0.24 if down else 0.15)
		_:
			c = Color(1, 1, 1, 0.20) if down else CARD_HI
	if shape == "panneau":
		c = Color(CARD.lightened(0.05), CARD.a) if color == "clair" else CARD
	c.a *= alpha
	var sb := box(c, _RADIUS[shape], Color(0, 0, 0, 0), 0, 0)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


## Nom de la couleur d'habillage la plus proche d'une couleur de bouton.
static func skin_color(bg: Color) -> String:
	if bg.a < 0.5 or bg.v < 0.45:
		return "verre"
	if bg == BLUE:
		return "bleu"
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


## Habille un bouton (normal, enfoncé, désactivé). shape vide : déduite de sa taille.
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


## Style d'un bouton d'après sa couleur (l'or pour l'action principale, le verre pour le reste).
static func bevel(b: Button, bg: Color, _edge: Color, _radius := 30, _depth := 10) -> void:
	skin_button(b, skin_color(bg))


## Panneau, avec la marge intérieure pad.
static func panel_box(pad := 28, alpha := 0.96, color := "") -> StyleBox:
	var sb := skin("panneau", color, false, alpha)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


const _PLAY := ["JOUER", "COMMENCER", "REPRENDRE", "CONTINUER"]


## Gros bouton à une ou deux lignes (« JOUER » / « Ronde de 18 trous »). bg doré ou vert : action principale (fond
## doré, texte foncé); toute autre couleur : action secondaire (verre, texte blanc).
static func big_button(parent: Control, text: String, sub: String, bg: Color, _edge: Color, _fg := INK,
		height := 168, size_px := 64) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -8)
	b.add_child(v)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	if text in _PLAY:
		var ic := Icon.new("jouer", NAVY, size_px * 0.66)
		ic.name = "IconeJouer"
		h.add_child(ic)
	var t := label(h, text, size_px, INK, "titre")
	t.name = "Titre"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var d := label(v, sub, 26, INK, "demi")
	d.name = "Detail"
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.visible = sub != ""
	tint_big(b, bg)
	press_scale(b)
	if parent != null:
		parent.add_child(b)
	return b


## Change la couleur d'un gros bouton, et celle de son texte avec.
static func tint_big(b: Button, bg: Color) -> void:
	bevel(b, bg, bg)
	var fg := NAVY if skin_color(bg) in ["or", "vert", "blanc"] else INK
	(b.find_child("Titre", true, false) as Label).add_theme_color_override("font_color", fg)
	(b.find_child("Detail", true, false) as Label).add_theme_color_override("font_color", Color(fg, 0.78))
	var ic := b.find_child("IconeJouer", true, false) as Icon
	if ic != null:
		ic.set_color(fg)
		ic.visible = fg == NAVY # le triangle « jouer » ne marque que l'action principale


## Le bouton se resserre un peu sous le doigt, puis revient.
static func press_scale(b: Button, k := 0.97) -> void:
	b.pivot_offset_ratio = Vector2(0.5, 0.5)
	b.button_down.connect(func(): b.create_tween().tween_property(b, "scale", Vector2.ONE * k, 0.06))
	b.button_up.connect(func():
		b.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(b, "scale", Vector2.ONE, 0.18))


## Icône au centre d'un bouton (à la place d'un caractère comme ☰ ou ◀).
static func button_icon(b: Button, kind: String, side := 44.0, color := INK) -> Icon:
	b.text = ""
	var ic := Icon.new(kind, color, side)
	b.add_child(ic)
	ic.set_anchors_preset(Control.PRESET_CENTER)
	for edge in [[SIDE_LEFT, -0.5], [SIDE_TOP, -0.5], [SIDE_RIGHT, 0.5], [SIDE_BOTTOM, 0.5]]:
		ic.set_offset(edge[0], side * edge[1])
	return ic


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
static func hole_plan(n: int, layout := "longchamp") -> Texture2D:
	var path := "res://assets/menu/%s/trou_%02d.jpg" % [layout, n]
	return load(path) if ResourceLoader.exists(path) else null


## Nombre avec une espace pour les milliers (6 029).
static func thousands(n: int) -> String:
	return str(n) if n < 1000 else "%d %03d" % [n / 1000, n % 1000]


## Score par rapport à la normale (« Pair », « +3 », « −2 »).
static func diff_text(d: int) -> String:
	return "Pair" if d == 0 else ("+%d" % d if d > 0 else "−%d" % -d)


static func diff_color(d: int) -> Color:
	return INK if d == 0 else (Color("#ff8a7e") if d < 0 else Color("#8fc4ff"))


# ---------------------------------------------------------------- icônes

## Icône au trait, teintée : "accueil", "carriere", "aide", "reglages", "drapeau", "carte", "recommencer", "retour",
## "suivant", "jouer", "quitter", "golfeur", "trophee", "pause", "menu", "fermer", "agrandir", "vue", "parcours".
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

	func _draw() -> void:
		var tex := MenuStyle.icon_tex(kind)
		if tex == null:
			return
		var s := minf(size.x, size.y)
		draw_texture_rect(tex, Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s)), false, color)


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
		var track := Color(1, 1, 1, 0.18).lerp(MenuStyle.GOLD, _t)
		var sb := StyleBoxFlat.new()
		sb.bg_color = track
		sb.set_corner_radius_all(int(r))
		sb.anti_aliasing_size = 1.2
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var x := lerpf(r, size.x - r, _t)
		draw_circle(Vector2(x, r), r - 7, Color.WHITE.lerp(MenuStyle.NAVY, _t), true, -1.0, true)
