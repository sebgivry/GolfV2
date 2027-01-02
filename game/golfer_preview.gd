class_name GolferPreview
extends SubViewportContainer
## Aperçu 3D du golfeur dans « Mon golfeur » : debout, on le fait tourner du doigt, et il peut montrer son élan.
## Son monde 3D est à lui : aucun trou n'est chargé, et rien n'est calculé quand la page est fermée.

const FULL := [0.86, 2.15] ## hauteur visée et hauteur vue (m) : le corps au complet
const HEAD := [1.44, 0.98] ## la tête

var golfer := GolferBody.new()
var _pivot := Node3D.new()
var _cam := Camera3D.new()
var _view := SubViewport.new()
var _t := 0.0
var _yaw := 0.35
var _zoom := 0.0 ## 0 : corps, 1 : tête
var _zoom_to := 0.0
var _swing_left := 0.0


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_view.handle_input_locally = false
	add_child(_view)
	light(_view)
	_cam.fov = 22.0
	_view.add_child(_cam)
	_view.add_child(_pivot)
	_pivot.add_child(golfer)


## Lumière chaude de fin d'après-midi, comme sur le parcours.
static func light(parent: Node) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#a9c4d6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cfe0f2")
	env.ambient_light_energy = 0.62
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff0d8")
	sun.light_energy = 0.95
	sun.rotation = Vector3(-0.75, 0.65, 0)
	parent.add_child(sun)


func _ready() -> void:
	golfer.stand(0.0)
	_place_camera()


func focus_head(on: bool) -> void:
	_zoom_to = 1.0 if on else 0.0


func show_swing() -> void:
	focus_head(false)
	golfer.basis = Basis(Vector3.UP, -PI / 2.0) # à l'adresse, il regarde la balle, face à nous
	golfer.set_club(Clubs.DRIVER)
	golfer._ball_pos = golfer.basis * golfer.ball_local
	golfer.swing()
	_swing_left = GolferBody.T_END + 1.3


func _gui_input(e: InputEvent) -> void:
	var d := 0.0
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		d = e.relative.x
	if d != 0.0:
		_yaw = wrapf(_yaw + d * 0.009, -PI, PI)
		accept_event()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if _swing_left > 0.0:
		_swing_left -= delta
		if _swing_left <= 0.0:
			golfer.basis = Basis.IDENTITY
	if _swing_left <= 0.0:
		golfer.stand(_t)
	_zoom = move_toward(_zoom, _zoom_to, delta * 3.0)
	_place_camera()


func _place_camera() -> void:
	_pivot.rotation.y = _yaw
	var z := smoothstep(0.0, 1.0, _zoom)
	var wide := 1.35 if _swing_left > 0.0 else 1.0 # place pour le bâton
	var see: float = lerpf(FULL[1], HEAD[1], z) * wide
	var at: float = lerpf(FULL[0], HEAD[0], z) * (1.15 if _swing_left > 0.0 else 1.0)
	_cam.position = Vector3(0, at, see * 0.5 / tan(deg_to_rad(_cam.fov * 0.5)))
