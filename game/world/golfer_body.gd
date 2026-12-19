class_name GolferBody
extends Node3D
## Le golfeur animé (purement visuel : la physique et les talents ne dépendent jamais de lui).
## Corps : personnage stylisé CC0 (Quaternius, adouci et tête agrandie), fabriqué par
## tools/golfeur2/build_swing.py. L'élan vient d'une vraie capture de mouvement (CMU, sujet 64),
## transférée et cuite dans l'animation « Elan » : le jeu la joue telle quelle, sans aucun calcul
## par image (rien d'IK ici), pour rester fluide sur téléphone.
##
## Repère local : le golfeur regarde vers +X (vers la balle), la cible est vers -Z.

## Mesures de l'élan, écrites par build_swing.py à côté du modèle (repère de Blender : z vers le haut)
static var _info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/golfeur/golfeur_elan.json"))
static var T_IMPACT: float = _info.impact ## le bâton frappe la balle (s)
static var T_END: float = _info.end ## fin de l'élan (s)
static var GRIP_IMPACT := _to_godot(_info.grip_impact) ## haut de la poignée à l'impact
static var SHAFT_IMPACT := _to_godot(_info.shaft_impact) ## direction du manche à l'impact


static func _to_godot(v: Array) -> Vector3:
	return Vector3(v[0], v[2], -v[1])


## Longueur du bâton affiché (m), de la poignée à la semelle. Un seul élan pour l'instant : tous les
## bâtons ont la longueur qui fait toucher le sol à la semelle (les élans propres au bois 1 et aux
## cocheurs viendront comme types d'élan).

var club_index := -1
## Couleurs des vêtements (futur créateur de personnage).
var shirt_color := Color("#c0392b")
var pants_color := Color("#1c2333")
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _club_root := Node3D.new()
var _swing_t := -1.0 ## temps dans l'élan (-1 = à l'adresse, -2 = fin d'élan tenue)
var _at_address := false
var _alpha_addr := 0.0
var _alpha_imp := 0.0
var _addr_basis := Basis() ## bâton dans la main à l'adresse : la tête posée derrière la balle
var ball_local := Vector3.ZERO ## où est la balle dans le repère du golfeur (selon le bâton)
var _addr_shift := Vector3.ZERO ## décalage du golfeur à l'adresse (repère du golfeur)
var _ball_pos := Vector3.ZERO


func _ready() -> void:
	var model: Node3D = preload("res://assets/golfeur/golfeur.glb").instantiate()
	add_child(model)
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	var att := BoneAttachment3D.new()
	att.bone_name = "Club"
	_skel.add_child(att)
	att.add_child(_club_root)
	_anim.get_animation("Elan").loop_mode = Animation.LOOP_NONE
	_anim.play("Elan")
	_anim.seek(0.0, true)
	_anim.pause()
	_update_position()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		_style(mi as MeshInstance3D)
	_make_shadow()
	set_club(Clubs.DRIVER + 7)


## Fini « arcade » : ombrage en aplats doux (toon) et liseré de lumière sur les contours.
func _style(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.layers = 1 | 2 # couche 2 : projette l'ombre du soleil
	for s in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if src == null:
			continue
		var m := src.duplicate() as BaseMaterial3D
		var n := src.resource_name
		m.metallic = 0.0
		# Blender exporte tout en « mélange alpha » : le corps se dessinerait dans le désordre et on
		# verrait au travers. Tout est opaque, sauf les mèches (découpées plus bas) et la cornée des yeux.
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_BACK
		if n.contains("high-poly"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
		if n == "Polo" or n == "Pantalon":
			m.albedo_color = shirt_color if n == "Polo" else pants_color
			# Tissu : mat, avec le léger voile clair des fibres sur les contours (effet « velours »)
			m.roughness = 0.88
			m.rim_enabled = true
			m.rim = 0.35
			m.rim_tint = 0.75
		elif n.contains("eyebrow") or n.contains("eyelashes") or n.contains("short02"):
			# sourcils, cils, cheveux : mèches découpées dans la texture
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.35
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.7
		elif n.contains("body"):
			m.roughness = 0.62 # peau
			m.rim_enabled = true
			m.rim = 0.12
			m.rim_tint = 0.6
		if m.roughness_texture == null and m.roughness > 0.95:
			m.roughness = 0.8
		mi.set_surface_override_material(s, m)


## Ombre douce sous le golfeur : le terrain a des ombres précalculées, sans elle il semble flotter.
func _make_shadow() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.38))
	g.set_color(1, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var q := PlaneMesh.new()
	q.size = Vector2(0.75, 0.5) # ombre de contact sous les pieds
	var sh := MeshInstance3D.new()
	sh.mesh = q
	sh.material_override = m
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.position = Vector3(0.0, 0.012, 0.0) # entre les pieds
	add_child(sh)


func is_swinging() -> bool:
	return _swing_t >= 0.0


## Lance l'élan; renvoie le temps avant l'impact (s). k : ampleur (0,2 à 1), la force donnée à la jauge :
## un petit chip ne fait plus un élan complet (vidéo du 19 déc.). La montée s'arrête plus bas, le bâton
## redescend par le même chemin, puis le finish est raccourci d'autant.
func swing(k := 1.0) -> float:
	_at_address = false
	_swing_t = 0.0
	_k = clampf(k, 0.2, 1.0)
	_anim.play("Elan")
	_anim.seek(0.0, true)
	_anim.pause()
	return _back_s() + _down_s()


var _k := 1.0
static var T_TOP: float = _info.top ## haut de l'élan complet (s)


func _back_s() -> float:
	return T_TOP * (0.45 + 0.55 * _k)


func _down_s() -> float:
	return (T_IMPACT - T_TOP) * (0.7 + 0.3 * _k)


## Temps de l'animation pour un temps réel t depuis le début de l'élan.
func _anim_time(t: float) -> float:
	if _k >= 0.97:
		return t
	var b := _back_s()
	var d := _down_s()
	if t < b: # montée jusqu'à la hauteur voulue
		var u := t / b
		return _reach() * u * u * (3.0 - 2.0 * u)
	if t < b + d: # redescente par le même chemin, plus vite en bas ; l'impact (bâton rapide) masque le raccord
		var u := (t - b) / d
		return _reach() * (1.0 - u * u)
	# Chip et geste de putt : le bâton reste bas après la frappe (l'animation tourne vite le corps après
	# l'impact, ce qui ressemblait encore à un plein élan)
	if _k < 0.35:
		return 0.0
	# Finish raccourci : on suit l'animation depuis l'impact, puis on tient la pose
	return minf(T_IMPACT + (t - b - d), _finish())


## Hauteur de la montée (temps de l'animation) : le début de l'élan complet est lent, d'où la racine.
func _reach() -> float:
	return T_TOP * sqrt(_k)


## Pose de fin tenue : bâton à l'horizontale pour un chip, finish complet pour un plein élan.
func _finish() -> float:
	# (l'animation tourne vite le corps après l'impact : un chip garde la pose de l'impact, à peine prolongée)
	var u := clampf((_k - 0.35) / 0.65, 0.0, 1.0)
	return T_IMPACT + 0.05 + (T_END - T_IMPACT - 0.05) * u * u


## Remet le golfeur à l'adresse.
func address() -> void:
	if _swing_t == -1.0 and _at_address:
		return
	_club_root.basis = _addr_basis
	_at_address = true
	_swing_t = -1.0
	_anim.play("Elan")
	_anim.seek(0.0, true)
	_anim.pause()
	_update_position()


func _process(delta: float) -> void:
	if _swing_t < 0.0:
		return
	_swing_t += delta
	var a := _anim_time(_swing_t)
	_anim.seek(a, true)
	_club_root.basis = _club_basis_at(a)
	_update_position()
	if _swing_t >= _back_s() + _down_s() + (_finish() - T_IMPACT):
		_anim.pause() # la fin d'élan reste tenue jusqu'au coup suivant
		_swing_t = -2.0


## Le golfeur se place pour frapper la balle (position 3D) vers l'angle aim (radians, repère du parcours).
func place(ball: Vector3, aim: float) -> void:
	var d := Vector3(cos(aim), 0.0, sin(aim))
	basis = Basis.looking_at(d, Vector3.UP)
	_ball_pos = ball
	_update_position()


func _update_position() -> void:
	var w := 1.0 - smoothstep(0.1, T_IMPACT * 0.7, _swing_t / (_back_s() + _down_s()) * T_IMPACT) if _swing_t >= 0.0 else (1.0 if _swing_t == -1.0 else 0.0)
	if _k < 0.35 and _swing_t != -1.0:
		w = 1.0 # petit geste : le golfeur reste placé comme à l'adresse
	position = _ball_pos - basis * (ball_local - _addr_shift * w)


## Bâtons du sac (dans l'ordre de Clubs.LIST) : longueur réelle (m), loft (°) et forme de la tête.
const CLUB_SPECS := [
	[0.89, 3.0, "putter"], [1.15, 10.5, "driver"], [1.09, 15.0, "wood"], [1.07, 18.0, "wood"],
	[1.02, 21.0, "hybrid"], [0.99, 22.0, "iron"], [0.98, 25.0, "iron"], [0.96, 28.0, "iron"],
	[0.94, 32.0, "iron"], [0.93, 36.0, "iron"], [0.91, 40.0, "iron"], [0.90, 45.0, "wedge"],
	[0.89, 50.0, "wedge"], [0.89, 56.0, "wedge"],
]

## Couleurs du bâton (personnalisables plus tard : cosmétique seulement)
var club_colors := {
	"crown": Color("#15171c"), "accent": Color("#e0312b"), "metal": Color("#d5d9df"),
	"shaft": Color("#b9bfc8"), "grip": Color("#1b1c1f"),
}


func set_club(i: int) -> void:
	if i == club_index:
		return
	club_index = i
	var spec: Array = CLUB_SPECS[clampi(i, 0, CLUB_SPECS.size() - 1)]
	var length: float = spec[0]
	for c in _club_root.get_children():
		_club_root.remove_child(c)
		c.queue_free()
	# Un seul élan pour tous les bâtons : on incline le bâton dans la main (dans le plan d'élan)
	# pour que la semelle touche le sol à l'impact, quelle que soit sa longueur.
	var imp := _club_at(T_IMPACT)
	_alpha_imp = _solve_alpha(imp, length)
	_alpha_addr = _solve_alpha(_club_at(0.0), length)
	_club_root.basis = Basis(Vector3(1, 0, 0), _alpha_imp)
	var club_t := imp * _club_root.transform
	# la balle est juste devant le centre de la face à l'impact
	var face_c := club_t * _build_club(spec, length, club_t)
	ball_local = face_c + Vector3(0, 0, -0.024)
	ball_local.y = 0.0
	# À l'adresse, le bâton n'est pas tout à fait au même endroit qu'à l'impact (mains plus en arrière) :
	# le golfeur se tient alors un peu décalé pour que la face soit derrière la balle, puis rejoint
	# sa place d'impact pendant la descente (quelques centimètres, invisibles dans la vitesse).
	# À l'adresse, on oriente le bâton des mains vers la balle (semelle au sol), au lieu de
	# seulement l'incliner dans le plan d'élan : sinon la tête se pose 20 à 40 cm à côté.
	var face_local := club_t.affine_inverse() * face_c
	var addr := _club_at(0.0)
	var g := addr.origin
	var rh := sqrt(maxf(length * length - (g.y + 0.003) * (g.y + 0.003), 0.01))
	var to_ball := Vector3(ball_local.x - g.x, 0.0, ball_local.z + 0.024 - g.z)
	var tip := Vector3(g.x, -0.003, g.z) + to_ball.normalized() * rh
	var d0 := addr.basis.y.normalized()
	var q := Quaternion(d0, (tip - g).normalized())
	_addr_basis = (addr.basis.inverse() * Basis(q) * addr.basis).orthonormalized()
	_club_root.basis = _addr_basis
	var addr_face := (addr * _club_root.transform) * face_local
	_addr_shift = ball_local - (addr_face + Vector3(0, 0, -0.024))
	_addr_shift.y = 0.0
	if _swing_t == -1.0:
		_at_address = false
		address()


## Angle (autour de l'axe X de l'os du bâton) qui pose la semelle au sol pour la pose tr.
func _solve_alpha(tr: Transform3D, length: float) -> float:
	var a := tr.basis.y.y
	var c := tr.basis.z.y
	var r := sqrt(a * a + c * c)
	var phi := atan2(c, a)
	var k := clampf(-(tr.origin.y + 0.003) / (length * r), -1.0, 1.0)
	var a1 := wrapf(phi - acos(k), -PI, PI)
	var a2 := wrapf(phi + acos(k), -PI, PI)
	return a1 if absf(a1) < absf(a2) else a2


## Inclinaison du bâton dans la main pendant l'élan : posé au sol à l'adresse, au sol à l'impact.
func _club_basis_at(t: float) -> Basis:
	if t < 0.0:
		return _addr_basis
	var w := 1.0 - smoothstep(0.0, 0.45, absf(t - T_IMPACT))
	var imp := Quaternion(Basis(Vector3(1, 0, 0), _alpha_imp))
	return Basis(Quaternion(_addr_basis).slerp(imp, w))


## Transform du haut de la poignée (os du bâton) dans le repère du golfeur, au temps t de l'élan.
func _club_at(t: float) -> Transform3D:
	var cur := _anim.current_animation_position
	_anim.seek(t, true)
	var bi := _skel.find_bone("Club")
	var to_golfer := Transform3D.IDENTITY
	var n: Node = _skel
	while n != null and n != self:
		if n is Node3D:
			to_golfer = (n as Node3D).transform * to_golfer
		n = n.get_parent()
	var tr := to_golfer * _skel.get_bone_global_pose(bi)
	_anim.seek(cur, true)
	return tr


# ---------------------------------------------------------------- le bâton

func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.metallic_specular = 0.6
	return m


func _part(mesh: Mesh, m: Material, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.layers = 1 | 2
	_club_root.add_child(mi)


## Construit le bâton; renvoie le centre de la face (repère de l'os du bâton).
func _build_club(spec: Array, length: float, club_t: Transform3D) -> Vector3:
	var kind: String = spec[2]
	var loft: float = deg_to_rad(spec[1])
	# Poignée et manche. L'os part du haut de la poignée et suit le manche (+Y) vers la tête.
	var gm := CylinderMesh.new()
	gm.top_radius = 0.0145
	gm.bottom_radius = 0.0105
	gm.height = 0.27
	gm.radial_segments = 10
	gm.rings = 1
	_part(gm, _mat(club_colors.grip, 0.0, 0.85), Transform3D(Basis(), Vector3(0, 0.135, 0)))
	var sm := CylinderMesh.new()
	sm.top_radius = 0.0068
	sm.bottom_radius = 0.0045
	sm.height = length - 0.27
	sm.radial_segments = 8
	sm.rings = 1
	_part(sm, _mat(club_colors.shaft, 0.95, 0.2), Transform3D(Basis(), Vector3(0, 0.27 + (length - 0.27) * 0.5, 0)))
	# Repère de la tête : semelle à plat sur le sol à l'impact, face vers la cible (X), pointe vers l'extérieur.
	var inv := club_t.basis.inverse()
	var toe_g := -club_t.basis.z
	toe_g.y = 0.0
	var toe := (inv * toe_g.normalized())
	var fx := Vector3(1, 0, 0)
	toe = (toe - fx * toe.dot(fx)).normalized()
	var up := toe.cross(fx).normalized() # haut de la tête
	if (club_t.basis * up).y < 0.0:
		up = -up
	var face := up.cross(toe).normalized()
	# le loft penche la face vers le haut (rotation autour de l'axe pointe-talon)
	var hb := Basis(toe, -loft) * Basis(face, up, toe)
	var base := Vector3(0, length, 0)
	var face_c := base
	var mats := {
		"crown": _mat(club_colors.crown, 0.3, 0.35), "accent": _mat(club_colors.accent, 0.2, 0.4),
		"metal": _mat(club_colors.metal, 0.95, 0.22),
	}
	match kind:
		"driver", "wood", "hybrid":
			var big: float = {"driver": 1.0, "wood": 0.78, "hybrid": 0.62}[kind]
			var sp := SphereMesh.new()
			sp.radius = 0.5
			sp.height = 1.0
			sp.radial_segments = 16
			sp.rings = 8
			var size := Vector3(0.105, 0.058, 0.11) * big # (avant-arrière, hauteur, pointe-talon)
			var center := base + hb.y * size.y * 0.5 + hb.z * size.z * 0.42 - hb.x * size.x * 0.45
			var b := Basis(hb.x * size.x, hb.y * size.y, hb.z * size.z)
			_part(sp, mats.crown, Transform3D(b, center))
			# bande de couleur sur le dessus (accent personnalisable)
			var band := Basis(hb.x * size.x * 0.25, hb.y * size.y * 0.25, hb.z * size.z * 0.9)
			_part(sp, mats.accent, Transform3D(band, center + hb.y * size.y * 0.42 - hb.x * size.x * 0.2))
			# face métallique
			var bx := BoxMesh.new()
			face_c = center + hb.x * size.x * 0.47
			_part(bx, mats.metal, Transform3D(Basis(hb.x * 0.006, hb.y * size.y * 0.75, hb.z * size.z * 0.8), face_c))
		_:
			var wedge := kind == "wedge"
			var size := Vector3(0.022, 0.05 if not wedge else 0.058, 0.078) # (épaisseur, hauteur, longueur)
			var bx := BoxMesh.new()
			var center := base + hb.y * size.y * 0.5 + hb.z * size.z * 0.45
			_part(bx, mats.metal, Transform3D(Basis(hb.x * size.x, hb.y * size.y, hb.z * size.z), center))
			face_c = center + hb.x * size.x * 0.5
			# dos creux (cavité) coloré : marque visuelle du fer, couleur d'accent
			_part(bx, mats.accent if not wedge else mats.crown, Transform3D(
					Basis(hb.x * 0.008, hb.y * size.y * 0.45, hb.z * size.z * 0.7),
					center - hb.x * size.x * 0.55 - hb.y * size.y * 0.08))
	# col (hosel) qui relie le manche à la tête
	var hm := CylinderMesh.new()
	hm.top_radius = 0.0065
	hm.bottom_radius = 0.0075
	hm.height = 0.045
	hm.radial_segments = 8
	hm.rings = 1
	_part(hm, mats.metal if kind != "driver" else mats.crown, Transform3D(Basis(), base - Vector3(0, 0.02, 0)))
	return face_c
