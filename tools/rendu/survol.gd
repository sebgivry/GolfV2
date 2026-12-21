extends SceneTree
## Survol d'intro d'un trou, image par image, pour repérer les sauts du décor (outil de développement) :
## godot --path . --script res://tools/rendu/survol.gd -- prefixe trou [t0 t1 pas_de_capture]
## Avance de 1/60 s par image. Affiche, pour chaque image, la part des pixels du décor (moitié haute) qui change
## nettement : un mouvement continu donne une courbe lisse, un saut (bascule de modèle) donne un pic.
## HAUTE=1 dans l'environnement : qualité Haute.
## Enregistre une image toutes les pas_de_capture images (0 = aucune).

const DT := 1.0 / 60.0
const L := 270
const H := 540

var main: Node
var frames := 0
var k := 0
var t0 := 0.0
var t1 := 5.5
var pas := 0
var args: PackedStringArray
var prev := PackedByteArray()
var parts := PackedFloat32Array()


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	if args.size() > 3:
		t0 = float(args[2])
		t1 = float(args[3])
	if args.size() > 4:
		pas = int(args[4])
	root.size = Vector2i(1080, 2160)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3 and OS.get_environment("HAUTE") != "":
		main.ui.render_quality = 1 # qualité Haute (arbres détaillés plus loin)
		TreeModels.set_detail(TreeModels.DETAIL_HAUTE)
	if frames == 5:
		main.round_course = main.longchamp()
		main.mode = "parcours"
		main.pin_seed = 3
		main._load_hole(int(args[1]) - 1)
	if frames == 10:
		main.ui.view_container.scale = Vector2.ONE
		main.ui.view_container.size = main.ui.size
		main.world.set_process(false)
		main.world.golfer.visible = false
		main.world.aim_arrow.visible = false
	if frames < 20:
		return false
	if frames > 20: # l'image de la position posée au tour précédent
		_mesure(main.ui.viewport.get_texture().get_image())
		k += 1
	var t := t0 + k * DT
	if t > t1:
		_bilan()
		return true
	main.world._flyover_camera(t / main.world.FLYOVER_S, 0.0)
	return false


func _mesure(img: Image) -> void:
	if pas > 0 and k % pas == 0:
		img.save_png("%s_%03d.png" % [args[0], k])
	img.resize(L, H, Image.INTERPOLATE_TRILINEAR)
	img.convert(Image.FORMAT_L8)
	var d := img.get_data()
	if not prev.is_empty():
		var n := 0
		for i in range(0, L * H * 6 / 10):
			if absi(d[i] - prev[i]) > 22:
				n += 1
		parts.append(1000.0 * n / (L * H * 0.6))
	prev = d


func _bilan() -> void:
	# Pic : ce qui dépasse la médiane des images voisines
	var tot := 0.0
	var pics := []
	for i in parts.size():
		var v := parts.slice(maxi(0, i - 4), mini(parts.size(), i + 5))
		v.sort()
		var e := maxf(parts[i] - v[v.size() / 2], 0.0)
		tot += e
		pics.append([e, i + 1])
	pics.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("SURVOL trou %s : %d images, excédent moyen %.2f pour mille" % [args[1], parts.size(), tot / parts.size()])
	for p in pics.slice(0, 12):
		print("  image %d (%.2f s) : +%.1f pour mille" % [p[1], t0 + p[1] * DT, p[0]])
