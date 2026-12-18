extends SceneTree
## Captures des menus (outil de développement).
## xvfb-run godot --path . --script res://tools/menu/captures.gd -- /tmp/cap/menu [pages] [exemple]
## Pages : accueil, partie, parcours, pause, carriere, reglages, aide, carte, bilan, chargement.
## « exemple » : records et scores d'exemple (pour voir les pages remplies), sans rien sauvegarder.

var main: Node
var frames := 0
var out := "/tmp/cap/menu"
var pages: Array = ["accueil", "partie", "parcours", "pause", "carriere", "reglages", "aide", "carte", "bilan", "chargement"]
var sample := false
var per := 40


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1 and args[1] != "":
		pages = Array(args[1].split(","))
	sample = args.size() > 2 and args[2] == "exemple"
	root.size = Vector2i(540, 1080)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _records() -> Dictionary:
	return {"rounds": 7, "aces": 1, "best": {"longchamp": {"total": 79, "diff": 7, "date": "2026-12-14"}},
		"best_hole": {"longchamp:1": 5, "longchamp:2": 3, "longchamp:3": 4, "longchamp:4": 5, "longchamp:5": 4,
			"longchamp:6": 4, "longchamp:7": 2, "longchamp:8": 4, "longchamp:9": 5, "longchamp:10": 4,
			"longchamp:12": 3, "longchamp:13": 6, "longchamp:14": 4, "longchamp:15": 3},
		"history": [{"date": "2026-12-17", "total": 84, "diff": 12, "putts": 33}, {"date": "2026-12-14", "total": 79, "diff": 7, "putts": 30},
			{"date": "2026-12-12", "total": 88, "diff": 16, "putts": 35}, {"date": "2026-12-11", "total": 72, "diff": 0, "putts": 28}]}


func _process(_delta: float) -> bool:
	frames += 1
	var k := frames - 30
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
		if main.scores.is_empty():
			var st := [5, 4, 5, 4, 3, 5, 4, 3, 6, 4, 4, 3]
			for i in st.size():
				main.scores[i + 1] = st[i]
			main.hole_no = 13
			main.stat_holes = 12
			main.stat_strokes = 50
			main.stat_par = 47
	if s != "chargement":
		main.ui.hide_loading()
	main.ui.close_sheets()
	match s:
		"accueil":
			main.menu.open(false, "")
			main.ui.hud.visible = false
		"partie":
			main.menu.open(true, main._menu_info())
		"parcours":
			main.menu.open(false, "")
			main.menu.show_page("parcours")
		"pause":
			main.open_menu()
		"carriere", "reglages", "aide":
			main.menu.open(false, "")
			main.menu.show_page(s)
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
