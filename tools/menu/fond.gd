extends SceneTree
## Images de fond des menus : le jeu lui-même, photographié sous un angle de cinéma. Le menu n'a ainsi aucun
## trou à charger (outil de développement) :
## xvfb-run godot --path . --script res://tools/menu/fond.gd -- prefixe trou largeur vue [vue ...]
##   vue : nom:repère:ax,dr,h:ax,dr,h:champ[:sans]
##   repère : « balle » (départ) ou « trou » (drapeau). Œil puis point regardé, en mètres depuis ce repère : vers la
##   cible, vers la droite, hauteur au-dessus du sol. « sans » : sans le golfeur.
## Puis tools/menu/fond.py en fait les fichiers assets/menu/fond_*.jpg.

const PAR_VUE := 4

var main: Node
var frames := 0
var args: PackedStringArray


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	var w := int(args[2])
	root.size = Vector2i(w, w * 2)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _pt(base: Vector2, dir: Vector2, s: String) -> Vector3:
	var p := s.split(",")
	var at := base + dir * float(p[0]) + Vector2(-dir.y, dir.x) * float(p[1])
	return Vector3(at.x, main.world.vis_height(at.x, at.y) + float(p[2]), at.y)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 2:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main.ui.render_quality = 1
		main.world.realtime_shadows = true
		main._load_hole(int(args[1]) - 1)
		main.world.apply_shadows()
		main.world.skip_flyover()
		main.menu.visible = false
		main.ui.hud.visible = false
		main.ui.aim_marks.visible = false
	if frames == 4:
		main.ui.apply_render_scale()
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
	var k := frames - 14
	if k < 0:
		return false
	var idx := k / PAR_VUE + 3
	var f := k % PAR_VUE
	if idx >= args.size():
		return true
	var v := args[idx].split(":")
	main.world.set_process(false)
	main.world.target_ring.visible = false
	main.world.golfer.visible = v.size() < 6
	main.world.ball.scale = Vector3.ONE
	var ball := Vector2(main.play.x, main.play.y)
	var hole: Vector2 = main.play.hole_world()
	var dir := Vector2.from_angle(main.aim)
	var base := ball if v[1] == "balle" else hole
	var cam: Camera3D = main.world.camera
	cam.fov = float(v[4])
	cam.look_at_from_position(_pt(base, dir, v[2]), _pt(base, dir, v[3]))
	if f == PAR_VUE - 1:
		var path := "%s_%s.png" % [args[0], v[0]]
		main.ui.viewport.get_texture().get_image().save_png(path)
		print("capture ", path)
	return false
