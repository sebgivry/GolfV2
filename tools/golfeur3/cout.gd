extends SceneTree
## Coût d'affichage réel du golfeur au départ du trou 1 : la vue est redessinée à chaque image, avec puis sans lui.
var main: Node
var n := 0
var gpu := [[], []]
var info := [[0, 0], [0, 0]]
var pose_us := 0

func _initialize() -> void:
	root.size = Vector2i(720, 1440)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)

func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
	if n == 10:
		main._load_hole(0)
		main.world.skip_flyover()
	if n < 150:
		return false
	var vp: SubViewport = main.ui.viewport
	var g: GolferBody = main.world.golfer
	if n == 150:
		main.set_process(false)
		main.world.set_process(false)
		g.set_process(false)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	var k := ((n - 150) / 60) % 2 # 0 : avec, 1 : sans
	g.visible = k == 0
	if k == 0:
		var t0 := Time.get_ticks_usec()
		g.pose_at(fmod(n * 0.016, 2.5))
		pose_us += Time.get_ticks_usec() - t0
	if (n - 150) % 60 > 20:
		gpu[k].append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
		var i0 := 0
		var i1 := 0
		for t in [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_TYPE_SHADOW]:
			i0 += vp.get_render_info(t, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			i1 += vp.get_render_info(t, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		info[k] = [i0, i1]
	if n < 150 + 60 * 12:
		return false
	for a in gpu:
		a.sort()
	var m0: float = gpu[0][gpu[0].size() / 2]
	var m1: float = gpu[1][gpu[1].size() / 2]
	print("COUT golfeur : GPU %.3f ms (%.3f avec, %.3f sans) | %d dessins | %d triangles | pose %.2f ms" % [m0 - m1, m0, m1, info[0][0] - info[1][0], info[0][1] - info[1][1], pose_us / 360.0 / 1000.0])
	return true