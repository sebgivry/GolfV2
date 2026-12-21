extends SceneTree
## Temps d'une image au départ d'un trou, sans synchro verticale (outil de développement) :
## godot --path . --disable-vsync --script res://tools/rendu/fps_depart.gd -- trou [x,y]
## Affiche la médiane et le 95e centile du temps d'image, le temps de la carte graphique, les
## appels de dessin et les triangles. Ne rien lancer d'autre pendant la mesure.

const CHAUFFE := 240
const MESURE := 1200

var main: Node
var frames := 0
var t_prev := 0
var ms := PackedFloat32Array()
var gpu := PackedFloat32Array()


func _initialize() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1080, 2160)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _sans_limite() -> void:
	Engine.max_fps = 0


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3 and OS.get_environment("HAUTE") != "": # HAUTE=1 : qualité Haute (détails Haute)
		main.ui.render_quality = 1
		TreeModels.set_detail(TreeModels.DETAIL_HAUTE)
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(OS.get_cmdline_user_args()[0]) - 1)
		var args := OS.get_cmdline_user_args()
		if args.size() > 1: # balle posée en x,y : mesure à l'adresse de ce coup
			var xy := args[1].split(",")
			main.play.x = float(xy[0])
			main.play.y = float(xy[1])
			main._prepare_next_shot()
		main.world.skip_flyover()
		RenderingServer.viewport_set_measure_render_time(main.ui.viewport.get_viewport_rid(), true)
		# Le jeu se limite à 60 ou 40 images/s à chaque image (main.gd, _pace_cap) : on lève la limite après lui
		RenderingServer.frame_pre_draw.connect(_sans_limite)
	if frames == 10:
		# 3D à la résolution d'un téléphone (1080 de large), même si la fenêtre est plus petite
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	var now := Time.get_ticks_usec()
	if frames > CHAUFFE:
		ms.append((now - t_prev) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(main.ui.viewport.get_viewport_rid()))
	t_prev = now
	if ms.size() < MESURE:
		return false
	RenderingServer.frame_pre_draw.disconnect(_sans_limite)
	ms.sort()
	gpu.sort()
	var rs := RenderingServer
	print("FPS_DEPART image %.2f ms (p95 %.2f) = %.0f FPS | GPU 3D %.2f ms (p95 %.2f) | %d dessins, %d k triangles | 3D %s" % [
		ms[MESURE / 2], ms[MESURE * 95 / 100], 1000.0 / ms[MESURE / 2], gpu[MESURE / 2], gpu[MESURE * 95 / 100],
		rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, main.ui.viewport.size])
	return true
