extends SceneTree
## Parcours complet du menu, sans affichage : démarrage sans trou chargé, choix de la ronde, fermeture en plein vol,
## reprise, trou recommencé, fin de ronde. À lancer avec un dossier de données vide (il écrit dans user://) :
## XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://tests/run_menu.gd

var main: Node
var fails := 0


func check(ok: bool, what: String) -> void:
	print("  ok  " if ok else "  ÉCHEC  ", what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run()


func _boot() -> void:
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame


func _until(cond: Callable, limit := 4000) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return false


func _loaded() -> bool:
	return main._loaded and (main.ui._loading == null or not main.ui._loading.visible)


func _stopped() -> bool:
	return not main.is_rolling() and main._drop < 0.0


## Un vrai coup de main.gd : plein élan au bois 1, face droite.
func _hit() -> void:
	var s: Shot = main._template_shot()
	main._launch(900_000, s.down_time_us(), PackedInt32Array(), PackedInt32Array())


## Pose la balle à 30 cm du trou et la rentre.
func _hole_out() -> void:
	var c: Course = main.play.course
	main.play.flight = null
	main.play.putt = null
	main.play.x = c.hole_x - 0.3
	main.play.y = c.hole_y
	main._prepare_next_shot()
	main.set_mode(10)
	var s := Shot.make(main.aim, 10, 300_000, 0)
	main._launch(300_000, s.down_time_us(), PackedInt32Array(), PackedInt32Array())


## Passage à l'horizontale puis retour : chaque bloc doit revenir exactement à sa place.
func _landscape_round_trip() -> void:
	var before := _tree_of(main.ui) + _tree_of(main.menu)
	var size := root.size
	root.size = Vector2i(1170, 540)
	main.landscape.choose(true)
	await process_frame
	check(Landscape.on and root.content_scale_size == Vector2i(2160, 1080), "à l'horizontale : la disposition change")
	check(not main.ui.setup_bar.get_parent() == main.ui.meter.get_parent(), "à l'horizontale : réglages et jauge séparés")
	main.landscape.choose(false)
	root.size = size
	await process_frame
	await process_frame
	check(not Landscape.on and root.content_scale_size == Vector2i(1080, 2160), "retour à la verticale")
	check(_tree_of(main.ui) + _tree_of(main.menu) == before, "retour à la verticale : tous les blocs à leur place")


## Un vrai toucher au centre d'un bouton : il passe par tout ce qui pourrait le couvrir.
func _tap(c: Control) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = root.get_final_transform() * c.get_global_rect().get_center()
		e.global_position = e.position
		root.push_input(e)
		await process_frame


## Chaque commande de l'écran de jeu, touchée pour vrai.
func _touches(where: String) -> void:
	var ui: GameUI = main.ui
	main.world.skip_flyover()
	ui.show_controls(true)
	await process_frame
	await process_frame
	var club: int = main.club
	await _tap(ui.b_club_next)
	check(main.club == club + 1, where + " : bâton suivant")
	await _tap(ui.b_club_prev)
	check(main.club == club, where + " : bâton précédent")
	var aim: float = main.aim
	await _tap(ui.b_right)
	check(not is_equal_approx(main.aim, aim), where + " : visée à droite")
	await _tap(ui.b_left)
	check(is_equal_approx(main.aim, aim), where + " : visée à gauche")
	for e in [[ui.b_club, "club"], [ui.b_shot, "type"], [ui.b_ball, "effet"], [ui.b_hole, "pointage"]]:
		await _tap(e[0])
		check(ui.sheet_open() and ui.sheets()[e[1]].visible, where + " : panneau « %s »" % e[1])
		await _tap(ui.tap_pad)
		check(ui.meter.phase == PowerMeter.Phase.IDLE, where + " : panneau ouvert, FRAPPER ne part pas")
		ui.close_sheets()
	await _map_screen(where)
	await process_frame
	# La jauge reste à sa place, avec ou sans guide, et au-dessus du pouce posé sur FRAPPER
	var y := ui.meter.global_position.y
	ui.coach_enabled = false
	await process_frame
	await process_frame
	check(is_equal_approx(ui.meter.global_position.y, y), where + " : la jauge ne bouge pas sans le guide")
	ui.coach_enabled = true
	check(not ui.meter.get_global_rect().intersects(ui.tap_pad.get_global_rect().grow(60.0 if not Landscape.on else 10.0)), where + " : la jauge est loin de FRAPPER")
	await _tap(ui.tap_pad)
	check(ui.meter.phase == PowerMeter.Phase.UP, where + " : FRAPPER lance l'élan")
	ui.meter.cancel()
	await _tap(ui.b_menu)
	check(main.menu.visible, where + " : pause")
	main.menu.resume.emit()
	await process_frame


func _touch_at(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	main.ui.map_screen._gui_input(e)


func _drag_to(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	main.ui.map_screen._gui_input(e)


## Toucher la carte l'ouvre en grand ; on y vise, on zoome, on change de bâton, et on revient à la 3D.
func _map_screen(where: String) -> void:
	var ui: GameUI = main.ui
	var small: MiniMap = ui.strip if GameUI.split_on else ui.minimap
	check(small.is_visible_in_tree() and ui.strip.is_visible_in_tree() != ui.minimap.is_visible_in_tree(), where + " : une seule carte du trou")
	await _tap(small)
	await process_frame
	var m := ui.map_screen
	check(m.visible and not main.view3d and not ui.hud.visible and is_equal_approx(_view_h(), ui.size.y), where + " : la carte prend tout l'écran")
	var aim: float = main.aim
	var at := m.size * Vector2(0.42, 0.55)
	for p in [m.size * Vector2(0.6, 0.3), at]:
		aim = main.aim
		_touch_at(0, p, true)
		_touch_at(0, p, false)
	check(not is_equal_approx(main.aim, aim), where + " : toucher la carte vise à cet endroit")
	aim = main.aim
	_touch_at(0, m.size * 0.4, true)
	_touch_at(1, m.size * 0.6, true)
	_drag_to(1, m.size * 0.8)
	_drag_to(0, m.size * 0.2)
	_touch_at(1, m.size * 0.8, false)
	_touch_at(0, m.size * 0.2, false)
	check(absf(main.world.map_zoom - 3.0) < 0.05 and is_equal_approx(main.aim, aim), where + " : pincer zoome sans changer la visée")
	var pan: Vector2 = main.world.map_pan
	_touch_at(0, m.size * 0.5, true)
	_drag_to(0, m.size * 0.5 + Vector2(0, 120))
	_touch_at(0, m.size * 0.5 + Vector2(0, 120), false)
	check(not pan.is_equal_approx(main.world.map_pan) and is_equal_approx(main.aim, aim), where + " : glisser déplace la carte")
	var club: int = main.club
	await _tap(m.b_next)
	check(main.club == club + 1, where + " : bâton changé sur la carte")
	await _tap(m.b_prev)
	await _tap(m.b_close)
	check(not m.visible and main.view3d and ui.hud.visible and main.club == club, where + " : retour à la vue 3D")


## Le choix du terrain et du tertre, puis la ronde des bleus reprise après une relance.
func _course_and_tee() -> void:
	var m: MainMenu = main.menu
	m.show_page("parcours")
	await process_frame
	await process_frame
	await _tap(m._course_tiles[1])
	check(m._course_sel == 1 and str(m._course().id) == "val_pinede", "deuxième terrain choisi : Val-Pinède")
	await _tap(m._b_go)
	check(await _until(_loaded) and main.play.course.map.course_name == "val_pinede" and main.round_course.id == "val_pinede", "ronde à Val-Pinède : le trou se charge")
	main.open_menu()
	m.show_page("parcours")
	await process_frame
	await process_frame
	await _tap(m._course_tiles[0])
	await _tap(m._tee_buttons[2])
	check(m.tee == "bleus", "tertre : les bleus")
	m._format = "18"
	await _tap(m._b_go)
	await process_frame
	await process_frame
	await _tap(m._ask.find_children("*", "Button", true, false)[0]) # « Remplacer ta ronde ? » : COMMENCER
	check(await _until(func() -> bool: return main.round_course.id == "longchamp" and _loaded()), "ronde des bleus : le trou se charge")
	var want := CourseMap.tee_pos("longchamp", 1, "bleus")
	check(want.length() > 5.0 and Vector2(main.play.x, main.play.y).distance_to(want) < 0.5 and main.rstats.tee == "bleus", "ronde des bleus : la balle est au tertre bleu")
	_hit()
	await process_frame
	main.free()
	await _boot()
	check(main.menu.tee == "bleus" and main.menu._hole_info.get("tee", "") == "bleus", "relance : toujours des bleus")
	main.menu.resume.emit()
	check(await _until(_loaded) and main.play.course.tee_x == want.x and main.play.course.tee_y == want.y, "reprise : le trou a son tertre bleu")
	main.rstats.restarted = []
	main.rstats.holes[main.hole_no] = {"strokes": 4, "par": 4, "putts": 2, "fairway": 1, "gir": 1, "penalties": 0}
	main.rstats.record_hole()
	var r: Dictionary = main.rstats.load_records()
	check(RoundStats.hole_best(r, "longchamp@bleus", 1, RoundStats.NO_LEVEL) == 4 and RoundStats.hole_best(r, "longchamp", 1, RoundStats.NO_LEVEL) == -1, "records séparés par tertre")


## « Mon golfeur » : chaque choix s'applique au golfeur de la partie et se retrouve à la relance.
func _golfer_page() -> void:
	var m: MainMenu = main.menu
	var body: GolferBody = main.world.golfer
	var start := GolferLook.new()
	check(body.look.styles == start.styles and body.look.colors == start.colors, "golfeur : celui d'origine au départ")
	var missing := []
	for hat in GolferLook.STYLES.chapeau:
		for k in GolferLook.STYLES:
			for s in GolferLook.STYLES[k]:
				var l := GolferLook.new()
				l.styles.chapeau = hat[0]
				l.styles[k] = s[0]
				for p in l.pieces():
					if GolferLook.mesh(p) == null and not p in missing:
						missing.append(p)
	check(missing.is_empty(), "golfeur : toutes les pièces existent %s" % [missing])
	var ball := body.ball_local
	await _tap(m.tab_buttons()["golfeur"])
	await process_frame
	await process_frame
	check(m.page("golfeur").visible, "golfeur : l'onglet ouvre la page")
	var pg := m.golfer_page
	await _tap(pg._tabs[1])
	await process_frame
	await process_frame
	var hair := pg._pages[1].get_node("Style_coiffure").find_children("*", "Button", true, false)
	await _tap(hair[2])
	check(body.look.styles.coiffure == "pics" and body.look.pieces().has("cheveux_pics_bas"), "golfeur : coiffure touchée, coiffure en partie")
	await _tap(pg._tabs[2])
	await process_frame
	await process_frame
	var cloth := pg._pages[2].get_node("Couleur_polo")
	var parts := cloth.get_child(0).get_children()
	await _tap(parts[3])
	await process_frame
	await _tap((cloth.get_child(1) as GridContainer).get_child(7))
	check(body.look.colors.pantalon == GolferLook.CLOTH[7] and body.look.colors.polo == start.colors.polo, "golfeur : seul le pantalon change de couleur")
	await _tap(pg.b_swing)
	check(pg.preview.golfer.is_swinging(), "golfeur : l'aperçu montre l'élan")
	check(body.ball_local == ball, "golfeur : l'apparence ne déplace pas la balle")
	main.free()
	await _boot()
	check(main.world.golfer.look.styles.coiffure == "pics" and main.world.golfer.look.colors.pantalon == GolferLook.CLOTH[7], "golfeur : choix gardés à la relance")
	var cfg := ConfigFile.new()
	cfg.set_value("styles", "chapeau", "inconnu")
	cfg.set_value("couleurs", "polo", 12)
	cfg.save("user://golfeur_abime.cfg")
	var bad := GolferLook.new()
	bad.load_saved("user://golfeur_abime.cfg")
	check(bad.styles == start.styles and bad.colors == start.colors, "golfeur : fichier abîmé, golfeur de départ")


## Glisser le doigt du centre d'un bloc fait défiler la page ; un simple toucher agit toujours.
func _scrolls(page: String, from: Control, what: String) -> void:
	var m: MainMenu = main.menu
	var scroll := m.page(page).find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	# Assez de contenu pour défiler, quelle que soit la page
	var extra := Control.new()
	extra.custom_minimum_size.y = 3000
	scroll.get_child(0).add_child(extra)
	await process_frame
	await process_frame
	scroll.scroll_vertical = 0
	var xf := root.get_final_transform()
	var at := from.get_global_rect().get_center()
	for k in 12:
		var e: InputEvent
		if k == 0 or k == 11:
			e = InputEventScreenTouch.new()
			e.pressed = k == 0
		else:
			e = InputEventScreenDrag.new()
			e.relative = xf.basis_xform(Vector2(0, -30))
		e.position = xf * (at - Vector2(0, 30.0 * mini(k, 10)))
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
	check(scroll.scroll_vertical > 150, "défiler au doigt : %s (%d)" % [what, scroll.scroll_vertical])
	extra.free()
	await process_frame
	scroll.scroll_vertical = 0


func _scroll_checks() -> void:
	var m: MainMenu = main.menu
	Input.emulate_touch_from_mouse = true # sans écran tactile, le moteur ne fait pas défiler au doigt
	m.show_page("reglages")
	for e in [[0, m.b_vibe, "interrupteur"], [0, m.b_music, "bruitages"], [1, m._quality_buttons[1], "choix de qualité"], [1, m.b_grass, "herbe"], [2, m.b_fps, "essais"]]:
		m.show_options(e[0])
		var heard := [0]
		var hear := func(): heard[0] += 1
		e[1].pressed.connect(hear)
		await _scrolls("reglages", e[1], "réglages, " + e[2])
		check(heard[0] == 0, "défiler ne change pas le réglage : " + e[2])
		e[1].pressed.disconnect(hear)
	m.show_options(0)
	await process_frame
	await process_frame
	var heard := [0]
	m._option_tabs[1].pressed.connect(func(): heard[0] += 1)
	await _tap(m._option_tabs[1])
	check(heard[0] == 1 and m.b_grass.is_visible_in_tree() and not m.b_vibe.is_visible_in_tree(), "réglages : sous-menu Graphismes")
	m.show_options(0)
	m.show_page("aide")
	await _scrolls("aide", m.page("aide").find_children("*", "PanelContainer", true, false)[1], "aide")
	m.show_page("carriere")
	await process_frame
	await process_frame
	await _scrolls("carriere", m._career._content.get_child(1), "statistiques")
	Input.emulate_touch_from_mouse = false
	m.show_page("accueil")


## Hauteur de la 3D à l'écran (unités de l'interface).
func _view_h() -> float:
	return main.ui.view_container.size.y * main.ui.view_container.scale.y


## Écran partagé : la 3D s'arrête au panneau, et tout ce qui se touche tient dans le panneau.
func _split_checks() -> void:
	var ui: GameUI = main.ui
	var top := ui.panel_bg.get_global_rect().position.y
	check(GameUI.split_on and absf(_view_h() - top) < 1.0 and ui.viewport.size.y < ui.viewport.size.x * 1.5, "écran partagé : la 3D n'est calculée qu'au-dessus du panneau")
	for c: Control in [ui.meter, ui.tap_pad, ui.setup_bar, ui.info_card]:
		check(c.get_global_rect().position.y >= top and c.get_global_rect().end.y <= ui.size.y, "écran partagé : %s dans le panneau" % c.get_class())
	ui.trace_overlay.start(PackedInt32Array([500, 800, 520, 200]), 1400)
	await process_frame
	check(ui.trace_overlay.get_global_rect().position.y >= top, "écran partagé : le tracé ne couvre pas le golfeur")
	await _tap(ui.trace_overlay)
	check(ui.trace_overlay._trace.is_empty(), "écran partagé : un double toucher sur FRAPPER ne commence pas le tracé")
	ui.trace_overlay._t0 -= 200_000
	await _tap(ui.trace_overlay)
	check(not ui.trace_overlay._trace.is_empty(), "écran partagé : le tracé suit le doigt")
	ui.trace_overlay.cancel()
	# Survol : le panneau présente le trou, et son bouton lance le jeu
	main.world.flyover_t = 0.0
	await process_frame
	await process_frame
	check(ui.shot_panel.visible and ui.shot_panel._skip.visible, "survol : le trou est présenté dans le panneau")
	await _until(func() -> bool: return not ui.controls.visible)
	main.world.flyover_t = 0.0
	await _tap(ui.shot_panel._skip)
	await process_frame
	await process_frame
	check(main.world.flyover_t < 0.0 and ui.controls_shown() and not ui.shot_panel.visible, "« Jouer » : les commandes reviennent")


func _tree_of(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		out.append([n.get_instance_id(), c.get_instance_id()])
		out.append_array(_tree_of(c))
	return out


## Balle à l'eau au trou 13, application fermée pendant le choix, puis reprise et choix confirmé.
func _water_choice() -> void:
	main.rstats.hole_no = 13
	main.new_hole(12)
	await _until(func() -> bool: return main.hole_no == 13 and _loaded())
	_hit()
	var p: HolePlay = main.play
	var c := p.course
	var y := 0.0 # le ruisseau, sur la ligne qui le coupe à droite de l'allée
	var x := 0.0
	while x < 60.0 and c.water_q(x, y) >= 1.0:
		y += 0.5
		if y > 350.0:
			y = 30.0
			x += 4.0
	p.flight.x = x
	p.flight.y = y
	p.flight.in_water = true
	p.flight.phase = FlightSim.Phase.DONE
	p.entry_x = x
	p.entry_y = y - 0.5
	p.x = x
	p.y = y
	p._settle(false)
	main._hold = 0.0
	main._finish()
	check(main.in_splash() and not main.ui.continue_btn.visible, "balle à l'eau : on voit d'abord le plouf")
	check(await _until(func() -> bool: return main.ui.relief_panel.visible), "puis le choix s'ouvre")
	main._continue()
	check(p.relief_pending and main._awaiting, "impossible de continuer sans choisir")
	main.ui.relief_panel.picked.emit(Relief.LINE)
	var at := Vector2(p.x, p.y)
	check(at == p.relief_spot(Relief.LINE), "carte touchée : la balle y est posée")
	main.free()
	await _boot()
	main.menu.resume.emit()
	check(await _until(_loaded), "relance pendant le choix")
	check(main.ui.relief_panel.visible and Vector2(main.play.x, main.play.y) == at and main.play.strokes == 2, "le choix est encore offert, même balle, 2 coups")
	main.ui.relief_panel.picked.emit(Relief.REPLAY)
	main.ui.relief_panel.confirmed.emit()
	await process_frame
	await process_frame
	check(not main.ui.relief_panel.visible and main.ui.meter.enabled and not main.ui.tap_pad.disabled and main.ui.controls_shown(), "choix confirmé : prêt à frapper")
	check(main.play.course.surface_at(main.play.x, main.play.y) == Course.Surface.TEE and main.play.strokes == 2, "rejouer : du départ, 3e coup à jouer")
	_hit()
	check(main.is_rolling() and main.play.strokes == 3, "le 3e coup part")
	await _until(_stopped)


func _run() -> void:
	if FileAccess.file_exists(RoundStats.ROUND_PATH) or FileAccess.file_exists(RoundStats.RECORDS_PATH):
		print("Dossier de données déjà utilisé : lance avec XDG_DATA_HOME sur un dossier vide.")
		quit(2)
		return
	await _boot()
	check(main.menu.visible and not main._loaded and main.play == null, "au démarrage : le menu, aucun trou chargé")
	await _landscape_round_trip()
	await _scroll_checks()
	await _golfer_page()
	check(not main.menu.b_resume.visible, "première fois : pas de ronde à continuer")
	main.menu.level_chosen.emit(2)
	main.menu.course_chosen.emit(0, "retour")
	check(await _until(_loaded), "le trou se charge après le choix de la ronde")
	check(main.hole_no == 10 and main.difficulty == 2 and not main.menu.visible, "retour, niveau Pro : trou 10")
	await _touches("écran partagé")
	await _split_checks()
	main.menu.split_chosen.emit(false)
	await process_frame
	check(not GameUI.split_on and is_equal_approx(_view_h(), main.ui.size.y), "plein écran : la 3D prend toute la hauteur")
	await _touches("plein écran")
	main.menu.split_chosen.emit(true)
	await process_frame
	var size := root.size
	root.size = Vector2i(1170, 540)
	main.landscape.choose(true)
	await _touches("à l'horizontale")
	main.landscape.choose(false)
	root.size = size
	await process_frame
	main.menu.level_chosen.emit(0)
	check(main.difficulty == 2, "changer le niveau dans le menu ne change pas la ronde en cours")
	_hit()
	check(main.is_rolling(), "la balle est partie")
	await process_frame
	# L'application est tuée en plein vol
	main.free()
	await _boot()
	check(main.menu.b_resume.visible and not main._loaded, "relance : « Continuer », toujours sans trou chargé")
	check(main._strokes_now() == 1 and main.difficulty == 2, "relance : 1 coup joué, niveau Pro")
	main.menu.resume.emit()
	check(await _until(_loaded), "le trou se charge à la reprise")
	check(main.play.strokes >= 1 and main.play.shots.size() == 1, "reprise : le coup compte")
	check(Vector2(main.play.x, main.play.y).distance_to(Vector2(main.play.course.tee_x, main.play.course.tee_y)) > 50.0
		or main.play.penalty != "", "reprise : la balle est là où le coup l'a menée")
	var before: int = main.play.strokes
	_hole_out()
	check(await _until(_stopped) and main.play.holed, "putt rentré")
	await _until(func() -> bool: return main.ui.continue_btn.visible)
	await _until(func() -> bool: return not main.ui.controls.visible)
	check(main.ui.result_card.visible and main.ui.shot_panel.visible and not main.ui.controls.visible, "trou fini : la carte remplace les commandes")
	check(main.scores == {10: before + 1} and main.stat_strokes == before + 1, "score du trou 10")
	# Trou recommencé
	main.open_menu()
	main.menu.restart.emit()
	check(await _until(func() -> bool: return _loaded() and not main.holed), "trou recommencé")
	check(main.scores.is_empty() and main.rstats.restarted == [10], "trou recommencé : score effacé, ronde hors records")
	await _water_choice()
	# Dernier trou d'une ronde sans trou recommencé
	main.rstats.restarted = []
	for n in range(10, 18):
		main.rstats.holes[n] = {"strokes": 4, "par": 4, "putts": 2, "fairway": 1, "gir": 1, "penalties": 0}
	main.new_hole(17)
	check(await _until(func() -> bool: return main.hole_no == 18 and _loaded()), "trou 18")
	_hole_out()
	await _until(func() -> bool: return main.play.holed and _stopped())
	main._next_hole()
	var r: Dictionary = main.rstats.load_records()
	check(main._round_over and RoundStats.leaderboard(r, "longchamp", "retour", 2).size() == 1, "fin du retour : record au niveau Pro")
	check(not FileAccess.file_exists(RoundStats.ROUND_PATH), "fin de ronde : plus rien à reprendre")
	main.ui.close_sheets()
	check(main.menu.visible and not main.menu.b_resume.visible, "après le bilan : le menu, prêt pour une nouvelle ronde")
	await _course_and_tee()
	main.open_menu()
	main.menu.show_page("carriere")
	await process_frame
	main.free()
	print("\n%d échec(s)" % fails)
	quit(1 if fails > 0 else 0)
