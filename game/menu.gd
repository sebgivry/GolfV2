class_name MainMenu
extends Control
## Menu principal, en trois pages simples :
##   - Accueil : Continuer (si une partie est en cours), Jouer, Entraînement, Options, Comment jouer;
##   - Options : musique, bruitages;
##   - Comment jouer : la jauge à 3 touches et le tracé, en quelques lignes.
## Il s'affiche par-dessus le parcours (on voit le décor derrière).

signal course_chosen(index: int)
signal level_chosen(index: int)
signal putting_practice
var b_putt: Button
signal resume
signal restart

const CREAM := Color("#f4f7ff")
const INK := Color("#f4f7ff") ## texte sur la carte (sombre, translucide)
const DIM := Color("#b9c8e6")
const GOLD := Color("#f2b632")
const GREEN := Color("#2fa35a")
const LINE := Color(1, 1, 1, 0.14)
const GLASS := Color(1, 1, 1, 0.09) ## bouton secondaire : verre clair sur la carte sombre
const NAVY := Color("#0b1a3a") ## texte sur un bouton doré

var b_resume: Button
var b_music: Button
var b_sfx: Button
var b_grass: Button
var b_fps: Button
var b_quality: Button
var b_restart: Button

var _pages := {}
var _courses_page: VBoxContainer
var _level_buttons: Array[Button] = []
var _level_detail: Label
var _subtitle: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.05, 0.12, 0.45) # on voit le parcours derrière, assombri
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 34)
	center.add_child(outer)
	# Titre
	var title := Label.new()
	title.text = "Golf Réaliste"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", CREAM)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 8)
	outer.add_child(title)
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 32)
	_subtitle.add_theme_color_override("font_color", GOLD)
	_subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	_subtitle.add_theme_constant_override("shadow_offset_y", 2)
	outer.add_child(_subtitle)
	# Carte crème qui contient la page
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(800, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.07, 0.16, 0.74) # carte en verre sombre, comme les pastilles du jeu
	sb.border_color = Color(1, 1, 1, 0.16)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(40)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 40
	sb.content_margin_bottom = 40
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 10)
	card.add_theme_stylebox_override("panel", sb)
	outer.add_child(card)
	_build_home(card)
	_courses_page = _page(card, "parcours")
	_build_options(card)
	_build_help(card)
	show_page("accueil")


func _build_home(card: Control) -> void:
	var col := _page(card, "accueil")
	b_resume = _choice(col, "Continuer", "Reprendre la partie en cours", GREEN, CREAM)
	b_resume.pressed.connect(func(): resume.emit())
	b_restart = _small(col, "Recommencer ce trou")
	b_restart.pressed.connect(func(): restart.emit())
	var b_new := _choice(col, "Jouer", "Choisis ton parcours : 18 trous", GOLD, NAVY)
	b_new.pressed.connect(show_page.bind("parcours"))
	b_putt = _choice(col, "Entraînement", "Putting : lis les pentes du green", GLASS, CREAM)
	b_putt.pressed.connect(func(): putting_practice.emit())
	_separator(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	col.add_child(row)
	var b_opt := _small(row, "Options")
	b_opt.pressed.connect(show_page.bind("options"))
	var b_help := _small(row, "Comment jouer")
	b_help.pressed.connect(show_page.bind("aide"))
	# Numéro de version (mis par la fabrication de l'APK) : pour savoir quelle version est installée
	var ver := Label.new()
	ver.text = "Version " + str(ProjectSettings.get_setting("application/config/version", "dev"))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 24)
	ver.add_theme_color_override("font_color", Color(INK, 0.55))
	col.add_child(ver)


func _build_options(card: Control) -> void:
	var col := _page(card, "options")
	_heading(col, "Options")
	b_music = _choice(col, "", "", GLASS, CREAM)
	b_sfx = _choice(col, "", "", GLASS, CREAM)
	b_grass = _choice(col, "", "Brins d'herbe dans le rough. Coupe-la si le jeu saccade.", GLASS, CREAM)
	b_fps = _choice(col, "", "Images par seconde et pire image de la dernière seconde, en haut de l'écran.", GLASS, CREAM)
	b_quality = _choice(col, "", "Qualité de la 3D. Équilibrée : fluide sur la plupart des téléphones. Haute : ombres des arbres en temps réel et anticrénelage plus fort, plus lourd. Économie si le jeu saccade.", GLASS, CREAM)
	_separator(col)
	var back := _small(col, "Retour")
	back.pressed.connect(show_page.bind("accueil"))


func _build_help(card: Control) -> void:
	var col := _page(card, "aide")
	_heading(col, "Comment jouer")
	var steps := [
		["1. Départ", "Touche le bouton FRAPPER : la jauge monte."],
		["2. Force", "2e touche : arrête la jauge à la force voulue (96 % et plus = plein élan)."],
		["3. Précision", "3e touche sur la ligne blanche : la face du bâton est droite. Trop tôt ou trop tard, la balle part de côté."],
		["4. Le tracé", "Une ligne apparaît : trace-la d'un seul trait, du point vert jusqu'au cercle, et restes-y. Le contact dépend de deux choses : la fidélité du trait (zigzag, retour en arrière ou trait à côté de la ligne = balle frappée mince) et l'endroit où tu finis. Finir au centre du cercle = centre de la face; à côté = pointe, talon, haut ou bas de la face : la balle part moins vite et dévie."],
	]
	for s in steps:
		var name := Label.new()
		name.text = s[0]
		name.add_theme_font_size_override("font_size", 32)
		name.add_theme_color_override("font_color", INK)
		col.add_child(name)
		var body := Label.new()
		body.text = s[1]
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(700, 0)
		body.add_theme_font_size_override("font_size", 26)
		body.add_theme_color_override("font_color", DIM)
		col.add_child(body)
	_separator(col)
	var back := _small(col, "Retour")
	back.pressed.connect(show_page.bind("accueil"))


## La liste des parcours à choisir (voir CourseCatalog).
func set_courses(list: Array[Dictionary]) -> void:
	for ch in _courses_page.get_children():
		ch.queue_free()
	# Niveau de difficulté : plus haut = plus loin, mais jauge et tracé plus exigeants
	var lt := Label.new()
	lt.text = "Ton niveau"
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lt.add_theme_font_size_override("font_size", 34)
	lt.add_theme_color_override("font_color", INK)
	_courses_page.add_child(lt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_courses_page.add_child(row)
	_level_buttons.clear()
	for i in Shot.LEVEL_NAMES.size():
		var b := _small(row, Shot.LEVEL_NAMES[i])
		b.add_theme_font_size_override("font_size", 26)
		b.custom_minimum_size.y = 72
		b.pressed.connect(func(): level_chosen.emit(i))
		_level_buttons.append(b)
	_level_detail = Label.new()
	_level_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_detail.add_theme_font_size_override("font_size", 23)
	_level_detail.add_theme_color_override("font_color", DIM)
	_courses_page.add_child(_level_detail)
	_separator(_courses_page)
	_heading(_courses_page, "Choisis ton parcours")
	for i in list.size():
		var e: Dictionary = list[i]
		var b := _choice(_courses_page, e.name, e.detail, GOLD if i == 0 else GLASS, NAVY if i == 0 else CREAM)
		b.disabled = not e.get("ready", true)
		if b.disabled:
			b.modulate = Color(1, 1, 1, 0.5)
		b.pressed.connect(func(): course_chosen.emit(i))
	_separator(_courses_page)
	var back := _small(_courses_page, "Retour")
	back.pressed.connect(show_page.bind("accueil"))


## Montre le niveau choisi.
func set_level(i: int) -> void:
	for k in _level_buttons.size():
		_style(_level_buttons[k], GOLD if k == i else GLASS, 26)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			_level_buttons[k].add_theme_color_override(c, NAVY if k == i else INK)
	if _level_detail != null:
		_level_detail.text = Shot.LEVEL_DETAILS[i]


## Affiche une page du menu : "accueil", "options" ou "aide".
func show_page(page: String) -> void:
	for k in _pages:
		_pages[k].visible = k == page
	_subtitle.text = {"accueil": "Le vrai golf, dans ta poche", "options": "Réglages", "aide": "La jauge et le tracé", "parcours": "Une ronde de 18 trous"}[page]


## Ouvre le menu sur l'accueil. in_game : une partie est en cours (bouton Continuer).
func open(in_game: bool, info: String) -> void:
	b_resume.visible = in_game
	b_restart.visible = in_game
	(b_resume.find_child("Detail", true, false) as Label).text = info if info != "" else "Reprendre la partie en cours"
	show_page("accueil")
	visible = true


func set_fps_label(on: bool) -> void:
	_set_choice_title(b_fps, "Compteur FPS : " + ("oui" if on else "non"))


func set_quality_label(q: int) -> void:
	_set_choice_title(b_quality, "Qualité 3D : " + GameUI.QUALITY_NAMES[q])


func set_grass_label(on: bool) -> void:
	_set_choice_title(b_grass, "Herbe 3D : " + ("oui" if on else "non"))


func set_audio_labels(music: bool, sfx: bool) -> void:
	_set_choice_title(b_music, "Musique : " + ("oui" if music else "non"))
	_set_choice_title(b_sfx, "Bruitages : " + ("oui" if sfx else "non"))


# ---------------------------------------------------------------- construction

func _page(card: Control, name: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	card.add_child(col)
	_pages[name] = col
	return col


func _heading(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 48)
	l.add_theme_color_override("font_color", INK)
	parent.add_child(l)


func _separator(parent: Control) -> void:
	var r := ColorRect.new()
	r.color = LINE
	r.custom_minimum_size = Vector2(0, 3)
	parent.add_child(r)


## Gros bouton à deux lignes : un titre et une explication courte.
func _choice(parent: Control, title: String, detail: String, bg: Color, fg: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 128 if detail != "" else 100)
	_style(b, bg, 30)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	b.add_child(box)
	var t := Label.new()
	t.name = "Titre"
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 44)
	t.add_theme_color_override("font_color", fg)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(t)
	if detail != "":
		var d := Label.new()
		d.name = "Detail"
		d.text = detail
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.add_theme_font_size_override("font_size", 23)
		d.add_theme_color_override("font_color", Color(fg, 0.8))
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(d)
	parent.add_child(b)
	return b


func _set_choice_title(b: Button, text: String) -> void:
	(b.find_child("Titre", true, false) as Label).text = text


## Petit bouton clair (Options, Comment jouer, Retour).
func _small(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 88)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 34)
	_style(b, GLASS, 26)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, INK)
	parent.add_child(b)
	return b


func _style(b: Button, bg: Color, radius: int) -> void:
	for s in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		# Style actuel : coins arrondis, liseré fin et lumineux, ombre douce (plus de grosse
		# bordure du bas qui donnait un air de vieux jeu)
		var pressed: bool = s in ["pressed", "hover_pressed"]
		sb.bg_color = bg if not pressed else (bg.lightened(0.12) if bg.a < 0.5 else bg.darkened(0.12))
		if bg.a < 0.5 and pressed:
			sb.bg_color = Color(1, 1, 1, 0.18)
		sb.set_corner_radius_all(radius + 6)
		sb.border_color = Color(1, 1, 1, 0.28 if bg.a < 0.5 else 0.5)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0, 0, 0, 0.22)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
		b.add_theme_stylebox_override(s, sb)
