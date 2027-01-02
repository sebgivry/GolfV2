extends SceneTree
## Planche de contrôle de la garde-robe : une variante par case.
## xvfb-run godot --path . --script res://tools/golfeur3/garde_robe.gd -- sortie.png cle [cote|dos|corps] [chapeau]
## cle : expression, coiffure, barbe, chapeau, lunettes… ou « hasard » (corps au complet).
var out := ""
var frames := 0
var size := Vector2i.ZERO
var all: Array[GolferBody] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var key: String = args[1]
	var view: String = args[2] if args.size() > 2 else ""
	var n: int = 12 if key == "hasard" else GolferLook.STYLES[key].size()
	var full := view == "corps" or key == "hasard"
	var cols := mini(n, 6) if full else n
	var rows := ceili(n / float(cols))
	var cell := Vector2(1.1, 2.0) if full else Vector2(0.72, 0.84)
	size = Vector2i(int(cols * cell.x * (330 if full else 420)), int(rows * cell.y * (330 if full else 420)))
	GolferPreview.light(root)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = rows * cell.y
	cam.position = Vector3((cols - 1) * cell.x * 0.5, (0.9 if full else 1.48) - (rows - 1) * cell.y * 0.5, 8)
	root.add_child(cam)
	seed(4)
	for i in n:
		var g := GolferBody.new()
		if key == "hasard":
			g.look.shuffle()
		else:
			if args.size() > 3:
				g.look.styles.chapeau = args[3]
			g.look.styles[key] = GolferLook.STYLES[key][i][0]
		var pivot := Node3D.new()
		pivot.position = Vector3((i % cols) * cell.x, -(i / cols) * cell.y, 0)
		pivot.rotation.y = {"cote": 0.9, "dos": 2.6}.get(view, 0.25)
		root.add_child(pivot)
		pivot.add_child(g)
		all.append(g)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 2: # la fenêtre a pris la taille du projet au premier affichage
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = size
		for g in all:
			g.stand(0.0)
	if frames < 8:
		return false
	root.get_texture().get_image().save_png(out)
	return true
