class_name MainMenu
extends Control
## Les menus de GolfPro (refaits le 28 déc. 2026). Une idée par écran et un seul bouton doré, toujours au même endroit :
##   - une image du parcours en fond (assets/menu/fond_*.jpg, faites par tools/menu/fond.gd) : aucun trou n'est chargé
##     pour le menu;
##   - l'accueil : le parcours écrit directement sur l'image, puis JOUER (ou CONTINUER, et « Nouvelle ronde » en second);
##   - une barre d'onglets en bas : Jouer, Stats (game/career_page.gd), Aide, Réglages;
##   - « Nouvelle ronde » : 18 trous, aller ou retour, le niveau, puis COMMENCER (le trou se charge là);
##   - en partie, le bouton pause ouvre la PAUSE : le trou en cours, Reprendre, la carte de pointage,
##     Recommencer le trou, Réglages, Aide et Quitter vers l'accueil;
##   - les réglages en interrupteurs, regroupés (Jeu, Son, Graphismes).
## Le style commun (polices, surfaces, icônes) est dans menu_style.gd.
## Ce fichier n'affiche que les menus : main.gd branche les boutons sur le jeu.

signal sens_chosen(horizontal: bool)
signal split_chosen(on: bool)
signal course_chosen(index: int, format: String)
signal level_chosen(index: int)
signal quality_chosen(index: int)
signal putting_practice
signal resume
signal restart
signal scorecard
signal bench
signal diag_sol_chosen(mode: int)

var _diag_buttons: Array[Button] = []

const TABS := [["accueil", "Jouer", "drapeau"], ["carriere", "Stats", "carriere"], ["aide", "Aide", "aide"],
	["reglages", "Réglages", "reglages"]]

var b_resume: Button
var b_new: Button
var b_putt: Button
var b_music: Button
var b_sfx: Button
var b_grass: Button
var b_arbres: Button
var b_fps: Button
var b_coach: Button
var b_vibe: Button
var b_restart: Button
var b_card: Button

## Rend les records du joueur (RoundStats.load_records), lu à chaque ouverture du menu.
var records_source: Callable

var _pages := {}
var _page := "accueil"
var _in_game := false
var _from_pause := false ## Réglages ou Aide ouverts depuis la pause : Retour y ramène
var _tabbar: PanelContainer
var _tab_buttons := {}
var _topbar: Control
var _logo: Control
var _shade: TextureRect
var _shade_dark: ColorRect
var _courses: Array[Dictionary] = []
var _course_sel := 0
var _level := 1
var _quality_buttons: Array[Button] = []
var _level_buttons: Array[Button] = []
var _level_detail: Label
var _profile_level: Label
var _record_chip: Label
var _hero: Dictionary = {} ## libellés de la carte du parcours (accueil)
var _round_card: Dictionary = {} ## libellés de la carte du parcours (nouvelle ronde)
var _pause: Dictionary = {} ## libellés de la pause
var _career: CareerPage
var _past: VBoxContainer ## carte d'une ronde passée (page « ronde »)
var _format := "18" ## format de la prochaine ronde (RoundStats.FORMATS)
var _format_buttons: Array[Button] = []
var tee := "blancs" ## tertre de la prochaine ronde (CourseCatalog.TEES)
var _tee_buttons: Array[Button] = []
var _tee_lines := [] ## par tertre : [nom, longueur]
var _course_row: HBoxContainer
var _course_tiles: Array[Button] = []
var _b_go: Button
var _back_image: TextureRect
var _back_tw: Tween
var _hole_info := {} ## le trou en cours (set_hole), pour la carte de l'accueil
var _top_margin: MarginContainer
var _body_margin: MarginContainer
var _option_tabs: Array[Button] = []
var _option_pages: Array[VBoxContainer] = []
var _sens_buttons: Array[Button] = []
var _split_buttons: Array[Button] = []
var _ask: Control ## question oui / non par-dessus le menu


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# L'image du parcours; en pause, elle disparaît et on voit le trou en cours
	_back_image = TextureRect.new()
	_back_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_back_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_back_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back_image)
	# Le parcours derrière, assombri en dégradé : l'image reste nette en haut, le texte se lit en bas
	_shade = TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.17, 0.36, 0.68, 1.0])
	g.colors = PackedColorArray([Color(MenuStyle.NIGHT, 0.66), Color(MenuStyle.NIGHT, 0.40), Color(MenuStyle.NIGHT, 0.0),
		Color(MenuStyle.NIGHT, 0.62), Color(MenuStyle.NIGHT, 0.95)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 256
	gt.fill_to = Vector2(0, 1)
	_shade.texture = gt
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	# Voile plus sombre pour les pages de lecture (carrière, réglages, aide, pause)
	_shade_dark = ColorRect.new()
	_shade_dark.color = Color(MenuStyle.NIGHT, 0.80)
	_shade_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade_dark)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	var top := MarginContainer.new()
	top.name = "Haut"
	_top_margin = top
	for side in ["left", "right"]:
		top.add_theme_constant_override("margin_" + side, 40)
	top.add_theme_constant_override("margin_top", 40)
	root.add_child(top)
	_build_topbar(top)
	var body := MarginContainer.new()
	_body_margin = body
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 40)
	body.add_theme_constant_override("margin_top", 24)
	body.add_theme_constant_override("margin_bottom", 32)
	root.add_child(body)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(holder)
	_build_home(holder)
	_build_round(holder)
	_build_pause(holder)
	_build_career(holder)
	_build_options(holder)
	_build_help(holder)
	_past = _scroll_page(holder, "ronde", "Carte de la ronde")
	_build_tabbar(root)
	show_page("accueil")


## Zone sûre de l'écran (encoche en haut, barre de gestes en bas), en unités de l'interface.
func _safe_insets() -> Vector2:
	var win := DisplayServer.window_get_size()
	var safe_px := DisplayServer.get_display_safe_area()
	if win.y <= 0 or safe_px.size.y <= 0 or OS.has_feature("pc"):
		return Vector2.ZERO
	var k := get_viewport().get_visible_rect().size.y / float(win.y)
	return Vector2(safe_px.position.y * k, maxf(0.0, win.y - safe_px.end.y) * k)


# ---------------------------------------------------------------- barre du haut

func _build_topbar(parent: Control) -> void:
	_topbar = HBoxContainer.new()
	_topbar.add_theme_constant_override("separation", 16)
	parent.add_child(_topbar)
	# Profil : avatar rond, « Golfeur » et le niveau
	var prof := PanelContainer.new()
	var sb := _pill_box()
	sb.content_margin_left = 8
	sb.content_margin_right = 30
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	prof.add_theme_stylebox_override("panel", sb)
	_topbar.add_child(prof)
	_opens_stats(prof)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 16)
	prof.add_child(ph)
	var av := PanelContainer.new()
	var avs := MenuStyle.skin("rond", "or")
	av.add_theme_stylebox_override("panel", avs)
	av.custom_minimum_size = Vector2(72, 72)
	ph.add_child(av)
	av.add_child(MenuStyle.Icon.new("golfeur", MenuStyle.NAVY, 42))
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", -2)
	ph.add_child(pv)
	MenuStyle.label(pv, "Golfeur", 30, MenuStyle.INK, "gras")
	_profile_level = MenuStyle.label(pv, "Amateur", 25, MenuStyle.DIM, "demi")
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_topbar.add_child(sp)
	# Record sur le parcours
	var rec := PanelContainer.new()
	var rs := _pill_box()
	rs.content_margin_left = 20
	rs.content_margin_right = 28
	rs.content_margin_top = 10
	rs.content_margin_bottom = 10
	rec.add_theme_stylebox_override("panel", rs)
	rec.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_topbar.add_child(rec)
	_opens_stats(rec)
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 12)
	rec.add_child(rh)
	rh.add_child(MenuStyle.Icon.new("trophee", MenuStyle.INK, 40))
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", -6)
	rh.add_child(rv)
	MenuStyle.label(rv, "Record", 24, MenuStyle.DIM, "demi")
	_record_chip = MenuStyle.label(rv, "—", 32, MenuStyle.INK, "gras")


## Toucher le profil ou le record ouvre les statistiques.
func _opens_stats(p: Control) -> void:
	p.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			show_page("carriere"))


## Pastille de la barre du haut (profil, record).
func _pill_box() -> StyleBox:
	return MenuStyle.skin("rond", "hud")


# ---------------------------------------------------------------- accueil

func _page_box(holder: Control, name: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 22)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(col)
	_pages[name] = col
	return col


func _spacer(parent: Control) -> Control:
	var s := Control.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)
	return s


func _build_home(holder: Control) -> void:
	var col := _page_box(holder, "accueil")
	_logo = MenuStyle.logo(col, 168)
	_spacer(col)
	_hero = _course_card(col, true)
	b_resume = MenuStyle.big_button(col, "CONTINUER", "", MenuStyle.GOLD, MenuStyle.GOLD_EDGE)
	b_resume.pressed.connect(func(): resume.emit())
	b_new = MenuStyle.big_button(col, "JOUER", "Ronde de 18 trous", MenuStyle.GOLD, MenuStyle.GOLD_EDGE)
	b_new.pressed.connect(show_page.bind("parcours"))
	b_new.name = "NouvelleRonde"
	b_putt = MenuStyle.big_button(col, "ENTRAÎNEMENT", "Putting", MenuStyle.BLUE, MenuStyle.BLUE_EDGE, MenuStyle.INK, 120, 48)
	b_putt.pressed.connect(func(): putting_practice.emit())


## Carte d'un parcours : texte à gauche, plan illustré du trou 1 à droite. À l'accueil, sans cadre, sur l'image.
func _course_card(parent: Control, home: bool) -> Dictionary:
	var p := PanelContainer.new()
	var sb: StyleBox = StyleBoxEmpty.new() if home else MenuStyle.panel_box(20)
	sb.content_margin_left = 6 if home else 34
	sb.content_margin_right = 6 if home else 20
	sb.content_margin_bottom = 16 if home else 20
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	var out := {}
	out.kicker = MenuStyle.label(v, "Prochaine ronde" if home else "Parcours", 28, MenuStyle.DIM, "demi")
	out.name = MenuStyle.title(v, "", 96 if home else 68)
	out.name.add_theme_constant_override("line_spacing", -18)
	out.name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.where = MenuStyle.label(v, "", 28, MenuStyle.INK, "demi")
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 10)
	chips.add_theme_constant_override("v_separation", 10)
	v.add_child(chips)
	out.chips = chips
	out.note = MenuStyle.label(v, "", 26, MenuStyle.DIM, "texte")
	out.note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.img = MenuStyle.rounded_image(h, MenuStyle.hole_plan(1), Vector2(220, 300), 32)
	out.badge = MenuStyle.chip(out.img, "Trou 1", Color(MenuStyle.NIGHT, 0.8), MenuStyle.INK)
	out.badge.position = Vector2(12, 12)
	return out


func _card_hole(c: Dictionary, n: int) -> void:
	var lay: String = _hole_info.get("layout", "longchamp") if c == _hero and _in_game else _course().get("layout", "longchamp")
	(c.img.get_node("Image") as TextureRect).texture = MenuStyle.hole_plan(n, lay)
	c.badge.text = "Trou %d" % n


## Le terrain choisi, du tertre choisi (le premier de la liste si le choix n'est pas encore jouable).
func _course() -> Dictionary:
	if _courses.is_empty():
		return {}
	var e := _courses[_course_sel]
	return CourseCatalog.with_tee(e if e.get("ready", false) else _courses[0], tee)


## Les trous du parcours affiché (vrai parcours), dans l'ordre.
func _course_holes() -> Array:
	var e := _course()
	if e.get("kind", "") != "donnees":
		return []
	return CourseMap.course_data(e.get("layout", "")).get("trous", [])


## La carte de l'accueil : la ronde en cours s'il y en a une, sinon le parcours.
func _fill_hero() -> void:
	if not _in_game or _hole_info.is_empty():
		_hero.kicker.text = "Prochaine ronde"
		_fill_course_card(_hero, _course())
		_card_hole(_hero, 1)
		return
	_hero.kicker.text = "Ronde en cours"
	_hero.name.text = "Trou %d" % _hole_info.n
	_hero.where.text = "%s · normale %d · %d v" % [_hole_info.course, _hole_info.par, _hole_info.yards]
	for ch in _hero.chips.get_children():
		ch.queue_free()
	MenuStyle.chip(_hero.chips, "Score %s" % _hole_info.score)
	MenuStyle.chip(_hero.chips, "Coup %s" % _hole_info.stroke)
	MenuStyle.chip(_hero.chips, str(_hole_info.level))
	_hero.note.text = "La ronde reprend exactement où tu l'as laissée."
	_card_hole(_hero, _hole_info.n)


## first, last : les trous joués (format de la ronde).
func _fill_course_card(c: Dictionary, e: Dictionary, first := 1, last := 18) -> void:
	c.name.text = e.get("name", "")
	for ch in c.chips.get_children():
		ch.queue_free()
	if e.get("kind", "") == "donnees":
		var holes: Array = CourseMap.course_data(e.get("layout", "")).get("trous", []).slice(first - 1, last)
		var par := 0
		var yards := 0
		for hh in holes:
			par += int(hh.get("normale", 4))
			yards += CourseCatalog.hole_yards(e, int(hh.trou))
		c.where.text = e.get("where", "")
		MenuStyle.chip(c.chips, "%d trous" % holes.size())
		MenuStyle.chip(c.chips, "Normale %d" % par)
		MenuStyle.chip(c.chips, "%s v" % MenuStyle.thousands(yards))
		if c == _hero:
			MenuStyle.chip(c.chips, "Départs " + str(CourseCatalog.TEES[e.get("tee", "blancs")][0]).to_lower())
	else:
		c.where.text = e.get("detail", e.get("where", ""))


# ---------------------------------------------------------------- nouvelle ronde

func _header(col: Control, text: String, back: Callable) -> Button:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	col.add_child(h)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(96, 96)
	MenuStyle.skin_button(b, "hud", "rond")
	MenuStyle.button_icon(b, "retour", 48)
	b.pressed.connect(back)
	h.add_child(b)
	var t := MenuStyle.title(h, text, 76)
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return b


func _build_round(holder: Control) -> void:
	var col := _page_box(holder, "parcours")
	_header(col, "Nouvelle ronde", show_page.bind("accueil"))
	_spacer(col)
	_course_row = HBoxContainer.new()
	_course_row.add_theme_constant_override("separation", 16)
	col.add_child(_course_row)
	_round_card = _course_card(col, false)
	_round_card.kicker.visible = false
	var tc := MenuStyle.card(col, 26)
	MenuStyle.label(tc, "Tertre de départ", 28, MenuStyle.DIM, "demi")
	var names := []
	for k in CourseCatalog.TEES:
		names.append("")
	_tee_buttons = segmented(tc, names, func(i: int):
		tee = CourseCatalog.TEES.keys()[i]
		_fill_round()
		_refresh_records()
		if not _in_game:
			_fill_hero())
	for i in _tee_buttons.size():
		_tee_lines.append(_tee_button(_tee_buttons[i], CourseCatalog.TEES.values()[i]))
	var card := MenuStyle.card(col, 26)
	MenuStyle.label(card, "Trous et niveau", 28, MenuStyle.DIM, "demi")
	names = []
	for k in RoundStats.FORMATS:
		names.append(RoundStats.FORMATS[k][2])
	_format_buttons = segmented(card, names, func(i: int):
		_format = RoundStats.FORMATS.keys()[i]
		_fill_round())
	var seg := segmented(card, Shot.LEVEL_NAMES, func(i: int): level_chosen.emit(i))
	_level_buttons = seg
	_level_detail = MenuStyle.label(card, "", 26, MenuStyle.DIM, "demi")
	_level_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_b_go = MenuStyle.big_button(col, "COMMENCER", "", MenuStyle.GOLD, MenuStyle.GOLD_EDGE)
	_b_go.pressed.connect(func():
		if _courses.is_empty() or not _courses[_course_sel].get("ready", false):
			return
		if _in_game:
			ask("Remplacer ta ronde ?", "Ta ronde en cours, au trou %d, sera abandonnée. Elle ne comptera pas dans tes rondes." % _hole_info.get("n", 1),
				"COMMENCER", func(): course_chosen.emit(_course_sel, _format))
		else:
			course_chosen.emit(_course_sel, _format))


## Un tertre : sa couleur, son nom et sa longueur totale. Rend le texte de la longueur et celui du nom.
func _tee_button(b: Button, t: Array) -> Array[Label]:
	b.custom_minimum_size.y = 112
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(28, 28)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", MenuStyle.box(t[1], 14, Color(0, 0, 0, 0.35), 3, 0))
	h.add_child(dot)
	var out: Array[Label] = [MenuStyle.label(h, t[0], 32, MenuStyle.INK, "gras"), MenuStyle.label(v, "", 26, MenuStyle.INK, "demi")]
	out[1].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return out


## Une tuile par terrain. Un terrain qui n'est pas prêt se montre, avec un cadenas, mais ne se joue pas.
func _build_course_tiles() -> void:
	for ch in _course_row.get_children():
		_course_row.remove_child(ch)
		ch.queue_free()
	_course_tiles.clear()
	for i in _courses.size():
		var e := _courses[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 128)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_course_sel = i
			_fill_round()
			_refresh_records())
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", -2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var n := MenuStyle.label(v, str(e.name), 32, MenuStyle.INK, "gras")
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.clip_text = true
		MenuStyle.label(v, str(e.get("where", "")) if e.ready else "Bientôt", 25, MenuStyle.DIM if e.ready else MenuStyle.GOLD, "demi").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		MenuStyle.press_scale(b)
		_course_row.add_child(b)
		_course_tiles.append(b)


## La page « Nouvelle ronde » selon le terrain, le tertre, le format et le niveau choisis.
func _fill_round() -> void:
	set_segment(_format_buttons, RoundStats.FORMATS.keys().find(_format))
	var sel := CourseCatalog.TEES.keys().find(tee)
	set_segment(_tee_buttons, sel)
	if _courses.is_empty():
		return
	for i in _course_tiles.size():
		var on := i == _course_sel
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			_course_tiles[i].add_theme_stylebox_override(s, MenuStyle.box(Color(MenuStyle.NIGHT, 0.9 if on else 0.6), 30,
				MenuStyle.GOLD if on else Color(1, 1, 1, 0.12), 5 if on else 2, 12))
	var e := _courses[_course_sel]
	var f: Array = RoundStats.FORMATS[_format]
	for i in _tee_lines.size():
		var c := MenuStyle.NAVY if i == sel else MenuStyle.INK
		var total := _yards(CourseCatalog.with_tee(e, CourseCatalog.TEES.keys()[i]), f[0], f[1])
		_tee_lines[i][1].text = "%s v" % MenuStyle.thousands(total) if total > 0 else "–"
		for l in _tee_lines[i]:
			l.add_theme_color_override("font_color", c)
	_fill_course_card(_round_card, CourseCatalog.with_tee(e, tee), f[0], f[1])
	_round_card.img.visible = e.ready
	_b_go.disabled = not e.ready
	_b_go.modulate.a = 1.0 if e.ready else 0.45
	if not e.ready:
		_round_card.note.text = "Ce terrain arrive dans une prochaine version."
		return
	_card_hole(_round_card, f[0])
	var note := "© contributeurs OpenStreetMap"
	if records_source.is_valid():
		var top := RoundStats.leaderboard(records_source.call(), RoundStats.record_id(str(e.id), tee), _format, _level)
		note = ("Pas encore de record de ce tertre, à ce niveau" if top.is_empty() else \
			"Ton record de ce tertre, à ce niveau : %d (%s)" % [int(top[0].total), MenuStyle.diff_text(int(top[0].diff))]) + "\n" + note
	_round_card.note.text = note


static func _yards(e: Dictionary, first: int, last: int) -> int:
	var y := 0
	if e.get("kind", "") == "donnees":
		for n in range(first, last + 1):
			y += CourseCatalog.hole_yards(e, n)
	return y


## Sélecteur à pastilles (niveau, qualité) : une rangée de boutons, un seul choisi.
func segmented(parent: Control, names: Array, on_pick: Callable) -> Array[Button]:
	var p := PanelContainer.new()
	var sb := MenuStyle.box(Color(1, 1, 1, 0.08), 32, Color(0, 0, 0, 0), 0, 6)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	p.add_child(row)
	var out: Array[Button] = []
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", MenuStyle.font("gras"))
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(on_pick.bind(i))
		row.add_child(b)
		out.append(b)
	return out


func set_segment(buttons: Array[Button], sel: int) -> void:
	for k in buttons.size():
		var on := k == sel
		if on:
			MenuStyle.bevel(buttons[k], MenuStyle.GOLD, MenuStyle.GOLD_EDGE, 26, 6)
		else:
			for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				buttons[k].add_theme_stylebox_override(s, MenuStyle.box(Color(0, 0, 0, 0), 26, Color(0, 0, 0, 0), 0, 0))
			buttons[k].add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			buttons[k].add_theme_color_override(c, MenuStyle.NAVY if on else MenuStyle.INK)


## La liste des terrains à montrer (le premier est jouable).
func set_courses(list: Array[Dictionary]) -> void:
	_courses = list
	_course_sel = 0
	if list.is_empty():
		return
	_build_course_tiles()
	_fill_hero()
	_fill_round()
	_refresh_records()


## Montre le niveau choisi.
func set_level(i: int) -> void:
	_level = i
	set_segment(_level_buttons, i)
	if _level_detail != null:
		_level_detail.text = Shot.LEVEL_DETAILS[i]
	_profile_level.text = "Niveau " + Shot.LEVEL_NAMES[i]
	_fill_round()
	_refresh_records()


# ---------------------------------------------------------------- pause (en partie)

func _build_pause(holder: Control) -> void:
	var col := _page_box(holder, "pause")
	MenuStyle.title(col, "Pause", 120)
	_spacer(col)
	# Le trou en cours : plan illustré et infos
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", MenuStyle.panel_box(20))
	col.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	p.add_child(h)
	_pause.img = MenuStyle.rounded_image(h, MenuStyle.hole_plan(1), Vector2(250, 400), 32)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	_pause.course = MenuStyle.label(v, "", 28, MenuStyle.DIM, "demi")
	_pause.hole = MenuStyle.title(v, "Trou 1", 104)
	_pause.par = MenuStyle.label(v, "", 30, MenuStyle.INK, "demi")
	var sep := ColorRect.new()
	sep.color = MenuStyle.LINE
	sep.custom_minimum_size = Vector2(0, 2)
	v.add_child(sep)
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 30)
	v.add_child(sr)
	_pause.score = _stat(sr, "—", "Score")
	_pause.stroke = _stat(sr, "—", "Coup")
	_spacer(col)
	var go := MenuStyle.big_button(col, "REPRENDRE", "", MenuStyle.GOLD, MenuStyle.GOLD_EDGE)
	go.pressed.connect(func(): resume.emit())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	col.add_child(grid)
	b_card = _tile(grid, "carte", "Carte de pointage")
	b_card.pressed.connect(func(): scorecard.emit())
	b_restart = _tile(grid, "recommencer", "Recommencer le trou")
	b_restart.pressed.connect(func():
		if int(_hole_info.get("stroke", 1)) <= 1: # rien de joué : rien à perdre
			restart.emit()
			return
		ask("Recommencer le trou ?", "Tes coups sur ce trou seront effacés, mais cette ronde ne pourra plus battre un record.",
			"RECOMMENCER", func(): restart.emit()))
	var b_opt := _tile(grid, "reglages", "Réglages")
	b_opt.pressed.connect(func(): _open_from_pause("reglages"))
	var b_help := _tile(grid, "aide", "Comment jouer")
	b_help.pressed.connect(func(): _open_from_pause("aide"))
	var quit := _link(col, "Quitter vers l'accueil")
	quit.pressed.connect(show_page.bind("accueil"))


func _stat(parent: Control, value: String, caption: String) -> Label:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	parent.add_child(v)
	var l := MenuStyle.title(v, value, 64)
	MenuStyle.label(v, caption, 26, MenuStyle.DIM, "demi")
	return l


## Tuile carrée : icône et nom (pause).
func _tile(parent: Control, icon: String, text: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 132)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.skin_button(b, "verre", "bouton")
	MenuStyle.press_scale(b)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 30
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(MenuStyle.Icon.new(icon, MenuStyle.INK, 46))
	var l := MenuStyle.label(h, text, 28, MenuStyle.INK, "demi")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 200
	parent.add_child(b)
	return b


func _link(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 84)
	b.add_theme_font_override("font", MenuStyle.font("demi"))
	b.add_theme_font_size_override("font_size", 30)
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, MenuStyle.DIM)
	parent.add_child(b)
	return b


func _open_from_pause(page: String) -> void:
	_from_pause = true
	show_page(page)


## Le trou en cours, pour la pause et l'accueil. info : { n, par, yards, course, score, stroke, level }.
func set_hole(info: Dictionary) -> void:
	_hole_info = info
	var n: int = info.get("n", 1)
	(_pause.img.get_node("Image") as TextureRect).texture = MenuStyle.hole_plan(n, info.get("layout", "longchamp"))
	_pause.course.text = str(info.get("course", ""))
	_pause.hole.text = "Trou %d" % n
	_pause.par.text = "Normale %d · %d v\nDéparts %s" % [info.get("par", 4), info.get("yards", 0),
		str(CourseCatalog.TEES[info.get("tee", "blancs")][0]).to_lower()]
	_pause.score.text = info.get("score", "—")
	_pause.stroke.text = str(info.get("stroke", "—"))


# ---------------------------------------------------------------- carrière

func _scroll_page(holder: Control, name: String, heading: String) -> VBoxContainer:
	var col := _page_box(holder, name)
	var back := _header(col, heading, go_back)
	back.name = "Retour"
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 16 # un toucher un peu tremblé reste un toucher
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 22)
	scroll.add_child(list)
	return list


## Le doigt fait défiler la page partout où il se pose : sur une carte, un texte ou un interrupteur. Sans ça, ces blocs
## gardent le geste pour eux et il faut tirer la barre de droite.
static func let_scroll(n: Node) -> void:
	for ch in n.get_children():
		if ch is Control and ch.mouse_filter == Control.MOUSE_FILTER_STOP:
			ch.mouse_filter = Control.MOUSE_FILTER_PASS
		let_scroll(ch)


func _build_career(holder: Control) -> void:
	_career = CareerPage.new()
	_scroll_page(holder, "carriere", "Statistiques").add_child(_career)
	_career.build(self)
	_career.round_opened.connect(func(e: Dictionary):
		CareerPage.fill_round(_past, e)
		(_past.get_parent() as ScrollContainer).scroll_vertical = 0
		show_page("ronde"))


func _refresh_records() -> void:
	if not records_source.is_valid():
		return
	var r: Dictionary = records_source.call()
	var cid := str(_course().get("id", ""))
	# Le record affiché est celui des 18 trous, du tertre et au niveau choisis
	var top := RoundStats.leaderboard(r, RoundStats.record_id(cid, tee), "18", _level)
	_record_chip.text = "—" if top.is_empty() else "%d (%s)" % [int(top[0].total), MenuStyle.diff_text(int(top[0].diff))]
	if not _in_game:
		_hero.note.text = "Pas encore de record à ce niveau : à toi de jouer !" if top.is_empty() else \
			"À battre : %d (%s), le %s" % [int(top[0].total), MenuStyle.diff_text(int(top[0].diff)), CareerPage.date_text(str(top[0].date))]
	_career.fill(r, cid, tee, _course_holes().map(func(h: Dictionary) -> int: return int(h.get("normale", 4))))


# ---------------------------------------------------------------- réglages

func _build_options(holder: Control) -> void:
	var all := _scroll_page(holder, "reglages", "Réglages")
	# Trois sous-menus, chacun tient sur un écran ; les onglets restent en haut
	var scroll := all.get_parent() as ScrollContainer
	_option_tabs = segmented(scroll.get_parent(), ["Jeu et son", "Graphismes", "Essais"], show_options)
	var tabs := _option_tabs[0].get_parent().get_parent()
	scroll.get_parent().move_child(tabs, scroll.get_index())
	for i in 3:
		var pg := VBoxContainer.new()
		pg.add_theme_constant_override("separation", 22)
		all.add_child(pg)
		_option_pages.append(pg)
	var list := _option_pages[0]
	var jeu := _section(list, "Jeu")
	var sq := VBoxContainer.new()
	sq.add_theme_constant_override("separation", 12)
	jeu.add_child(sq)
	MenuStyle.label(sq, "Sens du téléphone", 32, MenuStyle.INK, "demi")
	_sens_buttons = segmented(sq, ["Vertical", "Horizontal (essai)"], func(i: int): sens_chosen.emit(i == 1))
	MenuStyle.label(sq, "Écran de jeu (vertical)", 32, MenuStyle.INK, "demi")
	_split_buttons = segmented(sq, ["Partagé", "Plein écran"], func(i: int): split_chosen.emit(i == 0))
	var sd := MenuStyle.label(sq, "Partagé : le trou en haut, les commandes en bas, et moins de travail pour le téléphone. Plein écran : les commandes par-dessus le terrain.", 24, MenuStyle.DIM)
	sd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b_coach = _toggle(jeu, "Aide pas à pas", "Une pastille dit quoi faire à chaque étape du coup.")
	b_vibe = _toggle(jeu, "Vibrations", "À l'impact, dans la coupe et dans l'eau.")
	var son := _section(list, "Son")
	b_music = _toggle(son, "Musique", "")
	b_sfx = _toggle(son, "Bruitages", "")
	var gfx := _section(_option_pages[1], "Affichage")
	var q := VBoxContainer.new()
	q.add_theme_constant_override("separation", 12)
	gfx.add_child(q)
	MenuStyle.label(q, "Qualité 3D", 32, MenuStyle.INK, "demi")
	_quality_buttons = segmented(q, GameUI.QUALITY_NAMES, func(i: int): quality_chosen.emit(i))
	var qd := MenuStyle.label(q, "Équilibrée (conseillée) : bords lissés 2x. Haute : bords lissés 4x, pleine résolution, pour les téléphones puissants. Économie : sans lissage, résolution réduite et arbres légers, pour les téléphones plus anciens.", 24, MenuStyle.DIM)
	qd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_line(gfx)
	b_grass = _toggle(gfx, "Herbe 3D", "Brins d'herbe dans le rough. Coupe-la si le jeu saccade.")
	b_arbres = _toggle(gfx, "Arbres légers (essai)", "Sans les grappes de feuilles dessinées : si le jeu saccade. Au trou suivant.")
	gfx = _section(_option_pages[2], "Mesurer le jeu sur ton téléphone")
	b_fps = _toggle(gfx, "Compteur FPS", "Images par seconde, en haut de l'écran.")
	_row_line(gfx)
	var bb := MenuStyle.big_button(gfx, "Banc d'essai FPS", "Environ 1 minute 45, puis un tableau à m'envoyer", MenuStyle.BLUE, MenuStyle.BLUE_EDGE, MenuStyle.INK, 120, 40)
	bb.pressed.connect(func(): bench.emit())
	# (2 janv.) Diagnostic du sol : une couche à la fois, pour voir laquelle fait les traits de l'allée
	_row_line(gfx)
	var dq := VBoxContainer.new()
	dq.add_theme_constant_override("separation", 12)
	gfx.add_child(dq)
	MenuStyle.label(dq, "Diagnostic du sol (essai)", 32, MenuStyle.INK, "demi")
	_diag_buttons = segmented(dq, ["0", "1", "2", "3", "4"], func(i: int):
		set_segment(_diag_buttons, i)
		diag_sol_chosen.emit(i))
	set_segment(_diag_buttons, 0)
	var dd := MenuStyle.label(dq, "0 normal · 1 sans l'image du sol lointain · 2 l'image lointaine partout · 3 sans les tuiles allégées · 4 tuiles allégées en rouge, fines en bleu. Dis-moi avec lequel les traits de l'allée disparaissent.", 24, MenuStyle.DIM)
	dd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var ver := MenuStyle.label(all, "GolfPro" + (" · version " + version if version != "" else ""), 24, MenuStyle.FAINT)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	show_options(0)


## Sous-menu des réglages : 0 jeu et son, 1 graphismes, 2 essais.
func show_options(i: int) -> void:
	set_segment(_option_tabs, i)
	for k in _option_pages.size():
		_option_pages[k].visible = k == i
	(_option_pages[0].get_parent().get_parent() as ScrollContainer).scroll_vertical = 0


func _section(parent: Control, text: String) -> VBoxContainer:
	MenuStyle.label(parent, text, 30, MenuStyle.DIM, "demi")
	var c := MenuStyle.card(parent, 26)
	c.add_theme_constant_override("separation", 6)
	return c


func _row_line(parent: Control) -> void:
	var l := ColorRect.new()
	l.color = MenuStyle.LINE
	l.custom_minimum_size = Vector2(0, 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)


## Ligne de réglage : titre et explication à gauche, interrupteur à droite (toute la ligne se touche).
func _toggle(parent: Control, title: String, detail: String) -> Button:
	if parent.get_child_count() > 0:
		_row_line(parent)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 112 if detail != "" else 88)
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	MenuStyle.label(v, title, 32, MenuStyle.INK, "demi")
	if detail != "":
		var d := MenuStyle.label(v, detail, 24, MenuStyle.DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sw := MenuStyle.Switch.new()
	sw.name = "Interrupteur"
	h.add_child(sw)
	parent.add_child(b)
	return b


func _set_toggle(b: Button, on: bool) -> void:
	(b.find_child("Interrupteur", true, false) as MenuStyle.Switch).set_on(on, visible)


func set_coach_label(on: bool) -> void:
	_set_toggle(b_coach, on)


func set_vibe_label(on: bool) -> void:
	_set_toggle(b_vibe, on)


func set_fps_label(on: bool) -> void:
	_set_toggle(b_fps, on)


func set_sens_label(horizontal: bool) -> void:
	set_segment(_sens_buttons, 1 if horizontal else 0)


func set_split_label(on: bool) -> void:
	set_segment(_split_buttons, 0 if on else 1)


func set_quality_label(q: int) -> void:
	set_segment(_quality_buttons, q)


func set_arbres_label(on: bool) -> void:
	_set_toggle(b_arbres, on)


func set_grass_label(on: bool) -> void:
	_set_toggle(b_grass, on)


func set_audio_labels(music: bool, sfx: bool) -> void:
	_set_toggle(b_music, music)
	_set_toggle(b_sfx, sfx)


# ---------------------------------------------------------------- aide

func _build_help(holder: Control) -> void:
	var list := _scroll_page(holder, "aide", "Comment jouer")
	var steps := [
		["drapeau", "Choisis ton bâton", "Touche le bâton en bas à gauche : ton sac s'ouvre avec la distance de vol de chaque bâton. Le bâton CONSEILLÉ porte jusqu'au drapeau. Les flèches ‹ › changent de bâton d'un coup."],
		["jouer", "Vise", "Glisse le doigt sur le terrain, ou touche ◀ ▶ pour un réglage fin. Le cercle au sol montre où la balle tombera à pleine force."],
		["", "1re touche : l'élan", "Touche FRAPPER : la jauge se remplit. La caméra recule pour te montrer tout le coup."],
		["", "2e touche : la force", "Touche encore pour arrêter la jauge. Sous la jauge, les repères donnent la distance de vol. Dans la bande dorée (96 % et plus), c'est le plein élan."],
		["", "3e touche : la précision", "Le curseur revient vers la ligne jaune : touche pile dessus pour une face droite. Trop tôt, la balle part à gauche; trop tard, à droite."],
		["", "Le tracé", "Une ligne apparaît : trace-la d'un seul trait, du point vert jusqu'au cercle, et restes-y. Un trait fidèle donne un bon contact; l'endroit où tu finis donne le point d'impact sur la face."],
		["", "Type de coup et effet", "Au besoin, avant le coup : « Type » (punch, lob, chip…) change la hauteur et le roulement; « Effet » met du rétro, du coulé, du draw ou du fade. Tant qu'un de ces panneaux est ouvert, FRAPPER ne répond pas."],
		["", "Sur le green", "Lis les pentes : regarde derrière la balle, accroupis-toi, passe à la vue du dessus et aux couleurs. Choisis la portée de la jauge (10, 50 ou 120 pi), vise, puis 3 touches sur FRAPPER."],
	]
	for i in steps.size():
		var c := MenuStyle.card(list, 26)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 22)
		c.add_child(r)
		var n := MenuStyle.title(r, str(i + 1), 44, MenuStyle.NAVY)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.custom_minimum_size = Vector2(72, 72)
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		n.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		n.add_theme_stylebox_override("normal", MenuStyle.box(MenuStyle.GOLD, 36, Color(0, 0, 0, 0), 0, 0))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		r.add_child(v)
		MenuStyle.title(v, steps[i][1], 44)
		var body := MenuStyle.label(v, steps[i][2], 26, MenuStyle.DIM)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ---------------------------------------------------------------- barre d'onglets

func _build_tabbar(root: Control) -> void:
	_tabbar = PanelContainer.new()
	var sb := MenuStyle.box(Color(MenuStyle.NIGHT, 0.97), 0, Color(0, 0, 0, 0), 0, 0)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 14 + _safe_insets().y
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	_tabbar.add_theme_stylebox_override("panel", sb)
	root.add_child(_tabbar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tabbar.add_child(row)
	for t in TABS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 124)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		# L'onglet ouvert : une pastille dorée derrière son icône
		var pill := PanelContainer.new()
		pill.name = "Pastille"
		pill.custom_minimum_size = Vector2(116, 62)
		pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pill)
		var ic := MenuStyle.Icon.new(t[2], MenuStyle.DIM, 42)
		ic.name = "Icone"
		pill.add_child(ic)
		var l := MenuStyle.label(v, t[1], 26, MenuStyle.DIM, "demi")
		l.name = "Nom"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(func():
			_from_pause = false
			show_page(t[0]))
		row.add_child(b)
		_tab_buttons[t[0]] = b


func _style_tabs() -> void:
	for k in _tab_buttons:
		var b: Button = _tab_buttons[k]
		var on: bool = k == _page
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		(b.find_child("Pastille", true, false) as Control).add_theme_stylebox_override("panel", MenuStyle.skin("rond", "or") if on else StyleBoxEmpty.new())
		(b.find_child("Icone", true, false) as MenuStyle.Icon).set_color(MenuStyle.NAVY if on else MenuStyle.DIM)
		(b.find_child("Nom", true, false) as Label).add_theme_color_override("font_color", MenuStyle.INK if on else MenuStyle.DIM)


# ---------------------------------------------------------------- navigation

## Affiche une page : "accueil", "parcours", "pause", "carriere", "ronde", "reglages" ou "aide".
func show_page(page: String) -> void:
	if page == "accueil" or page == "pause" or page == "parcours":
		_from_pause = false
	_page = page
	for k in _pages:
		_pages[k].visible = k == page
	var tab_page := page in ["accueil", "carriere", "aide", "reglages"] and not _from_pause
	_tabbar.visible = tab_page
	_topbar.visible = page == "accueil"
	_shade_dark.visible = page not in ["accueil", "parcours"]
	_show_back("" if page == "pause" or _from_pause else ("accueil" if page == "accueil" else "ronde"))
	if page == "parcours":
		_fill_round()
	# Sur les pages d'onglet, pas de bouton Retour (sauf venues de la pause)
	for k in ["carriere", "reglages", "aide"]:
		var back := _pages[k].find_child("Retour", true, false) as Button
		back.visible = _from_pause
	if page == "carriere" or page == "accueil":
		_refresh_records()
	let_scroll(_pages[page])
	_style_tabs()
	refresh_page()
	# La page arrive en montant un peu
	var pg: Control = _pages[page]
	pg.modulate.a = 0.0
	pg.offset_transform_enabled = true
	pg.offset_transform_position = Vector2(0, 36)
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pg, "modulate:a", 1.0, 0.2)
	tw.tween_property(pg, "offset_transform_position", Vector2.ZERO, 0.32)


func page(name: String) -> VBoxContainer:
	return _pages[name]


func tab_buttons() -> Dictionary:
	return _tab_buttons


## Marges selon le sens du téléphone : à l'horizontale, les pages restent au centre, sans lignes trop longues.
func refresh_page() -> void:
	var side := 40
	var top := 40
	if Landscape.on:
		var wide: float = 1500.0 if _page in ["carriere", "ronde", "reglages", "aide"] else 1960.0
		side = maxi(40, int((get_viewport().get_visible_rect().size.x - wide) * 0.5))
		top = 20
	for m: MarginContainer in [_top_margin, _body_margin]:
		m.add_theme_constant_override("margin_left", side)
		m.add_theme_constant_override("margin_right", side)
	_top_margin.add_theme_constant_override("margin_top", top)
	_body_margin.add_theme_constant_override("margin_top", 12 if Landscape.on else 24)
	_body_margin.add_theme_constant_override("margin_bottom", 16 if Landscape.on else 32)


## Bouton Retour (ou retour du téléphone). Faux si on est déjà au premier niveau (accueil ou pause).
func go_back() -> bool:
	if _from_pause:
		_from_pause = false
		show_page("pause")
		return true
	if _ask != null:
		_close_ask()
		return true
	if _page == "ronde":
		show_page("carriere")
		return true
	if _page == "accueil" or _page == "pause":
		return false
	show_page("accueil")
	return true


## L'image derrière le menu : "accueil", "ronde", ou "" (le trou en cours). Un lent mouvement la rend vivante.
func _show_back(name: String) -> void:
	_back_image.visible = name != ""
	if name == "":
		return
	var tex: Texture2D = load("res://assets/menu/fond_%s.jpg" % name)
	if _back_image.texture == tex and _back_tw != null:
		return
	_back_image.texture = tex
	if _back_tw != null:
		_back_tw.kill()
	_back_image.scale = Vector2.ONE
	_back_image.pivot_offset_ratio = Vector2(0.5, 0.35)
	_back_tw = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_back_tw.tween_property(_back_image, "scale", Vector2.ONE * 1.06, 14.0)
	_back_tw.tween_property(_back_image, "scale", Vector2.ONE, 14.0)


## Question oui / non par-dessus le menu.
func ask(heading: String, text: String, yes: String, on_yes: Callable) -> void:
	_close_ask()
	var shade := ColorRect.new()
	shade.color = Color(MenuStyle.NIGHT, 0.8)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_ask = shade
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var v := MenuStyle.card(center, 40, Color(MenuStyle.CARD, 1.1)) # opaque : la page ne se lit pas au travers
	v.custom_minimum_size.x = 820
	MenuStyle.title(v, heading, 60).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var l := MenuStyle.label(v, text, 30, MenuStyle.DIM, "demi")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ok := MenuStyle.big_button(v, yes, "", MenuStyle.GOLD, MenuStyle.GOLD_EDGE, MenuStyle.INK, 130, 52)
	ok.pressed.connect(func():
		_close_ask()
		on_yes.call())
	_link(v, "Annuler").pressed.connect(_close_ask)


func _close_ask() -> void:
	if _ask != null:
		_ask.queue_free()
		_ask = null


## Ouvre le menu. in_game : une partie est en cours (bouton Continuer); pause : ouvrir la pause
## (bouton ☰ en partie) plutôt que l'accueil. info : où en est la partie (« Trou 3 · +1 »).
func open(in_game: bool, info: String, pause := false) -> void:
	_in_game = in_game
	_close_ask()
	_fill_hero()
	b_resume.visible = in_game
	MenuStyle.set_big_text(b_resume, "CONTINUER", info if info != "" else "Reprendre la partie en cours")
	# En partie, « Jouer » devient « Nouvelle ronde », plus petit et en bleu (en second)
	if in_game:
		MenuStyle.set_big_text(b_new, "Nouvelle ronde", "")
		MenuStyle.tint_big(b_new, MenuStyle.BLUE)
		b_new.custom_minimum_size.y = 120
		(b_new.find_child("Titre", true, false) as Label).add_theme_font_size_override("font_size", 48)
	else:
		MenuStyle.set_big_text(b_new, "JOUER", "18 trous, aller ou retour")
		MenuStyle.tint_big(b_new, MenuStyle.GOLD)
		b_new.custom_minimum_size.y = 168
		(b_new.find_child("Titre", true, false) as Label).add_theme_font_size_override("font_size", 64)
	_refresh_records()
	show_page("pause" if pause and in_game else "accueil")
	visible = true
