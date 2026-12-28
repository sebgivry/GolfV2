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
	check(not main.menu.b_resume.visible, "première fois : pas de ronde à continuer")
	main.menu.level_chosen.emit(2)
	main.menu.course_chosen.emit(0, "retour")
	check(await _until(_loaded), "le trou se charge après le choix de la ronde")
	check(main.hole_no == 10 and main.difficulty == 2 and not main.menu.visible, "retour, niveau Pro : trou 10")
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
	main.menu.show_page("carriere")
	await process_frame
	main.free()
	print("\n%d échec(s)" % fails)
	quit(1 if fails > 0 else 0)
