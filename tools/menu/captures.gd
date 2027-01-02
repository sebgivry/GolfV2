extends SceneTree
## Captures des menus (outil de développement).
## xvfb-run godot --path . --script res://tools/menu/captures.gd -- /tmp/cap/menu [pages] [exemple]
## Pages : accueil, partie, parcours, pause, carriere, stats, ronde, question, reglages, aide, carte, bilan, chargement.
## « exemple » : records et scores d'exemple (pour voir les pages remplies), sans rien sauvegarder.

var main: Node
var frames := 0
var out := "/tmp/cap/menu"
var pages: Array = ["accueil", "partie", "parcours", "pause", "carriere", "stats", "ronde", "question", "reglages", "aide", "carte", "bilan", "chargement"]
var sample := false
var per := 20


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1 and args[1] != "":
		pages = Array(args[1].split(","))
	sample = args.size() > 2 and args[2] == "exemple"
	root.size = Vector2i(540, 1170)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


## Rondes d'exemple : [date, niveau, format, coups par trou].
const RONDES := [["2026-12-24", 1, "18", [5, 4, 4, 5, 4, 4, 3, 4, 5, 4, 5, 3, 5, 4, 3, 4, 4, 5]],
	["2026-12-22", 2, "18", [6, 4, 4, 5, 5, 4, 3, 5, 5, 4, 4, 4, 6, 4, 3, 5, 4, 5]],
	["2026-12-21", 1, "aller", [5, 3, 4, 5, 4, 4, 2, 4, 5]],
	["2026-12-19", 1, "18", [6, 4, 5, 5, 4, 5, 3, 4, 5, 5, 4, 3, 6, 4, 4, 4, 5, 5]],
	["2026-12-17", 1, "18", [5, 5, 4, 5, 6, 4, 3, 5, 5, 4, 5, 4, 6, 5, 3, 4, 5, 6]],
	["2026-12-14", 1, "18", [6, 5, 4, 7, 5, 4, 4, 5, 6, 4, 5, 4, 5, 5, 4, 4, 5, 6]]]
var _sample := {}


func _records() -> Dictionary:
	if not _sample.is_empty():
		return _sample
	var r := RoundStats.new()
	r.round_path = "user://exemple_ronde.cfg"
	r.records_path = "user://exemple_records.cfg"
	r.shots_dir = "user://exemple_rondes"
	var holes: Array = CourseMap.course_data("longchamp").trous
	var old := RONDES.duplicate()
	old.reverse()
	for e in old:
		r.reset("longchamp", 1, e[2], e[1])
		for i in e[3].size():
			var par := int(holes[r.first_hole() - 1 + i].normale)
			r.begin_hole(r.first_hole() + i, par)
			r.note_shot(1, 1, Course.Surface.FAIRWAY if i % 3 != 1 else Course.Surface.ROUGH, false, 205.0 + i * 2.0)
			r.note_shot(par - 2, par - 2, Course.Surface.GREEN if e[3][i] <= par else Course.Surface.ROUGH, i == 12)
			r.finish_hole(e[3][i], 1 if i % 4 == 0 else 2, 1.2 + i * 0.3)
			r.record_hole()
		r.record_round(e[0])
	_sample = r.load_records()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(r.records_path))
	return _sample


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 2:
		root.size = Vector2i(540, 1170) # la fenêtre reprend la taille du projet au premier affichage
	var k := frames - 5
	if k < 0:
		return false
	var idx := k / per
	var f := k % per
	if idx >= pages.size():
		return true
	var s: String = pages[idx]
	if f == 0:
		_setup(s)
	if f == per - 1:
		var img: Image = root.get_texture().get_image()
		img.save_png("%s_%02d_%s.png" % [out, idx, s])
		print("capture ", s)
	return false


func _setup(s: String) -> void:
	if sample:
		main.menu.records_source = _records
		if main.rstats.holes.is_empty():
			main.round_course = main.longchamp()
			main.mode = "parcours"
			main.rstats.round_path = "user://exemple_ronde.cfg"
			main.rstats.reset("longchamp", 1)
			var st := [5, 4, 5, 4, 3, 5, 4, 3, 6, 4, 4, 3]
			for i in st.size():
				main.rstats.begin_hole(i + 1, int(main._hole_facts(i + 1).par))
				main.rstats.finish_hole(st[i], 2)
			main.rstats.hole_no = 13
			main.hole_no = 13
			main._sync_totals()
	if s in ["pause", "carte", "bilan"] and not main._loaded: # les autres pages n'ont besoin d'aucun trou
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main._load_hole(12)
		main.world.skip_flyover()
	if s != "chargement":
		main.ui.hide_loading()
	main.ui.close_sheets()
	match s:
		"accueil":
			main.menu.open(false, "")
			main.ui.hud.visible = false
		"partie":
			main.menu.set_hole(main._pause_info())
			main.menu.open(true, main._menu_info())
		"parcours":
			main.menu.open(false, "")
			main.menu.show_page("parcours")
		"pause":
			main.open_menu()
		"golfeur", "carriere", "reglages", "aide":
			main.menu.open(false, "")
			main.menu.show_page(s)
		"stats": # bas de la page Stats
			main.menu.open(false, "")
			main.menu.show_page("carriere")
			await process_frame
			main.menu._career.get_parent().get_parent().scroll_vertical = 1500
		"ronde":
			main.menu.open(false, "")
			main.menu._career.round_opened.emit(_records().history[0])
		"question":
			main.menu.set_hole(main._pause_info())
			main.menu.open(true, main._menu_info())
			main.menu.show_page("parcours")
			main.menu.ask("Remplacer ta ronde ?", "Ta ronde en cours, au trou 13, sera abandonnée. Elle ne comptera pas dans tes rondes.", "COMMENCER", Callable())
		"carte":
			main._close_menu()
			main.open_scorecard()
		"bilan":
			main._close_menu()
			var t := {"holes": 18, "strokes": 84, "par": 72, "putts": 32, "fairways": 8, "fairway_holes": 14, "gir": 6,
				"penalties": 2, "eagles": 0, "birdies": 2, "pars": 7, "bogeys": 6, "doubles": 3}
			main.ui.set_round_summary("Golf de Longchamp", t, "Nouveau record personnel !")
			main.ui.open_sheet("bilan")
		"chargement":
			main._close_menu()
			main.ui.show_loading("Golf de Longchamp", "Trou 5 · chargement du terrain…", main._hole_facts(5))
