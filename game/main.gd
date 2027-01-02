extends Node
## Le chef d'orchestre : choix du mode, boutons, jauge, caméras.
## Les règles et la physique sont dans core/ (HolePlay) : ce fichier ne décide jamais où va la balle.

const SETTINGS_PATH := "user://reglages.cfg"
const SLOWMO_RADIUS := 0.35 ## ralenti à moins de 35 cm du trou...
const SLOWMO_NEAR := 0.14 ## ... et seulement si la balle va passer à moins de 14 cm du centre (elle le frôle ou y tombe)
const SPEEDS := [1, 2, 3] ## vitesses pour regarder la balle voler et rouler (bouton « ×1 »)
const SLOWMO := 0.55
const SHORT_M := 40.0 ## en deçà, un chip, un pitch ou un lob a une jauge à trois portées
const HIGH_VIEW_M := 45.0 ## la vue haute est offerte au putting, et pour les approches plus courtes que ça (m)
const ON_GREEN_DELAY := 1.4 ## secondes avant de passer à la vue de putting quand la balle arrive sur le green

var ui: GameUI
## Un seul monde 3D (game/world/golf_world.gd) pour tout le trou, putting compris : les deux noms
## désignent le même objet (repris de l'ancienne version, où il y avait deux vues).
var world: GolfWorld
var green_view: GolfWorld
var course_view: GolfWorld
var play: HolePlay ## l'état du trou (la référence)
var mode := "putting" ## « putting » ou « parcours »
var seed_value := 0
var aim := 0.0 ## direction visée (radians)
var club := 1 ## bâton choisi (coup complet)
var difficulty := Shot.DEFAULT_LEVEL ## niveau de la ronde en cours (Shot.LEVELS), fixé à son départ
var _tee := "blancs" ## dernier tertre choisi (CourseCatalog.TEES)
var level_choice := Shot.DEFAULT_LEVEL ## niveau choisi dans le menu, pour la prochaine ronde
var style_full := Shot.Style.FULL
var spin_ctl := 0
var side_ctl := 0
var mode_ft := 50
var style := "shade" ## lecture de la vue 3D : l'ombrage naturel (en vue du dessus : couleurs)
var _quality := 0 ## netteté de la 3D (réglage lu avant que l'interface existe)
var grass_3d := true ## herbe 3D dans le rough (réglage, purement visuel)
var show_fps := false ## compteur FPS (réglage)
var _coach := true ## aide pas à pas (réglage lu avant que l'interface existe)
var landscape: Landscape ## jeu à l'horizontale (game/landscape.gd)
var _split := true ## réglage « Écran de jeu » : partagé ou plein écran
var _horizontal := false ## réglage « Sens du téléphone »
var view3d := true
var sound: Sound
var day_seed := 1 ## numéro du premier trou du jour
var round_course := {} ## le parcours de la ronde (voir CourseCatalog)
var hole_no := 1 ## numéro du trou dans la ronde
var pin_seed := 0 ## positions des drapeaux de la ronde (0 = d'origine)
var menu: MainMenu
var stat_holes := 0
var stat_strokes := 0
var stat_par := 0
var scores := {} ## coups par trou de la ronde en cours (numéro du trou -> coups)
var rstats := RoundStats.new() ## statistiques de la ronde, sauvegarde et records (game/round_stats.gd)
var vibrate_on := true ## vibrations (réglage)
var _hold := 0.0 ## attente avant l'impact (le golfeur fait son élan)
var _ball_sounds: BallSounds
var _swished := false ## le sifflement de l'élan est parti
var _acc := 0.0
var _dragging := false
var _drag_x := 0.0
var _green_timer := -1.0
var _carry_cache := {}
var reach := 100 ## portée de la jauge pour un coup court (Shot.REACHES)
var chip := false ## sur le collet : on chippe (coup complet) au lieu de putter
var _line := PackedInt32Array() ## ligne à tracer pour le coup complet en cours
var _pending_taps := PackedInt32Array() ## les 3 touches faites, en attente du tracé
var _drop := -1.0 ## temps écoulé de la chute de la balle au fond du trou (< 0 : pas de chute)
var _drop_from := Vector3.ZERO ## position affichée quand la physique a déclaré la balle dans le trou
var _awaiting := false ## coup fini : l'analyse reste affichée jusqu'au prochain toucher

# Lu par les vues 3D
var ball_x := 0.0 ## position sur le green (vue de putting)
var ball_y := 0.0
var ball_z := 0.0 ## hauteur de la balle en vol (vue du parcours)
var start_x := 0.0
var start_y := 0.0
var shot_aim := 0.0
var holed := false
var landing_water := 0 ## eau à l'arrivée du coup préparé (LandingPreview.Water)
var trail := PackedVector2Array() ## trace sur le green
var flight_trail := PackedVector3Array() ## trace en vol
var _trail_landed := false ## la balle a touché le sol : la trace ne s'allonge plus


func _ready() -> void:
	sound = Sound.new()
	add_child(sound)
	_ball_sounds = BallSounds.new(sound)
	_load_settings()
	ui = GameUI.new()
	ui.render_quality = _quality
	ui.coach_enabled = _coach
	ui.split_wanted = _split
	add_child(ui)
	world = GolfWorld.new()
	world.game = self
	world.realtime_shadows = ui.render_quality == 1
	# Temps de la carte graphique par image, lu par le régulateur de cadence (_pace_cap)
	RenderingServer.viewport_set_measure_render_time(ui.viewport.get_viewport_rid(), true)
	TreeModels.set_detail(1.0) # détails normaux dans toutes les qualités (choix du 21 déc., banc d'essai 4)
	world.grass_enabled = grass_3d
	green_view = world
	course_view = world
	ui.viewport.add_child(world)
	ui.aim_marks.world = world

	ui.meter.started.connect(func():
		say("")
		ui.impact_inset.clear()
		_clear_putt_report())
	ui.meter.power_set.connect(_on_power_set)
	ui.meter.struck.connect(_on_struck)
	for m: int in ui.mode_buttons:
		ui.mode_buttons[m].pressed.connect(set_mode.bind(m))
	ui.b_left.pressed.connect(func(): _nudge(-1.0))
	ui.b_right.pressed.connect(func(): _nudge(1.0))
	ui.b_style.pressed.connect(_watch_partner)
	ui.b_fast.pressed.connect(_toggle_speed)
	ui.shot_panel.speed_pressed.connect(_toggle_speed)
	ui.shot_panel.skip_pressed.connect(func():
		if mate != null:
			_end_partner()
		else:
			world.skip_flyover())
	ui.b_view.pressed.connect(func(): _set_view(not view3d))
	ui.map_screen.world = world
	ui.map_tapped.connect(_open_map)
	ui.map_screen.closed.connect(_close_map)
	ui.map_screen.moved.connect(func(): _force_render = 3)
	ui.map_screen.aimed.connect(func(px: Vector2):
		_aim_at(ui.view_container.get_transform().affine_inverse() * px)
		_refresh_map())
	ui.map_screen.b_prev.pressed.connect(func(): _map_club(-1))
	ui.map_screen.b_next.pressed.connect(func(): _map_club(1))
	world.photo_ready.connect(func(c: Course, tex: Texture2D):
		if play != null and c == play.course:
			for m: MiniMap in [ui.minimap, ui.strip, ui.shot_panel.map]:
				m.set_photo(tex))
	ui.b_high.pressed.connect(func():
		world.putt_high = not world.putt_high
		ui.b_high.text = "Vue basse" if world.putt_high else "Vue haute"
		_force_render = 40) # le temps que la caméra change de place
	ui.b_club_prev.pressed.connect(func(): _set_club(club - 1))
	ui.b_club_next.pressed.connect(func(): _set_club(club + 1))
	for i in ui.club_buttons.size():
		ui.club_buttons[i].pressed.connect(func():
			sound.play("click")
			_set_club(i + 1)
			ui.close_sheets())
	for i in ui.style_buttons.size():
		ui.style_buttons[i].pressed.connect(func():
			sound.play("click")
			_set_style_full(i))
	ui.spin_ball.changed.connect(func(sp: int, sd: int): _set_fx(sp, sd))
	for i in ui.spin_presets.size():
		ui.spin_presets[i].pressed.connect(func():
			sound.play("click")
			_set_fx(SpinBall.PRESETS[i][1], SpinBall.PRESETS[i][2]))
	ui.b_hole.pressed.connect(open_scorecard)
	ui.meter.started.connect(_on_swing_started)
	ui.meter.start_blocked = func() -> bool:
		if world.flyover_t >= 0.0:
			world.skip_flyover()
			return true
		if mate != null:
			_end_partner()
			return true
		return ui.sheet_open()
	ui.view_container.gui_input.connect(_on_view_input)
	ui.continue_btn.pressed.connect(_continue)
	ui.relief_panel.picked.connect(func(kind: int):
		sound.play("click")
		_pick_relief(kind))
	ui.relief_panel.confirmed.connect(_confirm_relief)
	for r: int in ui.reach_buttons:
		ui.reach_buttons[r].pressed.connect(func():
			sound.play("click")
			_set_reach(r))
	ui.b_chip.toggled.connect(func(on: bool):
		if ui.meter.phase != PowerMeter.Phase.IDLE or is_rolling():
			ui.b_chip.set_pressed_no_signal(chip)
			return
		chip = on
		if chip:
			_auto_style()
			_auto_club()
		else:
			_auto_mode()
		_show_active_view()
		_update_controls()
		_update_hud())
	ui.trace_overlay.finished.connect(_on_trace_done)
	ui.set_speed(play_speed)
	ui.set_note("")
	_set_view(true)

	# Le numéro du jour : tout le monde a les mêmes greens et les mêmes trous le même jour
	var d := Time.get_date_dict_from_system()
	day_seed = (d.year * 10000 + d.month * 100 + d.day) * 10 + 1
	# Aucun trou n'est chargé ici : le menu s'ouvre tout de suite, et le terrain se construit quand la ronde
	# est choisie (ou reprise)
	ui.b_menu.pressed.connect(open_menu)
	ui.sheet_closed.connect(func(id: String):
		if id == "bilan" or (id == "pointage" and _round_over):
			_after_round())
	ui.summary_card.pressed.connect(func():
		sound.play("click")
		_summary_to_card = true
		ui.close_sheets())
	_make_menu()
	landscape = Landscape.new()
	add_child(landscape)
	landscape.setup(ui, menu)
	landscape.changed.connect(func(_on: bool): _force_render = 6) # la 3D figée (menu, jauge) prend la nouvelle taille
	landscape.choose(_horizontal)
	open_home()
	sound.set_music(sound.music_on)


func is_rolling() -> bool:
	return play != null and play.is_moving()


## Vrai quand on montre la vue de putting.
func putting_view() -> bool:
	# Une balle d'approche qui vole, rebondit ou recule sur le green n'est pas encore un putt : on
	# garde la caméra du coup (sinon elle sautait en vue de putting, loin derrière, et on ne voyait
	# pas la balle mordre)
	if play.flight != null and play.putt == null and (play.is_moving() or play.holed):
		return false
	return mode == "putting" or (play.on_green_area() and not chip and _green_timer < 0.0)


## Le prochain coup est-il un coup complet (bâton, tracé) ? Sinon, un putt.
func full_shot() -> bool:
	return mode == "parcours" and (not play.on_green_area() or (chip and play.can_chip()))


## Nouvelle ronde sur un parcours du catalogue : nouveaux drapeaux (sauf en compétition).
## format : RoundStats.FORMATS (« 18 », « aller », « retour »).
func _start_round(entry: Dictionary, format := "18") -> void:
	round_course = entry
	difficulty = level_choice
	_carry_cache.clear()
	pin_seed = CourseCatalog.round_pin_seed(entry, int(Time.get_unix_time_from_system()) ^ Time.get_ticks_usec())
	mode = "parcours"
	rstats.reset(str(entry.get("id", "")), pin_seed, format, difficulty, int(entry.first_seed), str(entry.get("tee", "blancs")))
	_sync_totals()
	_round_over = false
	new_hole(int(entry.first_seed) + rstats.first_hole() - 1)


## Coups et normales de la ronde, recomptés à partir des trous terminés.
func _sync_totals() -> void:
	scores = rstats.strokes_by_hole()
	var t := rstats.totals()
	stat_holes = t.holes
	stat_strokes = t.strokes
	stat_par = t.par


## Lit la ronde sauvegardée (application fermée en pleine ronde), sans charger le trou.
## Faux s'il n'y a rien à reprendre.
func _find_saved_round() -> bool:
	if not rstats.load_round():
		return false
	var e := {}
	for c in _courses():
		if c.ready and str(c.id) == rstats.course_id:
			e = CourseCatalog.with_tee(c, rstats.tee)
	if e.is_empty():
		return false
	var n := rstats.next_hole()
	if n > rstats.last_hole():
		if rstats.is_complete(): # fermée après le dernier trou, avant le bilan : la ronde compte quand même
			rstats.record_round(_today())
		rstats.clear_round()
		return false
	round_course = e
	pin_seed = rstats.pin_seed
	mode = "parcours"
	difficulty = rstats.level
	_sync_totals()
	hole_no = n
	return true


## « Continuer » : ferme le menu, et charge d'abord le trou si la ronde vient de la sauvegarde.
func _resume() -> void:
	_close_menu()
	if not _loaded:
		_restore = true
		new_hole(int(round_course.first_seed) + hole_no - 1)


## Nouveau trou. La construction du terrain 3D prend plusieurs secondes sur téléphone : on montre
## d'abord un écran de chargement (deux images pour qu'il s'affiche), puis on construit le trou.
var _loading_id := 0
var _loaded := false ## le trou de la ronde en cours est construit (faux tant qu'on est au menu de départ)
var _restore := false ## le prochain trou chargé reprend là où la sauvegarde l'a laissé


func new_hole(s: int) -> void:
	if mode != "parcours" or ui == null or not is_node_ready():
		_load_hole(s) # au démarrage, l'écran de lancement couvre déjà le chargement
		return
	_loading_id += 1
	var id := _loading_id
	var title: String = round_course.get("name", "Parcours")
	var n := s - int(round_course.get("first_seed", s)) + 1
	ui.show_loading(title, "Trou %d · chargement du terrain…" % n, _hole_facts(n))
	await get_tree().process_frame
	await get_tree().process_frame
	if id != _loading_id:
		return # un autre trou a été demandé entre-temps
	_load_hole(s)
	# Quelques images encore sous l'écran de chargement : le premier rendu du trou et des effets
	# (shaders préparés) se fait ici, pas pendant le survol ou au premier atterrissage
	course_view.prewarm()
	for i in 4:
		await get_tree().process_frame
	course_view.end_prewarm()
	if id != _loading_id:
		return
	ui.hide_loading()


func _load_hole(s: int) -> void:
	seed_value = s
	_adapter_entre_trous()
	_pace_grace = PACE_GRACE_S
	_drop = -1.0
	_awaiting = false
	_next_left = -1.0
	_celebrate = -1.0
	_splash_t = -1.0
	ui.relief_panel.close()
	_inset_pending = Callable()
	ui.hide_banner()
	ui.continue_btn.visible = false
	ui.continue_btn.text = "Coup suivant"
	ui.tap_pad.disabled = false
	ui.impact_inset.clear()
	_clear_putt_report()
	if mode == "parcours":
		hole_no = s - int(round_course.get("first_seed", s)) + 1
		play = CourseCatalog.make_hole(round_course, hole_no, pin_seed)
		_loaded = not bench_on
		var live := not bench_on and _restore and rstats.hole_no == hole_no and rstats.has_live()
		if live:
			var pending := rstats.restore_live(play)
			if pending != null and play.play(pending) == "":
				_note_shot()
				if not play.holed:
					rstats.note_live(play)
		elif not bench_on:
			rstats.begin_hole(hole_no, play.course.par)
		_restore = false
		if not bench_on: # le banc d'essai ne touche pas à la ronde en cours
			rstats.save_round()
	else:
		play = HolePlay.putting(s)
	green_view.set_green(play.green, style if view3d else "colors")
	if mode == "parcours":
		course_view.set_course(play.course)
		ui.minimap.set_course(play.course)
		ui.shot_panel.map.share(ui.minimap)
		ui.strip.share(ui.minimap)
		# Le sol du trou suivant se calcule en arrière-plan pendant qu'on joue celui-ci
		if hole_no < rstats.last_hole():
			var nxt := CourseCatalog.make_hole(round_course, hole_no + 1, pin_seed)
			if nxt != null:
				course_view.prefetch(nxt.course)
	holed = false
	trail.clear()
	flight_trail.clear()
	_trail_landed = false
	_green_timer = -1.0
	ui.meter.cancel()
	ui.meter.enabled = true
	ui.pow_label.text = "Force : –"
	_prepare_next_shot()
	if mode == "putting":
		ui.seed_label.text = "Green n° %d · même numéro = même green pour tes amis" % s
		say("" if ui.coach_enabled else ("Glisse le doigt sur le green" if view3d else "Touche le green") + " pour viser, puis 3 touches sur FRAPPER.")
	else:
		var c := play.course
		ui.seed_label.text = "%s · trou %d/%d · normale %d · %s" % [round_course.get("name", ""), hole_no,
			int(round_course.get("holes", 18)), c.par, Fmt.yards(c.length)]
		say("" if ui.coach_enabled else "Choisis ton bâton, vise en glissant le doigt, puis 3 touches sur FRAPPER.")
	_update_hud()
	if play.holed: # reprise : le coup interrompu est entré dans le trou
		_sync_from_play()
		ui.meter.enabled = false
		_awaiting = true
		ui.tap_pad.disabled = true
		_finish_holed()
	elif play.relief_pending: # reprise : la balle est à l'eau, il reste à choisir d'où jouer
		_awaiting = true
		ui.meter.enabled = false
		ui.tap_pad.disabled = true
		course_view.skip_flyover()
		_open_relief()


## Après chaque coup : viser le drapeau, choisir le bon bâton ou le bon mode de jauge.
func _prepare_next_shot() -> void:
	mate = null
	ui.set_note("")
	_sync_from_play()
	chip = false
	var h := play.hole_world()
	aim = atan2(h.y - play.y, h.x - play.x)
	_show_active_view()
	if play.on_green_area():
		_auto_mode()
	else:
		_auto_style()
		_auto_club()
		_aim_around_trees()
	_update_controls()
	_update_hud()


## Trou en coude (ex. trou 6 de Longchamp) : si des arbres cachent le drapeau et qu'il est hors de
## portée, on vise d'abord l'axe de l'allée à la portée du bâton, comme un vrai golfeur.
func _aim_around_trees() -> void:
	var m := play.course.map
	var carry := _preview_carry()
	if m == null or play.distance_to_hole() <= carry * 1.05:
		return
	var h := play.hole_world()
	var ball := Vector2(play.x, play.y)
	if _trees_on_line(ball, h) < 2:
		return
	var pts: Array = m.data.get("axe", [])
	if pts.is_empty():
		return
	var k0 := 0
	for k in pts.size():
		if Vector2(pts[k][0], pts[k][1]).distance_to(ball) < Vector2(pts[k0][0], pts[k0][1]).distance_to(ball):
			k0 = k
	var best := Vector2.INF
	var best_d := 0.0
	for k in range(k0, pts.size()):
		var p := Vector2(pts[k][0], pts[k][1])
		var dd := p.distance_to(ball)
		if dd <= carry * 0.97 and dd > best_d:
			best = p
			best_d = dd
	if best != Vector2.INF and best_d > 40.0:
		aim = atan2(best.y - ball.y, best.x - ball.x)


## Nombre de grands arbres dont la couronne coupe la ligne de la balle au drapeau.
func _trees_on_line(a: Vector2, b: Vector2) -> int:
	var tf := play.course.trees()
	var n := 0
	var seen := {}
	var dist := a.distance_to(b)
	var t := 30.0
	while t < dist - 25.0:
		var p := a.lerp(b, t / dist)
		for i in tf.near(p.x, p.y):
			if seen.has(i) or tf.th[i] < 10.0:
				continue
			if Vector2(tf.tx[i], tf.ty[i]).distance_to(p) < tf.tr[i] * 0.8:
				seen[i] = true
				n += 1
		t += 4.0
	return n


func _sync_from_play() -> void:
	ball_x = play.green_x()
	ball_y = play.green_y()
	if play.putt != null:
		ball_z = play.putt.zc - PuttSim.BALL_R # négatif : la balle descend dans le trou
	else:
		# Altitude du parcours pendant le vol seulement : au repos, la balle est posée au sol
		# (sinon, sur un green en hauteur, la vue du green la dessinait des mètres au-dessus)
		ball_z = play.flight.z if play.flight != null and play.is_moving() else 0.0
	holed = play.holed


func _show_active_view() -> void:
	world.camera.current = true


func _update_controls() -> void:
	var full := full_shot()
	ui.set_full_shot(full)
	var here := _styles_here()
	if not Shot.style_allowed(style_full, club) or not style_full in here:
		style_full = Shot.Style.FULL
	for i in ui.style_buttons.size():
		var ok := Shot.style_allowed(i as Shot.Style, club)
		var why := "Pas avec %s" % Clubs.LIST[club].name.to_lower()
		ui.set_style_row(i, i in here, i == style_full, ok, why)
	ui.style_detail.text = "Ici : " + ", ".join(here.map(func(k: int) -> String: return Shot.STYLE_NAMES[k].to_lower()))
	ui.spin_ball.set_values(spin_ctl, side_ctl)
	var rec := _recommended_club()
	for i in ui.club_buttons.size():
		var ci := i + 1
		ui.set_club_card(i, Fmt.yards(_preview_carry(ci)), ci == club, ci < _min_club(), "CONSEILLÉ" if ci == rec else "")
	ui.spin_ball.enabled = ui.meter.phase == PowerMeter.Phase.IDLE
	ui.spin_label.text = SpinBall.describe(spin_ctl, side_ctl)
	var lg := Shot.make_full(0.0, club, 1, 0).ctl_long()
	if lg > 0.3 and (spin_ctl != 0 or side_ctl != 0):
		ui.spin_label.text += "\n%s : effet ×%s, jauge plus rapide" % [Clubs.LIST[club].name, ("%.1f" % (1.0 + lg)).replace(".", ",")]
	ui.set_shot_setup(Shot.STYLE_NAMES[style_full], spin_ctl, side_ctl)
	ui.b_chip.visible = mode == "parcours" and play.can_chip() and not play.holed
	ui.b_chip.set_pressed_no_signal(chip)
	ui.meter.idle_text = "Touche FRAPPER 3 fois, puis trace la ligne" if full else "Touche FRAPPER 3 fois"
	ui.coach_idle = "Vise, puis touche FRAPPER pour lancer l'élan" if full else "Glisse sur le green pour viser, puis touche FRAPPER"
	ui.meter.target_lv = -1.0 # pas de force conseillée sur la jauge (demande de Sébastien)
	ui.meter.queue_redraw()
	var tmpl := _template_shot() if full else Shot.make(0.0, mode_ft, 1, 0)
	ui.meter.down_us = tmpl.down_time_us()
	ui.meter.over_us = tmpl.over_us()
	if not full or not _short_shot():
		reach = 100
	ui.set_reach_row(full and _short_shot(), reach, func(r: int) -> String: return "0–%s" % Fmt.yards(_preview_carry() * r / 100.0))
	ui.meter.snap = Shot.FULL_SNAP if full and reach == 100 else 1.0
	ui.b_style.visible = view3d and _partner_ready()
	ui.legend.visible = putting_view() and not view3d
	ui.b_high.visible = view3d and mate == null and (putting_view() or play.distance_to_hole() < HIGH_VIEW_M)
	if full:
		ui.meter.text_for_level = func(lv: float) -> String:
			if lv >= Shot.FULL_SNAP and reach == 100:
				lv = 1.0
			lv *= reach / 100.0
			var vol := "vol " if style_full == Shot.Style.CHIP or style_full == Shot.Style.BUMP else ""
			return "%d %% · %s%s" % [roundi(maxf(lv, 0.0) * 100.0), vol, Fmt.yards(_preview_carry() * maxf(lv, 0.0))]
		ui.meter.tick_text = func(q: float) -> String: return Fmt.yards(_preview_carry() * q * reach / 100.0)
		var cl: Dictionary = Clubs.LIST[club]
		ui.set_club(cl.short, cl.name, "%s de vol" % Fmt.yards(_preview_carry()))
	else:
		ui.meter.text_for_level = func(lv: float) -> String: return Fmt.feet(mode_ft * Shot.FT * maxf(lv, 0.0))
		ui.meter.tick_text = func(q: float) -> String: return Fmt.feet(mode_ft * Shot.FT * q)


# ---------------------------------------------------------------- le coup
	_refresh_lie() # le bâton ou le type de coup a pu changer : la pénalité aussi


func _on_power_set(lv: float) -> void:
	if full_shot():
		ui.pow_label.text = "Force : %d %%" % (100 if lv >= Shot.FULL_SNAP and reach == 100 else roundi(lv * reach))
	else:
		ui.pow_label.text = "Force : %s sur plat" % Fmt.feet(mode_ft * Shot.FT * lv)


func _on_struck(up_us: int, down_us: int) -> void:
	# (le tracé du coup précédent reste affiché un instant : seul un tracé EN COURS bloque la frappe)
	if is_rolling() or play.holed or ui.trace_overlay.is_active():
		return
	var full := full_shot()
	if full:
		# Coup complet : après les 3 touches, la ligne apparaît; le coup part à la fin du temps
		_pending_taps = PackedInt32Array([up_us, down_us])
		ui.meter.enabled = false
		_start_trace()
		return
	_launch(up_us, down_us, PackedInt32Array(), PackedInt32Array())


func _launch(up_us: int, down_us: int, line: PackedInt32Array, trace: PackedInt32Array) -> void:
	var full := full_shot()
	var shot := Shot.make_full(aim, club, up_us, down_us, false, style_full, spin_ctl, side_ctl) if full \
		else Shot.make(aim, mode_ft, up_us, down_us)
	shot.difficulty = difficulty
	# Filet de sécurité : des touchers aux limites de la jauge ne doivent jamais faire refuser le coup
	shot.up_us = clampi(shot.up_us, 1, Shot.UP_US - 1)
	shot.down_us = clampi(shot.down_us, 0, shot.down_time_us() + shot.over_us())
	if full:
		shot.reach = reach
	if full and not line.is_empty():
		shot.line = line
		shot.trace = trace
		shot.touch = ui.trace_overlay.touch
	start_x = ball_x
	start_y = ball_y
	shot_aim = shot.aim()
	aim = shot.aim() # on garde exactement l'angle envoyé (arrondi au micro-radian)
	if mode == "parcours":
		rstats.note_live(play, shot)
	var err := play.begin(shot)
	if err != "":
		if mode == "parcours":
			rstats.note_live(play)
		say("Coup refusé : " + err)
		ui.pow_label.text = "Coup refusé : " + err
		ui.meter.enabled = true
		return
	if mode == "parcours":
		rstats.save_round() # le coup est joué : fermer le jeu pendant le vol ne l'annule pas
	var ms := roundi(shot.late_s() * 1000.0)
	var timing := "parfait" if ms == 0 else "%d ms %s" % [absi(ms), "trop tôt" if ms < 0 else "trop tard"]
	if full:
		# 3e touche = angle de la face par rapport à ta visée (la cible); le tracé = le path
		var face := rad_to_deg(shot.face_error())
		var sw := HolePlay.swing_for(shot)
		# La force et la distance qu'elle vise (sans vent ni pente) : la jauge est calibrée sur la portée
		ui.pow_label.text = "%d %% = %s · %s · face %s" % [roundi(shot.level() * 100.0), Fmt.yards(_preview_carry() * shot.level()), timing, _face_name(face)]
		if not shot.line.is_empty():
			ui.pow_label.text += " · tracé : %s" % SwingTrace.grade_name(sw.quality).to_lower()
		# L'analyse du coup attend que la balle soit arrêtée : elle ne doit pas cacher l'action
		var tol := SwingTrace.tolerance(shot.touch, SwingTrace.level_tolerance(shot))
		_inset_pending = func() -> void:
			ui.impact_inset.show_shot(face, sw, not shot.line.is_empty(), shot.line, shot.trace, tol, shot.club)
	else:
		ui.pow_label.text = "Force : %s · %s (%s°)" % [Fmt.feet(shot.power_m()), timing,
			Fmt.comma("%.1f" % rad_to_deg(shot.face_error()))]
	# En vue 3D, la balle part quand le bâton la frappe (après la montée et la descente)
	# L'ampleur de l'élan suit la jauge : petit chip = petit élan ; fer droit hors du green = geste de putt
	var amp := shot.level()
	if shot.style == Shot.Style.CHIP or shot.style == Shot.Style.BUMP:
		amp *= 0.6
	if shot.club == 0:
		amp = 0.15 + 0.15 * amp
	_hold = world.golfer.swing(amp) if world.golfer.visible and full else 0.0
	if _hold <= 0.0:
		_play_strike()
		_buzz(35 if full else 15, 0.6 if full else 0.3)
	trail = PackedVector2Array([Vector2(ball_x, ball_y)])
	flight_trail = PackedVector3Array()
	_trail_landed = false
	_acc = 0.0
	_swished = false
	ui.meter.enabled = false
	say("")
	_update_hud()


## La balle roule : à quelle distance du centre du trou passera-t-elle, si elle continue ainsi (m) ? INF si elle s'éloigne
## ou si elle va s'arrêter avant. Sert à la caméra et au ralenti seulement.
func hole_pass() -> float:
	var v: Vector2
	if play.putt != null:
		v = Vector2(play.putt.vx, play.putt.vy)
	elif play.flight != null and play.flight.phase == FlightSim.Phase.ROLL:
		v = Vector2(play.flight.vx, play.flight.vy)
	else:
		return INF
	var g := play.green
	var x := play.green_x()
	var y := play.green_y()
	var to := Vector2(g.hole_x - x, g.hole_y - y)
	if v.length() < 0.02 or to.length() < 0.001:
		return 0.0 if to.length() < SLOWMO_NEAR else INF
	var u := v.normalized()
	var along := to.dot(u)
	if along < -SLOWMO_NEAR:
		return INF
	var gr := g.gradient(x, y)
	var brake := g.green_decel() + PuttSim.ROLL * PuttSim.G * (gr[0] * u.x + gr[1] * u.y)
	if brake > 0.0 and v.length_squared() / (2.0 * brake) < along - PuttSim.HOLE_R:
		return INF
	return absf(to.cross(u))


## Vitesse à laquelle on regarde le coup : le choix du joueur, ou le ralenti si la balle frôle le trou.
func shot_speed() -> float:
	if not is_rolling() or _hold > 0.0:
		return 1.0
	var d := play.distance_to_hole()
	if d < SLOWMO_RADIUS and hole_pass() < SLOWMO_NEAR:
		return SLOWMO
	# Vitesse normale en arrivant près du trou : on ne manque pas la fin d'un putt accéléré
	return lerpf(1.0, float(play_speed), smoothstep(0.6, 1.8, d)) if hole_pass() < 0.6 else float(play_speed)


func _toggle_speed() -> void:
	play_speed = SPEEDS[(SPEEDS.find(play_speed) + 1) % SPEEDS.size()]
	ui.set_speed(play_speed)
	_save_settings()


# ---------------------------------------------------------------- le putt du partenaire (core/partner_putt.gd)

var play_speed := 1
var mate: PuttSim ## la balle du partenaire, pendant qu'on la regarde
var mate_from := Vector2.ZERO
var _mate_used := "" ## endroit où on l'a déjà regardé : une seule fois par putt
var _mate_task := -1
var _mate_acc := 0.0
var _mate_wait := 0.0
const MATE_BEFORE_S := 0.7 ## le temps de voir d'où il putte
const MATE_AFTER_S := 1.1


func _mate_key() -> String:
	return "%s/%d/%d/%.2f/%.2f" % [seed_value, pin_seed, play.strokes, play.x, play.y]


func _partner_ready() -> bool:
	return mode == "parcours" and play != null and putting_view() and not play.holed and not play.relief_pending and mate == null \
		and play.distance_to_hole() > PartnerPutt.MIN_M and _mate_used != _mate_key()


func _watch_partner() -> void:
	if not _partner_ready() or is_rolling() or _mate_task >= 0 or ui.meter.phase != PowerMeter.Phase.IDLE:
		return
	var key := _mate_key()
	_mate_used = key
	var g := play.green
	var c := play.course
	var from := PartnerPutt.spot(g, ball_x, ball_y, difficulty, hole_no + play.strokes)
	ui.b_style.visible = false
	_clear_putt_report()
	if from == Vector2.INF:
		say("Pas de partenaire bien placé pour ce putt.")
		return
	_mate_task = WorkerThreadPool.add_task(func() -> void:
		_partner_go.call_deferred(key, from, PartnerPutt.shot(g, c, from)))


func _partner_go(key: String, from: Vector2, shot: Shot) -> void:
	if _mate_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_mate_task)
		_mate_task = -1
	if key != _mate_key() or is_rolling() or ui.meter.phase != PowerMeter.Phase.IDLE:
		return
	mate_from = from
	mate = PartnerPutt.roll(play.green, play.course, from, shot)
	ui.b_high.visible = false
	_mate_acc = 0.0
	_mate_wait = -MATE_BEFORE_S
	ui.set_note("Ton partenaire putte droit au trou, d'un autre angle")


func _tick_partner(delta: float) -> void:
	if mate == null:
		return
	if menu != null and menu.visible:
		return
	if _mate_wait < 0.0:
		_mate_wait += delta
		if _mate_wait >= 0.0:
			_mate_wait = 0.0
			sound.play("putt", -6.0)
		return
	if mate.rolling:
		_mate_acc += minf(delta, 0.05) * play_speed
		while _mate_acc >= PuttSim.DT and mate.rolling:
			mate.step()
			_mate_acc -= PuttSim.DT
		return
	_mate_wait += delta
	if _mate_wait >= MATE_AFTER_S:
		_end_partner()


func _end_partner() -> void:
	mate = null
	ui.set_note("")
	_update_controls()
	_update_hud()


func _play_strike() -> void:
	sound.strike(play.shots[-1], play.flight.lie if play.flight != null else Course.Surface.GREEN)


func _process(delta: float) -> void:
	sound.on_course = menu != null and not menu.visible
	sound.wind_ms = Vector2(play.course.wind_x, play.course.wind_y).length() if play != null and play.course != null else 0.0
	_update_render_freeze()
	_tick_landing()
	_tick_partner(delta)
	ui.b_fast.visible = is_rolling() and _hold <= 0.0 or mate != null
	# Coup complet : les commandes se rangent dès que la balle part, et reviennent au coup suivant
	var full_in_play := play != null and play.putt == null and play.flight != null \
		and ((is_rolling() and _hold <= 0.0) or _awaiting or _drop >= 0.0)
	# Pendant le survol du trou aussi : un toucher sur FRAPPER y lançait l'élan sans qu'on voie la balle (vidéo du 26 déc.)
	var choosing := play != null and play.relief_pending
	ui.show_controls(not full_in_play and not choosing and world.flyover_t < 0.0 and mate == null \
		and not (GameUI.split_on and ui.continue_btn.visible))
	_refresh_shot_panel(delta)
	if in_splash():
		_splash_t -= delta
		if _splash_t < 0.0:
			_open_relief()
	_tick_celebration(delta)
	_tick_next_hole(delta)
	if _green_timer >= 0.0:
		_green_timer -= delta
		if _green_timer < 0.0:
			_prepare_next_shot()
			_update_hud()
	if _drop >= 0.0:
		_animate_drop(delta)
		return
	if not is_rolling():
		return
	if _hold > 0.0:
		_hold -= delta
		if _hold <= Sound.SWISH_LEAD and not _swished:
			_swished = true
			if play.shots[-1].club != 0:
				sound.play("elan", lerpf(-26.0, -11.0, clampf(play.shots[-1].level(), 0.0, 1.0)))
		if _hold > 0.0:
			return
		_play_strike()
	# La simulation avance au rythme du temps réel, mais toujours par pas FIXES :
	# le résultat ne dépend pas du nombre d'images par seconde.
	# Ralenti quand la balle arrive au bord du trou : on la voit tomber
	_acc += minf(delta, 0.05) * shot_speed()
	var pin_before := play.flight != null and play.flight.pin_hit
	while _acc >= PuttSim.DT and play.is_moving():
		_ball_sounds.before(play)
		play.step()
		_ball_sounds.after()
		_acc -= PuttSim.DT
	if play.flight != null and play.flight.pin_hit and not pin_before: # le toc vient de _ball_sounds
		_buzz(40, 0.6)
	if play.holed:
		# La physique a fini (balle dans le trou). À l'écran, on la laisse descendre en douceur jusqu'au fond.
		_drop_from = Vector3(ball_x, ball_y, ball_z)
		if play.putt != null:
			_drop_v = Vector3(play.putt.vx, play.putt.vy, play.putt.vz)
		else:
			# Chip ou coup complet : ball_z est une altitude du parcours, la coupe compte depuis le green
			var f := play.flight
			ball_z = clampf(ball_z - play.course.height(f.x, f.y), -PuttSim.CUP_DEPTH, 0.0)
			_drop_v = Vector3(f.vx, f.vy, f.vz)
		_cup_sounded = false
		_drop = 0.0
		return
	_sync_from_play()
	if play.putt != null:
		if trail.is_empty() or Vector2(ball_x, ball_y).distance_to(trail[-1]) > 0.08:
			trail.append(Vector2(ball_x, ball_y))
	elif play.flight != null:
		# La trace s'arrête au premier contact avec le sol : les rebonds dessinaient un « V » à l'écran
		var p := Vector3(play.x, play.flight.z, play.y)
		if not _trail_landed and (flight_trail.is_empty() or p.distance_to(flight_trail[-1]) > 0.5):
			flight_trail.append(p)
		if play.flight.bounces > 0 or play.flight.phase != FlightSim.Phase.AIR:
			_trail_landed = true
	if not play.is_moving():
		_finish()
	_update_hud()


## Pendant la jauge et le tracé, rien ne bouge dans la 3D : on garde la dernière image au lieu de
## la redessiner à chaque fois. Le téléphone ne dessine alors que la jauge, qui reste bien fluide
## (comme au putting, où la scène est légère). L'heure des touchers ne dépend pas des images.
var _force_render := 0
var _frozen := false


func _update_render_freeze() -> void:
	# Vue d'élan : coups complets en vue 3D seulement (jamais au putting)
	var swinging_now := ui.meter.phase != PowerMeter.Phase.IDLE or ui.trace_overlay.is_active()
	world.swing_view = swinging_now and view3d and full_shot() and not is_rolling() and not play.holed
	# On fige la 3D seulement quand la caméra est posée dans la vue d'élan
	var freeze := swinging_now and world.swing_settled() \
		and not is_rolling() and _drop < 0.0 and _force_render <= 0
	# Menu ouvert : la 3D est cachée (ou assombrie, en pause), inutile de la redessiner. La pile dure plus longtemps.
	var in_menu := menu != null and menu.visible
	if world.map_open: # la carte ne bouge que si on la touche
		freeze = _force_render <= 0
	if in_menu:
		freeze = _force_render <= 0
		_pace_grace = PACE_GRACE_S
	if _force_render > 0:
		_force_render -= 1
	# Écrans à 120 Hz : 60 images/s régulières plutôt que 45 à 55 irrégulières (et moins de chauffe).
	# Pendant la jauge et le tracé, aucune limite : les touchers restent lus aussi souvent qu'avant
	# (la précision du swing ne change pas), et la 3D est figée de toute façon.
	var swinging := ui.meter.phase != PowerMeter.Phase.IDLE or ui.trace_overlay.is_active()
	Engine.max_fps = 0 if swinging else (60 if in_menu else _pace_cap())
	if freeze != _frozen:
		_frozen = freeze
		if not freeze:
			# La 3D reprend après l'élan (image figée) : les premières images sont lentes le temps que la carte
			# graphique remonte en fréquence ; le régulateur ne les compte pas (sinon : 40 images/s tout le vol)
			_pace_grace = maxf(_pace_grace, PACE_RESUME_S)
		ui.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if freeze else SubViewport.UPDATE_ALWAYS


## Cadence régulière (purement visuelle) : un écran à 120 Hz n'affiche bien que 120, 60, 40 ou 30 images/s.
## Le jeu vise 60 images/s bien régulières. Le banc d'essai du 19 déc. (S24 Ultra) a montré que la carte
## graphique tient ce budget (12 à 13 ms par image) : les 40 images/s venaient de l'ancien repli, qui
## basculait à 40 dès quelques images lentes et y restait 8 s.
## Maintenant, si des images arrivent en retard de façon soutenue, on baisse d'abord un peu la résolution
## de la 3D (par pas de 5 %, jusqu'à 75 %), et on la remonte quand tout redevient fluide. Le repli à
## 40 images/s ne sert qu'en dernier recours, quand la résolution est déjà au plus bas.
const PACE_LATE_S := 0.0205 ## image en retard : un rafraîchissement de 120 Hz manqué au-delà de 60
const PACE_WINDOW := 1.5 ## durée d'une fenêtre de mesure (s)
var _pace := 60
var _pace_t := 0.0 ## temps passé dans la fenêtre actuelle (s)
var _pace_n := 0 ## images dans la fenêtre
var _pace_late := 0 ## images en retard dans la fenêtre
var _pace_calm := 0.0 ## temps passé sans retard notable (s)
var _pace_grace := 0.0 ## (s) début de trou : pas de repli (shaders et images du trou qui se préparent)
var _pace_work := 0.0 ## somme des temps de travail de la carte graphique dans la fenêtre (ms)
## Après un changement de trou, les premières images sont lentes le temps que le téléphone prépare les
## shaders et envoie les images du trou : le régulateur ne les compte pas (vidéo du trou 5, 21 déc. :
## il basculait à 40 images/s au départ et y restait pendant tout le vol).
const PACE_GRACE_S := 4.0
## À 40 images/s, on revient à 60 dès que la carte graphique n'a plus besoin que de ce temps par image (ms),
## même pendant un vol (changer de cadence ne coûte rien, contrairement à la résolution).
const PACE_BACK_MS := 12.5
## Après l'élan, la 3D figée reprend : pas de repli pendant ce temps (s)
const PACE_RESUME_S := 1.2
## À 40 images/s, on réessaie 60 après ce temps sans retard (s), même pendant un vol ; si 60 ne tient pas
## (repli de nouveau peu après), l'attente double, jusqu'à PACE_RETRY_MAX. Vidéo du 24 déc. au soir : bloqué
## à 40 pendant 20 s et plus, parce qu'à 40 la carte graphique ralentit sa fréquence et que son temps par
## image (18 à 22 ms) ne repassait jamais sous PACE_BACK_MS.
const PACE_RETRY_S := 4.5
const PACE_RETRY_MAX := 24.0
var _pace_retry := PACE_RETRY_S
var _pace_since60 := 99.0 ## temps passé à 60 depuis le dernier retour (s)
## (2 janv.) Téléphone qui chauffe (vidéo du 2 janv., trou 7 après 13 min : 40 images/s, carte graphique à
## 18-22 ms pour des vues qui en prenaient 12-14 au début). Changer la résolution en plein jeu coûte un à-coup
## (24 déc.) ; entre deux trous, pendant le chargement, il ne se voit pas. Donc : si le trou qui finit a passé
## plus d'un quart de son temps à 40 images/s, le suivant se charge avec la 3D un cran plus légère (-10 %,
## jusqu'à 80 %) ; s'il n'y est presque jamais passé, on remonte d'un cran.
const TROU_PART40_BAISSE := 0.25
const TROU_PART40_HAUSSE := 0.03
const TROU_DYN_MIN := 0.8
const TROU_DYN_PAS := 0.1
var _trou_t := 0.0 ## temps de jeu mesuré sur le trou (s)
var _trou_t40 := 0.0 ## dont à 40 images/s (s)


func _adapter_entre_trous() -> void:
	var t := _trou_t
	var part := _trou_t40 / t if t > 0.0 else 0.0
	_trou_t = 0.0
	_trou_t40 = 0.0
	if bench_on or t < 20.0: # premier trou, ou trou trop court pour juger
		return
	var avant := ui.dyn_scale
	if part > TROU_PART40_BAISSE:
		ui.dyn_scale = maxf(snappedf(ui.dyn_scale - TROU_DYN_PAS, 0.05), TROU_DYN_MIN)
	elif part < TROU_PART40_HAUSSE:
		ui.dyn_scale = minf(snappedf(ui.dyn_scale + TROU_DYN_PAS, 0.05), 1.0)
	if not is_equal_approx(avant, ui.dyn_scale):
		ui.apply_render_scale()
		# On repart à 60 sur le nouveau trou
		_pace = 60
		_pace_calm = 0.0
		_pace_retry = PACE_RETRY_S


var bench_on := false ## banc d'essai : sans limite de cadence (jusqu'à 120 sur ton écran), pas d'adaptation


func _pace_cap() -> int:
	if bench_on:
		return 0
	var dt := get_process_delta_time()
	if dt <= 0.0 or dt > 0.25: # chargement, retour d'arrière-plan : on ignore
		return _pace
	if _pace_grace > 0.0:
		_pace_grace -= dt
		_pace_t = 0.0
		_pace_n = 0
		_pace_late = 0
		_pace_work = 0.0
		return _pace
	_pace_t += dt
	_pace_n += 1
	_trou_t += dt
	if _pace == 40:
		_trou_t40 += dt
	_pace_work += RenderingServer.viewport_get_measured_render_time_gpu(ui.viewport.get_viewport_rid())
	if dt > (1.0 / 30.0 if _pace == 40 else PACE_LATE_S):
		_pace_late += 1
	if _pace_t < PACE_WINDOW:
		return _pace
	var late := float(_pace_late) / maxf(_pace_n, 1)
	var work := _pace_work / maxf(_pace_n, 1)
	_pace_t = 0.0
	_pace_n = 0
	_pace_late = 0
	_pace_work = 0.0
	var moving := is_rolling()
	if _pace == 60:
		_pace_since60 += PACE_WINDOW
	if late > 0.2:
		_pace_calm = 0.0
		if _pace == 60:
			# D'abord la résolution (jamais pendant un vol : le changement coûte une image)
			if not moving and ui.lower_dyn_scale():
				return _pace
			if ui.dyn_scale <= GameUI.DYN_MIN + 0.001:
				_pace = 40
				# 60 vient d'échouer juste après un essai : on attendra plus longtemps avant le prochain
				_pace_retry = minf(_pace_retry * 2.0, PACE_RETRY_MAX) if _pace_since60 < 10.0 else PACE_RETRY_S
	elif late < 0.04:
		_pace_calm += PACE_WINDOW
		if _pace == 40 and ((work > 0.0 and work < PACE_BACK_MS) or _pace_calm >= _pace_retry):
			_pace = 60 # la scène est redevenue légère, ou on réessaie 60
			_pace_calm = 0.0
			_pace_since60 = 0.0
		elif _pace == 60 and _pace_calm >= 6.0 and not moving and ui.raise_dyn_scale():
			_pace_calm = 0.0
	return _pace


## Balle dans le trou (la physique a fini) : à l'écran, elle continue sur sa lancée dans la coupe, purement
## visuel. Elle tape la paroi, tombe, claque au fond avec un ou deux petits rebonds, puis se pose contre la paroi.
const DROP_MAX_S := 1.4 ## au plus (s)
const CUP_WALL_E := 0.35
const CUP_FLOOR_E := 0.32
var _drop_v := Vector3.ZERO ## vitesse affichée dans la coupe (m/s)
var _cup_sounded := false


func _animate_drop(delta: float) -> void:
	_drop += delta
	var g: Green = play.green
	var r := PuttSim.HOLE_R - PuttSim.BALL_R
	var floor_z := -PuttSim.CUP_DEPTH
	# Le ralenti du bord du trou se relâche en douceur pendant la chute
	var sdt := minf(delta, 0.05) * lerpf(SLOWMO, 1.0, clampf(_drop / 0.5, 0.0, 1.0))
	var n := maxi(1, ceili(sdt / (1.0 / 480.0)))
	var h := sdt / float(n)
	var resting := false
	for i in n:
		_drop_v.z -= PuttSim.G * h
		ball_x += _drop_v.x * h
		ball_y += _drop_v.y * h
		ball_z += _drop_v.z * h
		var dx := ball_x - g.hole_x
		var dy := ball_y - g.hole_y
		var d := sqrt(dx * dx + dy * dy)
		if d > r and d > 1e-6: # la paroi
			var rx := dx / d
			var ry := dy / d
			ball_x = g.hole_x + rx * r
			ball_y = g.hole_y + ry * r
			var vr := _drop_v.x * rx + _drop_v.y * ry
			if vr > 0.0:
				if vr > 0.12 and not _cup_sounded: # ensuite, les petits chocs sont dans l'enregistrement
					sound.play("coupe_paroi", Sound.impact_db(vr, 1.5) - 4.0)
				_drop_v.x -= (1.0 + CUP_WALL_E) * vr * rx
				_drop_v.y -= (1.0 + CUP_WALL_E) * vr * ry
		if ball_z <= floor_z: # le fond
			ball_z = floor_z
			if not _cup_sounded:
				_cup_sounded = true
				sound.play("coupe_fond", 0.0)
			if _drop_v.z < -0.25:
				_drop_v.z = -_drop_v.z * CUP_FLOOR_E
			else:
				_drop_v.z = 0.0
			var k := exp(-7.0 * h) # frottement au fond
			_drop_v.x *= k
			_drop_v.y *= k
			resting = _drop_v.z == 0.0 and Vector2(_drop_v.x, _drop_v.y).length() < 0.03
	if resting or _drop >= DROP_MAX_S:
		var end := Vector3(ball_x, ball_y, floor_z)
		_drop = -1.0
		_finish()
		ball_x = end.x # la physique met la balle au centre : à l'écran, elle reste où elle s'est posée
		ball_y = end.y
		ball_z = end.z
		_update_hud()


func _finish() -> void:
	_sync_from_play()
	if mode == "parcours" and play.course != null:
		_note_shot()
		if not play.holed:
			rstats.note_live(play)
			rstats.save_round()
		if play.penalty != "":
			_buzz(70, 0.8)
	ui.meter.enabled = false
	_awaiting = true # on laisse le temps de lire l'analyse du coup
	ui.continue_btn.visible = true
	ui.tap_pad.disabled = true
	if not OS.has_feature("mobile"): # sur téléphone, le rejeu complet faisait une saccade à chaque fin de coup
		_verify_replay()
	if play.relief_pending:
		_finish_water()
	elif play.flight != null and play.putt == null:
		_finish_full()
	elif play.holed:
		_finish_holed()
	else:
		var g := play.green
		var d := Vector2(ball_x - g.hole_x, ball_y - g.hole_y).length()
		var to_hole := Vector2(g.hole_x - start_x, g.hole_y - start_y)
		var along := Vector2(ball_x - start_x, ball_y - start_y).dot(to_hole) / to_hole.length()
		var where: String = ["", " (dans le collet)", " (dans le rough)"][g.surface_at(ball_x, ball_y)]
		var said := play.penalty
		if said == "":
			said = (("Horseshoe ! La balle a fait le tour du trou. " if play.putt.horseshoe else ("Lèvre ! " if play.putt.lip else "")) + ("Court" if along < to_hole.length() else "Long") +
			", reste " + Fmt.feet(d) + where + ".")
		say(said)
		if play.penalty == "":
			_ask_putt_report()
		_prepare_next_shot()
		# Putt raté : on enchaîne tout de suite (pas de « Coup suivant »), la phrase reste affichée
		var m := ui.msg.text
		_continue()
		say(m)


## Balle à l'eau : on regarde le plouf un instant, puis le joueur choisit d'où il joue (game/relief_panel.gd).
const SPLASH_S := 1.5
var _splash_t := -1.0


func in_splash() -> bool:
	return _splash_t >= 0.0


func _finish_water() -> void:
	ui.continue_btn.visible = false
	_inset_pending = Callable()
	say("")
	sound.play("splash")
	course_view.splash(Vector3(play.splash_x, course_view.water_level(), play.splash_y))
	flight_trail.clear()
	trail.clear()
	_splash_t = SPLASH_S


func _open_relief() -> void:
	var options := {}
	for kind: int in Relief.KINDS:
		var p := play.relief_spot(kind)
		if p == Relief.NONE:
			continue
		var surf := play.course.surface_at(p.x, p.y)
		var d := Course.dist(p.x, p.y, play.course.hole_x, play.course.hole_y)
		var lie: String = Course.SURFACE_NAMES[surf]
		options[kind] = {"dist": Fmt.feet(d) if surf == Course.Surface.GREEN else Fmt.yards(d),
			"lie": lie.left(1).to_upper() + lie.substr(1)}
	# Reprise d'une partie : le dernier choix regardé ; sinon le drop latéral, le plus courant
	var first := Relief.REPLAY
	for kind: int in [play.shots[-1].relief, Relief.LATERAL, Relief.LINE]:
		if options.has(kind):
			first = kind
			break
	_pick_relief(first)
	ui.relief_panel.open(options, play.strokes + 1, first)


## Pose la balle selon ce choix, pour voir le coup à jouer. On peut encore changer.
func _pick_relief(kind: int) -> void:
	if not play.choose_relief(kind):
		return
	play.putt = null # la balle n'est plus sur le green d'où elle a roulé
	ui.relief_panel.select(kind)
	rstats.note_live(play)
	rstats.save_round()
	world.rig.glide()
	_prepare_next_shot()


func _confirm_relief() -> void:
	if not play.relief_pending:
		return
	sound.play("click")
	play.confirm_relief()
	rstats.note_live(play)
	rstats.save_round()
	ui.relief_panel.close()
	_continue()
	_update_controls()
	_update_hud()


## Analyse du putt raté (core/putt_report.gd) : calculée sur un autre cœur pendant qu'on prépare le putt suivant.
var _putt_job := 0 ## numéro de la dernière analyse demandée (une plus ancienne est ignorée)
var _putt_tasks: Array[int] = []


func _ask_putt_report() -> void:
	_putt_job += 1
	var job := _putt_job
	var shot: Shot = play.shots[-1]
	var g := play.green
	var c := play.course
	var x := start_x
	var y := start_y
	_putt_tasks.append(WorkerThreadPool.add_task(func() -> void:
		_apply_putt_report.call_deferred(job, PuttReport.analyse(g, c, x, y, shot))))


func _apply_putt_report(job: int, r: Dictionary) -> void:
	for t in _putt_tasks.duplicate():
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
			_putt_tasks.erase(t)
	if job != _putt_job or r.is_empty() or is_rolling() or ui.meter.phase != PowerMeter.Phase.IDLE:
		return
	ui.show_putt_card(PuttWords.title(r), PuttWords.rows(r))


func _clear_putt_report() -> void:
	_putt_job += 1
	ui.hide_putt_card()


## La balle est arrêtée : le coup entre dans les statistiques du trou.
func _note_shot() -> void:
	var surf := Course.Surface.GREEN if play.holed else play.course.surface_at(play.x, play.y)
	rstats.note_shot(play.shots.size(), play.strokes, surf, play.penalty != "",
		Course.dist(play.last_x, play.last_y, play.x, play.y))


var _inset_pending := Callable()


func _show_inset() -> void:
	if _inset_pending.is_valid():
		_inset_pending.call()
		_inset_pending = Callable()


## Balle dans le trou : on laisse voir la balle tomber et se poser au fond, puis la bannière du
## score arrive en fondu (en haut, compacte), puis le bouton « Trou suivant » et son compte à rebours.
const CELEB_BANNER_S := 0.8
const CELEB_BUTTON_S := 1.9
var _celebrate := -1.0


func _tick_celebration(delta: float) -> void:
	if _celebrate < 0.0:
		return
	var before := _celebrate
	_celebrate += delta
	if before < CELEB_BANNER_S and _celebrate >= CELEB_BANNER_S:
		var par := play.course.par if mode == "parcours" else 0
		var title := Fmt.score_name(play.strokes, par) if mode == "parcours" else ("1 putt !" if play.strokes == 1 else "%d putts" % play.strokes)
		var sub := ("Trou %d · %d coup%s" % [hole_no, play.strokes, "s" if play.strokes > 1 else ""]) if mode == "parcours" else "Dans le trou"
		if mode == "parcours" and _hole_record:
			sub += " · record du trou !"
		ui.show_banner(title, sub)
		if play.flight != null and play.putt == null: # coup roulé dans le trou depuis l'allée : l'analyse
			_show_inset()
			_show_report(play.flight)
	if before < CELEB_BUTTON_S and _celebrate >= CELEB_BUTTON_S:
		_celebrate = -1.0
		_next_left = AUTO_NEXT_S
		ui.continue_btn.text = "Trou suivant · %d" % ceili(AUTO_NEXT_S)
		ui.continue_btn.visible = true
		ui.continue_btn.modulate.a = 0.0
		create_tween().tween_property(ui.continue_btn, "modulate:a", 1.0, 0.35)


## Trou fini : on passe au suivant tout seul après ce délai (ou tout de suite avec le bouton).
const AUTO_NEXT_S := 6.0
var _next_left := -1.0


func _next_hole() -> void:
	_next_left = -1.0
	if is_rolling():
		return
	if mode == "parcours" and hole_no >= rstats.last_hole():
		_awaiting = false
		ui.continue_btn.visible = false
		_end_round()
		return
	new_hole(seed_value + 1)


func _tick_next_hole(delta: float) -> void:
	if _next_left < 0.0 or menu.visible:
		return
	_next_left -= delta
	ui.continue_btn.text = "Trou suivant · %d" % ceili(maxf(_next_left, 0.0))
	if _next_left <= 0.0:
		_next_hole()


## Passe au coup suivant : on efface toute l'analyse du coup précédent.
func _continue() -> void:
	if not _awaiting or play.relief_pending:
		return
	if play.holed:
		_next_hole()
		return
	_awaiting = false
	flight_trail.clear() # le tracé du coup précédent disparaît au coup suivant
	ui.continue_btn.visible = false
	ui.tap_pad.disabled = false
	ui.impact_inset.clear()
	ui.pow_label.text = ""
	ui.meter.cancel()
	ui.meter.clear_hit()
	ui.meter.enabled = not play.holed
	if not play.holed:
		say("")


func _notification(what: int) -> void:
	# Bouton « retour » du téléphone : ouvre le menu (ou revient à l'accueil du menu)
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and menu != null:
		if menu.visible:
			if not menu.go_back():
				if not _loaded:
					get_tree().quit() # premier écran, rien de chargé : on sort, comme dans les autres applications
				elif menu.b_resume.visible:
					_resume()
		elif world.map_open:
			_close_map()
		else:
			open_menu()


func _finish_full() -> void:
	var f := play.flight
	if play.holed:
		_finish_holed() # l'analyse viendra avec la bannière, après la célébration
		return
	_show_inset()
	_show_report(f)
	if play.penalty != "":
		ui.set_result(play.penalty, "", ui.pow_label.text)
		say("")
		flight_trail.clear()
		_prepare_next_shot()
		return
	if play.holed:
		_finish_holed()
		return
	var surf := play.course.surface_at(play.x, play.y)
	var total := Course.dist(f.start_x, f.start_y, play.x, play.y)
	# La carte de résultat (game/ui.gd) : le vol et le total en gros, puis le lie et ce qui reste
	var left := Fmt.yards(play.distance_to_hole()) if not play.on_green_area() else Fmt.feet(play.distance_to_hole())
	var lie_txt: String = Course.SURFACE_NAMES[surf]
	ui.set_result("%s de vol · %s au total" % [Fmt.yards(f.carry), Fmt.yards(total)],
		("Poteau ! " if f.pin_hit else ("Lèvre ! " if f.lip else ("Dans les arbres ! " if f.in_leaves or f.tree_hits > 0 else ""))) + "%s · reste %s" % [lie_txt.left(1).to_upper() + lie_txt.substr(1), left],
		ui.pow_label.text)
	say("")
	if play.on_green_area():
		_green_timer = ON_GREEN_DELAY # on laisse voir la balle arriver, puis vue de putting
		var h := play.hole_world()
		aim = atan2(h.y - play.y, h.x - play.x)
	else:
		_prepare_next_shot()


## Bilan du coup dans l'encadré : vol prévu, effet du lie, de la précision et du terrain.
func _show_report(f: FlightSim) -> void:
	if f == null or play.shots.is_empty() or not ui.impact_inset.has_content:
		return
	var shot: Shot = play.shots[-1]
	ui.impact_inset.set_spin(f.spin_summary(), shot)
	var title := "%s à %d %%" % [Clubs.LIST[shot.club].name, roundi(minf(shot.level(), 1.0) * 100.0)]
	if shot.style != Shot.Style.FULL:
		title += " · " + Shot.STYLE_NAMES[shot.style].to_lower()
	title += " : vol prévu"
	# Le bilan rejoue le vol trois fois (calcul inchangé) : sur un autre cœur, pour que l'image ne
	# gèle pas à l'arrêt de la balle. Il s'affiche dès qu'il est prêt (quelques centièmes de seconde).
	var golfer := play.golfer
	var sw := HolePlay.swing_for(shot)
	var lie := f.lie
	var carry := f.carry
	var trees := f.in_leaves or f.tree_hits > 0
	var wx := play.course.wind_x
	var wy := play.course.wind_y
	_report_job += 1
	var job := _report_job
	_release_report_tasks()
	_report_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var r := ShotReport.breakdown(shot, golfer, sw, lie, carry)
		# Le terrain en deux : le vent seul, puis la pente, l'altitude et les arbres
		var with_wind := ShotReport.wind_carry(shot, golfer, sw, lie, wx, wy)
		var with_prec: float = r.base + r.lie + r.precision
		r.wind = with_wind - with_prec
		r.ground = carry - with_wind
		r.lie_name = Course.SURFACE_NAMES[lie]
		r.trees = trees
		_apply_report.call_deferred(job, r, title)))


var _report_job := 0 ## numéro du dernier bilan demandé (un bilan plus ancien est ignoré)
var _report_tasks: Array[int] = []


func _apply_report(job: int, r: Dictionary, title: String) -> void:
	_release_report_tasks()
	if job == _report_job and ui.impact_inset.has_content:
		ui.impact_inset.set_report(r, title)


func _release_report_tasks() -> void:
	for t in _report_tasks.duplicate():
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
			_report_tasks.erase(t)


func _finish_holed() -> void:
	if not _cup_sounded: # au putting, le son part quand la balle claque au fond (_animate_drop)
		sound.play("coupe_fond")
	_cup_sounded = false
	ui.continue_btn.visible = false # il arrive après la bannière (_tick_celebration)
	_celebrate = 0.0
	if mode == "putting":
		stat_holes += 1
		stat_strokes += play.strokes
	if mode == "parcours":
		var putts := 0
		for sh in play.shots:
			if sh.kind == Shot.Kind.PUTT:
				putts += 1
		var last: Shot = play.shots[-1]
		rstats.finish_hole(play.strokes, putts, Course.dist(play.last_x, play.last_y, play.course.hole_x, play.course.hole_y)
			if last.kind == Shot.Kind.PUTT else 0.0)
		_sync_totals()
		rstats.save_hole_shots(play.shots)
		_hole_record = rstats.record_hole()
		rstats.save_round()
		_buzz(400 if play.strokes == 1 else 90, 1.0)
		say("") # la bannière du score arrive après la chute
	else:
		say("")
	_update_controls()


## Vérification anti-triche, en petit : on rejoue le trou à partir des seuls gestes
## du joueur, comme le fera le serveur, et on compare avec ce que le téléphone a montré.
func _verify_replay() -> void:
	if not OS.is_debug_build():
		return
	var r: Dictionary
	if mode == "putting":
		r = HoleReplay.replay(seed_value, play.shots)
	elif not round_course.is_empty():
		r = HoleReplay.replay_entry(round_course, hole_no, play.shots, pin_seed)
	else:
		r = HoleReplay.replay_full(seed_value, play.shots, null, pin_seed)
	var same: bool = r.ok and r.x == play.x and r.y == play.y and r.holed == play.holed and r.putts == play.strokes
	print("[rejeu] %s %d, %d coup(s) : %s" % [mode, seed_value, play.shots.size(), "identique" if same else "DIFFÉRENT %s" % r])


# ---------------------------------------------------------------- jauge, bâton et visée

func set_mode(m: int) -> void:
	if ui.meter.phase != PowerMeter.Phase.IDLE:
		ui.mode_buttons[mode_ft].button_pressed = true
		return
	mode_ft = m
	ui.meter.mode_ft = m
	ui.mode_buttons[m].button_pressed = true
	_update_controls()


func _auto_mode() -> void:
	# Le plus petit mode qui couvre la distance avec de la marge
	var ft := play.distance_to_hole() / Shot.FT
	for m: int in Shot.MODES:
		if m >= ft * 1.6:
			set_mode(m)
			return
	set_mode(Shot.MODES[-1])


## Les coups proposés à cet endroit (distance au drapeau et lie).
func _styles_here() -> Array:
	if play == null or play.course == null:
		return [Shot.Style.FULL]
	return Shot.styles_for(play.distance_to_hole(), play.course.surface_at(play.x, play.y))


## Nouvel emplacement : le coup le plus naturel ici (chip près du green, sinon complet).
func _auto_style() -> void:
	var here := _styles_here()
	style_full = here[0]
	spin_ctl = 0
	side_ctl = 0


func _auto_club() -> void:
	_set_club(_recommended_club())
	_auto_reach()
	_update_controls()


## Le plus court bâton qui porte au moins jusqu'au drapeau (bois 1 au maximum), avec les distances du niveau
## de la ronde (elles étaient toujours celles du niveau Pro : bâton trop long en Élite). Distance pure :
## au joueur d'ajuster (dénivelé, vent, lie, frappe). Marqué « CONSEILLÉ » dans le sac.
func _recommended_club() -> int:
	if play == null or play.course == null:
		return club
	var d := play.distance_to_hole()
	var best := _min_club()
	for c in range(_min_club(), Clubs.count()):
		if FlightSim.full_carry(c, difficulty) >= d * 0.95:
			best = c
	return best


## Coup court autour du green : la jauge a trois portées, comme au putting.
func _short_shot() -> bool:
	return Shot.short_style(style_full) and play != null and play.distance_to_hole() < SHORT_M


## Portée proposée : la plus courte qui garde de la marge. Un chip vole environ la moitié du chemin et roule le reste ;
## on ne dit pas la force, seulement l'échelle de la jauge.
func _auto_reach() -> void:
	reach = 100
	if not _short_shot():
		return
	var full := _preview_carry()
	for r: int in Shot.REACHES:
		if full * r / 100.0 >= play.distance_to_hole() * (0.6 if style_full in [Shot.Style.CHIP, Shot.Style.BUMP] else 0.95):
			reach = r


func _set_reach(r: int) -> void:
	if ui.meter.phase != PowerMeter.Phase.IDLE or is_rolling():
		return
	reach = r
	_update_controls()
	_update_hud()


## Le plus long bâton permis ici (le bois 1 seulement au départ).
func _min_club() -> int:
	if play == null or play.course == null:
		return Clubs.DRIVER
	return Clubs.first_on(play.course.surface_at(play.x, play.y))


func _set_club(c: int) -> void:
	if ui.meter.phase != PowerMeter.Phase.IDLE:
		return
	club = clampi(c, _min_club(), Clubs.count() - 1)
	_update_controls()


## Coup complet « modèle » avec les réglages choisis (pour la vitesse de la jauge et la portée).
func _template_shot() -> Shot:
	var s := Shot.make_full(0.0, club, 1, 0, false, style_full, spin_ctl, side_ctl)
	s.difficulty = difficulty
	return s


## Distance visée (m) : le drapeau s'il est à portée du bâton, sinon le point de chute à pleine
## puissance. La cible, c'est toujours le drapeau : un chip à 6 verges vise à 6 verges, pas à 33.
func aim_carry() -> float:
	return minf(_preview_carry(), play.distance_to_hole())


## Force conseillée (0 à 1) pour arriver au drapeau, en tenant compte du dénivelé (distance jouée).
## La portée suit exactement la jauge (calibrée bâton par bâton : FlightSim.effort).
func suggested_power() -> float:
	var full := _preview_carry()
	return clampf(play.plays_like() / maxf(full, 1.0), 0.0, 1.0) if full > 0.0 else 1.0


## Portée estimée à pleine puissance avec les réglages choisis (calculée par la vraie physique).
func _preview_carry(c := -1) -> float:
	if c < 0:
		c = club
	var key := "%d/%d/%d/%d/%d" % [c, style_full, spin_ctl, side_ctl, difficulty]
	if not _carry_cache.has(key):
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		var t := _template_shot()
		var full := Shot.make_full(PI / 2.0, c, Shot.UP_US - 1, 0, false, style_full, spin_ctl, side_ctl)
		full.difficulty = difficulty
		full.down_us = t.down_time_us()
		f.start(full, Golfer.new())
		while f.phase == FlightSim.Phase.AIR:
			f.step()
		_carry_cache[key] = f.carry
	return _carry_cache[key]


## Pastille du lie (game/ui.gd) : sol, pénalité moyenne avec le bâton choisi, pente et dénivelé.
## Mini-carte : en parcours, en vue 3D, hors du green ; la balle, la visée et la portée du bâton.
func _refresh_minimap() -> void:
	var show := mode == "parcours" and view3d and not putting_view() and not play.holed and not ui.shot_panel.visible
	ui.minimap.visible = show and not GameUI.split_on
	ui.strip.visible = show and GameUI.split_on and full_shot()
	ui.b_view.visible = not full_shot() and not ui.shot_panel.visible
	if show:
		# Pendant le vol, seule la balle bouge : la visée s'efface
		for m: MiniMap in [ui.minimap, ui.strip]:
			m.set_state(Vector2(play.x, play.y), aim, 0.0 if play.is_moving() else aim_carry(),
				Vector2(play.course.hole_x, play.course.hole_y), landing_water != LandingPreview.Water.NONE)


## Carte plein écran, pendant qu'on règle le coup.
func _open_map() -> void:
	if not full_shot() or is_rolling() or _awaiting or play.holed or world.flyover_t >= 0.0 \
			or ui.meter.phase != PowerMeter.Phase.IDLE or ui.trace_overlay.is_active():
		return
	sound.play("click")
	world.map_open = true
	_set_view(false)
	ui.open_map()
	_refresh_map()


func _close_map() -> void:
	if not world.map_open:
		return
	sound.play("click")
	world.map_open = false
	ui.close_map()
	_set_view(true)
	_update_hud()
	_force_render = 30


func _map_club(step: int) -> void:
	sound.play("click")
	_set_club(club + step)
	_update_hud()
	_refresh_map()


func _refresh_map() -> void:
	_force_render = 3
	var carry := aim_carry()
	var at := Vector2(play.x + cos(aim) * carry, play.y + sin(aim) * carry)
	var left := at.distance_to(play.hole_world())
	var warn := ""
	match landing_water:
		LandingPreview.Water.IN:
			warn = "Eau à l'arrivée"
		LandingPreview.Water.NEAR:
			warn = "Eau tout près de l'arrivée"
	ui.map_screen.set_info("Trou %d" % hole_no, "Touche pour viser · deux doigts pour zoomer", Clubs.LIST[club].name,
		Fmt.yards(carry), Fmt.yards(left) if left > 1.0 else "–", Fmt.yards(play.distance_to_hole()), warn)


## Écran partagé : le panneau du bas pendant le vol, le survol et le putt du partenaire.
func _refresh_shot_panel(delta: float) -> void:
	var p := ui.shot_panel
	ui.show_shot_panel(play != null and not ui.controls_shown() and not play.relief_pending)
	if not p.visible:
		return
	ui.b_fast.visible = false # le même bouton, en plus grand, est dans le panneau
	ui.minimap.visible = false
	ui.strip.visible = false
	ui.b_view.visible = false
	p.map.set_state(Vector2(play.x, play.y), aim, 0.0, Vector2(play.course.hole_x, play.course.hole_y))
	if mate != null:
		p.show_partner(ui.b_fast.text)
	elif world.flyover_t >= 0.0:
		p.show_hole(ui.hole_title.text if mode != "parcours" else "Trou %s" % ui.hole_badge.text, str(play.course.par), play.distance_to_hole())
	elif not ui.result_rows.is_empty():
		p.show_result(ui.result_sub.text, ui.result_rows)
	elif play.holed:
		p.show_result("", [["Coups", str(play.strokes)], ["Normale", str(play.course.par)]])
	elif play.flight != null:
		var f := play.flight
		var air := f.phase == FlightSim.Phase.AIR and is_rolling()
		p.show_flight(delta, "En vol" if air else ("Elle roule" if is_rolling() else "Arrêtée"),
			Course.dist(play.last_x, play.last_y, play.x, play.y), f.z - play.course.height(play.x, play.y) if air else 0.0,
			Vector3(f.vx, f.vy, f.vz).length() if is_rolling() else 0.0, ui.b_fast.text)


## Eau à l'arrivée du coup préparé (core/landing_preview.gd), sur un autre cœur : un calcul à
## la fois, et le dernier réglage demandé dès que le précédent est fini. Pendant qu'on tourne la visée, l'ancienne
## alerte reste affichée ; après un changement de bâton ou de place, on attend la nouvelle.
var _landing_key := ""
var _landing_task := -1


func _tick_landing() -> void:
	if _landing_task >= 0 or play == null or play.course == null or play.holed or is_rolling() or _awaiting \
			or not full_shot() or ui.meter.phase != PowerMeter.Phase.IDLE or ui.trace_overlay.is_active():
		return
	var lv := aim_carry() / maxf(_preview_carry(), 0.1)
	var setup := "%d/%d/%d/%d/%d/%.2f/%.2f/%s" % [club, style_full, spin_ctl, side_ctl, difficulty, play.x, play.y, seed_value]
	var key := "%s|%.4f" % [setup, aim]
	if key == _landing_key:
		return
	if not _landing_key.begins_with(setup + "|"):
		landing_water = LandingPreview.Water.NONE
	_landing_key = key
	var s := Shot.make_full(aim, club, clampi(roundi(lv * Shot.UP_US), 1, Shot.UP_US - 1), 0, false, style_full, spin_ctl, side_ctl)
	s.difficulty = difficulty
	var c := play.course
	var x := play.x
	var y := play.y
	var half := Shot.from_dict(s.to_dict())
	half.up_us = Shot.UP_US / 2
	_landing_task = WorkerThreadPool.add_task(func() -> void:
		# La calibration de la jauge (24 vols, voir FlightSim.effort) se prépare ici : au premier coup à force
		# partielle avec un bâton, elle se faisait à l'impact et l'image se figeait
		FlightSim.effort(half)
		_landing_done.call_deferred(key, LandingPreview.water(c, x, y, s)))


func _landing_done(key: String, r: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_landing_task)
	_landing_task = -1
	if key != _landing_key:
		return
	landing_water = r
	_force_render = maxi(_force_render, 3)
	if world.map_open:
		_refresh_map()
	_refresh_minimap()


## Fermeture : on attend les calculs en cours sur les autres cœurs, qui lisent le parcours.
func _exit_tree() -> void:
	if _landing_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_landing_task)
		_landing_task = -1
	if _mate_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_mate_task)
		_mate_task = -1
	for t: int in _putt_tasks + _report_tasks + _lie_tasks.values():
		WorkerThreadPool.wait_for_task_completion(t)
	_putt_tasks.clear()
	_report_tasks.clear()
	_lie_tasks.clear()


func _refresh_lie() -> void:
	if mode == "putting" or play == null or play.holed or play.on_green_area() and not (chip and play.can_chip()):
		ui.set_lie(-1, 1.0, "", false)
		return
	var gr := play.course.gradient(play.x, play.y)
	var along := (gr[0] * cos(aim) + gr[1] * sin(aim)) * 100.0
	var slope := "À plat" if absf(along) < 1.0 else ("Monte de %d %%" % roundi(along) if along > 0 else "Descend de %d %%" % roundi(-along))
	var surf := play.course.surface_at(play.x, play.y)
	var touchy: bool = FlightSim.LIE[surf][3] > 1.05 # la face tourne plus facilement : frappe plus délicate
	ui.set_lie(surf, _lie_ratio(surf), slope, touchy)


## Effet moyen du lie sur la distance, avec le bâton et le type de coup choisis : la vraie physique
## rejoue un coup parfait à pleine puissance sur terrain plat, depuis l'allée puis depuis ce sol
## (comme le bilan du coup). Purement informatif. Calculé sur un autre cœur : NAN en attendant.
var _lie_cache := {}
var _lie_tasks := {}


func _lie_ratio(lie: int) -> float:
	if lie in [Course.Surface.TEE, Course.Surface.FAIRWAY, Course.Surface.GREEN, Course.Surface.WATER]:
		return 1.0
	var key := "%d/%d/%d/%d/%d/%d" % [club, style_full, spin_ctl, side_ctl, difficulty, lie]
	if _lie_cache.has(key):
		return _lie_cache[key]
	if not _lie_tasks.has(key):
		var full := Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, 0, false, style_full, spin_ctl, side_ctl)
		full.difficulty = difficulty
		full.down_us = _template_shot().down_time_us()
		_lie_tasks[key] = WorkerThreadPool.add_task(func() -> void:
			var a := _flat_carry(full, Course.Surface.FAIRWAY)
			var b := _flat_carry(full, lie)
			_lie_done.call_deferred(key, b / maxf(a, 0.1)))
	return NAN


static func _flat_carry(shot: Shot, lie: int) -> float:
	var f := FlightSim.new(Course.flat(), 0.0, 0.0)
	f.lie = lie as Course.Surface
	f.start(Shot.from_dict(shot.to_dict()), Golfer.new())
	var n := 0
	while f.phase == FlightSim.Phase.AIR and n < 100000:
		f.step()
		n += 1
	return f.carry


func _lie_done(key: String, ratio: float) -> void:
	if _lie_tasks.has(key):
		WorkerThreadPool.wait_for_task_completion(_lie_tasks[key])
		_lie_tasks.erase(key)
	_lie_cache[key] = ratio
	_refresh_lie()


static func _face_name(face_deg: float) -> String:
	if absf(face_deg) < 0.25:
		return "square"
	return "%s° %s" % [Fmt.comma("%.1f" % absf(face_deg)), "ouverte" if face_deg > 0.0 else "fermée"]


func _start_trace() -> void:
	var line := SwingTrace.random_line(Time.get_ticks_usec() & 0x7FFFFFFF) # une nouvelle ligne à chaque coup
	_line = line
	ui.impact_inset.clear()
	ui.trace_overlay.tol_scale = SwingTrace.level_tolerance(_template_shot())
	ui.trace_overlay.note = ui.meter._verdict
	ui.trace_overlay.note_col = ui.meter._verdict_col
	ui.trace_overlay.start(line, SwingTrace.time_limit_ms(_template_shot()))
	say("")


func _on_trace_done(trace: PackedInt32Array) -> void:
	if _pending_taps.size() != 2:
		return
	var taps := _pending_taps
	_pending_taps = PackedInt32Array()
	ui.meter.enabled = true
	_launch(taps[0], taps[1], _line, trace)
	_line = PackedInt32Array()


func _set_style_full(i: int) -> void:
	if ui.meter.phase != PowerMeter.Phase.IDLE:
		_update_controls()
		return
	style_full = i as Shot.Style
	_auto_reach()
	_update_controls()


func _set_fx(sp: int, sd: int) -> void:
	if ui.meter.phase != PowerMeter.Phase.IDLE:
		return
	spin_ctl = clampi(sp, -Shot.CTL_MAX, Shot.CTL_MAX)
	side_ctl = clampi(sd, -Shot.CTL_MAX, Shot.CTL_MAX)
	_update_controls()


func _nudge(dir: float) -> void:
	if not is_rolling():
		aim += deg_to_rad(dir * (0.2 if play.on_green_area() else 0.5))
		_update_hud()


func _on_view_input(e: InputEvent) -> void:
	if is_rolling() or play.holed or play.relief_pending or _green_timer >= 0.0:
		return
	var mb := e as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		_drag_x = mb.position.x
		if mb.pressed and not view3d:
			_aim_at(mb.position)
		return
	var mm := e as InputEventMouseMotion
	if mm != null and _dragging:
		if view3d:
			var k := 0.0009 if putting_view() else 0.0015
			aim += (mm.position.x - _drag_x) * k # glisser vers la droite = viser à droite
			_drag_x = mm.position.x
		else:
			_aim_at(mm.position)
		_update_hud()


func _aim_at(screen_pos: Vector2) -> void:
	if putting_view():
		var p := green_view.screen_to_green(screen_pos)
		if Vector2(p.x - ball_x, p.y - ball_y).length() > 0.3:
			aim = atan2(p.y - ball_y, p.x - ball_x)
	else:
		var p := course_view.screen_to_course(screen_pos)
		if Vector2(p.x - play.x, p.y - play.y).length() > 2.0:
			aim = atan2(p.y - play.y, p.x - play.x)
	_update_hud()


# ---------------------------------------------------------------- affichage

func say(t: String) -> void:
	ui.msg.text = t


func _update_hud() -> void:
	_force_render = 3 # la visée a pu changer : on redessine la 3D
	var d := play.distance_to_hole()
	var on_green := play.on_green_area()
	if mode == "putting":
		ui.set_hole_info("GREEN N° %d" % seed_value, "Putt %d · moy. %s" % [play.strokes + 1,
			Fmt.comma("%.2f" % (float(stat_strokes) / stat_holes)) if stat_holes > 0 else "–"])
		ui.set_distance("–" if play.holed else Fmt.feet(d), "au trou")
		ui.set_wind(0.0, 0.0, 0.0, "Green\n%s pi" % Fmt.comma(str(play.green.stimp)))
	else:
		var par := play.course.par
		var diff := stat_strokes - stat_par
		var score := "Pair" if diff == 0 else "%+d" % diff
		ui.set_hole_info("TROU %d · NORMALE %d" % [hole_no, par],
			"Coup %d · %s" % [play.strokes + (0 if play.holed or is_rolling() or (_awaiting and not play.relief_pending) else 1), "Score " + score if stat_holes > 0 else _hole_length()])
		var sub := "au trou" if on_green else "au drapeau"
		var dz := play.elevation_to_hole() if not on_green else 0.0
		if not on_green and not play.holed and absf(dz) >= 0.9144:
			# Distance jouée : un drapeau plus haut se joue plus long (règle des caddies)
			sub = "joue %s (%s %s)" % [Fmt.yards(play.plays_like()), "▲" if dz > 0.0 else "▼", Fmt.yards(absf(dz))]
		ui.set_distance("–" if play.holed else (Fmt.feet(d) if on_green else Fmt.yards(d)), sub)
		if on_green:
			ui.set_wind(0.0, 0.0, 0.0, "Green\n%s pi" % Fmt.comma(str(play.green.stimp)))
		else:
			ui.set_wind(play.course.wind_x, play.course.wind_y, aim)
	_refresh_minimap()
	_refresh_lie()
	if play.holed:
		ui.aim_label.text = ""
		return
	var h := play.hole_world()
	if is_rolling():
		return # le texte reste celui du coup joué
	var off := rad_to_deg(wrapf(aim - atan2(h.y - play.y, h.x - play.x), -PI, PI))
	if absf(off) < 0.05:
		ui.aim_label.text = "Au drapeau" if not on_green else "Au trou"
	else:
		ui.aim_label.text = "%s° à %s" % [Fmt.comma("%.1f" % absf(off)), "droite" if off > 0 else "gauche"]


# ---------------------------------------------------------------- menu

func _make_menu() -> void:
	menu = MainMenu.new()
	menu.records_source = rstats.load_records
	add_child(menu)
	var look := GolferLook.new()
	look.load_saved()
	world.golfer.dress(look)
	menu.golfer_page.setup(look)
	menu.golfer_page.changed.connect(func():
		sound.play("click")
		look.save()
		world.golfer.dress(look))
	menu.set_audio_labels(sound.music_on, sound.sfx_on)
	menu.set_grass_label(grass_3d)
	menu.b_grass.pressed.connect(func():
		sound.play("click")
		grass_3d = not grass_3d
		course_view.grass_enabled = grass_3d
		menu.set_grass_label(grass_3d)
		_save_settings())
	menu.set_vibe_label(vibrate_on)
	menu.b_vibe.pressed.connect(func():
		vibrate_on = not vibrate_on
		menu.set_vibe_label(vibrate_on)
		_buzz(40, 0.7)
		_save_settings())
	menu.set_coach_label(ui.coach_enabled)
	menu.b_coach.pressed.connect(func():
		sound.play("click")
		ui.coach_enabled = not ui.coach_enabled
		menu.set_coach_label(ui.coach_enabled)
		_save_settings())
	menu.scorecard.connect(func():
		sound.play("click")
		_close_menu()
		open_scorecard())
	menu.set_arbres_label(TreeModels.legers)
	menu.b_arbres.pressed.connect(func():
		sound.play("click")
		TreeModels.set_legers(not TreeModels.legers)
		menu.set_arbres_label(TreeModels.legers)
		_save_settings())
	menu.set_fps_label(show_fps)
	ui.fps_label.visible = show_fps
	menu.b_fps.pressed.connect(func():
		sound.play("click")
		show_fps = not show_fps
		ui.fps_label.visible = show_fps
		menu.set_fps_label(show_fps)
		_save_settings())
	menu.bench.connect(func():
		sound.play("click")
		_close_menu()
		var b := Bench.new()
		b.main = self
		add_child(b))
	menu.set_sens_label(_horizontal)
	menu.sens_chosen.connect(func(horizontal: bool):
		sound.play("click")
		_horizontal = horizontal
		menu.set_sens_label(horizontal)
		_save_settings()
		landscape.choose(horizontal))
	menu.set_split_label(ui.split_wanted)
	menu.split_chosen.connect(func(on: bool):
		sound.play("click")
		ui.split_wanted = on
		menu.set_split_label(on)
		_save_settings()
		ui.refresh_split()
		_force_render = 6)
	menu.set_quality_label(ui.render_quality)
	menu.quality_chosen.connect(func(q: int):
		sound.play("click")
		ui.render_quality = q
		# Économie : arbres légers aussi (sans les grappes de feuilles), au trou suivant ; on peut les remettre
		if q == 2 and not TreeModels.legers:
			TreeModels.set_legers(true)
			menu.set_arbres_label(true)
		ui.dyn_scale = 1.0
		ui.apply_render_scale()
		course_view.realtime_shadows = ui.render_quality == 1
		course_view.apply_shadows()
		menu.set_quality_label(ui.render_quality)
		_force_render = 3 # menu de pause : le jeu reste visible derrière
		_save_settings())
	ui.hud.visible = false
	menu.restart.connect(func():
		sound.play("click")
		if not is_rolling():
			if play.strokes > 0:
				rstats.restart_hole()
				_sync_totals()
			new_hole(seed_value)
		_close_menu())
	var courses := _courses()
	menu.tee = _tee
	menu.set_courses(courses)
	menu.set_level(level_choice)
	menu.level_chosen.connect(func(i: int):
		sound.play("click")
		level_choice = i # la ronde en cours garde le sien
		menu.set_level(i)
		_save_settings())
	menu.course_chosen.connect(func(i: int, format: String):
		sound.play("click")
		if is_rolling():
			return
		var e: Dictionary = courses[i]
		if e.id == "hasard": # un nouveau parcours surprise à chaque fois
			e = e.duplicate()
			e.first_seed = (Time.get_ticks_usec() % 900000) * 10 + 7
		_tee = menu.tee
		_save_settings()
		_start_round(CourseCatalog.with_tee(e, _tee), format)
		_close_menu())
	menu.b_putt.visible = false # pas d'entraînement au putting hors parcours dans GolfPro
	menu.resume.connect(func():
		sound.play("click")
		_resume())
	menu.b_music.pressed.connect(func():
		sound.set_music(not sound.music_on)
		menu.set_audio_labels(sound.music_on, sound.sfx_on)
		_save_settings())
	menu.b_sfx.pressed.connect(func():
		sound.sfx_on = not sound.sfx_on
		sound.play("click")
		menu.set_audio_labels(sound.music_on, sound.sfx_on)
		_save_settings())


## Normale de chaque trou de la ronde (vrai parcours : lue dans ses données; sinon : trous joués).
func _round_pars() -> Array:
	var out := []
	var n := int(round_course.get("holes", 18))
	var holes: Array = []
	if round_course.get("kind", "") == "donnees":
		holes = CourseMap.course_data(round_course.get("layout", "longchamp")).get("trous", [])
	for i in n:
		var par := 4
		if i < holes.size():
			par = int(holes[i].get("normale", 4))
		elif i + 1 == hole_no and play != null and play.course != null:
			par = play.course.par
		out.append(par)
	return out


func _today() -> String:
	return Time.get_date_string_from_system()


## La carte de pointage (touche sur la carte du trou, ou dans le menu).
func open_scorecard() -> void:
	if mode != "parcours" or is_rolling():
		return
	var pars := _round_pars()
	var rows := []
	for i in range(rstats.first_hole() - 1, mini(rstats.last_hole(), pars.size())):
		var h: Dictionary = rstats.holes.get(i + 1, {})
		rows.append({"n": i + 1, "par": pars[i], "strokes": int(scores.get(i + 1, -1)), "putts": int(h.get("putts", -1))})
	ui.set_scorecard(rows, hole_no, RoundStats.stats_line(rstats.totals()), str(round_course.get("name", "")))
	ui.open_sheet("pointage")


## Le joueur lance l'élan (1re touche sur FRAPPER).
func _on_swing_started() -> void:
	ui.close_sheets()


func open_menu() -> void:
	if is_rolling():
		return
	ui.close_sheets()
	menu.set_hole(_pause_info())
	menu.open(true, _menu_info(), true)
	ui.hud.visible = false
	_force_render = 3 # une dernière image sans les repères, puis la 3D s'arrête derrière la pause


func _close_menu() -> void:
	menu.visible = false
	ui.hud.visible = true


## Les terrains du menu : les vrais parcours seulement (le nouveau rendu est fait pour eux).
func _courses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in CourseCatalog.list(day_seed, 1):
		if e.kind == "donnees":
			out.append(e)
	return out


## Le parcours de Longchamp (catalogue commun aux deux versions).
func longchamp() -> Dictionary:
	return parcours("longchamp")


## Un terrain du catalogue par son identifiant (Longchamp si inconnu).
func parcours(id: String) -> Dictionary:
	var first := {}
	for e in CourseCatalog.list(day_seed, 1):
		if e.id == id:
			return e
		if e.id == "longchamp":
			first = e
	return first


func _toggle_mode() -> void:
	if is_rolling():
		return
	if mode == "putting":
		_start_round(round_course if not round_course.is_empty() else longchamp())
		return
	mode = "putting"
	stat_holes = 0
	stat_strokes = 0
	stat_par = 0
	new_hole(seed_value)


## Vue du dessus du green : toujours la carte des pentes en couleurs. En 3D : au choix.
func _apply_style() -> void:
	var st := style if view3d else "colors"
	green_view.set_style(st)
	ui.set_legend(st)


func _set_view(v3: bool) -> void:
	if mate != null:
		_end_partner()
	view3d = v3
	ui.b_view.text = "Vue du dessus" if view3d else "Vue 3D"
	_apply_style()
	if play != null:
		_update_controls()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		play_speed = cfg.get_value("affichage", "vitesse", 1)
		if not play_speed in SPEEDS:
			play_speed = 1
		sound.music_on = cfg.get_value("son", "musique", true)
		sound.sfx_on = cfg.get_value("son", "bruitages", true)
		grass_3d = cfg.get_value("affichage", "herbe_3d", true)
		TreeModels.set_legers(cfg.get_value("affichage", "arbres_legers", false))
		show_fps = cfg.get_value("affichage", "fps", false)
		_horizontal = cfg.get_value("affichage", "horizontal", false)
		_split = cfg.get_value("affichage", "partage", true)
		_coach = cfg.get_value("jeu", "aide_pas_a_pas", true)
		vibrate_on = cfg.get_value("jeu", "vibrations", true)
		_quality = clampi(cfg.get_value("affichage", "nettete", 0), 0, GameUI.QUALITY_NAMES.size() - 1)
		_tee = str(cfg.get_value("jeu", "tertre", "blancs"))
		level_choice = clampi(cfg.get_value("jeu", "niveau", Shot.DEFAULT_LEVEL), 0, Shot.LEVELS.size() - 1)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("affichage", "vitesse", play_speed)
	cfg.set_value("son", "musique", sound.music_on)
	cfg.set_value("son", "bruitages", sound.sfx_on)
	cfg.set_value("affichage", "herbe_3d", grass_3d)
	cfg.set_value("affichage", "arbres_legers", TreeModels.legers)
	cfg.set_value("affichage", "fps", show_fps)
	cfg.set_value("affichage", "horizontal", _horizontal)
	cfg.set_value("affichage", "partage", ui.split_wanted)
	cfg.set_value("jeu", "aide_pas_a_pas", ui.coach_enabled)
	cfg.set_value("jeu", "vibrations", vibrate_on)
	cfg.set_value("affichage", "nettete", ui.render_quality)
	cfg.set_value("jeu", "niveau", level_choice)
	cfg.set_value("jeu", "tertre", _tee)
	cfg.save(SETTINGS_PATH)


## Où en est la partie, pour le bouton « Continuer » du menu (« Golf de Longchamp · trou 5 · score +2 »).
func _menu_info() -> String:
	if mode != "parcours":
		return ""
	var diff := stat_strokes - stat_par
	return "%s · trou %d · %s" % [round_course.get("name", ""), hole_no,
		("score " + ("pair" if diff == 0 else "%+d" % diff)) if stat_holes > 0 else "coup %d" % (_strokes_now() + 1)]


## Numéro, normale et longueur (du tertre joué) d'un trou du vrai parcours ({} pour un trou généré).
## Longueur du trou : celle de la carte du club, comme au menu et au chargement ; sinon, celle du terrain.
func _hole_length() -> String:
	var y := int(_hole_facts(hole_no).get("yards", 0))
	return "carte %d v" % y if y > 0 else Fmt.yards(play.course.length)


func _hole_facts(n: int) -> Dictionary:
	if round_course.get("kind", "") != "donnees":
		return {}
	var holes: Array = CourseMap.course_data(round_course.get("layout", "longchamp")).get("trous", [])
	if n < 1 or n > holes.size():
		return {}
	return {"n": n, "par": int(holes[n - 1].get("normale", 4)), "yards": CourseCatalog.hole_yards(round_course, n), "layout": round_course.get("layout", "longchamp")}


## Le trou en cours, pour la pause du menu.
func _pause_info() -> Dictionary:
	var f := _hole_facts(hole_no)
	var diff := stat_strokes - stat_par
	return {"n": hole_no, "par": f.get("par", 4),
		"yards": f.get("yards", 0), "course": round_course.get("name", ""),
		"score": MenuStyle.diff_text(diff) if stat_holes > 0 else "—",
		"stroke": _strokes_now() + 1, "level": Shot.LEVEL_NAMES[rstats.level],
		"layout": round_course.get("layout", "longchamp"), "tee": str(round_course.get("tee", "blancs"))}


## Coups joués sur le trou en cours, même s'il n'est pas encore chargé.
func _strokes_now() -> int:
	return play.strokes if _loaded else rstats.live_strokes()


## Accueil, avec la ronde sauvegardée à reprendre s'il y en a une (au démarrage, après le banc d'essai).
func open_home() -> void:
	_loaded = false
	var waiting := _find_saved_round()
	if waiting:
		menu.set_hole(_pause_info())
	menu.open(waiting, _menu_info() if waiting else "")
	ui.hud.visible = false


## Petite vibration (réglage « Vibrations »). ms : durée; amp : force de 0 à 1.
func _buzz(ms: int, amp: float) -> void:
	if vibrate_on and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, amp)


var _hole_record := false ## le trou qui vient de finir bat le record du joueur sur ce trou
var _summary_to_card := false ## le bilan se ferme pour montrer la carte de pointage
var _round_over := false ## les 18 trous sont joués : fermer le bilan (ou la carte) mène à la ronde suivante


## Le 18e trou est terminé : bilan de la ronde, records, puis une nouvelle ronde.
func _end_round() -> void:
	var t := rstats.totals()
	var rec := rstats.record_round(_today())
	rstats.clear_round()
	var line := ""
	var lv := "%s, %s, départs %s" % [RoundStats.FORMATS[rstats.format][2].to_lower(), Shot.LEVEL_NAMES[rstats.level],
		str(CourseCatalog.TEES[rstats.tee][0]).to_lower()]
	if not rec.official:
		line = "Hors records : trou recommencé"
	elif rec.first:
		line = "Premier record : %s !" % lv
	elif rec.new_best:
		line = "Nouveau record personnel !"
		_buzz(300, 1.0)
	elif int(t.strokes) == int(rec.best_total):
		line = "Tu égales ton record !"
	else:
		line = "Ton record : %d (%s)" % [rec.best_total, "pair" if rec.best_diff == 0 else "%+d" % rec.best_diff]
	ui.set_round_summary(str(round_course.get("name", "")), t, line)
	_round_over = true
	ui.open_sheet("bilan")


## Après le bilan : la carte de pointage si demandée, sinon le choix de la prochaine ronde.
func _after_round() -> void:
	if _summary_to_card:
		_summary_to_card = false
		open_scorecard()
		return
	_round_over = false
	menu.open(false, "")
	menu.show_page("parcours")
	ui.hud.visible = false
