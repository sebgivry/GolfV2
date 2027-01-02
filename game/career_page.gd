class_name CareerPage
extends VBoxContainer
## La page Statistiques du menu : records par format et par niveau, progression, jeu moyen, meilleurs
## trous et dernières rondes. Tout vient de RoundStats.load_records(); rien n'est calculé en partie.

signal round_opened(entry: Dictionary)

const LEVEL_CHOICES := ["Tous", "Débutant", "Amateur", "Pro", "Élite"]
const TREND_MAX := 12
const MONTHS := ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]

var menu: MainMenu
var _level := RoundStats.NO_LEVEL
var _format := "18"
var _course_id := ""
var _tee := "blancs"
var _tee_buttons: Array[Button] = []
var _hole_pars := []
var _records := {}
var _level_buttons: Array[Button] = []
var _format_buttons: Array[Button] = []
var _content := VBoxContainer.new()


func build(p_menu: MainMenu) -> void:
	menu = p_menu
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
	_level_buttons = menu.segmented(self, LEVEL_CHOICES, func(i: int):
		_level = i - 1
		_refresh())
	var names := []
	for k in RoundStats.FORMATS:
		names.append(RoundStats.FORMATS[k][2])
	_format_buttons = menu.segmented(self, names, func(i: int):
		_format = RoundStats.FORMATS.keys()[i]
		_refresh())
	_tee_buttons = menu.segmented(self, CourseCatalog.TEES.values().map(func(t: Array) -> String: return t[0]), func(i: int):
		_tee = CourseCatalog.TEES.keys()[i]
		_refresh())
	_content.add_theme_constant_override("separation", 22)
	add_child(_content)


func fill(records: Dictionary, course_id: String, tee: String, hole_pars: Array) -> void:
	_records = records
	_course_id = course_id
	_tee = tee
	_hole_pars = hole_pars
	_refresh()


func _refresh() -> void:
	if _records.is_empty():
		return
	menu.set_segment(_level_buttons, _level + 1)
	menu.set_segment(_format_buttons, RoundStats.FORMATS.keys().find(_format))
	menu.set_segment(_tee_buttons, CourseCatalog.TEES.keys().find(_tee))
	var rid := RoundStats.record_id(_course_id, _tee)
	for ch in _content.get_children():
		ch.queue_free()
	var rounds: Array = _records.history.filter(func(e: Dictionary) -> bool:
		return str(e.get("course", _course_id)) == _course_id and str(e.get("tee", "blancs")) == _tee \
			and str(e.get("format", "18")) == _format and (_level == RoundStats.NO_LEVEL or int(e.get("level", -1)) == _level))
	var top := RoundStats.leaderboard(_records, rid, _format, _level)
	_tiles(rounds, top)
	_leaderboard(top)
	_trend(rounds)
	_game(RoundStats.career_totals(_records, _level))
	_holes(rid)
	_history(rounds)
	MainMenu.let_scroll(_content)


func _tiles(rounds: Array, top: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	_content.add_child(grid)
	if top.is_empty():
		_big_stat(grid, "—", "Meilleure\nronde", MenuStyle.GOLD)
	else:
		_big_stat(grid, str(int(top[0].total)), "Meilleure\nronde (%s)" % MenuStyle.diff_text(int(top[0].diff)), MenuStyle.GOLD)
	var sum := 0
	for e in rounds:
		sum += int(e.total)
	_big_stat(grid, "—" if rounds.is_empty() else Fmt.comma("%.1f" % (float(sum) / rounds.size())), "Moyenne\npar ronde", MenuStyle.INK)
	_big_stat(grid, str(rounds.size()), "Ronde%s\njouée%s" % (["s", "s"] if rounds.size() > 1 else ["", ""]), MenuStyle.INK)


func _leaderboard(top: Array) -> void:
	var card := _card("Meilleures rondes")
	if top.is_empty():
		_note(card, "Termine une ronde sans recommencer de trou : elle entrera ici.")
	for i in mini(top.size(), 5):
		_round_row(card, top[i], str(i + 1))


func _history(rounds: Array) -> void:
	var card := _card("Dernières rondes")
	if rounds.is_empty():
		_note(card, "Aucune ronde terminée de ce tertre, dans ce format et à ce niveau.")
	for i in mini(rounds.size(), 8):
		_round_row(card, rounds[i], "")


## Une ronde : rang, date et niveau, putts, score. Toucher la ligne ouvre sa carte de pointage.
func _round_row(parent: Control, e: Dictionary, rank: String) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS # glisser sur la ligne fait défiler la page
	b.custom_minimum_size = Vector2(0, 88)
	for s in ["normal", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	for s in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, MenuStyle.box(Color(1, 1, 1, 0.08), 18, Color(0, 0, 0, 0), 0, 0))
	parent.add_child(b)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	if rank != "":
		var medal := MenuStyle.title(row, rank, 34, MenuStyle.NAVY if rank == "1" else MenuStyle.INK)
		medal.add_theme_stylebox_override("normal", MenuStyle.box(MenuStyle.GOLD if rank == "1" else Color(1, 1, 1, 0.1), 28, Color(0, 0, 0, 0), 0, 0))
		medal.custom_minimum_size = Vector2(56, 56)
		medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		medal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if rank == "1":
			medal.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	MenuStyle.label(v, date_text(str(e.get("date", ""))), 28, MenuStyle.INK, "demi")
	var parts := [level_name(int(e.get("level", -1)))]
	if e.has("putts"):
		parts.append("%d putts" % int(e.putts))
	if not e.get("official", true):
		parts.append("trou recommencé")
	MenuStyle.label(v, " · ".join(parts), 23, MenuStyle.DIM)
	var d := int(e.get("diff", 0))
	var sc := MenuStyle.title(row, str(int(e.get("total", 0))), 48)
	sc.custom_minimum_size.x = 76
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var dc := MenuStyle.chip(row, MenuStyle.diff_text(d), Color(MenuStyle.diff_color(d), 0.22), MenuStyle.diff_color(d))
	dc.custom_minimum_size.x = 90
	dc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if e.get("card", []).is_empty(): # ronde d'une version d'avant : la carte n'était pas gardée
		b.disabled = true
	else:
		b.pressed.connect(func(): round_opened.emit(e))


func _trend(rounds: Array) -> void:
	if rounds.size() < 2:
		return
	var card := _card("Progression")
	var t := Trend.new()
	var last := rounds.slice(0, TREND_MAX)
	last.reverse()
	t.values = last.map(func(e: Dictionary) -> int: return int(e.diff))
	t.custom_minimum_size = Vector2(0, 260)
	card.add_child(t)
	_note(card, "Score par rapport à la normale, %d dernières rondes. Plus bas, c'est mieux." % last.size())


## Le jeu moyen, sur tous les trous joués à ce niveau (tous formats, rondes abandonnées comprises).
func _game(t: Dictionary) -> void:
	var card := _card("Ton jeu")
	if int(t.holes) == 0:
		_note(card, "Joue un premier trou : tes allées, tes greens et tes putts seront comptés ici.")
		return
	var n := float(t.holes)
	_note(card, "%d trou%s joué%s, tous formats confondus" % [t.holes, "s" if n > 1 else "", "s" if n > 1 else ""])
	if int(t.fairway_holes) > 0:
		_gauge(card, "Allées touchées", float(t.fairways) / float(t.fairway_holes))
	_gauge(card, "Greens en régulation", float(t.gir) / n)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	card.add_child(grid)
	_small_stat(grid, Fmt.comma("%.2f" % (t.putts / n)), "Putts par trou")
	_small_stat(grid, Fmt.comma("%.1f" % (t.penalties * 18.0 / n)), "Pénalités / 18 trous")
	var drive := RoundStats.longest(_records, "drive", _level)
	var putt := RoundStats.longest(_records, "putt", _level)
	_small_stat(grid, Fmt.yards(drive) if drive > 0.0 else "—", "Plus long départ")
	_small_stat(grid, Fmt.feet(putt) if putt > 0.0 else "—", "Plus long putt")
	# Répartition des scores
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 3)
	bar.custom_minimum_size = Vector2(0, 32)
	card.add_child(bar)
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 20)
	legend.add_theme_constant_override("v_separation", 4)
	card.add_child(legend)
	for e in [["Aigles", t.eagles, MenuStyle.SCORE_COLORS[0]], ["Oiselets", t.birdies, MenuStyle.SCORE_COLORS[1]],
			["Normales", t.pars, Color(1, 1, 1, 0.75)], ["Bogueys", t.bogeys, MenuStyle.SCORE_COLORS[3]],
			["Doubles+", t.doubles, Color("#6f8fd8")]]:
		if int(e[1]) == 0:
			continue
		var seg := Panel.new()
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.size_flags_stretch_ratio = float(e[1])
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seg.add_theme_stylebox_override("panel", MenuStyle.box(e[2], 8, Color(0, 0, 0, 0), 0, 0))
		bar.add_child(seg)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		legend.add_child(h)
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(18, 18)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", MenuStyle.box(e[2], 9, Color(0, 0, 0, 0), 0, 0))
		h.add_child(dot)
		MenuStyle.label(h, "%s %d %%" % [e[0], roundi(100.0 * e[1] / n)], 23, MenuStyle.INK, "demi")


func _holes(rid: String) -> void:
	var card := _card("Tes meilleurs trous")
	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	card.add_child(grid)
	for i in _hole_pars.size():
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 2)
		grid.add_child(cell)
		MenuStyle.label(cell, str(i + 1), 20, MenuStyle.DIM, "gras").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(_mark(int(_hole_pars[i]), RoundStats.hole_best(_records, rid, i + 1, _level), 76))
	var aces := int(_records.aces)
	if aces > 0:
		_note(card, "%d trou%s d'un coup dans ta carrière" % [aces, "s" if aces > 1 else ""])


static func _mark(par: int, strokes: int, side: float) -> GameUI.ScoreMark:
	var m := GameUI.ScoreMark.new()
	m.par = par
	m.strokes = strokes
	m.custom_minimum_size = Vector2(side, side)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


## La carte de pointage d'une ronde passée (page « ronde » du menu).
static func fill_round(parent: Control, e: Dictionary) -> void:
	for ch in parent.get_children():
		ch.queue_free()
	var head := MenuStyle.card(parent)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	head.add_child(row)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(v)
	MenuStyle.label(v, date_text(str(e.date)), 34, MenuStyle.INK, "demi")
	MenuStyle.label(v, "%s · %s · départs %s" % [RoundStats.FORMATS[str(e.format)][2], level_name(int(e.level)),
		str(CourseCatalog.TEES[e.get("tee", "blancs")][0]).to_lower()], 26, MenuStyle.DIM)
	if not e.official:
		MenuStyle.label(v, "Hors records : un trou a été recommencé", 24, MenuStyle.GOLD, "demi")
	MenuStyle.title(row, str(int(e.total)), 100)
	MenuStyle.title(row, MenuStyle.diff_text(int(e.diff)), 60, MenuStyle.diff_color(int(e.diff))).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := MenuStyle.label(head, RoundStats.stats_line(e.merged({"holes": e.card.size()})), 26, MenuStyle.DIM, "demi")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for start in range(0, e.card.size(), 9):
		var part: Array = e.card.slice(start, start + 9)
		var card := MenuStyle.card(parent, 24)
		var total := 0
		var par := 0
		var putts := 0
		for h in part:
			par += int(h[1])
			total += int(h[2])
			putts += int(h[3])
		var hh := HBoxContainer.new()
		card.add_child(hh)
		var side := MenuStyle.label(hh, "Aller" if int(part[0][0]) <= 9 else "Retour", 28, MenuStyle.INK, "gras")
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MenuStyle.label(hh, "%d coups · normale %d · %d putts" % [total, par, putts], 25, MenuStyle.DIM, "demi")
		var grid := GridContainer.new()
		grid.columns = part.size()
		grid.add_theme_constant_override("h_separation", 6)
		card.add_child(grid)
		for h in part:
			var cell := VBoxContainer.new()
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_theme_constant_override("separation", 0)
			grid.add_child(cell)
			MenuStyle.label(cell, str(int(h[0])), 24, MenuStyle.INK, "gras").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			MenuStyle.label(cell, "n. %d" % int(h[1]), 21, MenuStyle.DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(_mark(int(h[1]), int(h[2]), 84))
			MenuStyle.label(cell, "%d p." % int(h[3]), 21, MenuStyle.DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# ---------------------------------------------------------------- petites pièces

func _card(text: String) -> VBoxContainer:
	var c := MenuStyle.card(_content)
	MenuStyle.label(c, text, 32, MenuStyle.INK, "gras")
	return c


func _note(parent: Control, text: String) -> void:
	MenuStyle.label(parent, text, 25, MenuStyle.DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _big_stat(parent: Control, value: String, caption: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", MenuStyle.panel_box(20))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	MenuStyle.title(v, value, 84, color).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.label(v, caption, 23, MenuStyle.DIM, "gras").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _small_stat(parent: Control, value: String, caption: String) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", MenuStyle.box(Color(1, 1, 1, 0.06), 22, Color(0, 0, 0, 0), 0, 18))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	p.add_child(v)
	MenuStyle.title(v, value, 56)
	MenuStyle.label(v, caption, 22, MenuStyle.DIM, "gras")


## Pourcentage avec sa barre.
func _gauge(parent: Control, text: String, ratio: float) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	MenuStyle.label(h, text, 28, MenuStyle.INK, "demi").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.label(h, "%d %%" % roundi(ratio * 100.0), 28, MenuStyle.INK, "gras")
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = ratio
	bar.custom_minimum_size = Vector2(0, 16)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", MenuStyle.box(Color(1, 1, 1, 0.12), 8, Color(0, 0, 0, 0), 0, 0))
	bar.add_theme_stylebox_override("fill", MenuStyle.box(MenuStyle.GREEN, 8, Color(0, 0, 0, 0), 0, 0))
	v.add_child(bar)


static func level_name(lv: int) -> String:
	return Shot.LEVEL_NAMES[lv] if lv >= 0 and lv < Shot.LEVEL_NAMES.size() else "Niveau non noté"


## « 2026-12-18 » → « 18 déc. 2026 ».
static func date_text(iso: String) -> String:
	var p := iso.split("-")
	if p.size() != 3:
		return iso
	return "%d %s %s" % [int(p[2]), MONTHS[clampi(int(p[1]) - 1, 0, 11)], p[0]]


## Courbe des scores par rapport à la normale, de la plus ancienne ronde à la plus récente.
class Trend extends Control:
	var values := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var lo: int = mini(values.min(), 0)
		var hi: int = maxi(values.max(), 0)
		var span := maxf(hi - lo, 1.0)
		var top := 48.0
		var bottom := size.y - 16.0
		var y_of := func(v: float) -> float: return bottom - (v - lo) / span * (bottom - top)
		var f := MenuStyle.font("gras")
		var zero: float = y_of.call(0.0)
		draw_dashed_line(Vector2(0, zero), Vector2(size.x, zero), Color(1, 1, 1, 0.3), 2.0, 10.0)
		draw_string(f, Vector2(0, zero - 8.0), "Pair", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, MenuStyle.DIM)
		var pts := PackedVector2Array()
		var x0 := 80.0
		for i in values.size():
			pts.append(Vector2(x0 + (size.x - x0 - 40.0) * i / maxf(values.size() - 1, 1), y_of.call(values[i])))
		draw_polyline(pts, MenuStyle.GOLD, 5.0, true)
		for i in pts.size():
			draw_circle(pts[i], 9.0, MenuStyle.GOLD, true, -1.0, true)
			var t := MenuStyle.diff_text(values[i])
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
			draw_string(f, pts[i] - Vector2(w * 0.5, 18.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, MenuStyle.INK)
