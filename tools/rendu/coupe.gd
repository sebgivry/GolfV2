extends SceneTree
## Le bord du trou vu de près, des quatre côtés, pour plusieurs trous, avec le relief de la vue de putting (outil de
## développement). Chaque rangée : un trou.
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --path . --fixed-fps 30 --script res://tools/rendu/coupe.gd -- /tmp/cap/coupe.png 1,3,11,15

const SIZE := Vector2i(360, 240)

var main: Node
var cam := Camera3D.new()
var out := "/tmp/cap/coupe.png"
var holes: Array = [1, 3]
var sheet: Image
var n := 0 ## trou en cours
var side := -1
var wait := 5


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		holes = Array(a[1].split(",")).map(func(s): return int(s))
	root.size = Vector2i(360, 720)
	sheet = Image.create(SIZE.x * 4, SIZE.y * holes.size(), false, Image.FORMAT_RGB8)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	wait -= 1
	if wait > 0:
		return false
	wait = 2
	if side < 0:
		_open(holes[n])
		side = 0
		wait = 6
		return false
	if side > 0:
		var img: Image = main.world.get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var h := img.get_width() * SIZE.y / SIZE.x
		img = img.get_region(Rect2i(0, (img.get_height() - h) / 2, img.get_width(), h))
		img.resize(SIZE.x, SIZE.y)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, SIZE), Vector2i((side - 1) * SIZE.x, n * SIZE.y))
	if side == 4:
		n += 1
		side = -1
		sheet.save_png(out)
		return n >= holes.size()
	var hole: Vector3 = main.world._hole_p
	var d := Vector3(cos(side * PI / 2.0 + 0.4), 0.0, sin(side * PI / 2.0 + 0.4))
	cam.look_at_from_position(hole + d * 0.45 + Vector3(0, 0.22, 0), hole)
	cam.make_current()
	side += 1
	return false


func _open(hole: int) -> void:
	main._close_menu()
	main.pin_seed = 0
	main._load_hole(hole - 1)
	main.world.skip_flyover()
	var play: HolePlay = main.play
	var c: Course = play.course
	var d := Vector2(c.tee_x - c.hole_x, c.tee_y - c.hole_y).normalized()
	play.x = c.hole_x + d.x * 5.0
	play.y = c.hole_y + d.y * 5.0
	main._prepare_next_shot()
	if cam.get_parent() == null:
		main.world.add_child(cam)
		cam.fov = 40.0
		cam.near = 0.02
	cam.make_current()
	(main.world.get_viewport() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main.world.pin.scale = Vector3.ONE * 0.001
