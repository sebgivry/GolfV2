extends SceneTree
## Les mêmes scènes à la verticale et à l'horizontale, en écran complet, avec le travail demandé à la carte graphique
## (appels de dessin et triangles : comptés, pas chronométrés). « retour » : passe à l'horizontale puis revient à la verticale.
## xvfb-run -s "-screen 0 2400x2400x24" godot --path . --script res://tools/rendu/sens.gd -- /tmp/cap/v vertical [trou] [scènes]

const ALL := ["depart", "elan", "trace", "rough", "chip", "pres", "putt", "putt_haut", "dessus", "resultat", "sac", "effet", "type", "carte", "bilan",
	"vol", "analyse", "accueil", "nouvelle", "pause", "reglages", "aide", "stats", "chargement"]

var main: Node
var out := "/tmp/cap/sens"
var horizontal := false
var a_retour := false
var ecran := "" ## vertical, horizontal, retour, plein (sans le panneau), court (16:9)
var hole := 1
var scenes: Array = ALL


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	horizontal = a.size() > 1 and a[1] == "horizontal"
	a_retour = a.size() > 1 and a[1] == "retour"
	ecran = a[1] if a.size() > 1 else ""
	hole = int(a[2]) if a.size() > 2 else 1
	if a.size() > 3:
		scenes = Array(a[3].split(","))
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Balle à dist mètres du trou, sur la ligne du départ, décalée de side mètres.
func _place(dist: float, side := 0.0) -> void:
	var c: Course = main.play.course
	var to_tee := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y).normalized()
	var p := Vector2(c.hole_x, c.hole_y) + to_tee * dist + to_tee.orthogonal() * side
	main.play.x = p.x
	main.play.y = p.y
	main._prepare_next_shot()


## Balle à côté du green, à out mètres du bord.
func _beside(out_m: float) -> void:
	var d := 4.0
	while d < 60.0:
		_place(d, d * 0.8)
		if not main.play.on_green_area():
			break
		d += 1.0
	_place(d + out_m * 0.78, (d + out_m * 0.78) * 0.8)


func _run() -> void:
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	root.size = Vector2i(1170, 540) if horizontal else Vector2i(540, 1170)
	await _frames(2)
	if horizontal:
		main.landscape.choose(true)
	elif a_retour:
		root.size = Vector2i(1170, 540)
		main.landscape.choose(true)
		await _frames(3)
		main.landscape.choose(false)
		root.size = Vector2i(540, 1170)
		await _frames(3)
	elif ecran in ["plein", "court"]: # commandes sur le terrain ; écran 16:9
		main.ui.split_wanted = ecran != "plein"
		if ecran == "court":
			root.size = Vector2i(540, 960)
		await _frames(2)
		main.ui.refresh_split()
	main.ui.coach_enabled = true
	main.round_course = main.longchamp()
	main.mode = "parcours"
	main.pin_seed = 3
	main._close_menu()
	main.rstats.reset("longchamp", 3)
	main._load_hole(int(main.round_course.first_seed) + hole - 1)
	main.ui.apply_render_scale()
	for s: String in scenes:
		main.world.skip_flyover()
		main.ui.close_sheets()
		main.ui.meter.cancel()
		if main.world.putt_high:
			main.world.putt_high = false
		main._close_map()
		if not main.view3d:
			main._set_view(true)
		await _scene(s)
		main._force_render = 30
		await _frames(4)
		var vp: RID = main.ui.viewport.get_viewport_rid()
		var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
		print("%-10s %5d appels  %8d triangles" % [s,
			RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
		root.get_texture().get_image().save_png("%s_%s.png" % [out, s])
	quit()


func _scene(s: String) -> void:
	main._close_menu()
	match s:
		"vol":
			main._load_hole(int(main.round_course.first_seed) + hole - 1)
			main.world.skip_flyover()
			await _frames(3)
			var t: Shot = main._template_shot()
			main._launch(900_000, t.down_time_us(), PackedInt32Array(), PackedInt32Array())
			main._hold = 0.0
			for i in 12:
				await process_frame
		"analyse":
			while not main._awaiting or not main.ui.continue_btn.visible:
				await process_frame
			main.ui.impact_inset.line = PackedInt32Array([500, 800, 520, 200])
			main.ui.impact_inset._resize()
			if not main.ui.impact_inset.visible:
				main.ui.b_details.pressed.emit()
			await _frames(9)
		"accueil":
			main.menu.set_hole(main._pause_info())
			main.menu.open(true, main._menu_info())
			main.ui.hud.visible = false
			await _frames(5)
		"nouvelle", "reglages", "reglages_gfx", "reglages_essais", "aide", "stats":
			main.menu.open(false, "")
			main.ui.hud.visible = false
			main.menu.show_page({"nouvelle": "parcours", "stats": "carriere", "reglages_gfx": "reglages", "reglages_essais": "reglages"}.get(s, s))
			main.menu.show_options({"reglages_gfx": 1, "reglages_essais": 2}.get(s, 0))
			await _frames(5)
		"pause":
			main.open_menu()
			await _frames(5)
		"carte_trou", "carte_zoom":
			_place(330.0) if s == "carte_trou" else _place(130.0, 12.0)
			if s == "carte_trou":
				main.play.x = main.play.course.tee_x
				main.play.y = main.play.course.tee_y
				main._prepare_next_shot()
			await _frames(3)
			main._open_map()
			await _frames(3)
			if s == "carte_zoom":
				main.ui.map_screen.zoom_at(main.ui.size * 0.5, 2.2)
			await _frames(4)
		"survol":
			main.world.flyover_t = 0.0
			await _frames(5)
			main.world.flyover_t = 2.0
			await _frames(2)
		"choix":
			main._load_hole(int(main.round_course.first_seed) + hole - 1)
			main.world.skip_flyover()
			await _frames(3)
			var ws: Shot = main._template_shot()
			main._launch(900_000, ws.down_time_us(), PackedInt32Array(), PackedInt32Array())
			main._hold = 0.0
			var p: HolePlay = main.play
			p.flight.in_water = true
			p.flight.phase = FlightSim.Phase.DONE
			p.entry_x = p.x
			p.entry_y = p.y
			p._settle(false)
			main._finish()
			while not main.ui.relief_panel.visible:
				await process_frame
			await _frames(9)
		"fini":
			_place(0.5)
			main.play.holed = true
			main.ui.set_result("", "", "")
			main.ui.show_banner("Oiselet", "Trou 2 · 3 coups")
			main.ui.continue_btn.text = "Trou suivant · 3"
			main.ui.continue_btn.visible = true
			await _frames(12)
		"chargement":
			main.ui.show_loading("Golf de Longchamp", "", main._hole_facts(5))
			await _frames(3)
		"depart":
			await _frames(9)
		"elan":
			main.ui.meter.tap(Time.get_ticks_usec() - 700_000)
			main.ui.meter._t1 = Time.get_ticks_usec() + 3_000_000 # la caméra se pose avant que la jauge parte
			await _frames(8)
			main.ui.meter._t1 = Time.get_ticks_usec() - 1_000_000
		"trace":
			main._pending_taps = PackedInt32Array()
			main._start_trace()
		"rough":
			main.ui.trace_overlay._finish()
			main.ui.trace_overlay.visible = false
			main.ui.meter.enabled = true
			_place(130.0, 22.0)
			await _frames(9)
		"chip":
			_beside(12.0)
			await _frames(9)
		"pres":
			_beside(3.0)
			await _frames(9)
		"putt", "putt_haut":
			_place(6.0, 1.0)
			main.world.putt_high = s == "putt_haut"
			await _frames(9)
		"dessus":
			_place(130.0)
			main._set_view(false)
			await _frames(6)
		"resultat":
			_place(60.0)
			main._awaiting = true
			main.ui.show_controls(false)
			main.ui.set_result("152 v de vol · 168 v au total", "Allée · reste 64 v", "92 % · 12 ms trop tôt · face square · tracé excellent")
			main.ui.continue_btn.visible = true
			await _frames(9)
		_:
			main._awaiting = false
			main.ui.continue_btn.visible = false
			main.ui.show_controls(true)
			if s == "carte":
				main.open_scorecard()
			elif s == "bilan":
				main.ui.set_round_summary("Golf de Longchamp", {"holes": 18, "strokes": 84, "par": 72, "putts": 32, "fairways": 8,
					"fairway_holes": 14, "gir": 6, "penalties": 2, "eagles": 0, "birdies": 2, "pars": 7, "bogeys": 6, "doubles": 3}, "Nouveau record personnel !")
				main.ui.open_sheet("bilan")
			else:
				main.ui.open_sheet({"sac": "club"}.get(s, s))
			await _frames(9)
