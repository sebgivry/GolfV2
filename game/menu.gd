class_name MainMenu
extends Control
## Menus d'avant partie de GolfPro, refaits comme les jeux de golf mobiles récents : un écran
## d'accueil avec un gros bouton « Jouer » et le parcours en vedette, puis une page « Nouvelle ronde »
## (parcours, niveau, bouton Commencer), les options en interrupteurs et l'aide illustrée pas à pas.
## Il s'affiche par-dessus le parcours (on voit le décor derrière, assombri).

signal course_chosen(index: int)
signal level_chosen(index: int)
signal putting_practice
signal resume
signal restart
signal scorecard

const INK := Color("#f4f7ff")
const DIM := Color("#b9c8e6")
const GOLD := Color("#ffc935")
const GREEN := Color("#2fa35a")
const LINE := Color(1, 1, 1, 0.14)
const GLASS := Color(1, 1, 1, 0.08) ## bouton secondaire : verre clair sur la carte sombre
const NAVY := Color("#0b1a3a") ## texte sur un bouton doré

var b_resume: Button
var b_new: Button
var b_putt: Button
var b_music: Button
var b_sfx: Button
var b_grass: Button
var b_fps: Button
var b_quality: Button
var b_coach: Button
var b_vibe: Button
var b_restart: Button
var b_card: Button

var _pages := {}
var _courses_page: VBoxContainer
var _course_buttons: Array[Button] = []
var _course_sel := 0
var _level_buttons: Array[Button] = []
var _level_detail: Label
var _subtitle: Label
var _hero_title: Label
var _hero_detail: Label
var _courses: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := TextureRect.new() # le parcours derrière, assombri en dégradé (plus sombre en bas)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.05, 0.12, 0.35), Color(0.02, 0.05, 0.12, 0.55), Color(0.02, 0.05, 0.12, 0.92)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	margin.add_theme_constant_override("margin_top", 120)
	margin.add_theme_constant_override("margin_bottom", 70)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 26)
	margin.add_child(outer)
	# Logo : « Golf » blanc, « Pro » doré
	var logo := HBoxContainer.new()
	logo.alignment = BoxContainer.ALIGNMENT_CENTER
	logo.add_theme_constant_override("separation", 0)
	outer.add_child(logo)
	_title_part(logo, "Golf", INK)
	_title_part(logo, "Pro", GOLD)
	_subtitle = _label(outer, "", 30, DIM)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(spacer)
	var holder := VBoxContainer.new()
	outer.add_child(holder)
	_build_home(holder)
	_build_round(holder)
	_build_options(holder)
	_build_help(holder)
	show_page("accueil")


func _title_part(parent: Control, text: String, color: Color) -> void:
	var t := _label(parent, text, 124, color)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	t.add_theme_constant_override("shadow_offset_y", 6)
	t.add_theme_constant_override("shadow_outline_size", 10)


# ---------------------------------------------------------------- accueil

func _build_home(holder: Control) -> void:
	var col := _page(holder, "accueil")
	# Le parcours en vedette
	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", _card_box(Color(0.03, 0.07, 0.16, 0.78), 36, GOLD))
	col.add_child(hero)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	hero.add_child(hv)
	var k := _label(hv, "PARCOURS", 22, GOLD)
	k.add_theme_constant_override("outline_size", 0)
	_hero_title = _label(hv, "Golf de Longchamp", 44, INK)
	_hero_detail = _label(hv, "", 25, DIM)
	_hero_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b_resume = _big(col, "Continuer", "", GREEN, INK)
	b_resume.pressed.connect(func(): resume.emit())
	b_new = _big(col, "Jouer", "Une ronde de 18 trous", GOLD, NAVY)
	b_new.pressed.connect(show_page.bind("parcours"))
	b_putt = _big(col, "Entraînement", "Putting : lis les pentes du green", GLASS, INK)
	b_putt.pressed.connect(func(): putting_practice.emit())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	b_card = _tile(row, "▦", "Carte")
	b_card.pressed.connect(func(): scorecard.emit())
	var b_opt := _tile(row, "⚙", "Options")
	b_opt.pressed.connect(show_page.bind("options"))
	var b_help := _tile(row, "?", "Comment jouer")
	b_help.pressed.connect(show_page.bind("aide"))
	b_restart = _link(col, "Recommencer ce trou")
	b_restart.pressed.connect(func(): restart.emit())
	var ver := _label(col, "Version " + str(ProjectSettings.get_setting("application/config/version", "dev")), 22, Color(INK, 0.45))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# ---------------------------------------------------------------- nouvelle ronde

func _build_round(holder: Control) -> void:
	_courses_page = _page(holder, "parcours")


## La page « Nouvelle ronde » : le parcours, le niveau, puis Commencer.
func set_courses(list: Array[Dictionary]) -> void:
	_courses = list
	for ch in _courses_page.get_children():
		ch.queue_free()
	_course_buttons.clear()
	var card := _card(_courses_page)
	_section(card, "1", "Parcours")
	for i in list.size():
		var e: Dictionary = list[i]
		var b := _big(card, e.name, e.detail, GLASS, INK)
		b.toggle_mode = true
		b.disabled = not e.get("ready", true)
		if b.disabled:
			b.modulate = Color(1, 1, 1, 0.5)
		b.pressed.connect(func():
			_course_sel = i
			_show_course_sel())
		_course_buttons.append(b)
	_show_course_sel()
	if not list.is_empty():
		_hero_title.text = list[0].name
		_hero_detail.text = _course_summary(list[0])
	_section(card, "2", "Ton niveau")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	_level_buttons.clear()
	for i in Shot.LEVEL_NAMES.size():
		var b := _pill(row, Shot.LEVEL_NAMES[i])
		b.pressed.connect(func(): level_chosen.emit(i))
		_level_buttons.append(b)
	_level_detail = _label(card, "", 24, DIM)
	_level_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var note := _label(card, "Les drapeaux changent de place à chaque ronde.", 22, Color(DIM, 0.8))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var go := _big(_courses_page, "Commencer la ronde  ▶", "", GOLD, NAVY)
	go.pressed.connect(func(): course_chosen.emit(_course_sel))
	var back := _link(_courses_page, "Retour")
	back.pressed.connect(show_page.bind("accueil"))


## « Sherbrooke · 18 trous · normale 72 · 6 386 v » pour un vrai parcours.
func _course_summary(e: Dictionary) -> String:
	if e.get("kind", "") != "donnees":
		return e.get("detail", "")
	var holes: Array = CourseMap.course_data(e.get("layout", "")).get("trous", [])
	var par := 0
	var yards := 0
	for h in holes:
		par += int(h.get("normale", 4))
		yards += int(h.get("verges_blanc", 0))
	var y := str(yards)
	if yards >= 1000:
		y = "%d %03d" % [yards / 1000, yards % 1000]
	return "Sherbrooke · %d trous · normale %d · %s v (départs blancs)" % [holes.size(), par, y]


func _show_course_sel() -> void:
	for i in _course_buttons.size():
		var on := i == _course_sel
		_course_buttons[i].set_pressed_no_signal(on)
		_style(_course_buttons[i], Color(GOLD, 0.2) if on else GLASS, 30, GOLD if on else Color(1, 1, 1, 0.2), 4 if on else 2)


## Montre le niveau choisi.
func set_level(i: int) -> void:
	for k in _level_buttons.size():
		_style(_level_buttons[k], GOLD if k == i else GLASS, 26)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			_level_buttons[k].add_theme_color_override(c, NAVY if k == i else INK)
	if _level_detail != null:
		_level_detail.text = Shot.LEVEL_DETAILS[i]


# ---------------------------------------------------------------- options

func _build_options(holder: Control) -> void:
	var col := _page(holder, "options")
	var card := _card(col)
	_heading(card, "Options")
	b_coach = _toggle(card, "Aide pas à pas", "Une pastille dit quoi faire à chaque étape du coup.")
	b_music = _toggle(card, "Musique", "")
	b_sfx = _toggle(card, "Bruitages", "")
	b_vibe = _toggle(card, "Vibrations", "Le téléphone vibre à l'impact, dans la coupe et dans l'eau.")
	b_grass = _toggle(card, "Herbe 3D", "Brins d'herbe dans le rough. Coupe-la si le jeu saccade.")
	b_quality = _toggle(card, "Qualité 3D", "Équilibrée : fluide partout. Haute : ombres des arbres en temps réel. Économie si le jeu saccade.")
	b_fps = _toggle(card, "Compteur FPS", "Images par seconde, en haut de l'écran.")
	var back := _link(col, "Retour")
	back.pressed.connect(show_page.bind("accueil"))


func set_coach_label(on: bool) -> void:
	_set_toggle(b_coach, "Oui" if on else "Non", on)


func set_vibe_label(on: bool) -> void:
	_set_toggle(b_vibe, "Oui" if on else "Non", on)


func set_fps_label(on: bool) -> void:
	_set_toggle(b_fps, "Oui" if on else "Non", on)


func set_quality_label(q: int) -> void:
	_set_toggle(b_quality, GameUI.QUALITY_NAMES[q], true)


func set_grass_label(on: bool) -> void:
	_set_toggle(b_grass, "Oui" if on else "Non", on)


func set_audio_labels(music: bool, sfx: bool) -> void:
	_set_toggle(b_music, "Oui" if music else "Non", music)
	_set_toggle(b_sfx, "Oui" if sfx else "Non", sfx)


# ---------------------------------------------------------------- aide

func _build_help(holder: Control) -> void:
	var col := _page(holder, "aide")
	var card := _card(col)
	_heading(card, "Comment jouer")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 1080)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 22)
	scroll.add_child(list)
	var steps := [
		["Choisis ton bâton", "Touche le bâton en bas à gauche : ton sac s'ouvre avec la distance de vol de chaque bâton. Le bâton CONSEILLÉ porte jusqu'au drapeau. Les flèches ‹ › changent de bâton d'un coup."],
		["Vise", "Glisse le doigt sur le terrain, ou touche ◀ ▶ pour un réglage fin. Le cercle au sol montre où la balle tombera à pleine force."],
		["1re touche : l'élan", "Touche FRAPPER : la jauge se remplit. La caméra recule pour te montrer tout le coup."],
		["2e touche : la force", "Touche encore pour arrêter la jauge. Sous la jauge, les repères donnent la distance de vol. Dans la bande dorée (96 % et plus), c'est le plein élan."],
		["3e touche : la précision", "Le curseur revient vers la ligne jaune : touche pile dessus pour une face droite. Trop tôt, la balle part à gauche; trop tard, à droite."],
		["Le tracé", "Une ligne apparaît : trace-la d'un seul trait, du point vert jusqu'au cercle, et restes-y. Un trait fidèle donne un bon contact; l'endroit où tu finis donne le point d'impact sur la face."],
		["Type de coup et effet", "Au besoin, avant le coup : « Type » (punch, lob, chip…) change la hauteur et le roulement; « Effet » met du rétro, du coulé, du draw ou du fade. Tant qu'un de ces panneaux est ouvert, FRAPPER ne répond pas."],
		["Sur le green", "Choisis la portée de la jauge (10, 50 ou 120 pi), vise, puis 3 touches sur FRAPPER. Les couleurs montrent les pentes."],
	]
	for i in steps.size():
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 20)
		list.add_child(r)
		var n := _label(r, str(i + 1), 30, NAVY)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.custom_minimum_size = Vector2(58, 58)
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var dot := StyleBoxFlat.new()
		dot.bg_color = GOLD
		dot.set_corner_radius_all(29)
		n.add_theme_stylebox_override("normal", dot)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		r.add_child(v)
		_label(v, steps[i][0], 32, INK)
		var body := _label(v, steps[i][1], 25, DIM)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var back := _link(col, "Retour")
	back.pressed.connect(show_page.bind("accueil"))


# ---------------------------------------------------------------- navigation

## Affiche une page du menu : "accueil", "parcours", "options" ou "aide".
func show_page(page: String) -> void:
	for k in _pages:
		_pages[k].visible = k == page
	_subtitle.text = {"accueil": "Le vrai golf, dans ta poche", "options": "Réglages", "aide": "La jauge et le tracé en 8 étapes", "parcours": "Nouvelle ronde"}[page]


## Ouvre le menu sur l'accueil. in_game : une partie est en cours (bouton Continuer).
## info : où en est la partie (« Trou 3 · +1 »).
func open(in_game: bool, info: String) -> void:
	b_resume.visible = in_game
	b_restart.visible = in_game
	b_card.disabled = not in_game
	b_card.modulate.a = 1.0 if in_game else 0.4
	var rd := b_resume.find_child("Detail", true, false) as Label
	rd.text = info if info != "" else "Reprendre la partie en cours"
	rd.visible = true
	# En partie, « Jouer » devient « Nouvelle ronde » (en second)
	(b_new.find_child("Titre", true, false) as Label).text = "Nouvelle ronde" if in_game else "Jouer"
	_style(b_new, GLASS if in_game else GOLD, 34)
	(b_new.find_child("Titre", true, false) as Label).add_theme_color_override("font_color", INK if in_game else NAVY)
	(b_new.find_child("Detail", true, false) as Label).add_theme_color_override("font_color", Color(INK if in_game else NAVY, 0.8))
	show_page("accueil")
	visible = true


# ---------------------------------------------------------------- construction

func _page(holder: Control, name: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	holder.add_child(col)
	_pages[name] = col
	return col


func _card(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _card_box(Color(0.03, 0.07, 0.16, 0.8), 40, Color(1, 1, 1, 0.16)))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	return v


func _card_box(bg: Color, radius: int, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.border_width_left = 6 if border == GOLD else 2
	sb.set_corner_radius_all(radius)
	for side in ["left", "right", "top", "bottom"]:
		sb.set("content_margin_" + side, 36)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 10)
	return sb


func _label(parent: Control, text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _heading(parent: Control, text: String) -> void:
	var l := _label(parent, text, 46, INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Titre de section numéroté (« 1 Parcours »).
func _section(parent: Control, num: String, text: String) -> void:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 14)
	parent.add_child(r)
	var n := _label(r, num, 26, NAVY)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.custom_minimum_size = Vector2(46, 46)
	var dot := StyleBoxFlat.new()
	dot.bg_color = GOLD
	dot.set_corner_radius_all(23)
	n.add_theme_stylebox_override("normal", dot)
	_label(r, text, 34, INK)


## Gros bouton à deux lignes : un titre et une explication courte.
func _big(parent: Control, title: String, detail: String, bg: Color, fg: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 150 if detail != "" else 124)
	_style(b, bg, 34)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24
	box.offset_right = -24
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	b.add_child(box)
	var t := _label(box, title, 46, fg)
	t.name = "Titre"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var d := _label(box, detail, 24, Color(fg, 0.8))
	d.name = "Detail"
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.visible = detail != ""
	parent.add_child(b)
	return b


## Tuile carrée (icône et nom) pour la rangée du bas de l'accueil.
func _tile(parent: Control, icon: String, text: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 150)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style(b, GLASS, 30)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	b.add_child(v)
	var i := _label(v, icon, 46, GOLD)
	i.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var t := _label(v, text, 26, INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(b)
	return b


func _pill(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 84)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 27)
	_style(b, GLASS, 26)
	parent.add_child(b)
	return b


## Lien discret (Retour, Recommencer ce trou).
func _link(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 88)
	b.add_theme_font_size_override("font_size", 30)
	_style(b, Color(0, 0, 0, 0), 26, Color(0, 0, 0, 0))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, DIM)
	parent.add_child(b)
	return b


## Ligne d'option : titre et explication à gauche, valeur (pastille) à droite.
func _toggle(parent: Control, title: String, detail: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 112 if detail != "" else 92)
	_style(b, GLASS, 26)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 26
	h.offset_right = -20
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	_label(v, title, 32, INK).name = "Titre"
	if detail != "":
		var d := _label(v, detail, 21, DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var val := _label(h, "", 26, NAVY)
	val.name = "Valeur"
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.custom_minimum_size = Vector2(170, 60)
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(b)
	return b


func _set_toggle(b: Button, value: String, on: bool) -> void:
	var l := b.find_child("Valeur", true, false) as Label
	l.text = value
	var sb := StyleBoxFlat.new()
	sb.bg_color = GOLD if on else Color(1, 1, 1, 0.16)
	sb.set_corner_radius_all(30)
	l.add_theme_stylebox_override("normal", sb)
	l.add_theme_color_override("font_color", NAVY if on else INK)


func _style(b: Button, bg: Color, radius: int, border := Color(-1, 0, 0), bw := 2) -> void:
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		var pressed: bool = s in ["pressed", "hover_pressed"] and not b.toggle_mode
		sb.bg_color = bg if not pressed else (Color(1, 1, 1, 0.18) if bg.a < 0.5 else bg.darkened(0.12))
		sb.set_corner_radius_all(radius)
		sb.border_color = border if border.r >= 0.0 else Color(1, 1, 1, 0.24 if bg.a < 0.5 else 0.6)
		sb.set_border_width_all(bw)
		if bg.a > 0.05:
			sb.shadow_color = Color(0, 0, 0, 0.22)
			sb.shadow_size = 6
			sb.shadow_offset = Vector2(0, 3)
		b.add_theme_stylebox_override(s, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
