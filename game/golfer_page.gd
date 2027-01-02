class_name GolferPage
extends RefCounted
## La page « Mon golfeur » du menu : l'aperçu en haut, puis quatre onglets (Visage, Cheveux, Tenue, Accessoires) de
## styles et de couleurs. Chaque toucher s'applique tout de suite, en aperçu comme en partie, et se garde.

signal changed

## Onglet : [nom, cadrer la tête, rangées]. Rangée : clé de GolferLook.STYLES ou COLORS, ou une liste de couleurs
## qui partagent une seule grille (on choisit d'abord le morceau).
const TABS := [
	["Visage", true, ["expression", "peau", "iris", "taches"]],
	["Cheveux", true, ["coiffure", "cheveux", "barbe"]],
	["Tenue", false, [["polo", "bande", "garniture", "pantalon", "ceinture", "souliers", "gant"]]],
	["Accessoires", true, ["chapeau", ["chapeau", "visiere"], "lunettes", "monture", "boucles"]],
]
const STYLE_NAMES := {"expression": "Expression", "taches": "Taches de rousseur", "coiffure": "Coiffure", "barbe": "Barbe",
	"chapeau": "Chapeau", "lunettes": "Lunettes", "boucles": "Boucles d'oreilles"}

var look := GolferLook.new()
var preview := GolferPreview.new()
var b_random: Button
var b_reset: Button
var b_swing: Button
var _menu: MainMenu
var _tabs: Array[Button] = []
var _pages: Array[VBoxContainer] = []
var _scroll: ScrollContainer
var _refresh: Array[Callable] = [] ## remet chaque rangée à jour d'après le choix


func build(menu: MainMenu, col: VBoxContainer) -> void:
	_menu = menu
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	var t := MenuStyle.title(head, "Mon golfeur", 76)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_random = _small(head, "Au hasard")
	b_random.pressed.connect(func():
		look.shuffle()
		_apply())
	b_reset = _small(head, "Réinitialiser")
	b_reset.pressed.connect(func():
		menu.ask("Revenir au golfeur de départ ?", "Tes couleurs et tes styles seront remplacés.", "REVENIR", func():
			look.reset()
			_apply()))
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(0, 300)
	col.add_child(preview)
	b_swing = _small(preview, "Voir l'élan")
	b_swing.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b_swing.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b_swing.grow_vertical = Control.GROW_DIRECTION_BEGIN
	b_swing.pressed.connect(preview.show_swing)
	_tabs = menu.segmented(col, TABS.map(func(e: Array) -> String: return e[0]), show_tab)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 16
	_scroll.custom_minimum_size.y = 660
	col.add_child(_scroll)
	var list := MarginContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for e in TABS:
		var pg := MenuStyle.card(list, 26)
		pg.add_theme_constant_override("separation", 26)
		_pages.append(pg)
		for r in e[2]:
			if r is Array:
				_color_rows(pg, r)
			elif GolferLook.STYLES.has(r):
				_style_row(pg, r)
			else:
				_color_rows(pg, [r])
	setup(look)
	show_tab(0)


func setup(l: GolferLook) -> void:
	look = l
	preview.golfer.dress(look)
	_update()


func show_tab(i: int) -> void:
	_menu.set_segment(_tabs, i)
	for k in _pages.size():
		(_pages[k].get_parent() as Control).visible = k == i
	_scroll.scroll_vertical = 0
	preview.focus_head(TABS[i][1])


func _apply() -> void:
	preview.golfer.dress(look)
	_update()
	changed.emit()


func _update() -> void:
	for f in _refresh:
		f.call()


func _small(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 84)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", MenuStyle.font("gras"))
	b.add_theme_font_size_override("font_size", 28)
	MenuStyle.skin_button(b, "hud", "bouton_p")
	MenuStyle.press_scale(b)
	parent.add_child(b)
	return b


func _row(parent: Control, caption: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	parent.add_child(v)
	if caption != "":
		MenuStyle.label(v, caption, 28, MenuStyle.DIM, "demi")
	return v


## Pastilles de texte, sur autant de lignes qu'il faut. Rend les boutons.
func _chips(parent: Control, names: Array, on_pick: Callable) -> Array[Button]:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	parent.add_child(flow)
	var out: Array[Button] = []
	for i in names.size():
		var b := _small(flow, names[i])
		b.pressed.connect(on_pick.bind(i))
		out.append(b)
	return out


func _mark(buttons: Array[Button], sel: int) -> void:
	for i in buttons.size():
		MenuStyle.skin_button(buttons[i], "or" if i == sel else "verre", "bouton_p")
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			buttons[i].add_theme_color_override(c, MenuStyle.NAVY if i == sel else MenuStyle.INK)


func _style_row(parent: Control, key: String) -> void:
	var v := _row(parent, STYLE_NAMES[key])
	v.name = "Style_" + key
	var ids: Array = GolferLook.STYLES[key].map(func(s: Array) -> String: return s[0])
	var bs := _chips(v, GolferLook.STYLES[key].map(func(s: Array) -> String: return s[1]), func(i: int):
		look.styles[key] = ids[i]
		_apply())
	_refresh.append(func(): _mark(bs, ids.find(look.styles[key])))


## Une grille de couleurs pour un ou plusieurs morceaux (toutes les clés offrent alors les mêmes couleurs).
func _color_rows(parent: Control, keys: Array) -> void:
	var v := _row(parent, GolferLook.COLORS[keys[0]][0] if keys.size() == 1 else "")
	v.name = "Couleur_" + keys[0]
	var at := [0] # morceau choisi
	var parts: Array[Button] = []
	if keys.size() > 1:
		parts = _chips(v, keys.map(func(k: String) -> String: return GolferLook.COLORS[k][0]), func(i: int):
			at[0] = i
			_update())
	var list: Array = GolferLook.COLORS[keys[0]][1]
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	var bs: Array[Button] = []
	for c: String in list:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(84, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			look.colors[keys[at[0]]] = c
			_apply())
		MenuStyle.press_scale(b)
		grid.add_child(b)
		bs.append(b)
	_refresh.append(func():
		_mark(parts, at[0])
		for i in bs.size():
			var on: bool = list[i] == look.colors[keys[at[0]]]
			var sb := MenuStyle.box(Color(list[i]), 26, MenuStyle.GOLD if on else Color(1, 1, 1, 0.22), 8 if on else 2, 0)
			for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				bs[i].add_theme_stylebox_override(s, sb)
		# Une couleur qui ne se verrait pas ne se propose pas
		if "monture" in keys:
			v.visible = look.styles.lunettes != "sans"
		elif "visiere" in keys:
			v.visible = look.styles.chapeau != "sans")
