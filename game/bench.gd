class_name Bench
extends Node
## Banc d'essai des FPS, lancé depuis Réglages (demande du 19 déc. : mesurer sur le téléphone avant
## d'annoncer un gain). Le trou 1 de Longchamp, trois vues fixes (départ, vol, green) ; pour chacune,
## plusieurs réglages du rendu, 2 s chacun après 0,6 s de mise en route. On mesure le temps de la carte
## graphique (GPU) quand le téléphone le donne, et les images par seconde. Puis un tableau à l'écran.

const WARM := 0.8
const MEASURE := 2.0
const LATE_MS := 20.5 ## image en retard : plus d'un rafraîchissement de 120 Hz au-delà de 60 images/s
const VIEWS := ["Départ", "Vol", "Green"]
## [nom, lissage (0 = aucun, 2, 4), sol simple, sans arbres, sans flore, résolution (1 = celle de l'écran)]
## Sans limite de cadence pendant le banc, et sans le repli automatique (qui faussait la 1re version).
## ★ = réglage actuel du jeu.
## Banc 4 : sans limite de cadence. À 60 images/s, le téléphone baisse la fréquence de sa carte graphique
## (elle prend alors ~13 ms quoi qu'on dessine) : seul le nombre d'images au-dessus de 60 dit la marge réelle.
## Deux passes, détails normaux puis ceux de la Haute (arbres, fleurs, herbe ; le trou est rechargé).
## (Suréchantillonnage à 115 % essayé le 19 déc. : 50 images/s en vol, retiré.)
const CONFIGS := [
	["Équilibrée 2x 90 %", 2, false, false, false, 0.9],
	["Haute 4x 100 %", 4, false, false, false, 1.0],
]
const PASSES := [["détails normaux", 1.0], ["détails Haute", TreeModels.DETAIL_HAUTE]]

var main: Node
var _pi := 0
var _vi := 0
var _ci := 0
var _t := 0.0
var _frames := 0
var _gpu_sum := 0.0
var _gpu_n := 0
var _worst := 0.0
var _cpu_sum := 0.0 ## préparation du rendu par le processeur (ms)
var _scr_sum := 0.0 ## scripts du jeu (ms)
var _late := 0
var _rows := [] ## [vue, réglage, fps, gpu ms, cpu ms, scripts ms, % en retard]
var _saved_msaa := Viewport.MSAA_2X
var _plain: StandardMaterial3D
var _label: Label
var _started := false


func _ready() -> void:
	main.round_course = main.longchamp()
	main.mode = "parcours"
	main.pin_seed = 3
	_load_pass()
	var vp: SubViewport = main.ui.viewport
	_saved_msaa = vp.msaa_3d
	main.bench_on = true
	main.ui.dyn_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	_plain = StandardMaterial3D.new()
	_plain.albedo_color = Color(0.36, 0.62, 0.25)
	_plain.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 34)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	_label.position = Vector2(40, 480)
	main.ui.add_child(_label)
	_apply()


func _load_pass() -> void:
	TreeModels.set_detail(PASSES[_pi][1])
	main._load_hole(int(main.round_course.get("first_seed", 1)))
	main.world.set_process(false)
	main.world.golfer.visible = false


func _process(delta: float) -> void:
	main._force_render = 3
	_t += delta
	if _t < WARM:
		return
	var vp: SubViewport = main.ui.viewport
	_frames += 1
	_worst = maxf(_worst, delta * 1000.0)
	if delta * 1000.0 > LATE_MS:
		_late += 1
	_cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid()) \
		+ RenderingServer.get_frame_setup_time_cpu()
	_scr_sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	if gpu > 0.0:
		_gpu_sum += gpu
		_gpu_n += 1
	if _t < WARM + MEASURE:
		return
	_rows.append([VIEWS[_vi] + " · " + PASSES[_pi][0], CONFIGS[_ci][0], _frames / MEASURE, _gpu_sum / maxf(_gpu_n, 1),
		_cpu_sum / maxf(_frames, 1), _scr_sum / maxf(_frames, 1), 100.0 * _late / maxf(_frames, 1)])
	_ci += 1
	if _ci >= CONFIGS.size():
		_ci = 0
		_vi += 1
	if _vi >= VIEWS.size():
		_vi = 0
		_pi += 1
		if _pi >= PASSES.size():
			_finish()
			return
		_load_pass()
	_apply()


## Pose la caméra de la vue et le réglage du rendu.
func _apply() -> void:
	_t = 0.0
	_frames = 0
	_gpu_sum = 0.0
	_gpu_n = 0
	_worst = 0.0
	_cpu_sum = 0.0
	_scr_sum = 0.0
	_late = 0
	var cfg: Array = CONFIGS[_ci]
	var n := VIEWS.size() * CONFIGS.size()
	_label.text = "Banc d'essai · %s · %s · %s\n%d / %d" % [VIEWS[_vi], PASSES[_pi][0], cfg[0],
		_pi * n + _vi * CONFIGS.size() + _ci + 1, PASSES.size() * n]
	var w: Node = main.world
	var vp: SubViewport = main.ui.viewport
	vp.msaa_3d = {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X}[cfg[1]]
	var k: float = main.ui.native_scale() * cfg[5]
	main.ui.view_container.scale = Vector2.ONE / k
	main.ui.view_container.size = main.ui.size * k
	_show(w._hole, cfg)
	match _vi:
		0:
			w._flyover_camera(0.999, 0.0)
		1:
			w._flyover_camera(0.5, 0.0)
		2:
			var c: Course = w.course
			var h := w.p3(c.hole_x, c.hole_y) as Vector3
			var t := w.p3(c.tee_x, c.tee_y) as Vector3
			var d := Vector3(h.x - t.x, 0.0, h.z - t.z).normalized()
			w.camera.position = h - d * 10.0 + Vector3(0, 1.4, 0)
			w.camera.look_at(h)


func _show(n: Node, cfg: Array) -> void:
	for ch in n.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if not mi.has_meta("bench_mat"):
				mi.set_meta("bench_mat", mi.material_override)
			var orig = mi.get_meta("bench_mat")
			var is_ground: bool = orig == main.world._terrain_mat
			mi.material_override = _plain if is_ground and cfg[2] else orig
			if orig is ShaderMaterial and String((orig as ShaderMaterial).shader.resource_path).contains("tree"):
				mi.visible = not cfg[3]
		elif ch is MultiMeshInstance3D:
			var mm := ch as MultiMeshInstance3D
			var flore: bool = mm.multimesh != null and mm.multimesh.mesh != null and String(mm.multimesh.mesh.resource_name).begins_with("flore")
			mm.visible = not (cfg[4] if flore else cfg[3])
		_show(ch, cfg)


func _finish() -> void:
	var cfg: Array = CONFIGS[0]
	cfg = cfg.duplicate()
	cfg[2] = false
	cfg[3] = false
	cfg[4] = false
	_show(main.world._hole, cfg)
	var vp: SubViewport = main.ui.viewport
	vp.msaa_3d = _saved_msaa
	main.bench_on = false
	TreeModels.set_detail(TreeModels.DETAIL_HAUTE if main.ui.render_quality == 1 else 1.0)
	main._pace = 60
	main._pace_calm = 0.0
	main.ui.apply_render_scale()
	main.world.set_process(true)
	var txt := "BANC D'ESSAI 4 · %s · sans limite (max 120)\nGPU = carte graphique, CPU = préparation du rendu,\nscr = étape du jeu, attentes comprises (ms par image) ; retard = images > 20 ms\n\n" % OS.get_model_name()
	var last := ""
	for r: Array in _rows:
		if r[0] != last:
			txt += "— %s —\n" % r[0]
			last = r[0]
		txt += "%s  %d FPS · GPU %.1f · CPU %.1f · scr %.1f · retard %d %%\n" % [r[1], roundi(r[2]), r[3], r[4], r[5], roundi(r[6])]
	print(txt)
	_label.text = txt + "\nFais une capture d'écran, puis touche ici."
	_label.add_theme_font_size_override("font_size", 24)
	_label.position = Vector2(20, 260)
	_label.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.07, 0.16, 0.92)
	bg.set_content_margin_all(24)
	bg.set_corner_radius_all(20)
	_label.add_theme_stylebox_override("normal", bg)
	_label.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_label.queue_free()
			main.new_hole(main.seed_value)
			queue_free())
	set_process(false)
