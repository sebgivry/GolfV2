class_name GameUI
extends Control
## L'interface en jeu de GolfPro (refaite le 28 déc. 2026). Le terrain d'abord : chaque information n'est écrite qu'une
## fois, dans une surface sombre et légère, et le bas de l'écran tient en trois rangées :
##   - en haut, une seule bande : pause, le trou (numéro, coup, score, distance; toucher = carte de pointage), le vent.
##     Dessous, la mini-carte : la toucher ouvre la vue du dessus;
##   - en bas : la jauge, le sol sous la balle, puis le bâton, la visée, le type de coup et l'effet à gauche de FRAPPER.
##     La jauge reste assez haut pour que le pouce posé sur FRAPPER ne la cache pas (vidéo du 26 déc.);
##   - pendant l'élan, les réglages s'effacent à demi : on ne regarde plus que la jauge;
##   - les réglages s'ouvrent dans des panneaux qui montent du bas, sur un fond assombri : tant qu'un
##     panneau est ouvert, aucun toucher n'atteint FRAPPER (on ne peut pas lancer un coup par mégarde);
##   - un guide pas à pas (pastille sous la jauge) dit quoi faire à chaque étape.
## La façon de jouer ne change pas (3 touches sur FRAPPER puis le tracé) : seule la présentation change.
## Ce fichier construit les boutons et les textes; la logique est dans main.gd, le style dans menu_style.gd.

const BG := MenuStyle.NAVY ## texte sur fond doré
const PANEL := MenuStyle.HUD_BG
const INK := MenuStyle.INK
const DIM := MenuStyle.DIM
const ACCENT := MenuStyle.GOLD ## choix actif
const GOOD := Color("#8fe388")
const WARN := Color("#ff9a6b")
const TOP_H := 124.0 ## hauteur de la bande du haut

var hud: Control ## toutes les commandes du jeu (cachées quand le menu est ouvert)
var viewport: SubViewport
var aim_marks: AimMarks ## flèche du point visé et drapeau lointain, par-dessus la 3D
var view_container: SubViewportContainer
var msg: Label ## message du jeu (court), au-dessus des commandes
var coach: PanelContainer ## guide pas à pas (pastille numérotée)
var coach_slot: CenterContainer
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
var hole_badge: Label ## numéro du trou
var hole_title: Label
var hole_score: Label ## score de la ronde (−2, Pair, +3)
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
var lie_dot: Panel
var lie_name: Label
var lie_effect: Label
var lie_slope: Label
var info_card: PanelContainer ## sol sous la balle, pénalité et pente
var setup_bar: VBoxContainer ## bâton (ou portée du putt), puis visée | type de coup | effet
var aim_tile: Control ## ◀ visée ▶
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

# --- Écran partagé (verticale) : la 3D en haut, les commandes sur un panneau opaque en bas. La 3D n'est vraiment
# calculée que dans sa moitié : c'est ce qui allège la carte graphique (un panneau posé par-dessus ne changerait rien).
static var split_on := false ## l'écran est partagé en ce moment (lu par les caméras)
var split_wanted := true ## réglage « Écran de jeu »
var panel_bg: Panel
var deck: MarginContainer ## contenu du bas : commandes, tracé, vol en direct ou résultat
var shot_panel: ShotPanel
var after_col: VBoxContainer ## vol en direct, puis la carte de résultat en dessous
var result_rows := [] ## vol, total, reste : pour shot_panel
var strip: MiniMap ## carte du trou couchée dans le panneau, entre la jauge et les réglages
var green_map: GreenMap ## carte des pentes du green en couleurs, au putting
var view_col: VBoxContainer
var view_row: HBoxContainer ## au putting, à la place de la carte : les vues du green, sous le pouce
var map_screen: MapScreen ## la carte plein écran
var _coach_over: CenterContainer ## écran partagé : le guide est au bas de la vue 3D
var _full := true
var _tile_h := TILE_H
signal map_tapped ## on a touché la carte : l'ouvrir en grand
const PANEL_SHARE := 0.42 ## part de la hauteur pour le panneau
const PANEL_MIN := 880.0 ## place qu'il faut aux commandes (écrans courts)
const PANEL_COL := Color("#17302d")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = MenuStyle.NIGHT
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

	panel_bg = Panel.new()
	panel_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel_bg.mouse_filter = Control.MOUSE_FILTER_STOP # un doigt à côté d'un bouton ne tourne pas la visée
	var pb := StyleBoxFlat.new()
	pb.bg_color = PANEL_COL
	pb.border_width_top = 3
	pb.border_color = Color(1, 1, 1, 0.16)
	panel_bg.add_theme_stylebox_override("panel", pb)
	add_child(panel_bg)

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
	deck = MarginContainer.new()
	deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m in ["left", "right", "top", "bottom"]:
		deck.add_theme_constant_override("margin_" + m, 0)
	col.add_child(deck)
	_build_bottom(deck)
	shot_panel = ShotPanel.new()
	after_col = VBoxContainer.new()
	after_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	after_col.add_theme_constant_override("separation", 18)
	deck.add_child(after_col)
	after_col.add_child(shot_panel)
	_coach_over = CenterContainer.new()
	_coach_over.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_coach_over.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_coach_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_coach_over)
	map_screen = MapScreen.new()
	add_child(map_screen)
	_build_sheets()
	resized.connect(refresh_split)
	refresh_split()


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
	b_menu = _button(row, "", false)
	b_menu.theme_type_variation = "HoleCard"
	b_menu.custom_minimum_size = Vector2(100, TOP_H)
	MenuStyle.button_icon(b_menu, "pause", 46)
	# Le trou : numéro, normale, coup et score; à droite la distance au drapeau
	b_hole = Button.new()
	b_hole.focus_mode = Control.FOCUS_NONE
	b_hole.theme_type_variation = "HoleCard"
	b_hole.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hole.custom_minimum_size = Vector2(0, TOP_H)
	row.add_child(b_hole)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 20
	hb.offset_right = -26
	hb.add_theme_constant_override("separation", 18)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hole.add_child(hb)
	hole_badge = MenuStyle.label(hb, "", 58, BG, "titre")
	hole_badge.custom_minimum_size = Vector2(84, 84)
	hole_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hole_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hole_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hole_badge.add_theme_stylebox_override("normal", MenuStyle.box(ACCENT, 24, Color(0, 0, 0, 0), 0, 0))
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 2)
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(hv)
	hole_title = MenuStyle.label(hv, "", 28, INK, "gras")
	var hs := HBoxContainer.new()
	hs.add_theme_constant_override("separation", 12)
	hs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(hs)
	hole_sub = MenuStyle.label(hs, "", 26, DIM, "demi")
	hole_score = MenuStyle.chip(hs, "", Color(1, 1, 1, 0.14))
	var dv := VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(dv)
	dist_big = MenuStyle.label(dv, "–", 72, INK, "titre")
	dv.add_theme_constant_override("separation", -12)
	dist_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dist_sub = MenuStyle.label(dv, "", 24, DIM, "demi")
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
	note_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var nb := MenuStyle.skin("bouton_p", "hud")
	note_label.add_theme_stylebox_override("normal", nb)
	note_label.visible = false
	legend = HBoxContainer.new()
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(legend)
	minimap = MiniMap.new()
	minimap.custom_minimum_size = Vector2(190, 330)
	minimap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(minimap)
	# La mini-carte ouvre la carte plein écran; le bouton « Vue du dessus » ne sert qu'au putting
	minimap.tapped.connect(func(): map_tapped.emit())
	minimap.visible = false
	# À droite : le vent (ou la vitesse du green au putting)
	var wv := VBoxContainer.new()
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_theme_constant_override("separation", 0)
	top.add_child(wv)
	wind_dial = WindDial.new()
	wind_dial.custom_minimum_size = Vector2(172, TOP_H)
	wv.add_child(wind_dial)
	green_speed = MenuStyle.label(wv, "", 24, INK, "gras")
	green_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	green_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	green_speed.custom_minimum_size = Vector2(172, TOP_H)
	green_speed.add_theme_stylebox_override("normal", MenuStyle.skin("bouton", "hud"))
	green_speed.visible = false
	b_high = _button(wv, "Vue haute", false)
	b_high.theme_type_variation = "ChipButton"
	b_high.custom_minimum_size = Vector2(172, 88)
	b_high.add_theme_font_size_override("font_size", 25)
	b_high.visible = false
	b_fast = _button(wv, "Vitesse ×1", false)
	b_fast.toggle_mode = true
	b_fast.theme_type_variation = "ModeButton"
	b_fast.custom_minimum_size = Vector2(172, 88)
	b_fast.add_theme_font_size_override("font_size", 27)
	b_fast.visible = false
	wv.add_theme_constant_override("separation", 10)


## Carte du trou. title : « TROU 3 · NORMALE 4 »; sub : « Coup 2 · Score +1 ».
func set_hole_info(title: String, sub: String) -> void:
	var parts := title.split(" · ")
	var numbered := parts.size() == 2 and parts[0].begins_with("TROU ")
	hole_badge.visible = numbered
	hole_badge.text = parts[0].trim_prefix("TROU ")
	hole_title.text = parts[1].capitalize() if numbered else title.capitalize()
	var bits := sub.split(" · Score ")
	hole_sub.text = bits[0]
	hole_score.visible = bits.size() == 2
	if hole_score.visible:
		var under := bits[1].begins_with("-")
		hole_score.text = bits[1].replace("-", "−")
		hole_score.add_theme_color_override("font_color", MenuStyle.diff_color(-1 if under else (1 if bits[1].begins_with("+") else 0)))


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
	b_details.theme_type_variation = "SheetButton"
	b_details.custom_minimum_size = Vector2(240, 116)
	b_details.add_theme_font_size_override("font_size", 28)
	b_details.pressed.connect(func():
		ImpactInset.details_open = not ImpactInset.details_open
		impact_inset.visible = impact_inset.has_content and ImpactInset.details_open
		_update_details_label())
	continue_btn = Button.new()
	continue_btn.text = "Coup suivant"
	continue_btn.focus_mode = Control.FOCUS_NONE
	continue_btn.visible = false
	continue_btn.theme_type_variation = "NextButton"
	continue_btn.add_theme_font_override("font", MenuStyle.font("titre"))
	continue_btn.add_theme_font_size_override("font_size", 48)
	continue_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	continue_btn.custom_minimum_size = Vector2(420, 116)
	MenuStyle.press_scale(continue_btn)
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
	banner_title = MenuStyle.title(bb, "", 104, ACCENT)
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

func _build_bottom(col: Container) -> void:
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
	# Sa place, entre la jauge et les boutons, reste prise même sans lui : la jauge ne bouge jamais, et elle reste
	# au-dessus du pouce posé sur FRAPPER
	coach_slot = CenterContainer.new()
	coach_slot.custom_minimum_size = Vector2(0, 62)
	coach_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(coach_slot)
	coach_slot.add_child(coach)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 14)
	coach.add_child(ch)
	coach_step = _label(ch, "1", 26, BG)
	coach_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coach_step.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coach_step.custom_minimum_size = Vector2(46, 46)
	var dot := StyleBoxFlat.new()
	dot.bg_color = ACCENT
	dot.set_corner_radius_all(22)
	coach_step.add_theme_stylebox_override("normal", dot)
	coach_text = _label(ch, "", 25, INK)
	coach_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Le sol sous la balle : sa pénalité et la pente, sur une ligne
	info_card = PanelContainer.new()
	info_card.theme_type_variation = "SetupBar"
	info_card.custom_minimum_size = Vector2(0, 60)
	info_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(info_card)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 12)
	lrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_card.add_child(lrow)
	lie_badge = PanelContainer.new()
	lie_badge.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	lie_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lie_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lie_badge.visible = false
	lrow.add_child(lie_badge)
	var lb := HBoxContainer.new()
	lb.add_theme_constant_override("separation", 12)
	lie_badge.add_child(lb)
	lie_dot = Panel.new()
	lie_dot.custom_minimum_size = Vector2(20, 20)
	lie_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lie_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.add_child(lie_dot)
	lie_name = MenuStyle.label(lb, "", 28, INK, "gras")
	lie_effect = MenuStyle.label(lb, "", 26, GOOD, "demi")
	lie_effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lie_effect.clip_text = true
	lie_slope = MenuStyle.label(lrow, "", 26, INK, "demi")
	lie_slope.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Les réglages, à gauche de FRAPPER : le bâton en haut; la visée, le type de coup et l'effet en bas
	tap_row = HBoxContainer.new()
	tap_row.add_theme_constant_override("separation", 22)
	tap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tap_row)
	setup_bar = VBoxContainer.new()
	setup_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_bar.size_flags_vertical = Control.SIZE_SHRINK_END
	setup_bar.add_theme_constant_override("separation", 12)
	setup_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tap_row.add_child(setup_bar)
	var top_tile := _tile(setup_bar)
	var sb := HBoxContainer.new()
	sb.add_theme_constant_override("separation", 8)
	top_tile.add_child(sb)
	club_row = HBoxContainer.new()
	club_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	club_row.add_theme_constant_override("separation", 0)
	sb.add_child(club_row)
	b_club_prev = _arrow(club_row, "retour")
	b_club = Button.new()
	b_club.focus_mode = Control.FOCUS_NONE
	b_club.theme_type_variation = "FlatButton"
	b_club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_club.custom_minimum_size = Vector2(0, TILE_H)
	club_row.add_child(b_club)
	var cb := HBoxContainer.new()
	cb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cb.add_theme_constant_override("separation", 20)
	cb.alignment = BoxContainer.ALIGNMENT_CENTER
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_club.add_child(cb)
	club_code = MenuStyle.label(cb, "F7", 46, BG, "titre")
	club_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	club_code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	club_code.custom_minimum_size = Vector2(88, 88)
	club_code.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	club_code.add_theme_stylebox_override("normal", MenuStyle.box(INK, 24, Color(0, 0, 0, 0), 0, 0))
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", -2)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.add_child(cv)
	club_name = MenuStyle.label(cv, "", 32, INK, "gras")
	club_carry = MenuStyle.label(cv, "", 27, DIM, "demi")
	b_club_next = _arrow(club_row, "suivant")
	# Putting : les portées de la jauge à la place du bâton
	putt_row = HBoxContainer.new()
	putt_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	putt_row.add_theme_constant_override("separation", 8)
	putt_row.visible = false
	sb.add_child(putt_row)
	var group := ButtonGroup.new()
	for m in Shot.MODES:
		var b := _button(putt_row, "%d pi" % m, true)
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "SegButton"
		b.custom_minimum_size.y = TILE_H
		b.add_theme_font_size_override("font_size", 32)
		mode_buttons[m] = b
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 12)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_bar.add_child(tools)
	# Visée fine : l'écart au drapeau est écrit entre les deux flèches qui le changent
	aim_tile = _tile(tools)
	aim_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 0)
	aim_tile.add_child(arow)
	b_left = _arrow(arow, "retour")
	var av := VBoxContainer.new()
	av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	av.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_theme_constant_override("separation", -2)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(av)
	_caption(av, "Visée")
	aim_label = MenuStyle.label(av, "", 27, INK, "gras")
	aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_right = _arrow(arow, "suivant")
	b_chip = _button(tools, "Chipper", false)
	b_chip.toggle_mode = true
	b_chip.theme_type_variation = "ModeButton"
	b_chip.custom_minimum_size = Vector2(170, TILE_H)
	b_chip.visible = false
	b_shot = _button(tools, "", false)
	b_shot.theme_type_variation = "HoleCard"
	b_shot.custom_minimum_size = Vector2(164, TILE_H)
	var sv := _tile_column(b_shot)
	_caption(sv, "Type")
	shot_name = MenuStyle.label(sv, "Complet", 27, INK, "gras")
	shot_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_ball = _button(tools, "", false)
	b_ball.theme_type_variation = "HoleCard"
	b_ball.custom_minimum_size = Vector2(138, TILE_H)
	var bv := _tile_column(b_ball)
	ball_icon = SpinBall.new()
	ball_icon.enabled = false
	ball_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ball_icon.custom_minimum_size = Vector2(74, 74)
	ball_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bv.add_child(ball_icon)
	ball_caption = _caption(bv, "Effet")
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
	# La jauge, avec ses repères de distance. Au-dessus du bloc de réglage, jamais collée à FRAPPER : le pouce la
	# cachait au moment de choisir la force (commentaire du 26 déc.)
	meter = PowerMeter.new()
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.slim = true
	box.add_child(meter)
	box.move_child(meter, coach_slot.get_index())
	box.move_child(info_card, coach_slot.get_index())
	box.move_child(reach_row, meter.get_index())
	strip = MiniMap.new()
	strip.wide = true
	strip.custom_minimum_size = Vector2(0, 120)
	strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	strip.visible = false
	strip.tapped.connect(func(): map_tapped.emit())
	box.add_child(strip)
	box.move_child(strip, coach_slot.get_index())
	view_row = HBoxContainer.new()
	view_row.add_theme_constant_override("separation", 12)
	view_row.alignment = BoxContainer.ALIGNMENT_CENTER
	view_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_row.visible = false
	box.add_child(view_row)
	view_col = VBoxContainer.new()
	view_col.add_theme_constant_override("separation", 10)
	view_col.alignment = BoxContainer.ALIGNMENT_CENTER
	view_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_row.add_child(view_col)
	green_map = GreenMap.new()
	green_map.visible = false
	view_row.add_child(green_map)
	view_row.move_child(green_map, 0)
	box.move_child(view_row, coach_slot.get_index())
	meter.start_blocked = func() -> bool: return sheet_open()
	pow_label = _small(box, "")
	pow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pow_label.visible = false # le détail de la frappe est sur la carte de résultat
	# FRAPPER, à droite sous le pouce
	tap_pad = Button.new()
	tap_pad.text = "FRAPPER"
	tap_pad.size_flags_vertical = Control.SIZE_SHRINK_END
	tap_pad.focus_mode = Control.FOCUS_NONE
	tap_pad.custom_minimum_size = Vector2(276, 276)
	tap_pad.add_theme_font_override("font", MenuStyle.font("titre"))
	tap_pad.add_theme_font_size_override("font_size", 56)
	tap_pad.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	tap_pad.theme_type_variation = "TapPad"
	tap_pad.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			meter.tap(Time.get_ticks_usec())) # heure du toucher, lue tout de suite
	tap_row.add_child(tap_pad)
	MenuStyle.press_scale(tap_pad, 0.94)
	var lift := Control.new() # marge au-dessus de la barre de gestes
	lift.custom_minimum_size = Vector2(0, 16)
	lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(lift)
	seed_label = _small(box, "")
	seed_label.visible = false


const TILE_H := 134.0 ## hauteur d'une tuile de réglage


## Surface d'une rangée de réglages.
func _tile(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "SetupTile"
	p.mouse_filter = Control.MOUSE_FILTER_STOP # à côté d'une flèche, le doigt ne tourne pas la visée
	parent.add_child(p)
	return p


func _arrow(parent: Control, kind: String) -> Button:
	var b := _button(parent, "", false)
	b.theme_type_variation = "FlatButton"
	b.custom_minimum_size = Vector2(96, TILE_H)
	MenuStyle.button_icon(b, kind, 48)
	return b


func _tile_column(b: Button) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	return v


func _caption(parent: Control, text: String) -> Label:
	var l := MenuStyle.label(parent, text, 24, DIM, "demi")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Bâton choisi dans la barre de réglage.
func set_club(code: String, name: String, carry: String) -> void:
	club_code.text = code
	club_name.text = name
	club_carry.text = carry


## Type de coup et effet dans la barre de réglage.
func set_shot_setup(style_name: String, spin: int, side: int) -> void:
	shot_name.text = style_name
	ball_icon.set_values(spin, side)
	ball_caption.text = "Effet" if spin == 0 and side == 0 else SpinBall.short(spin, side)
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
	b_fast.text = "Vitesse ×%d" % k
	b_fast.set_pressed_no_signal(k > 1)


func set_full_shot(full: bool) -> void:
	club_row.visible = full
	putt_row.visible = not full
	b_shot.visible = full
	b_ball.visible = full
	_full = full
	_place_views()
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
	_backdrop.color = Color(0.01, 0.03, 0.035, 0.6)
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
		b.theme_type_variation = "SheetButton"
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
	ring.add_theme_stylebox_override("panel", MenuStyle.box(Color(0, 0, 0, 0.25), 105, ACCENT, 6, 0))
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
	summary_card.theme_type_variation = "SheetButton"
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
	var tl := MenuStyle.title(v, title, 64)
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
	(b.find_child("Nom", true, false) as Label).add_theme_color_override("font_color", BG if selected else INK)
	(b.find_child("Detail", true, false) as Label).add_theme_color_override("font_color", Color(BG, 0.78) if selected else DIM)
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
		_score_cell("TROU", DIM, Color(1, 1, 1, 0.07), true)
		for r in part:
			var cur: bool = r.n == current
			_score_cell(str(r.n), BG if cur else INK, ACCENT if cur else Color(1, 1, 1, 0.07), false, "gras")
		_score_cell(side, DIM, Color(1, 1, 1, 0.07), true)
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
	_total_tile("Coups", str(total) if par_played > 0 else "—", INK)
	_total_tile("Score", MenuStyle.diff_text(diff) if par_played > 0 else "—", MenuStyle.diff_color(diff) if diff != 0 else ACCENT)
	_total_tile("Putts", str(putts) if putts > 0 else "—", INK)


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
	var c := MenuStyle.label(v, caption, 25, DIM, "demi")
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
	summary_strokes.text = "%d coups" % int(t.strokes)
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
		cells.append(["Allées touchées", "%d/%d" % [t.fairways, t.fairway_holes], "%d %%" % roundi(100.0 * t.fairways / maxf(1.0, t.fairway_holes))])
	cells.append(["Greens en régulation", "%d/%d" % [t.gir, t.holes], "%d %%" % roundi(100.0 * t.gir / maxf(1.0, t.holes))])
	cells.append(["Putts", str(t.putts), "%s par trou" % Fmt.comma("%.1f" % (float(t.putts) / maxf(1.0, float(t.holes))))])
	cells.append(["Pénalités", str(t.penalties), ""])
	for c in cells:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", MenuStyle.box(Color(1, 1, 1, 0.06), 22, Color(0, 0, 0, 0), 0, 18))
		summary_grid.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		p.add_child(v)
		MenuStyle.label(v, c[0], 25, DIM, "demi")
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
			draw_arc(c, r * 0.78, 0, TAU, 32, Color(0.04, 0.08, 0.1, 0.9), w)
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
	if split_on and impact_inset.visible and impact_inset.size.y > 0.0: # l'analyse tient dans la vue 3D
		var ik := minf(1.0, (stage.size.y - 12.0) / impact_inset.size.y)
		impact_inset.scale = Vector2.ONE * ik
		impact_inset.position = Vector2(stage.size.x - impact_inset.size.x * ik, 0.0)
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
		result_title.visible = result_title.text != "" and result_rows.is_empty()
		result_sub.visible = result_sub.text != "" and not (split_on and not result_rows.is_empty())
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
	# Pendant l'élan, on ne regarde plus que la jauge : les réglages s'effacent à demi
	setup_bar.modulate.a = move_toward(setup_bar.modulate.a, 0.35 if step >= 2 else 1.0, 0.08)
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
	info_card.modulate.a = 1.0 if surface >= 0 else 0.0 # sa place reste prise : la jauge ne bouge jamais
	info_card.visible = surface >= 0 or not (split_on and not _full) # au putting, la carte du green prend cette place
	lie_slope.text = slope # avant le retour : sur le green, l'ancienne pente restait affichée (vidéo du 26 déc.)
	if surface < 0:
		return
	var nm: String = Course.SURFACE_NAMES[surface]
	lie_name.text = nm.left(1).to_upper() + nm.substr(1)
	lie_dot.add_theme_stylebox_override("panel", MenuStyle.box(LIE_COLORS[surface], 10, Color(0, 0, 0, 0), 0, 0))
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
		MenuStyle.logo(logo, 110)
		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sp)
		_loading_img = MenuStyle.rounded_image(null, null, Vector2(420, 700), 34)
		_loading_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(_loading_img)
		_loading_hole = MenuStyle.title(v, "", 110)
		_loading_hole.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loading_title = MenuStyle.label(v, "", 34, INK, "demi")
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
	var tex := MenuStyle.hole_plan(n, hole.get("layout", "longchamp")) if n > 0 else null
	(_loading_img.get_node("Image") as TextureRect).texture = tex
	_loading_img.visible = tex != null
	_loading_hole.text = "Trou %d" % n if n > 0 else ""
	_loading_hole.visible = n > 0
	_loading_title.text = title if n <= 0 else "%s · Normale %d · %d v" % [title, int(hole.get("par", 4)), int(hole.get("yards", 0))]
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
	result_rows = []
	# Coup normal (« 152 v de vol · 168 v au total ») : en tuiles, comme les jeux de golf récents
	for ch in _result_tiles.get_children():
		ch.queue_free()
	for ch in _result_chips.get_children():
		ch.queue_free()
	var parts := title.split(" · ")
	var parsed := parts.size() == 2 and parts[0].ends_with(" de vol") and parts[1].ends_with(" au total")
	_result_tiles.visible = parsed and not split_on
	_result_chips.visible = parsed
	result_title.visible = not parsed
	result_swing.visible = not parsed
	if not parsed:
		return
	_result_tile("Vol", parts[0].trim_suffix(" de vol"), INK)
	result_rows = [["Vol", parts[0].trim_suffix(" de vol")], ["Total", parts[1].trim_suffix(" au total")]]
	_result_tile("Total", parts[1].trim_suffix(" au total"), ACCENT)
	var sp := sub.split(" · reste ")
	if sp.size() == 2:
		_result_tile("Reste", sp[1], INK)
		result_rows.append(["Reste", sp[1]])
		result_sub.text = sp[0]
	for bit in swing.split(" · "):
		var t := bit.strip_edges()
		if t == "":
			continue
		var col := Color(1, 1, 1, 0.14)
		var fg := INK
		var ms_err := t.contains(" ms trop") and int(t.get_slice(" ", 0)) <= PowerMeter.PERFECT_MS
		if t == "parfait" or ms_err or t.ends_with("square") or t.ends_with("excellent") or t.ends_with("parfait"):
			col = Color("#2f9e55")
		elif t.contains("trop tôt") or t.contains("trop tard") or t.contains("ouverte") or t.contains("fermée") or t.contains("raté"):
			col = Color("#c95a2a")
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
	var c := MenuStyle.label(v, caption, 25, DIM, "demi")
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
	g.colors = PackedColorArray([Color(0.02, 0.05, 0.055, 0.5), Color(0.02, 0.05, 0.055, 0.0)])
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
		tr.offset_top = -560
	return tr


func _outline(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 9)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.055, 0.85))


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
	# (2 janv.) Haute allégée, choix de Sébastien : 3D à 90 % et anticrénelage 2x. Après ~11 min le téléphone
	# chaud passait à 40 images/s (vidéo du 2 janv.) ; environ 20 % de travail en moins pour la carte graphique.
	elif render_quality == 1:
		q *= HAUTE_Q
	return maxf(native * q * dyn_scale, 0.35)


## Résolution de la 3D ajustée en jeu (1 = normale) : baissée par pas de 5 % quand des images
## arrivent en retard, remontée quand tout est fluide. Jamais sous 75 %.
const BASE_Q := 0.8
const HAUTE_Q := 0.9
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
	view_container.size = Vector2(size.x, size.y - panel_height()) * k
	# Anticrénelage : 4x en Haute seulement (il coûte cher avec les feuillages découpés)
	viewport.msaa_3d = [Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED][render_quality]


## Hauteur du panneau du bas (0 : la 3D prend tout l'écran).
func panel_height() -> float:
	if not split_on or (map_screen != null and map_screen.visible):
		return 0.0
	return minf(maxf(roundf(size.y * PANEL_SHARE), PANEL_MIN + safe_insets().y), size.y * 0.55)


## Passe de l'écran partagé au plein écran (réglage, ou téléphone à l'horizontale).
func refresh_split() -> void:
	split_on = split_wanted and not Landscape.on
	var ph := panel_height()
	panel_bg.visible = split_on
	panel_bg.offset_top = -ph
	shade_bottom.visible = not split_on
	deck.custom_minimum_size.y = ph - 36.0 - safe_insets().y if split_on else 0.0
	# Le tracé et les cartes d'après-coup : dans le panneau, ou par-dessus le terrain
	for c: Control in [trace_overlay, result_card, relief_panel]:
		var to: Control = stage if not split_on else (after_col if c == result_card else deck)
		if c.get_parent() != to:
			c.get_parent().remove_child(c)
			to.add_child(c)
		c.size_flags_vertical = Control.SIZE_FILL
		if not split_on:
			c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT if c == trace_overlay else Control.PRESET_BOTTOM_WIDE)
			if c != trace_overlay:
				c.offset_bottom = -24
				c.offset_top = -24
				c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stage.move_child(banner, -1)
	relief_panel.fill(split_on)
	trace_overlay.panel = PANEL_COL if split_on else Color(0, 0, 0, 0)
	result_card.theme_type_variation = "PlainPanel" if split_on else "ResultCard"
	for b: Button in [b_details, continue_btn]:
		b.custom_minimum_size.y = 150.0 if split_on else 116.0
	(continue_btn.get_parent().get_parent() as VBoxContainer).add_theme_constant_override("separation", 14 if split_on else 8)
	# Plus de place : des commandes plus grandes
	coach_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL if split_on else Control.SIZE_FILL
	meter.custom_minimum_size.y = 226.0 if split_on else 172.0
	var h := 154.0 if split_on else TILE_H
	for n: Control in setup_bar.find_children("*", "Button", true, false):
		if n.custom_minimum_size.y == _tile_h:
			n.custom_minimum_size.y = h
	_tile_h = h
	tap_pad.custom_minimum_size = Vector2.ONE * (h * 2.0 + 12.0 if split_on else 276.0)
	# Le guide : au bas de la vue 3D, pour laisser sa place à la carte
	var cs: Control = _coach_over if split_on else coach_slot
	if coach.get_parent() != cs:
		coach.get_parent().remove_child(coach)
		cs.add_child(coach)
	coach_slot.visible = not split_on
	_place_views()
	if map_screen.visible:
		close_map()
	apply_render_scale()


## Les boutons de vue du green : dans le panneau au putting (écran partagé), sinon en haut de l'écran.
func _place_views() -> void:
	if view_row == null:
		return
	var low := split_on and not _full
	view_row.visible = low
	var homes := [[b_view, fps_label.get_parent().get_parent().get_child(1), 0], [b_style, fps_label.get_parent().get_parent().get_child(1), 1], [b_high, b_fast.get_parent(), 2]]
	for i in 3:
		var b: Button = homes[i][0]
		var to: Node = view_col if low else homes[i][1]
		if b.get_parent() != to:
			b.get_parent().remove_child(b)
			to.add_child(b)
			to.move_child(b, i if low else homes[i][2])
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER if low else Control.SIZE_FILL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if low else Control.SIZE_FILL
		b.custom_minimum_size.y = 76.0 if low else (88.0 if b == b_high else 66.0)
		b.add_theme_font_size_override("font_size", 27 if low else 24)
	# Plein écran : la carte du green prend la place de celle du trou, en haut à gauche
	var home: Node = view_row if low else minimap.get_parent()
	if green_map.get_parent() != home:
		green_map.get_parent().remove_child(green_map)
		home.add_child(green_map)
		if low:
			home.move_child(green_map, 0)
	green_map.custom_minimum_size = Vector2(0, 150) if low else Vector2(230, 330)
	green_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL if low else Control.SIZE_SHRINK_BEGIN
	green_map.size_flags_vertical = Control.SIZE_EXPAND_FILL if low else Control.SIZE_FILL


## Carte plein écran : la 3D reprend tout l'écran le temps de regarder (main.gd met la caméra au-dessus du trou).
func open_map() -> void:
	close_sheets()
	map_screen.open(safe_insets(), hud.get_theme_constant("margin_left"))
	hud.visible = false
	panel_bg.visible = false
	shade_bottom.visible = false
	apply_render_scale()


func close_map() -> void:
	map_screen.visible = false
	hud.visible = true
	panel_bg.visible = split_on
	shade_bottom.visible = not split_on
	apply_render_scale()


## Le panneau du bas quand il n'y a ni commande, ni carte : le vol en direct, le survol (main.gd le remplit).
func show_shot_panel(on: bool) -> void:
	on = on and split_on and not relief_panel.visible
	if on == shot_panel.visible:
		return
	shot_panel.visible = on
	if on:
		shot_panel.modulate.a = 0.0
		create_tween().tween_property(shot_panel, "modulate:a", 1.0, 0.25)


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


## Le thème de l'écran de jeu : les variations que les blocs nomment (theme_type_variation). Sur le terrain, les
## surfaces sont en « hud »; dans un panneau, elles sont plus claires que lui.
func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = MenuStyle.font("demi")
	t.default_font_size = 26
	t.set_color("font_color", "Label", INK)
	t.set_constant("separation", "HBoxContainer", 10)
	var hud_box := MenuStyle.skin("bouton_p", "hud")
	var hud_dn := MenuStyle.skin("bouton_p", "hud", true)
	var gold := MenuStyle.skin("bouton_p", "or")
	var gold_dn := MenuStyle.skin("bouton_p", "or", true)
	var none := StyleBoxEmpty.new()
	# Sur le terrain
	_variation(t, "Button", hud_box, hud_dn)
	_variation(t, "ChipButton", hud_box, hud_dn)
	_variation(t, "RoundButton", MenuStyle.skin("rond", "hud"), MenuStyle.skin("rond", "hud", true))
	_variation(t, "HoleCard", MenuStyle.skin("bouton", "hud"), MenuStyle.skin("bouton", "hud", true))
	_variation(t, "ModeButton", hud_box, hud_dn, INK, gold, BG)
	_variation(t, "FlatButton", none, MenuStyle.box(Color(1, 1, 1, 0.12), 34, Color(0, 0, 0, 0), 0, 0))
	_variation(t, "SegButton", none, none, INK, gold, BG)
	# Dans un panneau
	_variation(t, "SheetButton", MenuStyle.skin("bouton_p"), MenuStyle.skin("bouton_p", "verre", true))
	_variation(t, "ClubCard", MenuStyle.skin("bouton_p"), gold, INK, gold, BG)
	_variation(t, "PrimaryButton", gold, gold_dn, BG)
	_variation(t, "NextButton", MenuStyle.skin("bouton", "or"), MenuStyle.skin("bouton", "or", true), BG)
	# FRAPPER : un disque doré dans un anneau clair, qui le détache du gazon
	var pad := MenuStyle.box(ACCENT, 999, Color(1, 1, 1, 0.92), 9, 0)
	pad.corner_detail = 24
	pad.shadow_color = Color(0, 0, 0, 0.28)
	pad.shadow_size = 14
	pad.shadow_offset = Vector2(0, 5)
	var pad_dn: StyleBoxFlat = pad.duplicate()
	pad_dn.bg_color = MenuStyle.GOLD_EDGE
	_variation(t, "TapPad", pad, pad_dn, BG)
	var pad_off: StyleBoxFlat = pad.duplicate()
	pad_off.bg_color = Color(HUD_OFF, 0.6)
	pad_off.border_color = Color(1, 1, 1, 0.25)
	t.set_stylebox("disabled", "TapPad", pad_off)
	t.set_color("font_disabled_color", "TapPad", Color(1, 1, 1, 0.4))
	# Surfaces
	_panel(t, "PanelContainer", MenuStyle.panel_box(16))
	var tile := MenuStyle.skin("bouton", "hud")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		tile.set_content_margin(side, 0)
	_panel(t, "SetupTile", tile)
	var bar := MenuStyle.skin("bouton_p", "hud")
	bar.content_margin_left = 24
	bar.content_margin_right = 24
	_panel(t, "SetupBar", bar)
	_panel(t, "LieBadge", bar)
	var sheet: StyleBoxFlat = MenuStyle.panel_box(32, 1.06)
	sheet.set_corner_radius_all(48)
	sheet.corner_radius_bottom_left = 0
	sheet.corner_radius_bottom_right = 0
	sheet.content_margin_top = 18
	_panel(t, "Sheet", sheet)
	var coach_box := MenuStyle.skin("rond", "hud")
	coach_box.content_margin_left = 10
	coach_box.content_margin_right = 28
	_panel(t, "Coach", coach_box)
	_panel(t, "ResultCard", MenuStyle.panel_box(26, 0.98))
	_panel(t, "PlainPanel", StyleBoxEmpty.new())
	var bn := MenuStyle.panel_box(22)
	bn.content_margin_left = 64
	bn.content_margin_right = 64
	_panel(t, "Banner", bn)
	return t


const HUD_OFF := Color(0.12, 0.17, 0.18)


func _panel(t: Theme, name: String, sb: StyleBox) -> void:
	if name != "PanelContainer":
		t.set_type_variation(name, "PanelContainer")
	t.set_stylebox("panel", name, sb)
