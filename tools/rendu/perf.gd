extends SceneTree
## Mesure du coût d'une image (outil de développement) : après un drive sur le trou 1, temps moyen
## d'une image complète, puis sans arbres, puis sans sol.
## xvfb-run godot --path . --resolution 720x1440 --script res://tools/rendu/perf.gd
var main: Node
var frames := 0
var shot_frame := -1
var cfgs := ["base", "nofoliage", "noterrain", "base2"]
var ci := 0
var phase := 0
var t0 := 0
var cnt := 0
var proc_sum := 0.0
var tf := 0
var t_world := 0
var t_main := 0
var t_ui := 0

func _initialize() -> void:
	root.size = Vector2i(720, 1440)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)

func _find(n: Node, cls: String, out: Array) -> void:
	if n.is_class(cls):
		out.append(n)
	for c in n.get_children():
		_find(c, cls, out)

func _apply(name: String, on: bool) -> void:
	var arr := []
	match name:
		"nofoliage":
			_find(main.world._hole, "MultiMeshInstance3D", arr)
		"noterrain":
			for m in main.world._hole.get_children():
				if m is MeshInstance3D and m.material_override == main.world._terrain_mat:
					arr.append(m)
	for m in arr:
		m.visible = not on

func _process(_d: float) -> bool:
	frames += 1
	if frames == 5:
		main.round_course = main.parcours(OS.get_environment("PARCOURS"))
		main.mode = "parcours"
		main.pin_seed = 3
		var t := Time.get_ticks_msec()
		main._load_hole(int(OS.get_cmdline_user_args()[0]) - 1 if OS.get_cmdline_user_args().size() > 0 else 0)
		print("LOAD ", Time.get_ticks_msec() - t, " ms")
		main.world.skip_flyover()
	if frames == 40:
		main._launch(Shot.UP_US - 1, Shot.DOWN_US, PackedInt32Array(), PackedInt32Array())
		shot_frame = frames
	if shot_frame > 0 and frames in [shot_frame + 30, shot_frame + 50, shot_frame + 70, shot_frame + 90]:
		var k := (frames - shot_frame - 30) / 20
		if k > 0:
			print("  tris %d k" % (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000))
			print("FLIGHT %s : %d ms" % [["base", "nofoliage", "noterrain"][k - 1], (Time.get_ticks_usec() - tf) / 20000])
			_apply(["base", "nofoliage", "noterrain"][k - 1], false)
		if k < 3:
			_apply(["base", "nofoliage", "noterrain"][k], true)
		tf = Time.get_ticks_usec()
	if shot_frame > 0 and frames == shot_frame + 30:
		t0 = Time.get_ticks_usec()
	if shot_frame > 0 and frames > shot_frame + 30 and frames <= shot_frame + 90:
		proc_sum += Performance.get_monitor(Performance.TIME_PROCESS)
		var ta := Time.get_ticks_usec()
		main.world._process(0.0)
		var tb := Time.get_ticks_usec()
		main._process(0.0)
		var tc := Time.get_ticks_usec()
		main.ui._process(0.0) if main.ui.has_method("_process") else null
		var td := Time.get_ticks_usec()
		t_world += tb - ta; t_main += tc - tb; t_ui += td - tc
	if shot_frame > 0 and frames == shot_frame + 90:
		print("FLIGHT process %.1f ms (world %.1f, main %.1f, ui %.1f)" % [proc_sum / 60.0 * 1000.0, t_world / 60000.0, t_main / 60000.0, t_ui / 60000.0])
		var rs := RenderingServer
		print("FLIGHT %d ms, %d draws, %d k tris" % [(Time.get_ticks_usec() - t0) / 60000,
			rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
		main.ui.viewport.get_texture().get_image().save_png("/tmp/gp_flight.png")
	if shot_frame > 0 and frames == shot_frame + 400:
		main._continue()
	if shot_frame > 0 and frames >= shot_frame + 440:
		var name: String = cfgs[ci]
		if phase == 0:
			_apply(name, true); phase = 1; cnt = 0
		elif phase == 1:
			cnt += 1
			if cnt == 8: t0 = Time.get_ticks_usec(); cnt = 0; phase = 2
		elif phase == 2:
			cnt += 1
			if cnt == 12:
				print("PERF %s : %d ms" % [name, (Time.get_ticks_usec() - t0) / 12000])
				if ci == 0:
					main.ui.viewport.get_texture().get_image().save_png("/tmp/gp_perf.png")
				_apply(name, false); ci += 1; phase = 0
				if ci >= cfgs.size(): return true
	return false
