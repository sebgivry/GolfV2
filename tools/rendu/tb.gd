extends SceneTree
## Temps de construction du sol et des arbres du trou 1 (outil de développement, --headless).
var main: Node
var f := 0
func _initialize():
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
func _process(_d):
	f += 1
	if f == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main._load_hole(0)
	if f == 8:
		var n := Node3D.new()
		var t := Time.get_ticks_msec()
		Terrain.build(main.world.course, n, main.world._terrain_mat)
		print("TERRAIN ", Time.get_ticks_msec() - t, " ms")
		t = Time.get_ticks_msec()
		Forest.build(main.world.course, main.world.ground, n, null, null, null, null)
		print("FOREST ", Time.get_ticks_msec() - t, " ms")
		quit()
	return false
