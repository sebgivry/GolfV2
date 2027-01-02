extends SceneTree
## Écran de putting, avec la carte des pentes en couleurs (outil de développement).
## xvfb-run godot --path . --fixed-fps 60 --script res://tools/rendu/green_carte.gd -- /tmp/cap/carte [trou] [dx,dy : balle par rapport au trou, m] [terrain]

var main: Node
var frames := 0
var out := "/tmp/cap/carte"
var hole := 1
var at := Vector2(-4.0, -2.0)
var course := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		hole = int(a[1])
	if a.size() > 2:
		at = Vector2(float(a[2].get_slice(",", 0)), float(a[2].get_slice(",", 1)))
	if a.size() > 3:
		course = int(a[3])
	root.size = Vector2i(720, 1560)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3: # le jeu règle sa fenêtre au démarrage
		root.size = Vector2i(720, 1560)
	if frames == 5:
		main._close_menu()
		main.pin_seed = 0
		main._load_hole(hole - 1)
		main.world.skip_flyover()
	if frames == 8:
		main.play.x = main.play.course.hole_x + at.x
		main.play.y = main.play.course.hole_y + at.y
		main._prepare_next_shot()
		RenderingServer.render_loop_enabled = false
	if frames == 100 or frames == 190:
		RenderingServer.render_loop_enabled = true
	if frames == 106:
		root.get_texture().get_image().save_png(out + "_1.png")
		main._set_view(false)
		RenderingServer.render_loop_enabled = false
	if frames == 196:
		root.get_texture().get_image().save_png(out + "_2.png")
	return frames > 196
