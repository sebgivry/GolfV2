class_name GreenHints
extends Node3D
## Repères de lecture du green, au choix (bouton « Lecture » au putting) :
##   « niveaux » : des barres posées en travers entre la balle et le trou, comme un niveau de menuisier. Chaque barre penche
##     du côté où le green penche. L'inclinaison est amplifiée, sinon elle ne se voit pas de derrière la balle ;
##   « perles » : des points sur le green qui glissent vers le bas de la pente, plus vite quand c'est raide.
## Ni l'un ni l'autre ne montre la ligne de la balle ni la force : c'est au joueur de les trouver.

const TILT := 7.0 ## amplification de la pente en travers
const TILT_MAX := 0.62 ## (rad)
const HALF_W := 0.27 ## demi-largeur d'une barre (m)
const STEP := 0.9 ## une perle par carré de 90 cm

var _bars := MeshInstance3D.new()
var _beads := MultiMeshInstance3D.new()
var _key := ""


func _ready() -> void:
	_bars.material_override = _bar_material()
	_bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bars)
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	q.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	_beads.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/green_beads.gdshader")
	_beads.material_override = mat
	_beads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beads)


static func _bar_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## at : (x, y) sur le green -> point 3D. Ne reconstruit que si la balle, le trou ou le choix a changé.
func refresh(show_it: bool, kind: String, g: Green, x: float, y: float, at: Callable) -> void:
	visible = show_it and (kind == "niveaux" or kind == "perles")
	if not visible:
		return
	_bars.visible = kind == "niveaux"
	_beads.visible = kind == "perles"
	var key := "%s/%d/%.3f/%.3f/%.3f/%.3f" % [kind, g.get_instance_id(), x, y, g.hole_x, g.hole_y]
	if key == _key:
		return
	_key = key
	if kind == "niveaux":
		_build_bars(g, x, y, at)
	else:
		_build_beads(g, x, y, at)


## Inclinaison affichée (rad) d'une barre : positive = la droite est plus haute.
static func bar_tilt(across: float) -> float:
	return clampf(across * TILT, -TILT_MAX, TILT_MAX)


func _build_bars(g: Green, x: float, y: float, at: Callable) -> void:
	var d := Vector2(g.hole_x - x, g.hole_y - y)
	var L := d.length()
	if L < 0.6:
		_bars.mesh = null
		return
	var u := d / L
	var r := Vector2(-u.y, u.x) # la droite du joueur
	var n := clampi(roundi(L / 2.0), 2, 4)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		# Première barre assez loin de la balle pour ne pas la cacher, dernière juste avant le trou
		var t := lerpf(clampf(1.2 / L, 0.3, 0.4), 0.92, float(i) / (n - 1))
		var px := x + d.x * t
		var py := y + d.y * t
		if not g.on_green(px, py):
			continue
		var gr := g.gradient(px, py)
		var a := bar_tilt(gr[0] * r.x + gr[1] * r.y)
		var along := gr[0] * u.x + gr[1] * u.y
		var side := Vector3(r.x, 0.0, r.y)
		var c: Vector3 = at.call(px, py) + Vector3(0, 0.035 + sin(absf(a)) * HALF_W, 0)
		var tilted := side * cos(a) + Vector3(0, sin(a), 0)
		# Orange : ça monte ici ; bleu : ça descend ; blanc : plat
		var col := Color.WHITE.lerp(Color("#ff9a2e") if along > 0.0 else Color("#4db8ff"), clampf(absf(along) / 0.02, 0.0, 1.0))
		_strip(st, c - side * HALF_W, c + side * HALF_W, 0.006, Color(1, 1, 1, 0.4)) # l'horizontale, pour comparer
		_strip(st, c - tilted * HALF_W, c + tilted * HALF_W, 0.026, Color(0.03, 0.08, 0.16, 0.75))
		_strip(st, c - tilted * (HALF_W - 0.008) - Vector3(u.x, 0, u.y) * 0.004, c + tilted * (HALF_W - 0.008) - Vector3(u.x, 0, u.y) * 0.004, 0.017, col)
	_bars.mesh = st.commit()


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, h: float, col: Color) -> void:
	var up := Vector3(0, h * 0.5, 0)
	for p: Vector3 in [a - up, a + up, b + up, a - up, b + up, b - up]:
		st.set_color(col)
		st.add_vertex(p)


func _build_beads(g: Green, x: float, y: float, at: Callable) -> void:
	var mid := Vector2(x + g.hole_x, y + g.hole_y) * 0.5
	var rad := Vector2(g.hole_x - x, g.hole_y - y).length() * 0.5 + 2.0
	var xf: Array[Transform3D] = []
	var data: Array[Color] = []
	var n := ceili(rad / STEP)
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := mid + Vector2(i + (0.5 if j % 2 != 0 else 0.0), j) * STEP
			if p.distance_to(mid) > rad or not g.on_green(p.x, p.y):
				continue
			var gr := g.gradient(p.x, p.y)
			xf.append(Transform3D(Basis(), at.call(p.x, p.y) + Vector3(0, 0.012, 0)))
			data.append(Color(gr[0], gr[1], fposmod(i * 0.37 + j * 0.61, 1.0), 0.0))
	var mm := _beads.multimesh
	mm.instance_count = 0
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_custom_data(i, data[i])
