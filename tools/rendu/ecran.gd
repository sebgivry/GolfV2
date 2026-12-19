extends SceneTree
## Captures de l'écran complet (3D + interface), pour vérifier l'interface (outil de développement).
## xvfb-run godot --path . --script res://tools/rendu/ecran.gd -- /tmp/cap/ecran [scenes]
## Scènes : menu, parcours, depart, club, effet, jauge, trace, approche, green, resultat, carte

var main: Node
var frames := 0
var out := "/tmp/cap/ecran"
var scenes: Array = ["menu", "parcours", "depart", "club", "effet", "jauge", "trace", "approche", "green", "resultat", "carte"]
var per := 70


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		scenes = Array(args[1].split(","))
	root.size = Vector2i(540, 1080)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	var k := frames - 20
	if k < 0:
		return false
	var idx := k / per
	var f := k % per
	if idx >= scenes.size():
		return true
	var s: String = scenes[idx]
	if f == 0:
		_setup(s)
	if s == "verdict" and f == per - 8:
		var n := Time.get_ticks_usec()
		var m: PowerMeter = main.ui.meter
		m.tap(n - 3_000_000)
		m.tap(n - 3_000_000 + 1_400_000)
		m.tap(n - 3_000_000 + 1_400_000 + m.down_us + 8_000)
	if f == per - 20 and s == "jauge":
		main.ui.meter.tap(Time.get_ticks_usec())
	if f == per - 1:
		var img: Image = root.get_texture().get_image()
		img.save_png("%s_%02d_%s.png" % [out, idx, s])
		print("capture ", s)
	return false


func _setup(s: String) -> void:
	if main.has_method("_close_menu") and s not in ["menu", "parcours", "accueil", "carriere", "reglages"]:
		main._close_menu()
	main.world.skip_flyover()
	main.ui.meter.cancel()
	if main.ui.has_method("close_sheets"):
		main.ui.close_sheets()
	match s:
		"menu":
			main.open_menu()
		"accueil":
			main.open_menu()
			main.menu.open(false, "")
		"carriere", "reglages":
			main.open_menu()
			main.menu.open(false, "")
			main.menu.show_page(s)
		"parcours":
			main.open_menu()
			main.menu.show_page("parcours")
		"depart":
			main._load_hole(0)
			main.world.skip_flyover()
		"club":
			main.ui.open_sheet("club") if main.ui.has_method("open_sheet") else (main.ui.club_popup.set("visible", true))
		"effet2":
			main._set_fx(2, -2)
			main.ui.open_sheet("effet")
		"effet":
			main.ui.open_sheet("effet") if main.ui.has_method("open_sheet") else (main.ui.spin_popup.set("visible", true))
		"jauge":
			pass
		"verdict":
			pass
		"trace":
			main.ui.meter.cancel()
			main._pending_taps = PackedInt32Array([1_600_000, 790_000])
			main._start_trace()
		"approche":
			main.ui.trace_overlay.call("stop") if main.ui.trace_overlay.has_method("stop") else null
			main._pending_taps = PackedInt32Array()
			var c: Course = main.play.course
			var dx: float = c.tee_x - c.hole_x
			var dy: float = c.tee_y - c.hole_y
			var L := sqrt(dx * dx + dy * dy)
			main.play.x = c.hole_x + dx * 130.0 / L
			main.play.y = c.hole_y + dy * 130.0 / L
			main._prepare_next_shot()
		"chip":
			var c4: Course = main.play.course
			var ex: float = c4.tee_x - c4.hole_x
			var ey: float = c4.tee_y - c4.hole_y
			var L4 := sqrt(ex * ex + ey * ey)
			main.play.x = c4.hole_x + ex * 32.0 / L4
			main.play.y = c4.hole_y + ey * 32.0 / L4
			main._prepare_next_shot()
		"green":
			var c2: Course = main.play.course
			main.play.x = c2.hole_x - 5.0
			main.play.y = c2.hole_y - 1.0
			main._prepare_next_shot()
		"resultat":
			var c3: Course = main.play.course
			main.play.x = c3.hole_x - 60.0
			main.play.y = c3.hole_y - 10.0
			main._prepare_next_shot()
			main._awaiting = true
			main.ui.set_result("152 v de vol · 168 v au total", "Allée · reste 64 v", "92 % · parfait · face square")
			main.ui.continue_btn.visible = true
		"carte":
			if main.has_method("open_scorecard"):
				main.open_scorecard()
