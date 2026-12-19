class_name Bench
extends Node
## Banc d'essai des FPS, lancé depuis Réglages (demande du 19 déc. : mesurer sur le téléphone avant
## d'annoncer un gain). Le trou 1 de Longchamp, trois vues fixes (départ, vol, green) ; pour chacune,
## plusieurs réglages du rendu, 2 s chacun après 0,6 s de mise en route. On mesure le temps de la carte
## graphique (GPU) quand le téléphone le donne, et les images par seconde. Puis un tableau à l'écran.

const WARM := 0.6
const MEASURE := 2.0
const VIEWS := ["Départ", "Vol", "Green"]
## [nom, lissage (0 = aucun, 2, 4), sol simple, sans arbres, sans flore, résolution]
const CONFIGS := [
	["Équilibrée (2x)", 2, false, false, false, 1.0],
	["Haute (4x)", 4, false, false, false, 1.0],
	["Sans lissage", 0, false, false, false, 1.0],
	["4x, sol simple", 4, true, false, false, 1.0],
	["4x, sans arbres", 4, false, true, false, 1.0],
	["4x, sans fleurs/herbes", 4, false, false, true, 1.0],
	["4x, 85 % de résolution", 4, false, false, false, 0.85],
]

var main: Node
var _vi := 0
var _ci := 0
var _t := 0.0
var _frames := 0
var _gpu_sum := 0.0
var _gpu_n := 0
var _worst := 0.0
var _rows := [] ## [vue, réglage, fps, gpu ms, pire ms]
var _saved_msaa := Viewport.MSAA_2X
var _saved_scale := Vector2.ONE
var _saved_size := Vector2.ZERO
var _plain: StandardMaterial3D
var _label: Label
var _started := false


func _ready() -> void:
	main.round_course = main.longchamp()
	main.mode = "parcours"
	main.pin_seed = 3
	main._load_hole(int(main.round_course.get("first_seed", 1)))
	var vp: SubViewport = main.ui.viewport
	_saved_msaa = vp.msaa_3d
	_saved_scale = main.ui.view_container.scale
	_saved_size = main.ui.view_container.size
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
	main.world.set_process(false)
	main.world.golfer.visible = false
	_apply()


func _process(delta: float) -> void:
	main._force_render = 3
	_t += delta
	if _t < WARM:
		return
	var vp: SubViewport = main.ui.viewport
	_frames += 1
	_worst = maxf(_worst, delta * 1000.0)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	if gpu > 0.0:
		_gpu_sum += gpu
		_gpu_n += 1
	if _t < WARM + MEASURE:
		return
	_rows.append([VIEWS[_vi], CONFIGS[_ci][0], _frames / MEASURE, _gpu_sum / maxf(_gpu_n, 1), _worst])
	_ci += 1
	if _ci >= CONFIGS.size():
		_ci = 0
		_vi += 1
	if _vi >= VIEWS.size():
		_finish()
		return
	_apply()


## Pose la caméra de la vue et le réglage du rendu.
func _apply() -> void:
	_t = 0.0
	_frames = 0
	_gpu_sum = 0.0
	_gpu_n = 0
	_worst = 0.0
	var cfg: Array = CONFIGS[_ci]
	_label.text = "Banc d'essai · %s · %s\n%d / %d" % [VIEWS[_vi], cfg[0], _vi * CONFIGS.size() + _ci + 1, VIEWS.size() * CONFIGS.size()]
	var w: Node = main.world
	var vp: SubViewport = main.ui.viewport
	vp.msaa_3d = {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X}[cfg[1]]
	var k: float = cfg[5]
	main.ui.view_container.scale = _saved_scale / k
	main.ui.view_container.size = _saved_size * k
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
	main.ui.view_container.scale = _saved_scale
	main.ui.view_container.size = _saved_size
	main.world.set_process(true)
	var txt := "BANC D'ESSAI · %s\nGPU = temps de la carte graphique par image\n\n" % OS.get_model_name()
	var last := ""
	for r: Array in _rows:
		if r[0] != last:
			txt += "— %s —\n" % r[0]
			last = r[0]
		txt += "%-24s %3d FPS  GPU %4.1f ms  pire %3d ms\n" % [r[1], roundi(r[2]), r[3], roundi(r[4])]
	print(txt)
	_label.text = txt + "\nFais une capture d'écran, puis touche ici."
	_label.add_theme_font_size_override("font_size", 27)
	_label.position = Vector2(30, 300)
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
