class_name TraceOverlay
extends Control
## Mini-jeu de l'élan (mode expert) : trace la ligne du doigt, du point vert vers la flèche,
## avant que la barre de temps soit vide. Le calcul du résultat est dans core/swing_trace.gd.

signal finished(trace: PackedInt32Array)

const INK := Color("#f3efe2")
const GOOD := Color("#5fd16e")
const RED := Color("#e4483b")

var line := PackedInt32Array()
var limit_ms := 1400
var panel := Color(0, 0, 0, 0) ## écran partagé : le tracé a son propre fond, sous la vue 3D (transparent = voile sur le terrain)
var note := "" ## jugement de la 3e touche, montré ici quand le tracé cache la jauge
var note_col := INK
## Le doigt vient de quitter FRAPPER, au même endroit que le tracé : un double toucher ne compte pas comme un début de ligne
const REST_MS := 120
var _t0 := 0
var _trace := PackedInt32Array()
var _drawing := false
var _active := false
var tol_scale := 1.0 ## largeur du tracé permis selon le niveau de difficulté
var touch := false ## tracé au doigt (tolérance plus large) : détecté aux évènements tactiles
var _result := {} ## note affichée un court instant après la fin du tracé
var _result_left := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func start(p_line: PackedInt32Array, p_limit_ms: int) -> void:
	line = p_line
	limit_ms = p_limit_ms
	_trace = PackedInt32Array()
	_drawing = false
	_active = true
	_result = {}
	mouse_filter = Control.MOUSE_FILTER_STOP
	touch = DisplayServer.is_touchscreen_available()
	_t0 = Time.get_ticks_usec() # le temps compte dès que la ligne apparaît
	visible = true
	queue_redraw()


func cancel() -> void:
	_active = false
	visible = false


func is_active() -> bool:
	return _active


func _box() -> Rect2:
	var side := minf(size.x, size.y) * 0.92
	return Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _to_screen(x: float, y: float) -> Vector2:
	var b := _box()
	return b.position + Vector2(x, y) / SwingTrace.SIZE * b.size.x


func _to_units(p: Vector2) -> Vector2i:
	var b := _box()
	var u := (p - b.position) / b.size.x * SwingTrace.SIZE
	return Vector2i(roundi(u.x), roundi(u.y))


func _elapsed_ms() -> int:
	return int((Time.get_ticks_usec() - _t0) / 1000)


func _gui_input(event: InputEvent) -> void:
	if not _active:
		return
	# Sur téléphone, Godot transforme le doigt en souris « émulée » : on reconnaît ainsi le doigt
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		touch = true
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		touch = false
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if mb.pressed:
			if panel.a > 0.0 and _elapsed_ms() < REST_MS:
				return
			_drawing = true
			_add(mb.position)
		else:
			_drawing = false # le coup part seulement quand le temps se termine
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drawing:
		accept_event()
		_add(mm.position)


func _add(p: Vector2) -> void:
	var u := _to_units(p)
	var n := _trace.size()
	if n >= 3 and Vector2(_trace[n - 3], _trace[n - 2]).distance_to(Vector2(u)) < 6.0:
		return
	if n >= SwingTrace.MAX_POINTS * 3:
		return
	_trace.append_array([clampi(u.x, -SwingTrace.SIZE, 2 * SwingTrace.SIZE), clampi(u.y, -SwingTrace.SIZE, 2 * SwingTrace.SIZE), _elapsed_ms()])
	queue_redraw()


func _finish() -> void:
	if not _active:
		return
	_active = false
	_drawing = false
	# On montre la note du tracé pendant que le golfeur s'élance
	_result = SwingTrace.evaluate(line, _trace, limit_ms, touch, tol_scale) if line.size() == 4 else {}
	_result_left = 0.9
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit(_trace)
	queue_redraw()


func _process(delta: float) -> void:
	if not _active:
		if visible and _result_left > 0.0:
			_result_left -= delta
			if _result_left <= 0.0:
				visible = false
			queue_redraw()
		return
	if _elapsed_ms() > limit_ms:
		_finish() # temps écoulé : on garde ce qui a été tracé
		return
	queue_redraw()


func _draw() -> void:
	if line.size() != 4:
		return
	if panel.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size).grow(20.0), panel)
	elif _active: # le voile s'enlève dès que le coup part : il cachait l'élan et le départ de la balle
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.07, 0.04, 0.55))
	var a := _to_screen(line[0], line[1])
	var b := _to_screen(line[2], line[3])
	var u := (b - a).normalized()
	var w := _box().size.x * SwingTrace.tolerance(touch, tol_scale) / SwingTrace.SIZE
	# Couloir de tolérance + ligne + départ et flèche
	draw_line(a, b, Color(INK, 0.12), w * 2.0)
	draw_line(a, b, INK, 6.0)
	draw_circle(a, 22.0, GOOD)
	# Cible d'impact au bout de la ligne : ton doigt doit y être quand le temps finit
	# Cible plus petite aux niveaux difficiles (comme le couloir du tracé)
	var r_center := _box().size.x * SwingTrace.STRIKE_RANGE * 0.3 * tol_scale / SwingTrace.SIZE
	draw_arc(b, r_center, 0.0, TAU, 40, Color(GOOD, 0.9), 4.0)
	draw_arc(b, r_center * 3.3, 0.0, TAU, 48, Color(INK, 0.35), 3.0)
	var nrm := Vector2(-u.y, u.x)
	draw_colored_polygon(PackedVector2Array([b + u * 30.0, b - u * 10.0 + nrm * 22.0, b - u * 10.0 - nrm * 22.0]), INK)
	# Ton tracé
	if _trace.size() >= 6:
		var pts := PackedVector2Array()
		for i in range(0, _trace.size(), 3):
			pts.append(_to_screen(_trace[i], _trace[i + 1]))
		var col := RED
		if not _result.is_empty():
			col = GOOD.lerp(RED, 1.0 - _result.quality)
		draw_polyline(pts, col, 8.0, true)
	var font := get_theme_default_font()
	if not _result.is_empty():
		# Note du tracé
		var a_res := clampf(_result_left / 0.3, 0.0, 1.0)
		var grade := SwingTrace.grade_name(_result.quality)
		var gc := GOOD.lerp(RED, 1.0 - _result.quality)
		var y := size.y * 0.42
		draw_string_outline(font, Vector2(0, y), grade, HORIZONTAL_ALIGNMENT_CENTER, size.x, 84, 14, Color(0.02, 0.07, 0.04, a_res))
		draw_string(font, Vector2(0, y), grade, HORIZONTAL_ALIGNMENT_CENTER, size.x, 84, Color(gc, a_res))
		var sub := "Tracé %d %% · contact %d %%" % [roundi(_result.quality * 100.0), roundi(FlightSim.contact(_result) * 100.0)]
		var tip := SwingTrace.fault_tip(_result.fault)
		if tip != "":
			sub += "\n" + tip
		draw_multiline_string_outline(font, Vector2(0, y + 64), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, -1, 10, Color(0.02, 0.07, 0.04, a_res))
		draw_multiline_string(font, Vector2(0, y + 64), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, -1, Color(INK, a_res))
		return
	# Temps restant
	var left := clampf(1.0 - float(_elapsed_ms()) / limit_ms, 0.0, 1.0)
	draw_rect(Rect2(24, 20, (size.x - 48) * left, 14), GOOD.lerp(RED, 1.0 - left))
	draw_string(font, Vector2(0, 80), "Trace la ligne jusqu'au cercle et restes-y", HORIZONTAL_ALIGNMENT_CENTER, size.x, 32, INK)
	if note != "" and panel.a > 0.0:
		draw_string(MenuStyle.font("titre"), Vector2(0, 128), note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 42, note_col)
