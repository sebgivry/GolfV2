class_name Bench
extends Node
## Banc d'essai des FPS, lancé depuis Réglages (demande du 19 déc. : mesurer sur le téléphone avant
## d'annoncer un gain). Le trou 1 de Longchamp, trois vues fixes (départ, vol, green) ; pour chacune,
## plusieurs réglages du rendu, 2 s chacun après 0,6 s de mise en route. On mesure le temps de la carte
## graphique (GPU) quand le téléphone le donne, et les images par seconde. Puis un tableau à l'écran.

const WARM := 0.8
const MEASURE := 2.0
const LATE_MS := 20.5 ## image en retard : plus d'un rafraîchissement de 120 Hz au-delà de 60 images/s
const VIEWS := ["Départ", "Près des arbres", "Green"]
## Banc 8 (26 déc.) : d'où vient le coût près des arbres (20 à 22 ms par image en jeu) et en vue de putting (17 à 19 ms).
## Réglage Équilibrée (celui du jeu) ; la scène complète, puis sans une partie à la fois.
## [nom, lissage, partie cachée ("" = rien), mode du sol (terrain.gdshader, banc), résolution]
const CONFIGS := [
	["tout", 2, "", 0, 0.8],
	["sans grappes de feuilles", 2, "cartes", 0, 0.8],
	["sans troncs ni cœurs", 2, "arbres", 0, 0.8],
	["sans herbe ni fleurs", 2, "flore", 0, 0.8],
	["sans sol", 2, "sol", 0, 0.8],
	["en plein écran", 2, "", 0, 0.8], # comme « tout », sans l'écran partagé (banc 9, 2 janv.)
]
const PASSES := [["trou 1", 0], ["trou 3", 2]]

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
	main.bench_on = true
	_load_pass()
	var vp: SubViewport = main.ui.viewport
	_saved_msaa = vp.msaa_3d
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
	main._load_hole(int(main.round_course.get("first_seed", 1)) + int(PASSES[_pi][1]))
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
	var k: float = main.ui.native_scale() * cfg[4]
	(main.world._terrain_mat as ShaderMaterial).set_shader_parameter("banc", cfg[3])
	main.ui.view_container.scale = Vector2.ONE / k
	main.ui.view_container.size = Vector2(main.ui.size.x, main.ui.size.y - (0.0 if _plein(cfg) else main.ui.panel_height())) * k # la même zone que le jeu
	_show(w._hole, cfg)
	match _vi:
		0:
			w._flyover_camera(0.999, 0.0)
		1:
			# Une balle dans le rough, à 6 m de l'arbre le plus proche du milieu du trou, vue d'adresse
			var c1: Course = w.course
			var a := Vector2(c1.tee_x, c1.tee_y)
			var b := Vector2(c1.hole_x, c1.hole_y)
			var tf: TreeField = c1.trees()
			var best := -1
			var bd := INF
			for i in tf.size():
				var q := Vector2(tf.tx[i], tf.ty[i])
				var u := clampf((q - a).dot(b - a) / (b - a).length_squared(), 0.3, 0.8)
				var dd := q.distance_to(a.lerp(b, u))
				if dd < bd:
					bd = dd
					best = i
			if best >= 0:
				var q := Vector2(tf.tx[best], tf.ty[best])
				var u := clampf((q - a).dot(b - a) / (b - a).length_squared(), 0.3, 0.8)
				var ball := q + (a.lerp(b, u) - q).normalized() * 6.0
				# Vue d'adresse tournée vers l'arbre, en biais vers le drapeau : les arbres remplissent l'écran
				var dir := ((q - ball).normalized() + (b - a).normalized()).normalized()
				var cam := ball - dir * 7.0
				w.camera.position = w.p3(cam.x, cam.y, 1.8)
				var tgt := ball + dir * 20.0
				w.camera.look_at(w.p3(tgt.x, tgt.y, 2.0))
		2:
			var c: Course = w.course
			var h := w.p3(c.hole_x, c.hole_y) as Vector3
			var t := w.p3(c.tee_x, c.tee_y) as Vector3
			var d := Vector3(h.x - t.x, 0.0, h.z - t.z).normalized()
			w.camera.position = h - d * 10.0 + Vector3(0, 1.4, 0)
			w.camera.look_at(h)
	if GameUI.split_on and not _plein(CONFIGS[_ci]):
		w.camera.fov = rad_to_deg(atan(tan(deg_to_rad(26.0)) * GolfWorld.SPLIT_ZOOM)) * 2.0
	else:
		w.camera.fov = 52.0
	if Landscape.on: # le même angle de vue qu'en jeu à l'horizontale
		w.camera.fov = rad_to_deg(atan(tan(deg_to_rad(26.0)) * GolfWorld.LAND_ZOOM)) * 2.0


func _plein(cfg: Array) -> bool:
	return cfg[0] == "en plein écran"


func _show(n: Node, cfg: Array) -> void:
	for ch in n.get_children():
		if ch is GeometryInstance3D:
			var gi := ch as GeometryInstance3D
			if not gi.has_meta("bench_vis"):
				gi.set_meta("bench_vis", gi.visible)
			var part := _part(gi)
			gi.visible = bool(gi.get_meta("bench_vis")) and (part == "" or part != cfg[2])
		_show(ch, cfg)


## La partie de la scène que dessine un objet, d'après son matériau.
func _part(gi: GeometryInstance3D) -> String:
	var m: Material = gi.material_override
	if m == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
		m = (gi as MeshInstance3D).mesh.surface_get_material(0)
	if m == null and gi is MultiMeshInstance3D:
		var mm := (gi as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null and mm.mesh.get_surface_count() > 0:
			m = mm.mesh.surface_get_material(0)
	if m == main.world._terrain_mat and gi is MeshInstance3D and not (gi is MultiMeshInstance3D):
		return "sol"
	if not (m is ShaderMaterial) or (m as ShaderMaterial).shader == null:
		return ""
	var path := String((m as ShaderMaterial).shader.resource_path)
	if path.contains("tree_cartes"):
		return "cartes"
	if path.contains("tree"):
		return "arbres"
	if path.contains("water"):
		return "eau"
	if path.contains("flore") or path.contains("grass") or path.contains("foliage"):
		return "flore"
	return ""


func _finish() -> void:
	_show(main.world._hole, CONFIGS[0])
	(main.world._terrain_mat as ShaderMaterial).set_shader_parameter("banc", 0)
	var vp: SubViewport = main.ui.viewport
	vp.msaa_3d = _saved_msaa
	main.bench_on = false
	main._pace = 60
	main._pace_calm = 0.0
	main.ui.apply_render_scale()
	main.world.set_process(true)
	var txt := "BANC D'ESSAI 9 · %s · Équilibrée, sans limite (max 120)%s\nGPU = carte graphique (ms par image) ; ce qu'une ligne gagne\nsur « tout » est le coût de la partie retirée\n\n" % [OS.get_model_name(), " · à l'horizontale" if Landscape.on else (" · écran partagé" if GameUI.split_on else "")]
	var last := ""
	for r: Array in _rows:
		if r[0] != last:
			txt += "— %s —\n" % r[0]
			last = r[0]
		txt += "%s  %d FPS · GPU %.1f · CPU %.1f\n" % [r[1], roundi(r[2]), r[3], r[4]]
	print(txt)
	_label.text = txt + "\nFais une capture d'écran, puis touche ici."
	_label.add_theme_font_size_override("font_size", 24)
	_label.position = Vector2(20, 20 if Landscape.on else 260)
	_label.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = MenuStyle.CARD
	bg.set_content_margin_all(24)
	bg.set_corner_radius_all(20)
	_label.add_theme_stylebox_override("normal", bg)
	_label.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_label.queue_free()
			main.open_home()
			queue_free())
	if Landscape.on: # moins haut : le deuxième trou va dans une colonne à droite
		var cut := txt.find("— %s —" % _rows[_rows.size() / 2][0])
		_label.text = txt.left(cut) + "\nFais une capture d'écran, puis touche ici."
		var right := _label.duplicate(0) as Label
		right.text = txt.substr(cut)
		right.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_child(right)
		right.position = Vector2(_label.get_minimum_size().x + 20.0, 0)
	set_process(false)
