class_name GameUI
extends Control
## L'interface en jeu de GolfPro, refaite à partir de ce que font les jeux de golf mobiles les plus
## joués (Golf Clash, Golf Rival, WGT, Ultimate Golf, PGA Tour 2K) :
##   - en haut : la carte du trou (numéro, normale, coup, score, distance et distance jouée) à gauche,
##     le cadran du vent à droite; on touche la carte du trou pour voir la carte de pointage;
##   - en bas, sous le pouce : la barre de réglage du coup (bâton, type de coup, effet), la jauge avec
##     ses repères de distance, et le gros bouton FRAPPER à droite;
##   - les réglages s'ouvrent dans des panneaux qui montent du bas, sur un fond assombri : tant qu'un
##     panneau est ouvert, aucun toucher n'atteint FRAPPER (on ne peut pas lancer un coup par mégarde);
##   - un guide pas à pas (pastille au-dessus de la jauge) dit quoi faire à chaque étape.
## La façon de jouer ne change pas (3 touches sur FRAPPER puis le tracé) : seule la présentation change.
## Ce fichier construit les boutons et les textes; la logique est dans main.gd.

const BG := Color("#0b1a3a")
const PANEL := Color(0.03, 0.07, 0.16, 0.64)
const INK := Color("#ffffff")
const DIM := Color("#b9d2ff")
const ACCENT := Color("#ffc935") ## choix actif : jaune doré
const GOOD := Color("#9fe07a")
const WARN := Color("#ff8a5c")
const OUTLINE := Color("#0b1a3a")

var hud: Control ## toutes les commandes du jeu (cachées quand le menu est ouvert)
var viewport: SubViewport
var aim_marks: AimMarks ## flèche du point visé et drapeau lointain, par-dessus la 3D
var view_container: SubViewportContainer
var msg: Label ## message du jeu (court), au-dessus des commandes
var coach: PanelContainer ## guide pas à pas (pastille numérotée)
var coach_step: Label
var coach_text: Label
var coach_enabled := true ## réglage « Aide pas à pas »
var coach_idle := "" ## texte du guide avant le coup (donné par main.gd)
var fps_label: Label
var _fps_frames := 0
var _fps_time := 0.0
var _fps_worst := 0.0
var _fps_gpu := 0.0 ## pire temps de la carte graphique de la seconde (ms)
var _fps_gpu_sum := 0.0 ## somme des temps de la carte graphique de la seconde (ms), pour la moyenne
var _fps_cpu_sum := 0.0 ## somme des temps de préparation des images (processeur, ms)

# --- En haut
var b_menu: Button
var b_hole: Button ## la carte du trou (touche = carte de pointage)
var hole_title: Label
var hole_sub: Label
var dist_big: Label
var dist_sub: Label
var wind_dial: WindDial
var minimap: MiniMap ## carte du trou, en haut à gauche (coups complets, vue 3D)
var green_speed: Label ## au putting : vitesse du green à la place du vent
var b_view: Button
var b_style: Button
var legend: HBoxContainer
var aim_label: Label

# --- Bas : réglage du coup
var controls: Control
var shade_top: Control
var shade_bottom: Control
var lie_badge: PanelContainer
var lie_dot: Label
var lie_name: Label
var lie_effect: Label
var lie_slope: Label
var setup_bar: PanelContainer ## bâton | type de coup | effet
var _setup_sep: ColorRect
var club_row: HBoxContainer
var b_club_prev: Button
var b_club_next: Button
var b_club: Button
var club_code: Label
var club_name: Label
var club_carry: Label
var b_shot: Button
var shot_name: Label
var b_ball: Button
var ball_icon: SpinBall
var ball_caption: Label
var putt_row: HBoxContainer
var reach_buttons := {} ## portée (%) -> bouton : jauge des chips courts
var reach_row: HBoxContainer
var note_label: Label ## une phrase en haut de l'image (putt du partenaire)
var b_fast: Button ## vitesse à laquelle on regarde le coup
var mode_buttons := {}
var b_chip: Button
var meter: PowerMeter
var pow_label: Label
var tap_row: HBoxContainer
var b_left: Button
var b_right: Button
var tap_pad: Button
var seed_label: Label

# --- Panneaux (montent du bas)
var sheet_layer: Control
var _backdrop: ColorRect
var _sheets := {}
var club_grid: GridContainer
var club_buttons: Array[Button] = []
var style_buttons: Array[Button] = []
var style_detail: Label
var spin_ball: SpinBall
var spin_label: Label
var spin_presets: Array[Button] = []
var score_grid: GridContainer
var score_head: Label ## parcours et score, sous le titre de la carte de pointage
var score_totals: HBoxContainer ## tuiles : coups, score, putts
var score_stats: Label ## allées, greens, putts de la ronde
var summary_score: Label ## bilan de fin de ronde
var summary_sub: Label
var summary_record: Label
var summary_strokes: Label
var summary_bar: HBoxContainer ## répartition des scores (aigles, oiselets, normales, bogueys, doubles)
var summary_legend: HFlowContainer
var summary_grid: GridContainer
var summary_card: Button

# --- Après le coup
var stage: Control
var trace_overlay: TraceOverlay
var impact_inset: ImpactInset
var result_card: PanelContainer
var result_title: Label
var result_sub: Label
var result_swing: Label
var _result_tiles: HBoxContainer ## vol, total, reste
var _result_chips: HFlowContainer ## force, timing, face, tracé
var b_details: Button
var continue_btn: Button
var relief_panel: ReliefPanel ## balle à l'eau : d'où jouer (game/relief_panel.gd)
var putt_card: PanelContainer ## analyse du putt raté, en haut du green (n'arrête pas le jeu)
var _putt_title: Label
var _putt_rows: GridContainer
var b_high: Button ## putting : vue haute ou vue basse
var banner: PanelContainer
var banner_title: Label
var banner_sub: Label
var _controls_shown := true
var _controls_tw: Tween
var _card_was_visible := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	view_container = SubViewportContainer.new()
	view_container.stretch = true
	add_child(view_container)
	viewport = SubViewport.new()
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.audio_listener_enable_3d = true
	view_container.add_child(viewport)
	aim_marks = AimMarks.new()
	aim_marks.view = view_container
	aim_marks.ui = self
	add_child(aim_marks)
	resized.connect(apply_render_scale)
	apply_render_scale.call_deferred()

	shade_top = _gradient_strip(true)
	add_child(shade_top)
	shade_bottom = _gradient_strip(false)
	add_child(shade_bottom)

	var safe := MarginContainer.new()
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := safe_insets()
	safe.add_theme_constant_override("margin_top", int(inset.x) + 16)
	safe.add_theme_constant_override("margin_bottom", int(inset.y) + 16)
	safe.add_theme_constant_override("margin_left", 18)
	safe.add_theme_constant_override("margin_right", 18)
	add_child(safe)
	hud = safe
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	_build_top(col)
	stage = Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(stage)
	_build_stage(stage)
	_build_bottom(col)
	_build_sheets()


# ---------------------------------------------------------------- en haut

func _build_top(col: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(left)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(row)
	b_menu = _button(row, "☰", false)
	b_menu.theme_type_variation = "RoundButton"
	b_menu.custom_minimum_size = Vector2(88, 88)
	b_menu.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b_menu.add_theme_font_size_override("font_size", 38)
	# La carte du trou : trou et normale, coup et score; à droite la distance au drapeau
	b_hole = Button.new()
	b_hole.focus_mode = Control.FOCUS_NONE
	b_hole.theme_type_variation = "HoleCard"
	b_hole.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hole.custom_minimum_size = Vector2(0, 124)
	row.add_child(b_hole)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 22
	hb.offset_right = -22
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hole.add_child(hb)
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 2)
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(hv)
	hole_title = MenuStyle.title(hv, "TROU –", 38, ACCENT)
	hole_sub = MenuStyle.label(hv, "", 24, DIM, "demi")
	var dv := VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.add_theme_constant_override("separation", 0)
	dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(dv)
	dist_big = MenuStyle.title(dv, "–", 70, INK)
	dv.add_theme_constant_override("separation", -10)
	dist_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dist_sub = _label(dv, "", 26, INK)
	dist_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Sous la carte : vue du dessus, lecture du green, FPS
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 10)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(chips)
	b_view = _button(chips, "Vue du dessus", false)
	b_view.theme_type_variation = "ChipButton"
	b_view.custom_minimum_size = Vector2(0, 66)
	b_view.add_theme_font_size_override("font_size", 24)
	b_style = _button(chips, "Putt du partenaire", false)
	b_style.theme_type_variation = "ChipButton"
	b_style.custom_minimum_size = Vector2(0, 66)
	b_style.add_theme_font_size_override("font_size", 24)
	# Le compteur a sa propre ligne, dans un cadre sans largeur minimale : sa 2e ligne de texte élargissait tout
	# l'écran au putting, et FRAPPER sortait du cadre (vidéo du 26 déc.)
	var fps_line := Control.new()
	fps_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(fps_line)
	fps_label = _small(fps_line, "")
	fps_label.visibility_changed.connect(func(): fps_line.custom_minimum_size.y = 62.0 if fps_label.visible else 0.0)
	fps_label.visible = false
	note_label = MenuStyle.label(left, "", 30, INK, "gras")
	_outline(note_label)
	note_label.visible = false
	legend = HBoxContainer.new()
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(legend)
	minimap = MiniMap.new()
	minimap.custom_minimum_size = Vector2(190, 330)
	minimap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	minimap.visible = false
	left.add_child(minimap)
	# À droite : le vent (ou la vitesse du green au putting)
	var wv := VBoxContainer.new()
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_theme_constant_override("separation", 0)
	top.add_child(wv)
	wind_dial = WindDial.new()
	wind_dial.custom_minimum_size = Vector2(150, 150)
	wv.add_child(wind_dial)
	green_speed = MenuStyle.label(wv, "", 24, INK, "gras")
	green_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	green_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	green_speed.custom_minimum_size = Vector2(150, 110)
	var gsb: StyleBox = MenuStyle.skin("bouton_p", "verre", false, 0.92)
	if gsb != null:
		green_speed.add_theme_stylebox_override("normal", gsb)
	else:
		_outline(green_speed)
	green_speed.visible = false
	b_high = _button(wv, "Vue haute", false)
	b_high.theme_type_variation = "ChipButton"
	b_high.custom_minimum_size = Vector2(150, 88)
	b_high.add_theme_font_size_override("font_size", 25)
	b_high.visible = false
	b_fast = _button(wv, "▶▶ ×1", false)
	b_fast.toggle_mode = true
	b_fast.theme_type_variation = "ModeButton"
	b_fast.custom_minimum_size = Vector2(150, 88)
	b_fast.add_theme_font_size_override("font_size", 27)
	b_fast.visible = false
	wv.add_theme_constant_override("separation", 10)


## Carte du trou. title : « TROU 3 · NORMALE 4 »; sub : « Coup 2 · Score +1 ».
func set_hole_info(title: String, sub: String) -> void:
	hole_title.text = title
	hole_sub.text = sub


## Distance au drapeau (gros) et la ligne en dessous (distance jouée, dénivelé).
func set_distance(big: String, sub: String) -> void:
	dist_big.text = big
	dist_sub.text = sub
	dist_sub.visible = sub != ""


## Vent (coups complets) ou vitesse du green (putting, speed_text non vide).
func set_wind(wx: float, wy: float, aim: float, speed_text := "") -> void:
	wind_dial.visible = speed_text == ""
	green_speed.visible = speed_text != ""
	if speed_text == "":
		wind_dial.set_wind(wx, wy, aim)
	else:
		green_speed.text = speed_text


# ---------------------------------------------------------------- milieu : tracé, analyse, résultat

func _build_stage(st: Control) -> void:
	impact_inset = ImpactInset.new()
	st.add_child(impact_inset)
	trace_overlay = TraceOverlay.new()
	st.add_child(trace_overlay)
	# Après un coup : une seule carte en bas (les commandes sont rangées)
	result_card = PanelContainer.new()
	result_card.visible = false
	result_card.mouse_filter = Control.MOUSE_FILTER_STOP
	result_card.theme_type_variation = "ResultCard"
	result_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	result_card.offset_bottom = -24
	result_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	st.add_child(result_card)
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 8)
	result_card.add_child(rc)
	result_title = _label(rc, "", 40, INK)
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_tiles = HBoxContainer.new()
	_result_tiles.add_theme_constant_override("separation", 12)
	rc.add_child(_result_tiles)
	result_sub = MenuStyle.label(rc, "", 28, DIM, "demi")
	result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_swing = _label(rc, "", 23, Color(1, 1, 1, 0.65))
	result_swing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_swing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_chips = HFlowContainer.new()
	_result_chips.alignment = FlowContainer.ALIGNMENT_CENTER
	_result_chips.add_theme_constant_override("h_separation", 8)
	_result_chips.add_theme_constant_override("v_separation", 8)
	rc.add_child(_result_chips)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 14)
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	rc.add_child(rrow)
	b_details = _button(rrow, "Analyse", false)
	b_details.theme_type_variation = "ChipButton"
	b_details.custom_minimum_size = Vector2(220, 104)
	b_details.add_theme_font_size_override("font_size", 28)
	b_details.pressed.connect(func():
		ImpactInset.details_open = not ImpactInset.details_open
		impact_inset.visible = impact_inset.has_content and ImpactInset.details_open
		_update_details_label())
	continue_btn = Button.new()
	continue_btn.text = "Coup suivant ▶"
	continue_btn.focus_mode = Control.FOCUS_NONE
	continue_btn.visible = false
	continue_btn.theme_type_variation = "NextButton"
	continue_btn.add_theme_font_override("font", MenuStyle.font("titre"))
	continue_btn.add_theme_font_size_override("font_size", 44)
	continue_btn.add_theme_color_override("font_outline_color", Color("#0d4a1e"))
	continue_btn.add_theme_constant_override("outline_size", 10)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		continue_btn.add_theme_color_override(c, Color.WHITE)
	continue_btn.custom_minimum_size = Vector2(420, 104)
	rrow.add_child(continue_btn)
	_build_putt_card(st)
	relief_panel = ReliefPanel.new()
	st.add_child(relief_panel)
	# Bannière du score (balle dans le trou)
	banner = PanelContainer.new()
	banner.visible = false
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.theme_type_variation = "Banner"
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 30)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	st.add_child(banner)
	var bb := VBoxContainer.new()
	bb.add_theme_constant_override("separation", 0)
	banner.add_child(bb)
	banner_title = MenuStyle.title(bb, "", 84, ACCENT)
	MenuStyle.raised_text(banner_title, Color("#5a3a00"), 10)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub = _label(bb, "", 28, DIM)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_putt_card(st: Control) -> void:
	putt_card = PanelContainer.new()
	putt_card.visible = false
	putt_card.theme_type_variation = "ResultCard"
	putt_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	st.add_child(putt_card)
	putt_card.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed:
			hide_putt_card())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	putt_card.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_putt_title = MenuStyle.label(head, "", 40, ACCENT, "gras")
	_putt_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.label(head, "✕", 36, DIM, "gras")
	_putt_rows = GridContainer.new()
	_putt_rows.columns = 3
	_putt_rows.add_theme_constant_override("h_separation", 22)
	_putt_rows.add_theme_constant_override("v_separation", 2)
	_putt_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_putt_rows)


## Analyse d'un putt raté. title : ce qui a manqué le plus; rows : [nom, ce que tu as fait, ce qu'il fallait, en cause].
## Elle reste affichée pendant qu'on prépare le putt suivant; un toucher ou FRAPPER la ferme.
func show_putt_card(title: String, rows: Array) -> void:
	_putt_title.text = title
	for c in _putt_rows.get_children():
		_putt_rows.remove_child(c)
		c.queue_free()
	for r: Array in rows:
		var hot: bool = r[3]
		MenuStyle.label(_putt_rows, r[0], 29, DIM, "demi")
		MenuStyle.label(_putt_rows, r[1], 31, WARN if hot else INK, "gras")
		var w := MenuStyle.label(_putt_rows, r[2], 29, INK if hot else DIM, "demi")
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	putt_card.visible = true
	putt_card.size = Vector2(stage.size.x, 0.0)
	putt_card.modulate.a = 0.0
	create_tween().tween_property(putt_card, "modulate:a", 1.0, 0.25)


func hide_putt_card() -> void:
	putt_card.visible = false


# ---------------------------------------------------------------- en bas : réglage du coup et frappe

func _build_bottom(col: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(box)
	controls = box
	# Message du jeu et guide pas à pas
	msg = _label(box, "", 26, INK)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_outline(msg)
	coach = PanelContainer.new()
	coach.theme_type_variation = "Coach"
	coach.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coach.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(coach)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 14)
	coach.add_child(ch)
	coach_step = _label(ch, "1", 26, BG)
	coach_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coach_step.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coach_step.custom_minimum_size = Vector2(44, 44)
	var dot := StyleBoxFlat.new()
	dot.bg_color = ACCENT
	dot.set_corner_radius_all(22)
	coach_step.add_theme_stylebox_override("normal", dot)
	coach_text = _label(ch, "", 25, INK)
	coach_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# La barre de réglage, d'un seul bloc (vidéo du 19 déc. : moins de lignes en bas, plus de terrain à l'écran) :
	# en haut, le lie (sol sous la balle), sa pénalité, la pente et la visée ; dessous, bâton, type de coup, effet
	setup_bar = PanelContainer.new()
	setup_bar.theme_type_variation = "SetupBar"
	setup_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(setup_bar)
	var sv0 := VBoxContainer.new()
	sv0.add_theme_constant_override("separation", 2)
	sv0.mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_bar.add_child(sv0)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var im := MarginContainer.new()
	im.add_theme_constant_override("margin_left", 14)
	im.add_theme_constant_override("margin_right", 14)
	im.mouse_filter = Control.MOUSE_FILTER_IGNORE
	im.add_child(info)
	sv0.add_child(im)
	lie_badge = PanelContainer.new()
	lie_badge.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	lie_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lie_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lie_badge.visible = false
	info.add_child(lie_badge)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	lie_badge.add_child(lrow)
	lie_dot = _label(lrow, "●", 26, GOOD)
	lie_name = _label(lrow, "", 27, INK)
	lie_effect = _label(lrow, "", 23, GOOD)
	lie_effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lie_effect.clip_text = true
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(row2)
	lie_slope = _label(row2, "", 25, INK)
	lie_slope.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lie_slope.clip_text = true
	aim_label = _label(row2, "", 25, INK)
	aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var sb := HBoxContainer.new()
	sb.add_theme_constant_override("separation", 8)
	sv0.add_child(sb)
	club_row = HBoxContainer.new()
	club_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	club_row.add_theme_constant_override("separation", 2)
	sb.add_child(club_row)
	b_club_prev = _button(club_row, "‹", false)
	b_club_prev.theme_type_variation = "FlatButton"
	b_club_prev.custom_minimum_size = Vector2(60, 100)
	b_club_prev.add_theme_font_size_override("font_size", 50)
	b_club = Button.new()
	b_club.focus_mode = Control.FOCUS_NONE
	b_club.theme_type_variation = "FlatButton"
	b_club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_club.custom_minimum_size = Vector2(0, 100)
	club_row.add_child(b_club)
	var cb := HBoxContainer.new()
	cb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cb.add_theme_constant_override("separation", 14)
	cb.alignment = BoxContainer.ALIGNMENT_CENTER
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_club.add_child(cb)
	club_code = _label(cb, "F7", 34, BG)
	club_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	club_code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	club_code.custom_minimum_size = Vector2(84, 84)
	var cc := StyleBoxFlat.new()
	cc.bg_color = ACCENT
	cc.set_corner_radius_all(42)
	cc.border_color = Color.WHITE
	cc.set_border_width_all(3)
	club_code.add_theme_stylebox_override("normal", cc)
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 0)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.add_child(cv)
	club_name = _label(cv, "", 28, INK)
	club_carry = _label(cv, "", 23, DIM)
	b_club_next = _button(club_row, "›", false)
	b_club_next.theme_type_variation = "FlatButton"
	b_club_next.custom_minimum_size = Vector2(60, 100)
	b_club_next.add_theme_font_size_override("font_size", 50)
	# Putting : les modes de la jauge à la place du bâton
	putt_row = HBoxContainer.new()
	putt_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	putt_row.add_theme_constant_override("separation", 8)
	putt_row.visible = false
	sb.add_child(putt_row)
	var group := ButtonGroup.new()
	for m in Shot.MODES:
		var b := _button(putt_row, "0–%d pi" % m, true)
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "ModeButton"
		b.custom_minimum_size.y = 100
		mode_buttons[m] = b
	b_chip = _button(sb, "Chipper", false)
	b_chip.toggle_mode = true
	b_chip.theme_type_variation = "ModeButton"
	b_chip.custom_minimum_size = Vector2(150, 100)
	b_chip.visible = false
	var sep := ColorRect.new()
	_setup_sep = sep
	sep.color = Color(1, 1, 1, 0.14)
	sep.custom_minimum_size = Vector2(2, 0)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb.add_child(sep)
	b_shot = Button.new()
	b_shot.focus_mode = Control.FOCUS_NONE
	b_shot.theme_type_variation = "FlatButton"
	b_shot.custom_minimum_size = Vector2(176, 120)
	sb.add_child(b_shot)
	var sv := VBoxContainer.new()
	sv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	sv.add_theme_constant_override("separation", 0)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_shot.add_child(sv)
	shot_name = _label(sv, "Complet", 28, INK)
	shot_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := _label(sv, "Type ▴", 21, DIM)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_ball = Button.new()
	b_ball.focus_mode = Control.FOCUS_NONE
	b_ball.theme_type_variation = "FlatButton"
	b_ball.custom_minimum_size = Vector2(150, 120)
	sb.add_child(b_ball)
	var bv := VBoxContainer.new()
	bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 0)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_ball.add_child(bv)
	ball_icon = SpinBall.new()
	ball_icon.enabled = false
	ball_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ball_icon.custom_minimum_size = Vector2(76, 76)
	ball_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bv.add_child(ball_icon)
	ball_caption = _label(bv, "Effet ▴", 21, DIM)
	ball_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_club.pressed.connect(open_sheet.bind("club"))
	b_shot.pressed.connect(open_sheet.bind("type"))
	b_ball.pressed.connect(open_sheet.bind("effet"))
	# Portées de la jauge pour les coups courts autour du green
	reach_row = HBoxContainer.new()
	reach_row.add_theme_constant_override("separation", 8)
	reach_row.visible = false
	box.add_child(reach_row)
	var rgroup := ButtonGroup.new()
	for i in range(Shot.REACHES.size() - 1, -1, -1):
		var rb := _button(reach_row, "", true)
		rb.toggle_mode = true
		rb.button_group = rgroup
		rb.theme_type_variation = "ModeButton"
		rb.custom_minimum_size.y = 80
		reach_buttons[Shot.REACHES[i]] = rb
	# La jauge, avec ses repères de distance. Au-dessus de la barre de réglage : le pouce sur FRAPPER la cachait au
	# moment de choisir la force (commentaire du 26 déc.)
	meter = PowerMeter.new()
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.slim = true
	box.add_child(meter)
	box.move_child(meter, setup_bar.get_index())
	box.move_child(reach_row, setup_bar.get_index())
	meter.start_blocked = func() -> bool: return sheet_open()
	pow_label = _small(box, "")
	pow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pow_label.visible = false # le détail de la frappe est sur la carte de résultat
	# Visée fine à gauche, FRAPPER à droite (sous le pouce); le centre reste libre pour la barre
	# de gestes du téléphone
	tap_row = HBoxContainer.new()
	tap_row.add_theme_constant_override("separation", 20)
	tap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tap_row)
	var aimbox := VBoxContainer.new()
	aimbox.alignment = BoxContainer.ALIGNMENT_CENTER
	aimbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aimbox.add_theme_constant_override("separation", 4)
	tap_row.add_child(aimbox)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 16)
	arow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aimbox.add_child(arow)
	b_left = _button(arow, "◀", false)
	b_left.theme_type_variation = "RoundButton"
	b_left.custom_minimum_size = Vector2(122, 122)
	b_left.add_theme_font_size_override("font_size", 34)
	b_right = _button(arow, "▶", false)
	b_right.theme_type_variation = "RoundButton"
	b_right.custom_minimum_size = Vector2(122, 122)
	b_right.add_theme_font_size_override("font_size", 34)
	var al := _small(aimbox, "Viser")
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	al.add_theme_color_override("font_color", DIM)
	tap_pad = Button.new()
	tap_pad.text = "FRAPPER"
	tap_pad.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	tap_pad.focus_mode = Control.FOCUS_NONE
	tap_pad.custom_minimum_size = Vector2(288, 288)
	tap_pad.add_theme_font_size_override("font_size", 38)
	tap_pad.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	tap_pad.theme_type_variation = "TapPad"
	tap_pad.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			meter.tap(Time.get_ticks_usec())) # heure du toucher, lue tout de suite
	tap_row.add_child(tap_pad)
	_skin_tap_pad()
	var lift := Control.new() # marge au-dessus de la barre de gestes
	lift.custom_minimum_size = Vector2(0, 24)
	lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(lift)
	seed_label = _small(box, "")
	seed_label.visible = false


## FRAPPER : le disque doré en relief (image Blender), toujours rond quelle que soit la place du bouton.
func _skin_tap_pad() -> void:
	var up := MenuStyle.ui_tex("disque_or")
	var dn := MenuStyle.ui_tex("disque_or_bas")
	if up == null or dn == null:
		return
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		tap_pad.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var disc := TextureRect.new()
	disc.texture = up
	disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	disc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	disc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	disc.offset_left = -20
	disc.offset_right = 20
	disc.offset_top = -20
	disc.offset_bottom = 12
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.show_behind_parent = true
	tap_pad.add_child(disc)
	tap_pad.button_down.connect(func(): disc.texture = dn)
	tap_pad.button_up.connect(func(): disc.texture = up)
	tap_pad.add_theme_font_override("font", MenuStyle.font("titre"))
	tap_pad.add_theme_font_size_override("font_size", 50)
	tap_pad.add_theme_color_override("font_outline_color", Color("#8a5200"))
	tap_pad.add_theme_constant_override("outline_size", 10)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		tap_pad.add_theme_color_override(c, Color.WHITE)
	tap_pad.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	tap_pad.draw.connect(func(): disc.modulate.a = 0.45 if tap_pad.disabled else 1.0)


## Bâton choisi dans la barre de réglage.
func set_club(code: String, name: String, carry: String) -> void:
	club_code.text = code
	club_name.text = name
	club_carry.text = carry


## Type de coup et effet dans la barre de réglage.
func set_shot_setup(style_name: String, spin: int, side: int) -> void:
	shot_name.text = style_name
	ball_icon.set_values(spin, side)
	ball_caption.text = "Effet ▴" if spin == 0 and side == 0 else SpinBall.short(spin, side)
	ball_caption.add_theme_color_override("font_color", DIM if spin == 0 and side == 0 else ACCENT)


## Coup complet (bâton, type, effet) ou putt (modes de la jauge).
## Portées de la jauge (chips courts). text_for : portée en % -> texte du bouton.
func set_reach_row(shown: bool, sel: int, text_for: Callable) -> void:
	reach_row.visible = shown
	if not shown:
		return
	for r: int in reach_buttons:
		reach_buttons[r].text = text_for.call(r)
		reach_buttons[r].set_pressed_no_signal(r == sel)


func set_note(text: String) -> void:
	note_label.text = text
	note_label.visible = text != ""


func set_speed(k: int) -> void:
	b_fast.text = "▶▶ ×%d" % k
	b_fast.set_pressed_no_signal(k > 1)


func set_full_shot(full: bool) -> void:
	club_row.visible = full
	putt_row.visible = not full
	b_shot.visible = full
	b_ball.visible = full
	_setup_sep.visible = full
	if not full:
		close_sheets()


# ---------------------------------------------------------------- panneaux

func _build_sheets() -> void:
	sheet_layer = Control.new()
	sheet_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet_layer.visible = false
	add_child(sheet_layer)
	# Fond assombri : il prend TOUS les touchers (FRAPPER compris); un toucher dessus ferme le panneau
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.01, 0.03, 0.08, 0.55)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close_sheets())
	sheet_layer.add_child(_backdrop)

	# --- Le sac : tous les bâtons, avec leur distance de vol
	var c := _sheet("club", "Ton sac", "Distance de vol à pleine force, avec le type de coup et l'effet choisis")
	club_grid = GridContainer.new()
	club_grid.columns = 3
	club_grid.add_theme_constant_override("h_separation", 12)
	club_grid.add_theme_constant_override("v_separation", 12)
	c.add_child(club_grid)
	for i in range(1, Clubs.count()):
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.theme_type_variation = "ClubCard"
		b.custom_minimum_size = Vector2(0, 132)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		club_grid.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var tag := _label(v, "", 17, BG)
		tag.name = "Tag"
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var nm := MenuStyle.label(v, Clubs.LIST[i].name, 26, INK, "gras")
		nm.name = "Nom"
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var cy := MenuStyle.title(v, "", 38, ACCENT)
		cy.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		cy.name = "Vol"
		cy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		club_buttons.append(b)
	_sheet_close(c, "Fermer")

	# --- Type de coup : une ligne par type, avec son explication
	var t := _sheet("type", "Type de coup", "Le type change la hauteur de la balle et son roulement")
	var sgroup := ButtonGroup.new()
	for i in Shot.STYLE_NAMES.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_group = sgroup
		b.theme_type_variation = "ClubCard"
		b.custom_minimum_size = Vector2(0, 104)
		c = VBoxContainer.new()
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.offset_left = 28
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_theme_constant_override("separation", 0)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(c)
		var n := _label(c, Shot.STYLE_NAMES[i], 30, INK)
		n.name = "Nom"
		var d := _label(c, Shot.STYLE_DETAILS[i], 22, DIM)
		d.name = "Detail"
		t.add_child(b)
		style_buttons.append(b)
	style_detail = _label(t, "", 22, DIM)
	style_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sheet_close(t, "OK")

	# --- L'effet : la balle en grand; on glisse le point là où le bâton va la frapper
	var e := _sheet("effet", "Effet sur la balle", "Glisse le point rouge sur la balle, ou choisis un effet tout fait")
	var eh := HBoxContainer.new()
	eh.add_theme_constant_override("separation", 26)
	eh.alignment = BoxContainer.ALIGNMENT_CENTER
	e.add_child(eh)
	spin_ball = SpinBall.new()
	spin_ball.custom_minimum_size = Vector2(400, 400)
	spin_ball.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eh.add_child(spin_ball)
	var preview := SpinPreview.new()
	preview.custom_minimum_size = Vector2(380, 440)
	eh.add_child(preview)
	spin_ball.on_values = func(sp: int, sd: int): preview.set_values(sp, sd)
	spin_label = _label(e, "", 32, INK)
	spin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pg := GridContainer.new()
	pg.columns = 3
	pg.add_theme_constant_override("h_separation", 10)
	pg.add_theme_constant_override("v_separation", 10)
	e.add_child(pg)
	for p in SpinBall.PRESETS:
		var b := _button(pg, p[0], true)
		b.theme_type_variation = "ChipButton"
		b.custom_minimum_size.y = 84
		b.add_theme_font_size_override("font_size", 25)
		spin_presets.append(b)
	var help := _label(e, "En bas = rétro (la balle s'arrête) · en haut = coulé (elle roule)\nÀ gauche = draw (courbe à gauche) · à droite = fade", 21, Color(1, 1, 1, 0.7))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet_close(e, "OK")

	# --- Carte de pointage : aller et retour, symboles de score, totaux
	var s := _sheet("pointage", "Carte de pointage", "")
	score_head = MenuStyle.label(s, "", 24, DIM, "demi")
	score_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_grid = GridContainer.new()
	score_grid.columns = 11
	score_grid.add_theme_constant_override("h_separation", 3)
	score_grid.add_theme_constant_override("v_separation", 3)
	s.add_child(score_grid)
	score_totals = HBoxContainer.new()
	score_totals.add_theme_constant_override("separation", 12)
	s.add_child(score_totals)
	score_stats = MenuStyle.label(s, "", 24, DIM, "demi")
	score_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_score_legend(s)
	_sheet_close(s, "Fermer")

	# --- Bilan de la ronde (après le 18e trou)
	var r := _sheet("bilan", "Ronde terminée", "")
	summary_sub = MenuStyle.label(r, "", 26, DIM, "demi")
	summary_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hero := HBoxContainer.new()
	hero.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_theme_constant_override("separation", 30)
	r.add_child(hero)
	var ring := PanelContainer.new()
	ring.custom_minimum_size = Vector2(210, 210)
	ring.add_theme_stylebox_override("panel", MenuStyle.box(Color(0.03, 0.07, 0.17, 1), 105, ACCENT, 8, 0))
	hero.add_child(ring)
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", -14)
	ring.add_child(rv)
	summary_score = MenuStyle.title(rv, "", 96, ACCENT)
	summary_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_strokes = MenuStyle.label(rv, "", 24, INK, "gras")
	summary_strokes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_theme_constant_override("separation", 10)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.add_child(hv)
	summary_record = MenuStyle.chip(hv, "", ACCENT, BG)
	summary_record.add_theme_font_size_override("font_size", 26)
	summary_record.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	summary_bar = HBoxContainer.new()
	summary_bar.add_theme_constant_override("separation", 3)
	summary_bar.custom_minimum_size = Vector2(0, 30)
	hv.add_child(summary_bar)
	summary_legend = HFlowContainer.new()
	summary_legend.add_theme_constant_override("h_separation", 16)
	summary_legend.add_theme_constant_override("v_separation", 4)
	hv.add_child(summary_legend)
	summary_grid = GridContainer.new()
	summary_grid.columns = 2
	summary_grid.add_theme_constant_override("h_separation", 12)
	summary_grid.add_theme_constant_override("v_separation", 12)
	r.add_child(summary_grid)
	summary_card = _button(r, "Voir la carte de pointage", true)
	summary_card.theme_type_variation = "ChipButton"
	summary_card.custom_minimum_size.y = 92
	summary_card.add_theme_font_override("font", MenuStyle.font("demi"))
	summary_card.add_theme_font_size_override("font_size", 30)
	_sheet_close(r, "Nouvelle ronde")


## Un panneau qui monte du bas : rend la colonne où mettre son contenu.
func _sheet(id: String, title: String, sub: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Sheet"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.visible = false
	sheet_layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	var grip := ColorRect.new() # la poignée, comme les panneaux des téléphones
	grip.color = Color(1, 1, 1, 0.3)
	grip.custom_minimum_size = Vector2(90, 8)
	grip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(grip)
	var tl := MenuStyle.title(v, title.to_upper(), 58)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if sub != "":
		var sl := _label(v, sub, 23, DIM)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sheets[id] = p
	return v


func _sheet_close(parent: Control, text: String) -> void:
	var b := _button(parent, text, true)
	b.theme_type_variation = "PrimaryButton"
	b.custom_minimum_size.y = 104
	b.add_theme_font_size_override("font_size", 34)
	b.pressed.connect(close_sheets)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, safe_insets().y)
	parent.add_child(pad)


signal sheet_opened(id: String)


## Ouvre un panneau (« club », « type », « effet », « pointage »). Jamais pendant l'élan.
func open_sheet(id: String) -> void:
	if meter.phase != PowerMeter.Phase.IDLE or trace_overlay.is_active():
		return
	for k in _sheets:
		_sheets[k].visible = k == id
	sheet_layer.visible = true
	var p: Control = _sheets[id]
	p.modulate.a = 0.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	_backdrop.modulate.a = 0.0
	tw.tween_property(_backdrop, "modulate:a", 1.0, 0.18)
	sheet_opened.emit(id)


signal sheet_closed(id: String)


func close_sheets() -> void:
	if sheet_layer == null:
		return
	var was := ""
	for k in _sheets:
		if _sheets[k].visible:
			was = k
	sheet_layer.visible = false
	for k in _sheets:
		_sheets[k].visible = false
	if was != "":
		sheet_closed.emit(was)


## Vrai si un panneau est ouvert : la jauge refuse alors de démarrer (meter.start_blocked).
func sheet_open() -> bool:
	return sheet_layer != null and sheet_layer.visible


## Une case du sac. carry : distance de vol; tag : « CONSEILLÉ » ou vide.
func set_club_card(i: int, carry: String, selected: bool, disabled: bool, tag: String) -> void:
	var b := club_buttons[i]
	b.set_pressed_no_signal(selected)
	b.disabled = disabled
	b.modulate = Color(1, 1, 1, 0.4 if disabled else 1.0)
	(b.find_child("Vol", true, false) as Label).text = "—" if disabled else carry
	# Sur le bouton doré (bâton choisi), texte foncé pour rester lisible
	for lab in b.find_children("*", "Label", true, false):
		if lab.name != "Tag":
			(lab as Label).add_theme_color_override("font_color", BG if selected else (ACCENT if lab.name == "Vol" else INK))
	var tl := b.find_child("Tag", true, false) as Label
	tl.text = tag
	tl.visible = tag != ""
	var sb := StyleBoxFlat.new()
	sb.bg_color = GOOD
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	tl.add_theme_stylebox_override("normal", sb)
	tl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## Une ligne du choix du type de coup.
func set_style_row(i: int, shown: bool, selected: bool, allowed: bool, why: String) -> void:
	var b := style_buttons[i]
	b.visible = shown
	b.set_pressed_no_signal(selected)
	b.disabled = not allowed
	b.modulate = Color(1, 1, 1, 1.0 if allowed else 0.45)
	(b.find_child("Detail", true, false) as Label).text = Shot.STYLE_DETAILS[i] if allowed else why


## La carte de pointage. rows : [{n, par, strokes (-1 = pas joué), putts (-1 = pas joué)}],
## current : trou en cours; stats : ligne des statistiques de la ronde (allées, greens, putts).
## course : nom du parcours (en tête de la carte).
func set_scorecard(rows: Array, current: int, stats := "", course := "") -> void:
	for ch in score_grid.get_children():
		ch.queue_free()
	var total := 0
	var par_played := 0
	var putts := 0
	for half in 2:
		var part := rows.slice(half * 9, half * 9 + 9)
		if part.is_empty():
			break
		var side := "ALLER" if int(part[0].n) <= 9 else "RETOUR"
		var s_par := 0
		var s_str := 0
		var s_putt := 0
		var played := 0
		for r in part:
			s_par += int(r.par)
			if int(r.strokes) >= 0:
				s_str += int(r.strokes)
				played += 1
			if int(r.get("putts", -1)) >= 0:
				s_putt += int(r.putts)
		# Rangée des numéros : bande foncée, trou en cours en doré
		_score_cell("TROU", DIM, Color(0.02, 0.05, 0.13, 1), true)
		for r in part:
			var cur: bool = r.n == current
			_score_cell(str(r.n), BG if cur else INK, ACCENT if cur else Color(0.02, 0.05, 0.13, 1), false, "gras")
		_score_cell(side, DIM, Color(0.02, 0.05, 0.13, 1), true)
		_score_cell("NORM.", DIM, Color(0, 0, 0, 0), true)
		for r in part:
			_score_cell(str(r.par), DIM, Color(0, 0, 0, 0), false)
		_score_cell(str(s_par), DIM, Color(1, 1, 1, 0.05), false, "gras")
		_score_cell("SCORE", DIM, Color(0, 0, 0, 0), true)
		for r in part:
			var sc := ScoreMark.new()
			sc.strokes = int(r.strokes)
			sc.par = int(r.par)
			sc.custom_minimum_size = Vector2(80, 74)
			score_grid.add_child(sc)
			if int(r.strokes) >= 0:
				total += int(r.strokes)
				par_played += int(r.par)
		_score_cell(str(s_str) if played > 0 else "·", INK if played > 0 else Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.05), false, "titre", 36)
		_score_cell("PUTTS", DIM, Color(0, 0, 0, 0), true)
		for r in part:
			var p: int = r.get("putts", -1)
			_score_cell("·" if p < 0 else str(p), Color(1, 1, 1, 0.3) if p < 0 else DIM, Color(0, 0, 0, 0), false)
		_score_cell(str(s_putt) if s_putt > 0 else "·", DIM, Color(1, 1, 1, 0.05), false, "gras")
		putts += s_putt
		if half == 0:
			for i in 11: # petit espace entre l'aller et le retour
				var gap := Control.new()
				gap.custom_minimum_size = Vector2(0, 8)
				score_grid.add_child(gap)
	score_stats.text = stats
	score_stats.visible = stats != ""
	score_head.text = course
	score_head.visible = course != ""
	for ch in score_totals.get_children():
		ch.queue_free()
	var diff := total - par_played
	_total_tile("COUPS", str(total) if par_played > 0 else "—", INK)
	_total_tile("SCORE", MenuStyle.diff_text(diff) if par_played > 0 else "—", MenuStyle.diff_color(diff) if diff != 0 else ACCENT)
	_total_tile("PUTTS", str(putts) if putts > 0 else "—", INK)


func _total_tile(caption: String, value: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", MenuStyle.box(Color(1, 1, 1, 0.06), 22, Color(0, 0, 0, 0), 0, 10))
	score_totals.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -8)
	p.add_child(v)
	var l := MenuStyle.title(v, value, 60, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := MenuStyle.label(v, caption, 20, DIM, "gras")
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Légende des symboles de score, sous la carte.
func _score_legend(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	parent.add_child(row)
	for e in [[-2, "Aigle"], [-1, "Oiselet"], [1, "Boguey"], [2, "Double+"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		row.add_child(h)
		var m := ScoreMark.new()
		m.par = 4
		m.strokes = 4 + int(e[0])
		m.blank = true
		m.custom_minimum_size = Vector2(38, 38)
		m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(m)
		MenuStyle.label(h, e[1], 22, DIM, "demi").vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## Le bilan de la ronde. t : RoundStats.totals(); record : texte du record (vide = rien).
func set_round_summary(course: String, t: Dictionary, record: String) -> void:
	var diff: int = int(t.strokes) - int(t.par)
	summary_score.text = MenuStyle.diff_text(diff)
	summary_strokes.text = "%d COUPS" % int(t.strokes)
	summary_sub.text = "%s · %d trous · normale %d" % [course, int(t.holes), int(t.par)]
	summary_record.text = record
	summary_record.visible = record != ""
	# Répartition des scores : une barre de couleurs et sa légende
	for ch in summary_bar.get_children():
		ch.queue_free()
	for ch in summary_legend.get_children():
		ch.queue_free()
	var parts := [["Aigles", int(t.eagles), MenuStyle.SCORE_COLORS[0]], ["Oiselets", int(t.birdies), MenuStyle.SCORE_COLORS[1]],
		["Normales", int(t.pars), Color(1, 1, 1, 0.75)], ["Bogueys", int(t.bogeys), MenuStyle.SCORE_COLORS[3]],
		["Doubles+", int(t.doubles), Color("#6f8fd8")]]
	for e in parts:
		if e[1] <= 0:
			continue
		var c := Panel.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_stretch_ratio = float(e[1])
		c.add_theme_stylebox_override("panel", MenuStyle.box(e[2], 8, Color(0, 0, 0, 0), 0, 0))
		summary_bar.add_child(c)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		summary_legend.add_child(h)
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(18, 18)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", MenuStyle.box(e[2], 9, Color(0, 0, 0, 0), 0, 0))
		h.add_child(dot)
		MenuStyle.label(h, "%d %s" % [e[1], e[0].to_lower()], 22, INK, "demi")
	for ch in summary_grid.get_children():
		ch.queue_free()
	var cells := []
	if int(t.fairway_holes) > 0:
		cells.append(["ALLÉES TOUCHÉES", "%d/%d" % [t.fairways, t.fairway_holes], "%d %%" % roundi(100.0 * t.fairways / maxf(1.0, t.fairway_holes))])
	cells.append(["GREENS EN RÉGULATION", "%d/%d" % [t.gir, t.holes], "%d %%" % roundi(100.0 * t.gir / maxf(1.0, t.holes))])
	cells.append(["PUTTS", str(t.putts), "%s par trou" % Fmt.comma("%.1f" % (float(t.putts) / maxf(1.0, float(t.holes))))])
	cells.append(["PÉNALITÉS", str(t.penalties), ""])
	for c in cells:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", MenuStyle.box(Color(1, 1, 1, 0.06), 22, Color(0, 0, 0, 0), 0, 18))
		summary_grid.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		p.add_child(v)
		MenuStyle.label(v, c[0], 20, DIM, "gras")
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		MenuStyle.title(h, c[1], 58)
		if c[2] != "":
			var d := MenuStyle.label(h, c[2], 22, DIM, "demi")
			d.size_flags_vertical = Control.SIZE_SHRINK_END
			d.custom_minimum_size.y = 52


func _score_cell(text: String, fg: Color, bgc: Color, head: bool, kind := "demi", size_px := 0) -> void:
	var l := MenuStyle.label(score_grid, text, size_px if size_px > 0 else (19 if head else 28), fg, "gras" if head else kind)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(104 if head else 80, 58)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bgc
	sb.set_corner_radius_all(10)
	l.add_theme_stylebox_override("normal", sb)


## Case de score : le nombre de coups dans le symbole des cartes de pointage (aigle : double cercle,
## oiselet : cercle, boguey : carré, double boguey ou pire : double carré). blank : symbole seul.
class ScoreMark extends Control:
	var strokes := -1
	var par := 4
	var blank := false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.4
		if strokes < 0:
			_text("·", Color(1, 1, 1, 0.3))
			return
		var d := strokes - par
		var w := maxf(2.0, r * 0.12)
		if strokes == 1 or d <= -2:
			draw_circle(c, r, MenuStyle.SCORE_COLORS[0])
			draw_arc(c, r * 0.78, 0, TAU, 32, Color(0.04, 0.08, 0.2, 0.9), w)
		elif d == -1:
			draw_circle(c, r, MenuStyle.SCORE_COLORS[1])
		elif d == 1:
			draw_rect(Rect2(c - Vector2(r, r) * 0.92, Vector2(r, r) * 1.84), MenuStyle.SCORE_COLORS[3])
		elif d >= 2:
			draw_rect(Rect2(c - Vector2(r, r) * 0.95, Vector2(r, r) * 1.9), MenuStyle.SCORE_COLORS[4])
			draw_rect(Rect2(c - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), Color(1, 1, 1, 0.85), false, w)
		if not blank:
			_text(str(strokes), Color.WHITE)

	func _text(t: String, col: Color) -> void:
		var f := MenuStyle.font("titre")
		var fs := int(minf(size.x, size.y) * 0.5)
		var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(f, Vector2((size.x - ts.x) * 0.5, (size.y + f.get_ascent(fs) - f.get_descent(fs)) * 0.5), t,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


# ---------------------------------------------------------------- chaque image

func _process(_delta: float) -> void:
	if fps_label != null and fps_label.visible:
		_fps_frames += 1
		_fps_time += _delta
		_fps_worst = maxf(_fps_worst, _delta)
		var vrid := viewport.get_viewport_rid()
		var g := RenderingServer.viewport_get_measured_render_time_gpu(vrid)
		_fps_gpu = maxf(_fps_gpu, g)
		_fps_gpu_sum += g
		_fps_cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vrid) + RenderingServer.get_frame_setup_time_cpu()
		if _fps_time >= 1.0:
			# (24 déc.) + le pire temps de la carte graphique de la seconde et la résolution de la 3D : on voit dans
			# les vidéos si une baisse vient de la carte graphique ou d'ailleurs
			fps_label.text = "%d FPS · pire %d ms · GPU %d ms · %d %%" % [roundi(_fps_frames / _fps_time), roundi(_fps_worst * 1000.0),
				roundi(_fps_gpu), roundi(100.0 * render_scale() / maxf(native_scale(), 0.01))]
			# (25 déc.) 2e ligne, pour savoir d'où vient une baisse au fil de la partie : moyenne de la carte graphique
			# (si elle monte pour la même vue, le téléphone se bride), processeur, appels de dessin et triangles (si
			# eux montent, quelque chose s'accumule dans le jeu), mémoire vidéo, minutes de jeu depuis le lancement.
			var n := maxf(_fps_frames, 1)
			fps_label.text += "\nmoy. GPU %d ms · CPU %d ms · %d appels · %d k tri. · %d Mo · %d min" % [
				roundi(_fps_gpu_sum / n), roundi(_fps_cpu_sum / n),
				RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(vrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000,
				roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
				Time.get_ticks_msec() / 60000]
			_fps_gpu = 0.0
			_fps_gpu_sum = 0.0
			_fps_cpu_sum = 0.0
			fps_label.add_theme_color_override("font_color", GOOD if _fps_worst < 0.025 else (ACCENT if _fps_worst < 0.05 else WARN))
			_fps_frames = 0
			_fps_time = 0.0
			_fps_worst = 0.0
	_update_coach()
	# La carte de résultat suit le bouton « Coup suivant » (que le jeu montre et cache)
	var show_card := continue_btn.visible
	if show_card != _card_was_visible:
		_card_was_visible = show_card
		result_card.visible = show_card
		if show_card:
			if result_title.text == "":
				result_title.text = msg.text # putt, trou fini : la phrase du jeu
			msg.visible = false
			result_card.modulate.a = 0.0
			create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
				.tween_property(result_card, "modulate:a", 1.0, 0.3)
		else:
			msg.visible = true
			set_result("", "", "")
	if show_card:
		result_title.visible = result_title.text != "" and not _result_tiles.visible
		result_sub.visible = result_sub.text != ""
		result_swing.visible = result_swing.text != "" and not _result_chips.visible
		b_details.visible = impact_inset.has_content
		_update_details_label()


## Le guide pas à pas : ce qu'il faut faire maintenant, selon l'étape de l'élan.
func _update_coach() -> void:
	var step := 0
	var txt := ""
	if trace_overlay.is_active():
		step = 4
		txt = "Trace la ligne d'un seul trait, du point vert au cercle"
	elif meter.phase == PowerMeter.Phase.UP:
		step = 2
		txt = "Touche FRAPPER pour choisir ta force"
	elif meter.phase == PowerMeter.Phase.DOWN:
		step = 3
		txt = "Touche quand le curseur revient sur la ligne jaune"
	elif coach_idle != "" and meter.enabled and not continue_btn.visible:
		step = 1
		txt = coach_idle
	# Pendant l'élan, le guide est toujours là (il remplace le texte de la jauge); avant le coup,
	# seulement si l'aide pas à pas est en marche
	var on := txt != "" and (coach_enabled or step >= 2) and msg.text == ""
	coach.visible = on
	if on:
		coach_step.text = str(step)
		coach_text.text = txt


func _update_details_label() -> void:
	b_details.text = "Masquer" if ImpactInset.details_open and impact_inset.visible else "Analyse"


const LIE_COLORS := [Color("#9fe07a"), Color("#7fd35a"), Color("#3f8f2e"), Color("#5c6b25"),
	Color("#f0dca8"), Color("#a8e68a"), Color("#c8f0b0"), Color("#5aa0ff")]


## Lie avant le coup. ratio : distance obtenue de ce sol / depuis l'allée (NAN = en calcul).
func set_lie(surface: int, ratio: float, slope: String, touchy: bool) -> void:
	lie_badge.visible = surface >= 0
	lie_slope.text = slope # avant le retour : sur le green, l'ancienne pente restait affichée (vidéo du 26 déc.)
	if surface < 0:
		return
	var nm: String = Course.SURFACE_NAMES[surface]
	lie_name.text = nm.left(1).to_upper() + nm.substr(1)
	lie_dot.add_theme_color_override("font_color", LIE_COLORS[surface])
	if is_nan(ratio):
		lie_effect.text = "…"
		lie_effect.add_theme_color_override("font_color", DIM)
	elif ratio > 0.985:
		lie_effect.text = "aucune pénalité"
		lie_effect.add_theme_color_override("font_color", GOOD)
	else:
		var pct := roundi((1.0 - ratio) * 100.0)
		lie_effect.text = "−%d %% de distance" % pct
		lie_effect.add_theme_color_override("font_color", ACCENT if pct < 15 else WARN)
	if touchy and not is_nan(ratio):
		lie_effect.text += " · frappe délicate"


## Écran de chargement (nouveau parcours, trou suivant) : par-dessus tout, il bloque les touchers.
var _loading: Control
var _loading_title: Label
var _loading_sub: Label
var _loading_img: Panel
var _loading_hole: Label
var _loading_bar: Panel
var _loading_tw: Tween


## Écran de chargement d'un trou : le logo, le plan illustré du trou, son numéro, sa normale et sa
## longueur, et une barre qui défile. hole : {n, par, yards} (vide : sans plan du trou).
func show_loading(title: String, sub: String, hole := {}) -> void:
	if _loading == null:
		_loading = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = MenuStyle.NIGHT
		_loading.add_theme_stylebox_override("panel", sb)
		_loading.mouse_filter = Control.MOUSE_FILTER_STOP
		_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_loading.z_index = 100
		add_child(_loading)
		var m := MarginContainer.new()
		for side in ["left", "right"]:
			m.add_theme_constant_override("margin_" + side, 60)
		m.add_theme_constant_override("margin_top", 120)
		m.add_theme_constant_override("margin_bottom", 140)
		_loading.add_child(m)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 18)
		m.add_child(v)
		var logo := HBoxContainer.new()
		logo.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(logo)
		MenuStyle.title(logo, "GOLF", 110)
		MenuStyle.title(logo, "PRO", 110, ACCENT)
		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sp)
		_loading_img = MenuStyle.rounded_image(null, null, Vector2(420, 700), 34)
		_loading_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(_loading_img)
		_loading_hole = MenuStyle.title(v, "", 110)
		_loading_hole.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loading_title = MenuStyle.label(v, "", 34, ACCENT, "gras")
		_loading_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var sp2 := Control.new()
		sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sp2)
		# Barre qui défile (la durée du chargement n'est pas connue)
		var track := Panel.new()
		track.custom_minimum_size = Vector2(520, 12)
		track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		track.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		track.add_theme_stylebox_override("panel", MenuStyle.box(Color(1, 1, 1, 0.12), 6))
		v.add_child(track)
		_loading_bar = Panel.new()
		_loading_bar.size = Vector2(170, 12)
		_loading_bar.add_theme_stylebox_override("panel", MenuStyle.box(ACCENT, 6))
		track.add_child(_loading_bar)
		_loading_sub = MenuStyle.label(v, "", 28, DIM, "demi")
		_loading_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Landscape.fit_loading(_loading.get_child(0), _loading_img)
	var n := int(hole.get("n", 0))
	var tex := MenuStyle.hole_plan(n) if n > 0 else null
	(_loading_img.get_node("Image") as TextureRect).texture = tex
	_loading_img.visible = tex != null
	_loading_hole.text = "TROU %d" % n if n > 0 else ""
	_loading_hole.visible = n > 0
	_loading_title.text = title.to_upper() if n <= 0 else "%s · NORMALE %d · %d V" % [title.to_upper(), int(hole.get("par", 4)), int(hole.get("yards", 0))]
	_loading_sub.text = sub if n <= 0 else "Chargement du terrain…"
	_loading.modulate.a = 1.0
	_loading.visible = true
	move_child(_loading, get_child_count() - 1)
	if _loading_tw != null:
		_loading_tw.kill()
	_loading_tw = create_tween().set_loops()
	_loading_tw.tween_property(_loading_bar, "position:x", 520.0, 0.9).from(-170.0)


func hide_loading() -> void:
	if _loading == null or not _loading.visible:
		return
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func():
		_loading.visible = false
		if _loading_tw != null:
			_loading_tw.kill())


## Résultat du coup pour la carte (vide = rien).
func set_result(title: String, sub: String, swing: String) -> void:
	result_title.text = title
	result_sub.text = sub
	result_swing.text = swing
	# Coup normal (« 152 v de vol · 168 v au total ») : en tuiles, comme les jeux de golf récents
	for ch in _result_tiles.get_children():
		ch.queue_free()
	for ch in _result_chips.get_children():
		ch.queue_free()
	var parts := title.split(" · ")
	var parsed := parts.size() == 2 and parts[0].ends_with(" de vol") and parts[1].ends_with(" au total")
	_result_tiles.visible = parsed
	_result_chips.visible = parsed
	result_title.visible = not parsed
	result_swing.visible = not parsed
	if not parsed:
		return
	_result_tile("VOL", parts[0].trim_suffix(" de vol"), INK)
	_result_tile("TOTAL", parts[1].trim_suffix(" au total"), ACCENT)
	var sp := sub.split(" · reste ")
	if sp.size() == 2:
		_result_tile("RESTE", sp[1], INK)
		result_sub.text = sp[0]
	for bit in swing.split(" · "):
		var t := bit.strip_edges()
		if t == "":
			continue
		var col := Color(1, 1, 1, 0.14)
		var fg := INK
		var ms_err := t.contains(" ms trop") and int(t.get_slice(" ", 0)) <= PowerMeter.PERFECT_MS
		if t == "parfait" or ms_err or t.ends_with("square") or t.ends_with("excellent") or t.ends_with("parfait"):
			col = Color("#2fbf55")
		elif t.contains("trop tôt") or t.contains("trop tard") or t.contains("ouverte") or t.contains("fermée") or t.contains("raté"):
			col = Color("#e8743b")
		_result_chips.add_child(MenuStyle.chip(null, t, col, fg))


## Tuile de résultat : petite légende et grand chiffre.
func _result_tile(caption: String, value: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", MenuStyle.box(Color(1, 1, 1, 0.07), 22, Color(1, 1, 1, 0.08), 2, 10))
	_result_tiles.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -8)
	p.add_child(v)
	var c := MenuStyle.label(v, caption, 20, DIM, "gras")
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var l := MenuStyle.title(v, value, 56, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Les panneaux, par nom (disposition horizontale : landscape.gd).
func sheets() -> Dictionary:
	return _sheets


func controls_shown() -> bool:
	return _controls_shown


## Range les commandes du bas (en fondu) pendant le vol et le bilan, et les ramène ensuite.
func show_controls(on: bool) -> void:
	if on == _controls_shown:
		return
	_controls_shown = on
	if _controls_tw != null:
		_controls_tw.kill()
	_controls_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if on:
		controls.visible = true
		_controls_tw.tween_property(controls, "modulate:a", 1.0, 0.25)
		_controls_tw.tween_property(shade_bottom, "modulate:a", 1.0, 0.25)
	else:
		close_sheets()
		_controls_tw.tween_property(controls, "modulate:a", 0.0, 0.3)
		_controls_tw.tween_property(shade_bottom, "modulate:a", 0.35, 0.3)
		_controls_tw.chain().tween_callback(func(): controls.visible = false)


## Bande en dégradé (haut ou bas de l'écran) : rend le texte lisible sans cacher le terrain.
func _gradient_strip(at_top: bool) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.05, 0.12, 0.62), Color(0.02, 0.05, 0.12, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 128
	gt.fill_from = Vector2(0, 0) if at_top else Vector2(0, 1)
	gt.fill_to = Vector2(0, 1) if at_top else Vector2(0, 0)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at_top:
		tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		tr.offset_bottom = 300
	else:
		tr.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		tr.offset_top = -760
	return tr


func _outline(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 9)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.12, 0.85))


## Netteté de la 3D. L'interface est dessinée en unités de 1080 de large; sur un téléphone plus
## défini (1440 px et plus), la 3D était rendue en 1080 puis agrandie, donc floue. On rend
## maintenant la 3D en vrais pixels de l'écran : le conteneur est agrandi de k puis réduit de 1/k,
## ce qui donne une image 3D à la résolution de l'écran, sans agrandissement.
## Qualité : 0 = auto (pleine résolution jusqu'à environ 3,7 millions de pixels, un peu moins
## au-delà pour garder la fluidité), 1 = maximale (toujours pleine résolution), 2 = économie.
var render_quality := 0 ## par défaut : Équilibrée (MSAA 2x, 80 %), choix du 24 déc. (marge pour la majorité des téléphones), 80 % le 25 déc. (téléphone chaud : 19 à 22 ms par image à 90 %)
const QUALITY_NAMES := ["Équilibrée", "Haute", "Économie"]


## Pixels de l'écran par unité d'interface (1 = la 3D à la résolution exacte de l'écran).
func native_scale() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	var vis := get_viewport().get_visible_rect().size
	if vis.x <= 0.0 or win.x <= 0.0:
		return 1.0
	return win.x / vis.x


func render_scale() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	var native := native_scale()
	var q := 1.0
	# Équilibrée : pleine résolution jusqu'à ~2,6 millions de pixels (1080×2340 inclus), anticrénelage 2x.
	# (Une résolution réduite rendait l'image floue; le vrai coût était les ombres des arbres.)
	match render_quality:
		0: q = minf(1.0, sqrt(2.6e6 / maxf(win.x * win.y, 1.0)))
		2: q = minf(1.0, sqrt(1.4e6 / maxf(win.x * win.y, 1.0)))
	# Équilibrée : 3D à 80 % ; Haute : pleine résolution (banc d'essai 2 : 60 images/s tenues) (quasi invisible sur un écran dense, donne de la marge pour
	# tenir 60 images/s régulières), puis l'ajustement automatique si des images arrivent en retard.
	if render_quality == 0:
		q *= BASE_Q
	return maxf(native * q * dyn_scale, 0.35)


## Résolution de la 3D ajustée en jeu (1 = normale) : baissée par pas de 5 % quand des images
## arrivent en retard, remontée quand tout est fluide. Jamais sous 75 %.
const BASE_Q := 0.8
## (24 déc.) Plus de baisse de résolution en cours de partie : chaque changement réalloue les images de la 3D
## et coûtait un à-coup de 100 à 150 ms (vidéo du 24 déc. 15 h 31) ; depuis le sol précalculé, la marge suffit.
const DYN_MIN := 1.0
const DYN_STEP := 0.05
var dyn_scale := 1.0


func lower_dyn_scale() -> bool:
	if dyn_scale <= DYN_MIN + 0.001:
		return false
	dyn_scale = maxf(dyn_scale - DYN_STEP, DYN_MIN)
	apply_render_scale()
	return true


func raise_dyn_scale() -> bool:
	if dyn_scale >= 0.999:
		return false
	dyn_scale = minf(dyn_scale + DYN_STEP, 1.0)
	apply_render_scale()
	return true


func apply_render_scale() -> void:
	if view_container == null:
		return
	var k := render_scale()
	view_container.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view_container.position = Vector2.ZERO
	view_container.scale = Vector2.ONE / k
	view_container.size = size * k
	# Anticrénelage : 4x en Haute seulement (il coûte cher avec les feuillages découpés)
	viewport.msaa_3d = [Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_DISABLED][render_quality]


func show_banner(title: String, sub: String) -> void:
	banner_title.text = title
	banner_sub.text = sub
	banner.visible = true
	banner.modulate.a = 0.0
	banner.pivot_offset = banner.size * 0.5
	banner.scale = Vector2.ONE * 0.85
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(banner, "modulate:a", 1.0, 0.35)
	tw.tween_property(banner, "scale", Vector2.ONE, 0.45)


func hide_banner() -> void:
	if banner != null:
		banner.visible = false


func safe_insets() -> Vector2:
	# Zone sûre de l'écran (encoche, barre de gestes), convertie en unités de l'interface
	var win := DisplayServer.window_get_size()
	var safe_px := DisplayServer.get_display_safe_area()
	if win.y <= 0 or safe_px.size.y <= 0 or OS.has_feature("pc"):
		return Vector2.ZERO
	var k := get_viewport().get_visible_rect().size.y / float(win.y)
	return Vector2(safe_px.position.y * k, maxf(0.0, win.y - safe_px.end.y) * k)


func set_legend(style: String) -> void:
	for c in legend.get_children():
		c.queue_free()
	if style != "colors":
		return
	_small(legend, "Bas")
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	grad.colors = PackedColorArray([Color8(42, 91, 215), Color8(31, 181, 201), Color8(60, 196, 90),
		Color8(242, 210, 48), Color8(242, 138, 46), Color8(224, 57, 62)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 160
	gt.height = 14
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	tr.custom_minimum_size = Vector2(160, 14)
	legend.add_child(tr)
	_small(legend, "Haut · 1 teinte = 1 po")


func _label(parent: Control, text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _small(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#e6efff"))
	l.add_theme_font_size_override("font_size", 22)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline(l)
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, expand: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 64
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b


func _box(color: Color, border: Color, radius: int, bw := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


## Une variante de bouton : normal, appuyé, choisi (toggle) et désactivé.
func _variation(t: Theme, name: String, normal: StyleBox, down: StyleBox, fg := INK, on: StyleBox = null, on_fg := INK) -> void:
	if name != "Button":
		t.set_type_variation(name, "Button")
	for st in ["normal", "hover", "disabled"]:
		t.set_stylebox(st, name, normal)
	t.set_stylebox("pressed", name, on if on != null else down)
	t.set_stylebox("hover_pressed", name, on if on != null else down)
	t.set_stylebox("focus", name, StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_disabled_color"]:
		t.set_color(c, name, fg)
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, name, on_fg if on != null else fg)


func _make_theme() -> Theme:
	var t := _make_flat_theme()
	_apply_skins(t)
	return t


## Habillages en relief (rendus dans Blender, assets/ui/) par-dessus le thème de base.
func _apply_skins(t: Theme) -> void:
	var sk := func(shape: String, color: String, down := false, alpha := 1.0) -> StyleBox:
		return MenuStyle.skin(shape, color, down, alpha)
	if sk.call("bouton_p", "verre") == null:
		return # images absentes : on garde le thème plat
	var glass: StyleBox = sk.call("bouton_p", "verre", false, 0.92)
	var glass_dn: StyleBox = sk.call("bouton_p", "verre", true, 0.95)
	_variation(t, "Button", glass, glass_dn)
	_variation(t, "ChipButton", glass, glass_dn)
	var rnd: StyleBox = sk.call("rond", "verre", false, 0.92)
	var rnd_dn: StyleBox = sk.call("rond", "verre", true, 0.95)
	for x in [rnd, rnd_dn]:
		x.content_margin_left = 4
		x.content_margin_right = 4
	_variation(t, "RoundButton", rnd, rnd_dn)
	var hole: StyleBox = MenuStyle.panel_box(10, 0.9)
	hole.content_margin_left = 22
	hole.content_margin_right = 18
	var hole_dn: StyleBox = MenuStyle.panel_box(10, 0.9, "clair")
	hole_dn.content_margin_left = 22
	hole_dn.content_margin_right = 18
	_variation(t, "HoleCard", hole, hole_dn)
	var on: StyleBox = sk.call("bouton_p", "or")
	_variation(t, "ModeButton", glass, glass_dn, INK, on, BG)
	var card: StyleBox = sk.call("bouton_p", "verre", false, 0.95)
	var card_on: StyleBox = sk.call("bouton_p", "or")
	for x in [card, card_on]:
		x.content_margin_top = 8
		x.content_margin_bottom = 14
	_variation(t, "ClubCard", card, card_on, INK, card_on, BG)
	_variation(t, "PrimaryButton", sk.call("bouton_p", "or"), sk.call("bouton_p", "or", true), BG)
	_variation(t, "NextButton", sk.call("bouton_p", "vert"), sk.call("bouton_p", "vert", true))
	var pad: StyleBox = sk.call("disque", "or")
	var pad_dn: StyleBox = sk.call("disque", "or", true)
	_variation(t, "TapPad", pad, pad_dn, BG)
	var pad_off: StyleBox = sk.call("disque", "or", false, 0.4)
	t.set_stylebox("disabled", "TapPad", pad_off)
	# Panneaux en relief, un peu transparents au-dessus du parcours
	var panel: StyleBox = MenuStyle.panel_box(14, 0.9)
	panel.content_margin_left = 18
	panel.content_margin_right = 18
	t.set_stylebox("panel", "PanelContainer", panel)
	var bar: StyleBox = MenuStyle.panel_box(6, 0.9)
	bar.content_margin_left = 8
	bar.content_margin_right = 8
	bar.content_margin_bottom = 10
	t.set_stylebox("panel", "SetupBar", bar)
	var sheet: StyleBox = MenuStyle.panel_box(24, 0.98)
	sheet.content_margin_left = 30
	sheet.content_margin_right = 30
	sheet.content_margin_top = 16
	sheet.expand_margin_bottom = 60 # coins du bas sous le bord de l'écran
	t.set_stylebox("panel", "Sheet", sheet)
	var lbox: StyleBox = MenuStyle.panel_box(8, 0.82)
	lbox.content_margin_left = 20
	lbox.content_margin_right = 20
	t.set_stylebox("panel", "LieBadge", lbox)
	var rc: StyleBox = MenuStyle.panel_box(22, 0.92)
	rc.content_margin_left = 26
	rc.content_margin_right = 26
	t.set_stylebox("panel", "ResultCard", rc)
	var bn: StyleBox = MenuStyle.panel_box(18, 0.94, "clair")
	bn.content_margin_left = 50
	bn.content_margin_right = 50
	t.set_stylebox("panel", "Banner", bn)


func _make_flat_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	t.set_color("font_color", "Label", INK)
	var glass := _box(PANEL, Color(1, 1, 1, 0.2), 30)
	glass.shadow_color = Color(0, 0, 0, 0.25)
	glass.shadow_size = 6
	glass.shadow_offset = Vector2(0, 3)
	var glass_down := _box(Color(0.12, 0.22, 0.42, 0.88), Color(1, 1, 1, 0.45), 30)
	_variation(t, "Button", glass, glass_down)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	# Pastilles et boutons ronds en verre sombre
	_variation(t, "ChipButton", glass, glass_down)
	var round := glass.duplicate()
	round.set_corner_radius_all(999)
	round.content_margin_left = 4
	round.content_margin_right = 4
	var round_down := glass_down.duplicate()
	round_down.set_corner_radius_all(999)
	_variation(t, "RoundButton", round, round_down)
	# Bouton plat (dans la barre de réglage) : invisible, un léger halo quand on appuie
	var flat := StyleBoxEmpty.new()
	var flat_down := _box(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), 22, 0)
	_variation(t, "FlatButton", flat, flat_down)
	# Carte du trou : verre, liseré doré à gauche
	var hole := _box(PANEL, Color(1, 1, 1, 0.2), 30)
	hole.border_width_left = 6
	hole.border_color = Color(ACCENT, 0.9)
	hole.shadow_color = Color(0, 0, 0, 0.25)
	hole.shadow_size = 6
	var hole_down := hole.duplicate()
	hole_down.bg_color = Color(0.12, 0.22, 0.42, 0.88)
	_variation(t, "HoleCard", hole, hole_down)
	# Choix (modes de putt, chipper) : le choix actif en doré
	var on := _box(ACCENT, Color.WHITE, 30)
	_variation(t, "ModeButton", glass, glass_down, INK, on, BG)
	# Cases du sac et types de coup : le choix actif en doré, le reste en verre
	var card := _box(Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.16), 24)
	var card_on := _box(Color(ACCENT, 0.22), ACCENT, 24, 4)
	_variation(t, "ClubCard", card, card_on, INK, card_on, INK)
	# Bouton principal (OK, Fermer) : doré
	var prim := _box(ACCENT, Color.WHITE, 34)
	var prim_down := _box(ACCENT.darkened(0.15), Color.WHITE, 34)
	_variation(t, "PrimaryButton", prim, prim_down, BG)
	# Coup suivant : vert, bien visible
	var nb := _box(Color("#2fa35a"), Color.WHITE, 40, 4)
	nb.shadow_color = Color(0, 0, 0, 0.4)
	nb.shadow_size = 10
	nb.shadow_offset = Vector2(0, 6)
	var nbd := nb.duplicate()
	nbd.bg_color = Color("#23824a")
	_variation(t, "NextButton", nb, nbd)
	# FRAPPER : un disque doré, plus clair quand on appuie
	var pad := _box(Color(1.0, 0.79, 0.21, 0.94), Color(1, 1, 1, 0.95), 999, 6)
	pad.shadow_color = Color(0, 0, 0, 0.4)
	pad.shadow_size = 16
	pad.shadow_offset = Vector2(0, 8)
	var pad_down := _box(Color(1.0, 0.9, 0.55, 0.98), Color.WHITE, 999, 9)
	_variation(t, "TapPad", pad, pad_down, BG)
	var pad_off := pad.duplicate()
	pad_off.bg_color = Color(1, 1, 1, 0.25)
	t.set_stylebox("disabled", "TapPad", pad_off)
	t.set_color("font_disabled_color", "TapPad", Color(BG, 0.5))
	# Panneaux
	var panel := _box(Color(0.03, 0.07, 0.16, 0.86), Color(1, 1, 1, 0.18), 36)
	panel.content_margin_left = 18
	panel.content_margin_right = 18
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_type_variation("SetupBar", "PanelContainer")
	var bar := _box(PANEL, Color(1, 1, 1, 0.2), 34)
	bar.content_margin_left = 6
	bar.content_margin_right = 6
	bar.content_margin_top = 4
	bar.content_margin_bottom = 4
	bar.shadow_color = Color(0, 0, 0, 0.25)
	bar.shadow_size = 6
	bar.shadow_offset = Vector2(0, 3)
	t.set_stylebox("panel", "SetupBar", bar)
	t.set_type_variation("Sheet", "PanelContainer")
	var sheet := _box(Color("#0e1e40"), Color(1, 1, 1, 0.16), 44)
	sheet.corner_radius_bottom_left = 0
	sheet.corner_radius_bottom_right = 0
	sheet.content_margin_left = 30
	sheet.content_margin_right = 30
	sheet.content_margin_top = 16
	sheet.content_margin_bottom = 24
	sheet.shadow_color = Color(0, 0, 0, 0.45)
	sheet.shadow_size = 24
	t.set_stylebox("panel", "Sheet", sheet)
	t.set_type_variation("LieBadge", "PanelContainer")
	var lbox := _box(Color(0.03, 0.07, 0.16, 0.66), Color(1, 1, 1, 0.14), 22)
	lbox.content_margin_left = 20
	lbox.content_margin_right = 20
	lbox.content_margin_top = 8
	lbox.content_margin_bottom = 8
	t.set_stylebox("panel", "LieBadge", lbox)
	t.set_type_variation("Coach", "PanelContainer")
	var cbox := _box(Color(0.03, 0.07, 0.16, 0.85), Color(ACCENT, 0.7), 34)
	cbox.content_margin_left = 10
	cbox.content_margin_right = 26
	cbox.content_margin_top = 8
	cbox.content_margin_bottom = 8
	t.set_stylebox("panel", "Coach", cbox)
	t.set_type_variation("ResultCard", "PanelContainer")
	var rc := _box(Color(0.03, 0.07, 0.16, 0.86), Color(1, 1, 1, 0.18), 34)
	rc.content_margin_left = 26
	rc.content_margin_right = 26
	rc.content_margin_top = 22
	rc.content_margin_bottom = 22
	rc.shadow_color = Color(0, 0, 0, 0.35)
	rc.shadow_size = 12
	rc.shadow_offset = Vector2(0, 6)
	t.set_stylebox("panel", "ResultCard", rc)
	t.set_type_variation("Banner", "PanelContainer")
	var bn := _box(Color(0.03, 0.07, 0.16, 0.88), Color(ACCENT, 0.85), 40, 3)
	bn.content_margin_left = 50
	bn.content_margin_right = 50
	bn.content_margin_top = 18
	bn.content_margin_bottom = 18
	t.set_stylebox("panel", "Banner", bn)
	t.set_constant("separation", "HBoxContainer", 10)
	return t
