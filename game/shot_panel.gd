class_name ShotPanel
extends HBoxContainer
## Écran partagé : ce que montre le panneau du bas quand il n'y a rien à régler. Pendant le vol, la carte du trou et les
## chiffres du coup en direct ; pendant le survol, la présentation du trou ; pendant le putt du partenaire, un rappel.

signal speed_pressed
signal skip_pressed

var map: MiniMap
var _title: Label
var _tiles := {} ## nom -> {box, cap, val}
var _speed: Button
var _skip: Button
var _tick := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 22)
	map = MiniMap.new()
	map.big = true
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_title = MenuStyle.label(v, "", 38, MenuStyle.GOLD, "gras")
	for id in ["a", "b", "c"]:
		var p := PanelContainer.new()
		p.theme_type_variation = "SetupTile"
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(p)
		var t := VBoxContainer.new()
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_theme_constant_override("separation", -8)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(t)
		var cap := MenuStyle.label(t, "", 28, MenuStyle.DIM, "demi")
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var val := MenuStyle.label(t, "", 76, MenuStyle.INK, "titre")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tiles[id] = {"box": p, "cap": cap, "val": val}
	_speed = _big(v, speed_pressed)
	_skip = _big(v, skip_pressed)


func _big(parent: Control, sig: Signal) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "ModeButton"
	b.custom_minimum_size = Vector2(0, 150)
	b.add_theme_font_size_override("font_size", 38)
	b.pressed.connect(func(): sig.emit())
	MenuStyle.press_scale(b)
	parent.add_child(b)
	return b


func _set_tile(id: String, cap: String, val: String) -> void:
	var t: Dictionary = _tiles[id]
	t.box.visible = cap != ""
	if t.cap.text != cap:
		t.cap.text = cap
	if t.val.text != val:
		t.val.text = val


## Les chiffres changent 12 fois par seconde : lisibles, et le panneau n'est pas redessiné à chaque image.
func show_flight(delta: float, title: String, dist_m: float, high_m: float, speed_ms: float, speed_text: String) -> void:
	_speed.visible = true
	_skip.visible = false
	_speed.text = speed_text
	_title.text = title
	_tick -= delta
	if _tick > 0.0 and _tiles.b.box.visible:
		return
	_tick = 0.08
	_set_tile("a", "Distance", Fmt.yards(dist_m))
	_set_tile("b", "Hauteur", "%d pi" % roundi(maxf(high_m, 0.0) / Shot.FT))
	_set_tile("c", "Vitesse", "%d km/h" % roundi(speed_ms * 3.6))


func show_hole(title: String, par: String, dist_m: float) -> void:
	_speed.visible = false
	_skip.visible = true
	_skip.text = "Jouer"
	_title.text = title
	_set_tile("a", "Normale", par)
	_set_tile("b", "Longueur", Fmt.yards(dist_m))
	_set_tile("c", "", "")


## Après le coup : la carte reste, les chiffres deviennent ceux du résultat ([légende, valeur], trois au plus).
func show_result(title: String, rows: Array) -> void:
	_speed.visible = false
	_skip.visible = false
	_title.text = title
	var i := 0
	for id in _tiles:
		_set_tile(id, rows[i][0] if i < rows.size() else "", rows[i][1] if i < rows.size() else "")
		i += 1


func show_partner(speed_text: String) -> void:
	_speed.visible = true
	_skip.visible = true
	_speed.text = speed_text
	_skip.text = "Passer"
	_title.text = "Putt du partenaire"
	for id in _tiles:
		_set_tile(id, "", "")


func _process(_delta: float) -> void:
	if visible and size.y > 0.0: # la carte garde les proportions du plan
		var w := roundf(size.y * MiniMap.RATIO)
		if map.custom_minimum_size.x != w:
			map.custom_minimum_size.x = w
