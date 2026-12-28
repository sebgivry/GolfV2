class_name Landscape
extends Node
## Le jeu à l'horizontale (réglage « Sens du téléphone »). La verticale reste la base : les écrans sont construits
## pour elle (ui.gd, menu.gd), et ce fichier déplace les mêmes blocs dans une autre disposition. Repasser à la
## verticale les remet exactement où ils étaient. Rien ici ne touche à la physique ni à la façon de frapper.
##
## En jeu : réglages du coup et visée fine sous le pouce gauche, la jauge au centre en bas, FRAPPER sous le pouce
## droit (le pouce ne passe jamais devant la jauge), la carte du trou en haut à gauche, le vent en haut à droite.

signal changed(on: bool)

const BASE := Vector2i(1080, 2160) ## taille de l'interface à la verticale (project.godot)
const LEFT_W := 800.0 ## largeur des réglages du coup, en bas à gauche
const INFO_W := 660.0 ## largeur de la carte du trou, en haut à gauche
const STAGE_W := 1000.0 ## tracé, cartes de résultat : même taille réelle qu'à la verticale
const RELIEF_W := 860.0 ## choix après une balle à l'eau, à droite
const MARGIN := 28

static var on := false ## l'écran est affiché à l'horizontale (lu par les vues 3D)

var wanted := false ## le réglage du joueur
var _ui: GameUI
var _menu: MainMenu
var _ui_moves := Moves.new()
var _menu_moves := Moves.new()
var _hud: Control ## disposition horizontale du jeu
var _center: VBoxContainer
var _side: Control
var _portrait_controls: Control


func setup(ui: GameUI, menu: MainMenu) -> void:
	_ui = ui
	_menu = menu
	_ui.sheet_opened.connect(_fit_sheet)
	get_window().size_changed.connect(_sync)


func _exit_tree() -> void:
	on = false


## Choix du joueur. Le téléphone tourne l'écran, puis la fenêtre change de taille : c'est là que la disposition change.
func choose(horizontal: bool) -> void:
	wanted = horizontal
	if OS.has_feature("mobile"):
		# « Sensor » : l'image suit le téléphone, bouton de charge à gauche ou à droite
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE if horizontal else DisplayServer.SCREEN_PORTRAIT)
	_sync()


func _sync() -> void:
	var win := get_window()
	var land := wanted and win.size.x > win.size.y
	if land == on:
		if land:
			_margins() # demi-tour : l'encoche a changé de côté
		return
	on = land
	# Mêmes tailles réelles dans les deux sens : 1080 unités pour le petit côté de l'écran
	win.content_scale_size = Vector2i(BASE.y, BASE.x) if land else BASE
	_ui.close_sheets()
	if land:
		_layout_ui()
		_layout_menu()
	else:
		_ui.controls.visible = true
		var shown := _ui.controls.modulate.a
		_ui.controls = _portrait_controls
		_ui.controls.modulate.a = shown
		_ui.controls.visible = _ui.controls_shown()
		_ui_moves.undo()
		_menu_moves.undo()
		_hud.queue_free()
		_hud = null
	_margins()
	_menu.refresh_page()
	_ui.apply_render_scale()
	changed.emit(land)


## Encoche et coins arrondis : la même marge des deux côtés, pour que rien ne bouge si on retourne le téléphone.
func _side_inset() -> float:
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0 or safe.size.x <= 0 or OS.has_feature("pc"):
		return 0.0
	var k := _ui.get_viewport().get_visible_rect().size.x / float(win.x)
	return maxf(maxf(safe.position.x, win.x - safe.end.x), 0.0) * k


func _margins() -> void:
	var v := _ui.safe_insets()
	var side := int(_side_inset()) + MARGIN if on else 18
	_ui.hud.add_theme_constant_override("margin_left", side)
	_ui.hud.add_theme_constant_override("margin_right", side)
	_ui.hud.add_theme_constant_override("margin_top", int(v.x) + 16)
	_ui.hud.add_theme_constant_override("margin_bottom", int(v.y) + 16)


# ---------------------------------------------------------------- en jeu

func _layout_ui() -> void:
	var ui := _ui
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.hud.add_child(_hud)
	var portrait_col: Control = ui.stage.get_parent()
	_ui_moves.set_prop(portrait_col, "visible", false)
	# En haut : la carte du trou à gauche, le vent (ou la vitesse du green) à droite
	var info: Control = ui.b_hole.get_parent().get_parent()
	_ui_moves.move(info, _hud)
	info.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	info.size = Vector2(INFO_W, 0)
	var wind: Control = ui.wind_dial.get_parent()
	_ui_moves.move(wind, _hud)
	wind.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	wind.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	# En bas : tout ce qui se range pendant le vol
	var bottom := Control.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(bottom)
	var left := _column(bottom, 10)
	left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	left.custom_minimum_size.x = LEFT_W
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_center = _column(bottom, 8)
	_center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_center.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_center.offset_left = LEFT_W + 24.0
	_center.offset_right = -(ui.tap_pad.custom_minimum_size.x + 48.0)
	var aim: Control = ui.b_left.get_parent().get_parent()
	var pad_row: Control = ui.tap_row
	var pad_size := ui.tap_pad.custom_minimum_size
	# La visée fine et, pour un chip court, les portées de la jauge sur la même rangée : le golfeur reste dégagé
	var above := HBoxContainer.new()
	above.add_theme_constant_override("separation", 20)
	above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(above)
	_ui_moves.move(aim, above)
	_ui_moves.move(ui.reach_row, above)
	ui.reach_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui_moves.set_prop(ui.reach_row, "size_flags_vertical", Control.SIZE_SHRINK_CENTER)
	_ui_moves.move(ui.tap_pad, bottom)
	ui.tap_pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ui.tap_pad.offset_left = -pad_size.x - 12.0
	ui.tap_pad.offset_right = -12.0
	ui.tap_pad.offset_top = -pad_size.y - 12.0
	ui.tap_pad.offset_bottom = -12.0
	# Les réglages sous le pouce gauche ; tout le reste (messages, guide, jauge) au centre, dans le même ordre
	for c in ui.controls.get_children():
		if c == ui.setup_bar:
			_ui_moves.move(c, left)
		elif c != pad_row and c != ui.meter:
			_ui_moves.move(c, _center)
			if c.get_class() == "Control":
				_ui_moves.set_prop(c, "visible", false) # marge au-dessus de la barre de gestes : inutile ici
	_ui_moves.move(ui.meter, _center)
	_portrait_controls = ui.controls
	bottom.modulate.a = ui.controls.modulate.a
	bottom.visible = ui.controls.visible
	ui.controls = bottom

	# Au milieu, sur toute la hauteur : tracé, résultat, bannière. L'analyse du coup va à droite.
	_side = Control.new()
	_side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_side)
	_ui_moves.move(ui.stage, _hud)
	ui.stage.anchor_left = 0.5
	ui.stage.anchor_right = 0.5
	ui.stage.anchor_top = 0.0
	ui.stage.anchor_bottom = 1.0
	ui.stage.offset_left = -STAGE_W * 0.5
	ui.stage.offset_right = STAGE_W * 0.5
	ui.stage.offset_top = 0.0
	ui.stage.offset_bottom = 0.0
	_ui_moves.move(ui.impact_inset, _side)
	# Balle à l'eau : les trois choix à droite, pour voir au centre la balle posée et le golfeur
	var relief: Control = ui.relief_panel
	_ui_moves.move(relief, _side)
	relief.anchor_left = 1.0
	relief.anchor_right = 1.0
	relief.offset_left = -RELIEF_W
	relief.offset_right = 0.0
	relief.offset_bottom = 0.0

	# Panneaux : au centre, pas sur toute la largeur
	for id in ui.sheets():
		var p: Control = ui.sheets()[id]
		_ui_moves.set_prop(p, "anchor_left", 0.5)
		_ui_moves.set_prop(p, "anchor_right", 0.5)
		_ui_moves.set_prop(p, "offset_left", -760.0)
		_ui_moves.set_prop(p, "offset_right", 760.0)
	_ui_moves.set_prop(ui.club_grid, "columns", 5)
	_ui_moves.set_prop(ui.score_grid, "size_flags_horizontal", Control.SIZE_SHRINK_CENTER)
	_ui_moves.set_prop(ui.spin_presets[0].get_parent(), "columns", 6)
	_ui_moves.set_prop(ui.shade_top, "offset_bottom", 130.0)
	_ui_moves.set_prop(ui.shade_bottom, "offset_top", -360.0)


func _process(_delta: float) -> void:
	if not on or _hud == null:
		return
	# Pendant le tracé, la jauge et les réglages passeraient sous la ligne à suivre
	var tracing := _ui.trace_overlay.is_active()
	_center.modulate.a = 0.0 if tracing else 1.0
	# Analyse du coup : réduite s'il le faut pour tenir en hauteur, collée à droite
	var inset := _ui.impact_inset
	if inset.visible and inset.size.y > 0.0:
		var k := minf(1.0, (_side.size.y - 24.0) / inset.size.y)
		inset.scale = Vector2.ONE * k
		inset.position = Vector2(_side.size.x - inset.size.x * k, 8.0)


## Un panneau plus haut que l'écran est réduit pour y tenir en entier.
func _fit_sheet(id: String) -> void:
	var p: Control = _ui.sheets()[id]
	p.scale = Vector2.ONE
	if not on:
		return
	for i in 2: # le temps que les textes prennent leur largeur
		await get_tree().process_frame
	if not on:
		return
	p.offset_top = 0.0
	p.pivot_offset = Vector2(p.size.x * 0.5, p.size.y)
	p.scale = Vector2.ONE * minf(1.0, (_ui.size.y - 20.0) / maxf(p.size.y, 1.0))


## Écran de chargement : le plan du trou plus petit, pour que tout tienne en hauteur.
static func fit_loading(margins: MarginContainer, plan: Control) -> void:
	margins.add_theme_constant_override("margin_top", 30 if on else 120)
	margins.add_theme_constant_override("margin_bottom", 40 if on else 140)
	plan.custom_minimum_size = Vector2(258, 430) if on else Vector2(420, 700)


static func _column(parent: Control, sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


# ---------------------------------------------------------------- menus

## Accueil, nouvelle ronde et pause : la carte à gauche, les choix et les boutons à droite.
func _layout_menu() -> void:
	_split("accueil", 0, 3)
	_split("parcours", 1, 3, [_menu.round_info])
	_split("pause", 0, 3)
	for k in _menu.tab_buttons():
		_menu_moves.set_prop(_menu.tab_buttons()[k], "custom_minimum_size", Vector2(0, 104))


## Page en deux colonnes. Les enfants [from, to[ vont à gauche avec ceux de extra, les suivants à droite.
func _split(page: String, from: int, to: int, extra: Array = []) -> void:
	var col := _menu.page(page)
	var kids := col.get_children()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 44)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_moves.add(col, row)
	var sides: Array[VBoxContainer] = []
	for i in 2:
		var v := _column(row, 18)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.append(v)
	for i in range(from, kids.size()):
		_menu_moves.move(kids[i], sides[0 if i < to or kids[i] in extra else 1])


## Déplacements de blocs d'une disposition à l'autre, et leur retour exact.
class Moves:
	var _nodes := [] ## [bloc, parent d'origine, rang, propriétés de placement]
	var _props := [] ## [objet, propriété, valeur d'origine]
	var _added: Array[Node] = [] ## conteneurs ajoutés, retirés au retour
	var _ranks := {} ## rang d'origine des enfants de chaque parent touché

	const PLACE := ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom", "offset_left", "offset_top",
		"offset_right", "offset_bottom", "grow_horizontal", "grow_vertical", "size_flags_horizontal", "scale"]

	func move(n: Control, to: Node) -> void:
		var from := n.get_parent()
		if not _ranks.has(from):
			_ranks[from] = from.get_children()
		var place := {}
		for p in PLACE:
			place[p] = n.get(p)
		_nodes.append([n, from, (_ranks[from] as Array).find(n), place])
		from.remove_child(n)
		to.add_child(n)

	func add(parent: Node, n: Node) -> void:
		if not _ranks.has(parent):
			_ranks[parent] = parent.get_children()
		parent.add_child(n)
		_added.append(n)

	func set_prop(o: Object, prop: String, value: Variant) -> void:
		_props.append([o, prop, o.get(prop)])
		o.set(prop, value)

	func undo() -> void:
		_props.reverse()
		for p in _props:
			p[0].set(p[1], p[2])
		_nodes.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
		for e in _nodes:
			var n: Control = e[0]
			n.get_parent().remove_child(n)
			e[1].add_child(n)
			for p in PLACE:
				n.set(p, e[3][p])
		for a in _added:
			a.get_parent().remove_child(a)
			a.queue_free()
		# L'ordre d'origine ; les blocs ajoutés entre-temps restent après
		for parent in _ranks:
			var i := 0
			for c in _ranks[parent]:
				if is_instance_valid(c) and c.get_parent() == parent:
					parent.move_child(c, i)
					i += 1
		_nodes.clear()
		_props.clear()
		_added.clear()
		_ranks.clear()
