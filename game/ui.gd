class_name GameUI
extends Control
## L'interface : la vue 3D occupe tout l'écran; par-dessus flottent des panneaux arrondis
## (infos en haut, pavé de frappe pour le pouce en bas), lisibles d'un coup d'œil.
## Ce fichier construit seulement les boutons et les textes; la logique est dans main.gd.

const BG := Color("#0b1a3a")
const PANEL := Color(0.04, 0.10, 0.24, 0.80)
const LINE := Color(1, 1, 1, 0.35)
const INK := Color("#ffffff")
const DIM := Color("#b9d2ff")
const BTN := Color("#2d7ff9")
const BTN_DOWN := Color("#1d5fd0")
const ACCENT := Color("#ffc935") ## choix actif : jaune
const OUTLINE := Color("#0b1a3a")

var s_dist: Label
var s_stimp: Label
var s_putts: Label
var s_avg: Label
var legend: HBoxContainer
var b_style: Button
var b_view: Button
var view_container: SubViewportContainer
var banner: PanelContainer
var banner_title: Label
var banner_sub: Label
var hud: Control ## toutes les commandes du jeu (cachées quand le menu est ouvert)
var viewport: SubViewport
var msg: Label
var mode_buttons := {}
var meter: PowerMeter
var pow_label: Label
var aim_label: Label
var b_left: Button
var b_right: Button
var seed_label: Label
var captions: Array[Label] = []
var b_menu: Button
var putt_row: HBoxContainer
var club_row: HBoxContainer
var b_club_prev: Button
var b_club_next: Button
var club_label: Button
var club_popup: PanelContainer
var club_grid: GridContainer
var club_buttons: Array[Button] = []
var spin_popup: PanelContainer
var b_ball: Button
var ball_icon: SpinBall
var lie_label: Label
var shot_row: HBoxContainer
var style_buttons: Array[Button] = []
var spin_ball: SpinBall
var spin_label: Label
var style_detail: Label
var b_shot: Button ## résumé du type de coup; ouvre la fenêtre de choix
var b_chip: Button ## sur le collet : chipper au lieu de putter
var shot_popup: PanelContainer
var tap_row: HBoxContainer
var tap_pad: Button
var continue_btn: Button ## dans la carte de résultat : coup suivant
var result_card: PanelContainer ## après un coup : une seule carte (résultat, détails, coup suivant)
var result_title: Label
var result_sub: Label
var result_swing: Label
var b_details: Button
var fps_label: Label ## compteur FPS (option) : images/s et pire image de la dernière seconde
var _fps_frames := 0
var _fps_time := 0.0
var _fps_worst := 0.0
var lie_badge: PanelContainer ## avant le coup : le sol sous la balle, sa pénalité et la pente
var lie_dot: Label
var lie_name: Label
var lie_effect: Label
var lie_slope: Label
var controls: Control ## commandes du bas (bâton, jauge, frappe) : rangées pendant le vol et le bilan
var _shade_bottom: Control
var _controls_shown := true
var _controls_tw: Tween
var _card_was_visible := false
var trace_overlay: TraceOverlay
var impact_inset: ImpactInset


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# La vue 3D, en plein écran, derrière les panneaux
	view_container = SubViewportContainer.new()
	view_container.stretch = true
	add_child(view_container)
	viewport = SubViewport.new()
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.audio_listener_enable_3d = true
	view_container.add_child(viewport)
	resized.connect(apply_render_scale)
	apply_render_scale.call_deferred()

	# Marges pour l'encoche et la barre du bas des téléphones
	var safe := MarginContainer.new()
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := _safe_insets()
	safe.add_theme_constant_override("margin_top", int(inset.x) + 14)
	safe.add_theme_constant_override("margin_bottom", int(inset.y) + 14)
	safe.add_theme_constant_override("margin_left", 14)
	safe.add_theme_constant_override("margin_right", 14)
	add_child(safe)
	hud = safe
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)

	# --- En haut : infos sans panneau (texte détouré sur un léger dégradé), comme les jeux de golf
	# récents (WGT Golf, Golf Clash) : le terrain reste visible jusqu'en haut de l'écran.
	var shade_top := _gradient_strip(true)
	add_child(shade_top)
	move_child(shade_top, view_container.get_index() + 1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	# Le menu : toujours le premier bouton, en haut à gauche, sur tous les écrans
	b_menu = _button(top, "☰", false)
	b_menu.theme_type_variation = "RoundButton"
	b_menu.custom_minimum_size = Vector2(76, 76)
	b_menu.add_theme_font_size_override("font_size", 34)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	top.add_child(grid)
	s_dist = _stat(grid, "Distance")
	s_dist.add_theme_font_size_override("font_size", 46)
	s_stimp = _stat(grid, "Stimp (vitesse)")
	s_putts = _stat(grid, "Putts ce trou")
	s_avg = _stat(grid, "Moy. / trou")

	# --- Sous les infos, à droite : la vue (3D / du dessus) en petit; légende des pentes au besoin
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	legend = HBoxContainer.new()
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.alignment = BoxContainer.ALIGNMENT_BEGIN
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(legend)
	b_style = _button(row, "Couleurs", false)
	b_style.theme_type_variation = "ChipButton"
	b_view = _button(row, "Vue du dessus", false)
	b_view.theme_type_variation = "ChipButton"
	# Message du jeu : une bulle discrète sous les infos, seulement quand il y a quelque chose à dire
	msg = Label.new()
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 24)
	_outline(msg)
	col.add_child(msg)

	fps_label = Label.new()
	fps_label.visible = false
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline(fps_label)
	row.add_child(fps_label)

	# --- Vue 3D
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(stage)
	impact_inset = ImpactInset.new()
	stage.add_child(impact_inset)
	trace_overlay = TraceOverlay.new()
	stage.add_child(trace_overlay)
	# Après un coup : une seule carte en bas (les commandes sont rangées) : le résultat en gros,
	# le lie et ce qui reste, la frappe en petit; « Détails » ouvre l'analyse (vue du dessus, bilan),
	# « Coup suivant » passe à la suite.
	result_card = PanelContainer.new()
	result_card.visible = false
	result_card.mouse_filter = Control.MOUSE_FILTER_STOP
	result_card.theme_type_variation = "ResultCard"
	result_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	result_card.offset_bottom = -24
	result_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stage.add_child(result_card)
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 6)
	result_card.add_child(rc)
	result_title = Label.new()
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_title.add_theme_font_size_override("font_size", 36)
	rc.add_child(result_title)
	result_sub = Label.new()
	result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_sub.add_theme_font_size_override("font_size", 27)
	result_sub.add_theme_color_override("font_color", DIM)
	rc.add_child(result_sub)
	result_swing = Label.new()
	result_swing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_swing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_swing.add_theme_font_size_override("font_size", 22)
	result_swing.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	rc.add_child(result_swing)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 14)
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	rc.add_child(rrow)
	b_details = _button(rrow, "Détails", false)
	b_details.theme_type_variation = "ChipButton"
	b_details.custom_minimum_size = Vector2(190, 100)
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
	continue_btn.add_theme_font_size_override("font_size", 36)
	continue_btn.custom_minimum_size = Vector2(400, 100)
	rrow.add_child(continue_btn)

	# --- Bannière du score (balle dans le trou) : compacte, en haut, arrive en fondu
	banner = PanelContainer.new()
	banner.visible = false
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 30)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stage.add_child(banner)
	var bb := VBoxContainer.new()
	bb.add_theme_constant_override("separation", 0)
	banner.add_child(bb)
	banner_title = Label.new()
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.add_theme_font_size_override("font_size", 58)
	banner_title.add_theme_color_override("font_color", ACCENT)
	bb.add_child(banner_title)
	banner_sub = Label.new()
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_font_size_override("font_size", 26)
	banner_sub.add_theme_color_override("font_color", DIM)
	bb.add_child(banner_sub)

	# --- Fenêtre « Type de coup » (s'ouvre au-dessus du pavé, seulement quand on la demande)
	shot_popup = PanelContainer.new()
	shot_popup.visible = false
	shot_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	shot_popup.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	shot_popup.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stage.add_child(shot_popup)
	var pbox := VBoxContainer.new()
	pbox.add_theme_constant_override("separation", 12)
	shot_popup.add_child(pbox)
	var ptitle := Label.new()
	ptitle.text = "Type de coup"
	ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ptitle.add_theme_font_size_override("font_size", 32)
	pbox.add_child(ptitle)
	shot_row = HBoxContainer.new()
	pbox.add_child(shot_row)
	var sgroup := ButtonGroup.new()
	for name in Shot.STYLE_NAMES:
		var sb := _button(shot_row, name, true)
		sb.toggle_mode = true
		sb.button_group = sgroup
		sb.theme_type_variation = "ModeButton"
		style_buttons.append(sb)
	style_detail = Label.new()
	style_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style_detail.add_theme_font_size_override("font_size", 24)
	style_detail.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	pbox.add_child(style_detail)
	var ok := _button(pbox, "OK", true)
	ok.pressed.connect(func(): shot_popup.visible = false)

	# --- Liste des bâtons : on touche le bâton voulu (comme dans les jeux de golf)
	club_popup = _popup(stage, "Choisis ton bâton · distance de vol (point de chute)")
	club_grid = GridContainer.new()
	club_grid.columns = 3
	club_grid.add_theme_constant_override("h_separation", 10)
	club_grid.add_theme_constant_override("v_separation", 10)
	club_popup.get_child(0).add_child(club_grid)
	for i in range(1, Clubs.count()):
		var cb := Button.new()
		cb.focus_mode = Control.FOCUS_NONE
		cb.custom_minimum_size = Vector2(0, 92)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.add_theme_font_size_override("font_size", 26)
		cb.theme_type_variation = "ModeButton"
		cb.toggle_mode = true
		club_grid.add_child(cb)
		club_buttons.append(cb)
	var cclose := _button(club_popup.get_child(0), "Fermer", true)
	cclose.pressed.connect(func(): club_popup.visible = false)

	# --- L'effet : la balle en grand, on glisse le point là où le bâton va la frapper
	spin_popup = _popup(stage, "Effet sur la balle")
	var sbox: VBoxContainer = spin_popup.get_child(0)
	spin_ball = SpinBall.new()
	spin_ball.custom_minimum_size = Vector2(360, 360)
	spin_ball.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sbox.add_child(spin_ball)
	spin_label = Label.new()
	spin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_label.add_theme_font_size_override("font_size", 32)
	sbox.add_child(spin_label)
	var fx_help := Label.new()
	fx_help.text = "En bas = rétro (s'arrête) · en haut = coulé (roule)\nà gauche / à droite = la balle tourne de ce côté"
	fx_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fx_help.add_theme_font_size_override("font_size", 22)
	fx_help.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	sbox.add_child(fx_help)
	var sok := _button(sbox, "OK", true)
	sok.pressed.connect(func(): spin_popup.visible = false)

	# --- En bas : pas de grand panneau. Un léger dégradé, puis des pastilles qui flottent sur le
	# terrain : le bâton à gauche, le type de coup et l'effet à droite, la jauge fine, et le bouton
	# de frappe rond au centre (le pouce), avec la visée fine de chaque côté.
	var shade_bot := _gradient_strip(false)
	add_child(shade_bot)
	move_child(shade_bot, view_container.get_index() + 1)
	_shade_bottom = shade_bot
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(box)
	controls = box
	# Le lie, bien visible avant le coup : sol (pastille de couleur), effet moyen sur la distance,
	# puis la pente sous les pieds et le dénivelé jusqu'au drapeau
	lie_badge = PanelContainer.new()
	lie_badge.theme_type_variation = "LieBadge"
	lie_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lie_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lie_badge.visible = false
	box.add_child(lie_badge)
	var lb := VBoxContainer.new()
	lb.add_theme_constant_override("separation", 0)
	lie_badge.add_child(lb)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	lb.add_child(lrow)
	lie_dot = Label.new()
	lie_dot.text = "●"
	lie_dot.add_theme_font_size_override("font_size", 30)
	lrow.add_child(lie_dot)
	lie_name = Label.new()
	lie_name.add_theme_font_size_override("font_size", 30)
	lrow.add_child(lie_name)
	lie_effect = Label.new()
	lie_effect.add_theme_font_size_override("font_size", 27)
	lrow.add_child(lie_effect)
	lie_slope = Label.new()
	lie_slope.add_theme_font_size_override("font_size", 23)
	lie_slope.add_theme_color_override("font_color", DIM)
	lb.add_child(lie_slope)
	# Ligne 1 : le bâton (ou la force de putt) et, à droite, le type de coup et l'effet
	var choose := HBoxContainer.new()
	choose.add_theme_constant_override("separation", 10)
	choose.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(choose)
	var modes := HBoxContainer.new()
	modes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	putt_row = modes
	choose.add_child(modes)
	club_row = HBoxContainer.new()
	club_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	club_row.add_theme_constant_override("separation", 4)
	choose.add_child(club_row)
	b_club_prev = _button(club_row, "‹", false)
	b_club_prev.theme_type_variation = "ChipButton"
	b_club_prev.custom_minimum_size = Vector2(56, 84)
	b_club_prev.add_theme_font_size_override("font_size", 40)
	club_label = _button(club_row, "", true)
	club_label.theme_type_variation = "ClubButton"
	club_label.custom_minimum_size.y = 84
	club_label.add_theme_font_size_override("font_size", 28)
	club_label.pressed.connect(func():
		club_popup.visible = not club_popup.visible
		shot_popup.visible = false
		spin_popup.visible = false)
	b_club_next = _button(club_row, "›", false)
	b_club_next.theme_type_variation = "ChipButton"
	b_club_next.custom_minimum_size = Vector2(56, 84)
	b_club_next.add_theme_font_size_override("font_size", 40)
	b_shot = _button(choose, "Complet", false)
	b_shot.theme_type_variation = "ChipButton"
	b_shot.custom_minimum_size = Vector2(150, 84)
	b_shot.add_theme_font_size_override("font_size", 22)
	b_shot.clip_text = true
	b_shot.pressed.connect(func():
		shot_popup.visible = not shot_popup.visible
		club_popup.visible = false
		spin_popup.visible = false)
	# La petite balle : montre l'effet choisi; on la touche pour l'afficher en grand
	b_ball = Button.new()
	b_ball.focus_mode = Control.FOCUS_NONE
	b_ball.theme_type_variation = "RoundButton"
	b_ball.custom_minimum_size = Vector2(84, 84)
	choose.add_child(b_ball)
	ball_icon = SpinBall.new()
	ball_icon.enabled = false
	ball_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ball_icon.custom_minimum_size = Vector2.ZERO
	ball_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b_ball.add_child(ball_icon)
	b_ball.pressed.connect(func():
		spin_popup.visible = not spin_popup.visible
		club_popup.visible = false
		shot_popup.visible = false)
	b_chip = _button(choose, "Chipper", false)
	b_chip.toggle_mode = true
	b_chip.theme_type_variation = "ModeButton"
	b_chip.visible = false
	var group := ButtonGroup.new()
	for m in Shot.MODES:
		var b := _button(modes, "0–%d pi" % m, true)
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "ModeButton"
		mode_buttons[m] = b
	# Infos du coup : une ligne, texte détouré, sans panneau
	var info := HBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(info)
	aim_label = _small(info, "")
	aim_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lie_label = _small(info, "")
	# Jauge : fine et translucide (on ne la touche pas, le pouce la cacherait)
	meter = PowerMeter.new()
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.slim = true
	box.add_child(meter)
	pow_label = _small(box, "")
	pow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Frappe : un gros bouton rond au centre; visée fine de chaque côté
	# Frappe à droite (sous le pouce), visée à gauche : le centre du bas reste libre pour la barre
	# d'accueil du téléphone (geste « accueil »), et on remonte un peu le tout.
	tap_row = HBoxContainer.new()
	tap_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	tap_row.add_theme_constant_override("separation", 26)
	tap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tap_row)
	b_left = _button(tap_row, "‹", false)
	b_left.theme_type_variation = "RoundButton"
	b_left.custom_minimum_size = Vector2(96, 96)
	b_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b_left.add_theme_font_size_override("font_size", 46)
	meter.start_blocked = func() -> bool:
		return spin_popup.visible or club_popup.visible or (shot_popup != null and shot_popup.visible)
	tap_pad = Button.new()
	tap_pad.text = "FRAPPER"
	tap_pad.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	tap_pad.focus_mode = Control.FOCUS_NONE
	tap_pad.custom_minimum_size = Vector2(230, 230)
	tap_pad.add_theme_font_size_override("font_size", 32)
	tap_pad.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	tap_pad.theme_type_variation = "TapPad"
	tap_pad.gui_input.connect(func(e: InputEvent):
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			meter.tap(Time.get_ticks_usec())) # heure du toucher, lue tout de suite
	b_right = _button(tap_row, "›", false)
	b_right.theme_type_variation = "RoundButton"
	b_right.custom_minimum_size = Vector2(96, 96)
	b_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b_right.add_theme_font_size_override("font_size", 46)
	tap_row.add_child(tap_pad) # après les flèches : à droite
	var lift := Control.new() # marge au-dessus de la barre d'accueil
	lift.custom_minimum_size = Vector2(0, 36)
	lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(lift)
	seed_label = _small(box, "")
	seed_label.visible = false # le numéro du trou est dans le menu


func _process(_delta: float) -> void:
	if fps_label != null and fps_label.visible:
		_fps_frames += 1
		_fps_time += _delta
		_fps_worst = maxf(_fps_worst, _delta)
		if _fps_time >= 1.0:
			fps_label.text = "%d FPS · pire %d ms" % [roundi(_fps_frames / _fps_time), roundi(_fps_worst * 1000.0)]
			fps_label.add_theme_color_override("font_color", Color("#9fe07a") if _fps_worst < 0.025 else (Color("#ffc935") if _fps_worst < 0.05 else Color("#ff8a5c")))
			_fps_frames = 0
			_fps_time = 0.0
			_fps_worst = 0.0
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
		result_title.visible = result_title.text != ""
		result_sub.visible = result_sub.text != ""
		result_swing.visible = result_swing.text != ""
		b_details.visible = impact_inset.has_content
		_update_details_label()


func _update_details_label() -> void:
	b_details.text = "Masquer" if ImpactInset.details_open and impact_inset.visible else "Détails"


const LIE_COLORS := [Color("#9fe07a"), Color("#7fd35a"), Color("#3f8f2e"), Color("#5c6b25"),
	Color("#f0dca8"), Color("#a8e68a"), Color("#c8f0b0"), Color("#5aa0ff")]


## Lie avant le coup. ratio : distance obtenue de ce sol / depuis l'allée (NAN = en calcul).
func set_lie(surface: int, ratio: float, slope: String, touchy: bool) -> void:
	lie_badge.visible = surface >= 0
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
		lie_effect.add_theme_color_override("font_color", Color("#9fe07a"))
	else:
		var pct := roundi((1.0 - ratio) * 100.0)
		lie_effect.text = "−%d %% de distance en moyenne" % pct
		lie_effect.add_theme_color_override("font_color", Color("#ffc935") if pct < 15 else Color("#ff8a5c"))
	if touchy and not is_nan(ratio):
		lie_effect.text += " · frappe plus délicate"
	lie_slope.text = slope
	lie_slope.visible = slope != ""


## Écran de chargement (nouveau parcours, trou suivant) : par-dessus tout, il bloque les touchers.
var _loading: Control
var _loading_title: Label
var _loading_sub: Label


func show_loading(title: String, sub: String) -> void:
	if _loading == null:
		_loading = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = BG
		_loading.add_theme_stylebox_override("panel", sb)
		_loading.mouse_filter = Control.MOUSE_FILTER_STOP
		_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_loading.z_index = 100
		add_child(_loading)
		var c := CenterContainer.new()
		_loading.add_child(c)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 18)
		c.add_child(v)
		var flag := Label.new()
		flag.text = "⛳"
		flag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		flag.add_theme_font_size_override("font_size", 96)
		v.add_child(flag)
		_loading_title = Label.new()
		_loading_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loading_title.add_theme_font_size_override("font_size", 46)
		_loading_title.add_theme_color_override("font_color", ACCENT)
		v.add_child(_loading_title)
		_loading_sub = Label.new()
		_loading_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loading_sub.add_theme_font_size_override("font_size", 28)
		_loading_sub.add_theme_color_override("font_color", DIM)
		v.add_child(_loading_sub)
	_loading_title.text = title
	_loading_sub.text = sub
	_loading.modulate.a = 1.0
	_loading.visible = true
	move_child(_loading, get_child_count() - 1)


func hide_loading() -> void:
	if _loading == null or not _loading.visible:
		return
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _loading.visible = false)


## Résultat du coup pour la carte (vide = rien).
func set_result(title: String, sub: String, swing: String) -> void:
	result_title.text = title
	result_sub.text = sub
	result_swing.text = swing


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
		_controls_tw.tween_property(_shade_bottom, "modulate:a", 1.0, 0.25)
	else:
		club_popup.visible = false
		shot_popup.visible = false
		spin_popup.visible = false
		_controls_tw.tween_property(controls, "modulate:a", 0.0, 0.3)
		_controls_tw.tween_property(_shade_bottom, "modulate:a", 0.35, 0.3)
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
		tr.offset_bottom = 260
	else:
		tr.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		tr.offset_top = -560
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
var render_quality := 0
const QUALITY_NAMES := ["Équilibrée", "Haute", "Économie"]


func render_scale() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	var vis := get_viewport().get_visible_rect().size
	if vis.x <= 0.0 or win.x <= 0.0:
		return 1.0
	var native := win.x / vis.x # pixels de l'écran par unité d'interface
	var q := 1.0
	# Équilibrée : pleine résolution jusqu'à ~2,6 millions de pixels (1080×2340 inclus), anticrénelage 2x.
	# (Une résolution réduite rendait l'image floue; le vrai coût était les ombres des arbres.)
	match render_quality:
		0: q = minf(1.0, sqrt(2.6e6 / maxf(win.x * win.y, 1.0)))
		2: q = minf(1.0, sqrt(1.4e6 / maxf(win.x * win.y, 1.0)))
	return maxf(native * q, 0.35)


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


func _safe_insets() -> Vector2:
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
	if style == "shade":
		_small(legend, "Ombrage · lumière du haut à gauche")
		b_style.text = "Couleurs"
		return
	b_style.text = "Ombrage"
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


func _fx_label(parent: Control) -> Label:
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 24)
	parent.add_child(l)
	return l


func _panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(p)
	return p


func _stat(parent: Control, caption: String) -> Label:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	parent.add_child(v)
	var big := Label.new()
	big.text = "–"
	big.add_theme_font_size_override("font_size", 34)
	big.add_theme_constant_override("outline_size", 10)
	big.add_theme_color_override("font_outline_color", OUTLINE)
	v.add_child(big)
	var small := Label.new()
	captions.append(small)
	small.text = caption
	small.add_theme_color_override("font_color", DIM)
	small.add_theme_font_size_override("font_size", 18)
	_outline(small)
	v.add_child(small)
	return big


func _small(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#e6efff"))
	l.add_theme_font_size_override("font_size", 22)
	_outline(l)
	parent.add_child(l)
	return l


## Fenêtre qui s'ouvre au-dessus du pavé de frappe, avec un titre; rend le panneau (enfant 0 = la colonne).
func _popup(parent: Control, title: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.visible = false
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 32)
	vb.add_child(t)
	return pc


func _button(parent: Control, text: String, expand: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 64
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b


func _box(color: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	t.set_color("font_color", "Label", INK)
	var normal := _box(Color(0.03, 0.07, 0.16, 0.7), Color(1, 1, 1, 0.22), 30)
	normal.shadow_color = Color(0, 0, 0, 0.3)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0, 3)
	var down := _box(Color(0.1, 0.2, 0.4, 0.85), Color(1, 1, 1, 0.4), 30)
	for s in ["normal", "hover", "disabled"]:
		t.set_stylebox(s, "Button", normal)
	t.set_stylebox("pressed", "Button", down)
	t.set_stylebox("hover_pressed", "Button", down)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", INK)
	# Boutons de mode : le mode choisi est en crème
	t.set_type_variation("ModeButton", "Button")
	var on := _box(ACCENT, Color.WHITE, 30)
	t.set_stylebox("pressed", "ModeButton", on)
	t.set_stylebox("hover_pressed", "ModeButton", on)
	t.set_color("font_pressed_color", "ModeButton", BG)
	t.set_color("font_hover_pressed_color", "ModeButton", BG)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.03, 0.07, 0.16, 0.86)
	panel.set_corner_radius_all(36)
	panel.border_color = Color(1, 1, 1, 0.18)
	panel.set_border_width_all(2)
	panel.content_margin_left = 18
	panel.content_margin_right = 18
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	# Bouton « Coup suivant » : vert, bien visible
	t.set_type_variation("NextButton", "Button")
	var nb := _box(Color("#2fa35a"), Color.WHITE, 40)
	nb.set_border_width_all(4)
	nb.shadow_color = Color(0, 0, 0, 0.4)
	nb.shadow_size = 10
	nb.shadow_offset = Vector2(0, 6)
	t.set_stylebox("normal", "NextButton", nb)
	t.set_stylebox("hover", "NextButton", nb)
	var nbd := nb.duplicate()
	nbd.bg_color = Color("#23824a")
	t.set_stylebox("pressed", "NextButton", nbd)
	# Pastille du lie : petit panneau sombre
	t.set_type_variation("LieBadge", "PanelContainer")
	var lbox := _box(Color(0.03, 0.07, 0.16, 0.72), Color(1, 1, 1, 0.16), 20)
	lbox.content_margin_left = 18
	lbox.content_margin_right = 18
	lbox.content_margin_top = 8
	lbox.content_margin_bottom = 8
	t.set_stylebox("panel", "LieBadge", lbox)
	# Carte de résultat : panneau sombre translucide aux coins ronds
	t.set_type_variation("ResultCard", "PanelContainer")
	var card := _box(Color(0.03, 0.07, 0.16, 0.82), Color(1, 1, 1, 0.18), 28)
	card.content_margin_left = 24
	card.content_margin_right = 24
	card.content_margin_top = 20
	card.content_margin_bottom = 20
	card.shadow_color = Color(0, 0, 0, 0.35)
	card.shadow_size = 12
	card.shadow_offset = Vector2(0, 6)
	t.set_stylebox("panel", "ResultCard", card)
	# Bouton Menu : doré, bien visible
	t.set_type_variation("MenuButtonGold", "Button")
	var mbox := _box(ACCENT, Color.WHITE, 24)
	t.set_stylebox("normal", "MenuButtonGold", mbox)
	t.set_stylebox("hover", "MenuButtonGold", mbox)
	t.set_color("font_color", "MenuButtonGold", BG)
	t.set_color("font_hover_color", "MenuButtonGold", BG)
	t.set_color("font_pressed_color", "MenuButtonGold", BG)
	# Zone de frappe : large, claire, avec un liseré doré
	t.set_type_variation("TapPad", "Button")
	# Bouton de frappe : un disque doré bien visible, plus clair quand on appuie
	var pad := _box(Color(1.0, 0.79, 0.21, 0.88), Color(1, 1, 1, 0.9), 999)
	pad.set_border_width_all(6)
	pad.shadow_color = Color(0, 0, 0, 0.35)
	pad.shadow_size = 14
	pad.shadow_offset = Vector2(0, 6)
	var pad_down := _box(Color(1.0, 0.9, 0.55, 0.95), Color.WHITE, 999)
	pad_down.set_border_width_all(8)
	t.set_color("font_color", "TapPad", BG)
	t.set_color("font_pressed_color", "TapPad", BG)
	t.set_color("font_hover_color", "TapPad", BG)
	t.set_color("font_hover_pressed_color", "TapPad", BG)
	t.set_color("font_disabled_color", "TapPad", Color(BG, 0.5))
	var pad_off := pad.duplicate()
	pad_off.bg_color = Color(1, 1, 1, 0.25)
	t.set_stylebox("disabled", "TapPad", pad_off)
	for st in ["normal", "hover"]:
		t.set_stylebox(st, "TapPad", pad)
	t.set_stylebox("pressed", "TapPad", pad_down)
	t.set_stylebox("hover_pressed", "TapPad", pad_down)
	# Style actuel : pastilles sombres translucides (« verre »), coins très arrondis, texte blanc
	var glass := _box(Color(0.03, 0.07, 0.16, 0.62), Color(1, 1, 1, 0.22), 42)
	glass.shadow_color = Color(0, 0, 0, 0.25)
	glass.shadow_size = 6
	glass.shadow_offset = Vector2(0, 3)
	var glass_down := _box(Color(0.1, 0.2, 0.4, 0.8), Color(1, 1, 1, 0.4), 42)
	for v in ["ChipButton", "ClubButton", "RoundButton"]:
		t.set_type_variation(v, "Button")
		var n := glass.duplicate()
		var d := glass_down.duplicate()
		if v == "RoundButton":
			n.set_corner_radius_all(999)
			d.set_corner_radius_all(999)
			n.content_margin_left = 4
			n.content_margin_right = 4
			d.content_margin_left = 4
			d.content_margin_right = 4
		if v == "ClubButton": # le bâton : liseré doré, c'est le choix principal
			n.border_color = Color(ACCENT, 0.8)
			n.set_border_width_all(3)
		for st in ["normal", "hover", "disabled"]:
			t.set_stylebox(st, v, n)
		t.set_stylebox("pressed", v, d)
		t.set_stylebox("hover_pressed", v, d)
	t.set_constant("separation", "HBoxContainer", 10)
	return t
