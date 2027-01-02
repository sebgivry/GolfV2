extends SceneTree
## Écran partagé contre plein écran : pixels calculés, appels, triangles et temps de rendu relatif de la 3D.
## xvfb-run -s "-screen 0 1200x2400x24" godot --path . --script res://tools/rendu/partage.gd -- [trou]
## Sans vraie carte graphique, seul le RAPPORT entre les deux colonnes a un sens, pas les millisecondes.

var main: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var hole := int(a[0]) if a.size() > 0 else 1
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)
	root.size = Vector2i(1080, 2340)
	await _frames(2)
	main.round_course = main.longchamp()
	main.mode = "parcours"
	main.pin_seed = 3
	main._close_menu()
	main.rstats.reset("longchamp", 3)
	main._load_hole(int(main.round_course.first_seed) + hole - 1)
	main.world.skip_flyover()
	for s in ["depart", "allee", "putt"]:
		if s != "depart":
			var c: Course = main.play.course
			var d := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y).normalized() * (130.0 if s == "allee" else 6.0)
			main.play.x = c.hole_x + d.x
			main.play.y = c.hole_y + d.y
			main._prepare_next_shot()
		for split: bool in [false, true]:
			main.ui.split_wanted = split
			main.ui.refresh_split()
			main._force_render = 60
			await _frames(6)
			var vp: RID = main.ui.viewport.get_viewport_rid()
			var t: Array[float] = []
			for i in 9:
				await process_frame
				t.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			t.sort()
			var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
			var sz: Vector2i = main.ui.viewport.size
			print("trou %d %-7s %-12s %dx%d = %.2f Mpx  %4d appels  %7d triangles  %.0f ms (médiane)" % [hole, s, "partagé" if split else "plein écran",
				sz.x, sz.y, sz.x * sz.y / 1e6,
				RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), t[4]])
	quit()
