class_name GolferBody
extends Node3D
## Le golfeur animé (purement visuel : la physique et les talents ne dépendent jamais de lui).
## Corps : personnage original au style dessin (formes rondes, grosse tête, grandes mains), modelé par
## tools/golfeur3/build_rond.py. L'élan est celui de Mixamo (tools/golfeur2/retarget_mixamo.py), recuit
## sur ses proportions dans l'animation « Elan ».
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


## Un seul élan (animation) pour tous les bâtons : chaque bâton garde sa vraie longueur (CLUB_SPECS) et le
## golfeur s'y adapte à l'exécution (voir _apply_posture) : doigts refermés sur la poignée, poings sur le
## manche, buste plus ou moins penché, lie, inclinaison des poignets à l'adresse et écartement des pieds.

var club_index := -1
var look := GolferLook.new() ## apparence choisie dans « Mon golfeur » (cosmétique seulement)
var _head: BoneAttachment3D ## porte les pièces de tête (visage, cheveux, chapeau…)
var _mat_body: StandardMaterial3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _club_root := Node3D.new()
var _swing_t := -1.0 ## temps dans l'élan (-1 = à l'adresse, -2 = fin d'élan tenue)
var _at_address := false
## Posture propre au bâton (19 déc.) : le bâton reste serré dans les poings, comme dans l'animation ; c'est
## le golfeur qui s'adapte à la longueur. Le buste se penche plus (bâton court) ou se redresse (bois 1)
## autour de la ligne de jeu, et le bâton s'ouvre un peu à plat dans les mains (angle de lie) : la
## semelle touche le sol à l'adresse et à l'impact, sans que les mains glissent sur la poignée.
var _bend_addr := 0.0 ## inclinaison du buste ajoutée à l'adresse (radians, + = plus penché)
var _bend_imp := 0.0 ## même chose à l'impact
var _lie := 0.0 ## rotation du bâton dans les mains autour de l'axe de la face (radians)
var _length := 0.93
var _hinge := 0.0 ## inclinaison du manche dans la ligne de jeu à l'adresse (radians)
var _stance := 0.0 ## écartement ajouté à chaque pied (m)
var _spine: PackedInt32Array
var _club_bone := -1
var _hand_bone := -1
var ball_local := Vector3.ZERO ## où est la balle dans le repère du golfeur (selon le bâton)
var _addr_shift := Vector3.ZERO ## décalage du golfeur à l'adresse (repère du golfeur)
var _ball_pos := Vector3.ZERO


func _ready() -> void:
	var model: Node3D = preload("res://assets/golfeur/golfeur.glb").instantiate()
	add_child(model)
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	_club_bone = _skel.find_bone("Club")
	_hand_bone = _skel.find_bone("mixamorig_LeftHand")
	for n in ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]:
		_spine.append(_skel.find_bone(n))
	var att := BoneAttachment3D.new()
	att.bone_name = "Club"
	_skel.add_child(att)
	att.add_child(_club_root)
	_anim.get_animation("Elan").loop_mode = Animation.LOOP_NONE
	_anim.play("Elan")
	_anim.seek(0.0, true)
	_anim.pause()
	_update_position()
	_mat_body = _body_material()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		_style(mi as MeshInstance3D)
	_head = BoneAttachment3D.new()
	_head.bone_name = "mixamorig_Head"
	_skel.add_child(_head)
	dress(look)
	_make_shadow()
	set_club(Clubs.DRIVER + 7)


## Un seul matériau pour tout le personnage : chaque pièce pointe sur une case de la palette, et l'ombrage doux
## (creux, joues rosées) est peint par sommet.
func _body_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.72
	m.metallic_specular = 0.35
	m.rim_enabled = true # liseré de lumière doux sur les contours
	m.rim = 0.3
	m.rim_tint = 0.7
	return m


func _style(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.layers = 1 | 2 # couche 2 : projette l'ombre du soleil
	mi.material_override = _mat_body


## Habille le golfeur : couleurs et pièces de tête. Peut être rappelé en tout temps ; l'élan et la prise n'y changent rien.
func dress(l: GolferLook) -> void:
	look = l
	if _head == null:
		return # pas encore dans la scène : _ready s'en charge
	_mat_body.albedo_texture = look.palette_texture()
	var want := look.pieces()
	for c in _head.get_children():
		if str(c.get_meta("piece")) in want:
			want.erase(str(c.get_meta("piece")))
		else:
			_head.remove_child(c)
			c.queue_free()
	# Les pièces sont modelées sur le personnage au repos : on retire la pose de repos de la tête
	var rest := _skel.get_bone_global_rest(_skel.find_bone("mixamorig_Head")).affine_inverse()
	for p in want:
		var mi := MeshInstance3D.new()
		mi.mesh = GolferLook.mesh(p)
		mi.set_meta("piece", p)
		mi.transform = rest
		_style(mi)
		_head.add_child(mi)


## Debout, les bras le long du corps, sans bâton (aperçu de « Mon golfeur »). t : temps, pour la respiration.
func stand(t: float) -> void:
	_swing_t = -3.0
	_at_address = false
	_anim.pause()
	_club_root.visible = false
	_skel.reset_bone_poses()
	position = Vector3.ZERO
	var br := sin(t * 1.9)
	_turn("Spine1", Basis(Vector3.RIGHT, 0.012 * br))
	_turn("Head", Basis(Vector3.UP, 0.09 * sin(t * 0.7)) * Basis(Vector3.RIGHT, 0.02 * br))
	for side in ["Left", "Right"]:
		var k := 1.0 if side == "Left" else -1.0
		_turn(side + "Arm", Basis(Vector3.UP, -0.10 * k) * Basis(Vector3.BACK, (-1.14 + 0.015 * br) * k))
		_turn(side + "ForeArm", Basis(Vector3.RIGHT, -0.30) * Basis(Vector3.BACK, -0.28 * k))
		_turn(side + "Hand", Basis(Vector3.BACK, -0.16 * k))
		for f in FINGERS: # doigts détendus, à demi refermés
			for j in 3:
				_turn("%sHand%s%d" % [side, f, j + 1], Basis(Vector3.BACK, -0.30 * k))


## Tourne un os de r (repère du squelette), par rapport à sa pose actuelle.
func _turn(bone: String, r: Basis) -> void:
	var b := _fb(bone)
	var g := _skel.get_bone_global_pose(b)
	var pg := _skel.get_bone_global_pose(_skel.get_bone_parent(b))
	_skel.set_bone_pose_rotation(b, (pg.basis.inverse() * r * g.basis).get_rotation_quaternion())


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
	_club_root.visible = true
	_swing_t = 0.0
	_k = clampf(k, 0.2, 1.0)
	_anim.play("Elan")
	pose_at(0.0)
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
	_at_address = true
	_club_root.visible = true
	_swing_t = -1.0
	_anim.play("Elan")
	pose_at(-1.0)
	_anim.pause()
	_update_position()


func _process(delta: float) -> void:
	if _swing_t < 0.0:
		return
	_swing_t += delta
	pose_at(_anim_time(_swing_t))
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
	_length = spec[0]
	for c in _club_root.get_children():
		_club_root.remove_child(c)
		c.queue_free()
	# Angle de lie : un bâton long se tient un peu plus à plat, un court un peu plus droit (le fer droit,
	# le plus droit de tous). Le reste de l'écart de longueur est pris par la posture.
	# (degrés, + = plus à plat)
	var lie_deg := clampf((_length - CLUB_LEN_ANIM) * 32.0, -4.0, 8.0)
	if spec[2] == "putter":
		lie_deg = -7.0
	_stance = clampf((_length - 0.95) * 0.3, -0.02, 0.06)
	var sgn := _lie_sign()
	_lie = deg_to_rad(lie_deg) * sgn
	_hinge = 0.0
	_bend_addr = _solve(0.0, true, _lie)
	# À l'impact, les bras tendus remontent les mains : le buste plonge au plus de 6° de plus qu'à
	# l'adresse, et le bâton se redresse un peu dans les mains pour le reste (comme le manche qui
	# fléchit vers le bas chez un vrai joueur).
	_bend_imp = _solve(T_IMPACT, true, _lie)
	_lie_imp = _lie
	if spec[2] == "putter": # le fer droit ne fait qu'un petit geste : il frappe dans la pose de l'adresse
		_bend_imp = _bend_addr
	elif _bend_imp > _bend_addr + MAX_DIP:
		_bend_imp = _bend_addr + MAX_DIP
		_lie_imp = _solve(T_IMPACT, false, _bend_imp)
	var putter: bool = spec[2] == "putter"
	# le fer droit frappe dans la pose de l'adresse (petit geste)
	var imp := _club_at(0.0 if putter else T_IMPACT, _bend_imp, _lie_imp)
	# la balle est juste devant le centre de la face à l'impact
	var face_c := imp * _build_club(spec, _length, imp)
	ball_local = face_c + Vector3(0, 0, -0.024)
	ball_local.y = 0.0
	# À l'adresse, les mains sont un peu plus en arrière qu'à l'impact : le golfeur se tient alors
	# décalé de quelques centimètres pour que la face soit derrière la balle, puis rejoint sa place
	# d'impact pendant la descente (invisible dans la vitesse).
	# À l'adresse, les mains sont plus en arrière qu'à l'impact : les poignets inclinent un peu le manche
	# (quelques degrés, dans la ligne de jeu) pour poser la face juste derrière la balle. Le petit écart
	# restant est pris par la place du golfeur, qu'il rejoint pendant la descente.
	var face_local := imp.affine_inverse() * face_c
	var want_z := ball_local.z + 0.024
	var fz := func(h: float) -> float:
		return (_club_at(0.0, _bend_addr, _lie, h) * face_local).z - want_z
	_hinge = 0.0
	for _pass in 2 if not putter else 0:
		_hinge = _solve_hinge(fz)
		# l'inclinaison change un peu la hauteur de la tête : on repose la semelle au sol
		_bend_addr = _solve(0.0, true, _lie)
	var addr_face := _club_at(0.0, _bend_addr, _lie, _hinge) * face_local
	_addr_shift = ball_local - (addr_face + Vector3(0, 0, -0.024))
	_addr_shift.y = 0.0
	if _swing_t == -1.0:
		_at_address = false
		address()
	else:
		pose_at(_anim.current_animation_position)


func _solve_hinge(fz: Callable) -> float:
	var lo := -0.2
	var hi := 0.2
	var f_lo: float = fz.call(lo)
	if f_lo * float(fz.call(hi)) < 0.0:
		for _it in 18:
			var m := (lo + hi) * 0.5
			var fm: float = fz.call(m)
			if (fm > 0.0) == (f_lo > 0.0):
				lo = m
				f_lo = fm
			else:
				hi = m
		return (lo + hi) * 0.5
	return 0.0


## Longueur du bâton tenu dans l'animation (mesurée par retarget_mixamo.py).
static var CLUB_LEN_ANIM: float = _info.get("club_len", 0.93)


const MAX_DIP := 0.1 ## plongée du buste permise entre l'adresse et l'impact (radians, 6°)
var _lie_imp := 0.0


## Inclinaison du buste (bend = true, l'autre valeur est le lie) ou lie du bâton (bend = false, l'autre
## valeur est l'inclinaison) à donner au temps t pour que la semelle touche le sol.
func _solve(t: float, bend: bool, other: float) -> float:
	var f := func(x: float) -> float:
		return _sole_y(t, x, other) if bend else _sole_y(t, other, x)
	var lo := -0.45
	var hi := 0.45
	var f_lo: float = f.call(lo)
	var f_hi: float = f.call(hi)
	if f_lo * f_hi > 0.0: # pas de solution dans l'intervalle : on garde le plus proche
		return lo if absf(f_lo) < absf(f_hi) else hi
	for _it in 22:
		var m := (lo + hi) * 0.5
		var fm: float = f.call(m)
		if (fm > 0.0) == (f_lo > 0.0):
			lo = m
			f_lo = fm
		else:
			hi = m
	return (lo + hi) * 0.5


func _sole_y(t: float, bend: float, lie: float) -> float:
	return (_club_at(t, bend, lie, _hinge if t == 0.0 else 0.0) * Vector3(0, _length, 0)).y - 0.004


## Sens de rotation qui met le bâton plus à plat (tête plus loin des pieds, à l'adresse).
func _lie_sign() -> float:
	var tr := _club_at(0.0, 0.0, 0.0)
	var a := tr * (Basis(Vector3(1, 0, 0), 0.1) * Vector3(0, 1, 0))
	var b := tr * (Basis(Vector3(1, 0, 0), -0.1) * Vector3(0, 1, 0))
	return 1.0 if a.x > b.x else -1.0


## Inclinaison du buste pendant l'élan : celle de l'adresse, puis celle de l'impact autour de la frappe.
func _bend_at(t: float) -> float:
	return lerpf(_bend_addr, _bend_imp, _imp_w(t))


func _lie_at(t: float) -> float:
	return lerpf(_lie, _lie_imp, _imp_w(t))


## Poids de la posture d'impact autour de la frappe.
func _imp_w(t: float) -> float:
	return 0.0 if t < 0.0 else 1.0 - smoothstep(0.0, 0.45, absf(t - T_IMPACT))


## Met le golfeur dans la pose du temps t de l'élan (t < 0 : adresse), adaptée au bâton tenu.
func pose_at(t: float) -> void:
	_anim.seek(maxf(t, 0.0), true)
	_apply_posture(_bend_at(t), _lie_at(t), _hinge * (1.0 - _imp_w(t)))


## Penche le buste de « bend » autour de la ligne de jeu (réparti sur les trois os du dos) et garde le
## bâton serré dans les mains, ouvert de « lie » autour de l'axe de la face (pivot au milieu des mains).
func _apply_posture(bend: float, lie: float, hinge := 0.0) -> void:
	# Écartement des pieds selon le bâton : plus large au bois 1 (surtout le pied arrière, la balle paraît
	# plus avancée dans le stance), plus serré aux cocheurs. Le pied avant est vers la cible (-Z).
	if absf(_stance) > 0.002:
		_move_limb(_fb("LeftUpLeg"), _fb("LeftLeg"), _fb("LeftFoot"), Vector3(0, 0, -_stance * 0.6))
		_move_limb(_fb("RightUpLeg"), _fb("RightLeg"), _fb("RightFoot"), Vector3(0, 0, _stance * (1.0 if _stance < 0.0 else 1.4)))
	var before := _skel.get_bone_global_pose(_hand_bone)
	var club := _skel.get_bone_global_pose(_club_bone)
	# Le golfeur regarde vers +X, la cible est vers -Z : se pencher vers la balle = tourner autour de -Z
	var r := Basis(Vector3(0, 0, -1), bend / _spine.size())
	for b in _spine:
		var g := _skel.get_bone_global_pose(b)
		var pg := _skel.get_bone_global_pose(_skel.get_bone_parent(b))
		var local := pg.affine_inverse() * Transform3D(r * g.basis, g.origin)
		_skel.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
	var after := _skel.get_bone_global_pose(_hand_bone)
	club = after * before.affine_inverse() * club
	# Les doigts se referment sur la poignée (l'animation les laisse entrouverts), puis le manche passe
	# par le creux des deux poings : main gauche en haut, la droite juste dessous.
	var d := club.basis.y.normalized()
	var lc := _close_fist("Left", d)
	var rc := _close_fist("Right", d)
	var mid := (lc + rc) * 0.5
	# chaque poing glisse sur le manche (petite IK du bras, quelques centimètres)
	for side in ["Left", "Right"]:
		var h: Vector3 = lc if side == "Left" else rc
		var on := mid + d * (h - mid).dot(d)
		_move_hand(side, (on - h).limit_length(0.05))
		if side == "Left":
			lc += (on - h).limit_length(0.05)
		else:
			rc += (on - h).limit_length(0.05)
	var top := lc if (lc - rc).dot(d) < 0.0 else rc
	club.origin = mid + d * ((top - mid).dot(d) - GRIP_END)
	var pivot := Vector3(0, (mid - club.origin).dot(d), 0) # entre les deux mains
	var lr := Basis(Vector3(1, 0, 0), lie) * Basis(Vector3(0, 0, 1), hinge)
	club = club * Transform3D(lr, pivot - lr * pivot)
	_skel.set_bone_pose_position(_club_bone, club.origin)
	_skel.set_bone_pose_rotation(_club_bone, club.basis.get_rotation_quaternion())


const GRIP_END := 0.045 ## du bout de la poignée au creux du poing du haut (m)
## Flexion des phalanges pour tenir la poignée (degrés, cumulés de la base vers le bout)
const CURL := [62.0, 145.0, 190.0]
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
var _finger_bones := {}


func _fb(name: String) -> int:
	if not _finger_bones.has(name):
		_finger_bones[name] = _skel.find_bone("mixamorig_" + name)
	return _finger_bones[name]


## Referme les doigts d'une main en poing autour de la poignée (shaft : direction du manche); renvoie le creux du poing (repère du
## squelette), où passe le manche.
func _close_fist(side: String, shaft: Vector3) -> Vector3:
	var hand := _skel.get_bone_global_pose(_fb(side + "Hand"))
	var m1 := _skel.get_bone_global_pose(_fb(side + "HandMiddle1")).origin
	var fdir := (m1 - hand.origin).normalized()
	var across := _skel.get_bone_global_pose(_fb(side + "HandIndex1")).origin \
			- _skel.get_bone_global_pose(_fb(side + "HandPinky1")).origin
	across = (across - fdir * across.dot(fdir)).normalized()
	# côté de la paume : celui du pouce
	var n := fdir.cross(across).normalized()
	if n.dot(_skel.get_bone_global_pose(_fb(side + "HandThumb2")).origin - hand.origin) < 0.0:
		n = -n
	var axis := fdir.cross(n).normalized() # tourner autour de cet axe amène les doigts vers la paume
	# Les doigts s'enroulent autour du manche : l'axe de flexion suit le manche (en travers des doigts)
	var sa := shaft - fdir * shaft.dot(fdir)
	if sa.length() > 0.3:
		sa = sa.normalized() * signf(sa.dot(axis))
		axis = axis.slerp(sa, 0.85).normalized()
	var hole := Vector3.ZERO
	for f in FINGERS:
		for j in 3:
			var b := _fb("%sHand%s%d" % [side, f, j + 1])
			var g := _skel.get_bone_global_pose(b)
			var want := Basis(axis, deg_to_rad(CURL[j])) * fdir
			var q := Quaternion(g.basis.y.normalized(), want)
			var pg := _skel.get_bone_global_pose(_skel.get_bone_parent(b))
			var local := pg.affine_inverse() * Transform3D(Basis(q) * g.basis, g.origin)
			_skel.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
		if f == "Middle":
			var p1 := _skel.get_bone_global_pose(_fb(side + "HandMiddle1")).origin
			var p2 := _skel.get_bone_global_pose(_fb(side + "HandMiddle2")).origin
			var p3 := _skel.get_bone_global_pose(_fb(side + "HandMiddle3")).origin
			hole = _circumcenter(p1, p2, p3)
	return hole


## Déplace la main de « delta » (repère du squelette) en pliant le bras (IK à deux os), sans la tourner.
func _move_hand(side: String, delta: Vector3) -> void:
	_move_limb(_fb(side + "Arm"), _fb(side + "ForeArm"), _fb(side + "Hand"), delta)


## IK à deux os : déplace le bout du membre (main ou pied) de delta sans le tourner.
func _move_limb(ia: int, ib: int, ih: int, delta: Vector3) -> void:
	if delta.length_squared() < 1e-8:
		return
	var ga := _skel.get_bone_global_pose(ia)
	var gb := _skel.get_bone_global_pose(ib)
	var gh := _skel.get_bone_global_pose(ih)
	var a := ga.origin
	var b := gb.origin
	var c := gh.origin
	var la := (b - a).length()
	var lb := (c - b).length()
	var t := c + delta - a
	var dist := minf(t.length(), (la + lb) * 0.999)
	var tn := t.normalized()
	var pole := (b - a) - tn * (b - a).dot(tn)
	pole = pole.normalized() if pole.length() > 1e-6 else Vector3(0, -1, 0)
	var ca := clampf((la * la + dist * dist - lb * lb) / (2.0 * la * dist), -1.0, 1.0)
	var b2 := a + tn * la * ca + pole * la * sqrt(maxf(0.0, 1.0 - ca * ca))
	var c2 := a + tn * dist
	var ga2 := Transform3D(Basis(Quaternion((b - a).normalized(), (b2 - a).normalized())) * ga.basis, a)
	var gb2 := Transform3D(Basis(Quaternion((c - b).normalized(), (c2 - b2).normalized())) * gb.basis, b2)
	var gp := _skel.get_bone_global_pose(_skel.get_bone_parent(ia))
	_skel.set_bone_pose_rotation(ia, (gp.affine_inverse() * ga2).basis.get_rotation_quaternion())
	_skel.set_bone_pose_rotation(ib, (ga2.affine_inverse() * gb2).basis.get_rotation_quaternion())
	_skel.set_bone_pose_rotation(ih, (gb2.affine_inverse() * Transform3D(gh.basis, c2)).basis.get_rotation_quaternion())


## Centre du cercle qui passe par trois points (les articulations du majeur replié autour du manche).
static func _circumcenter(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var n := ab.cross(ac)
	if n.length_squared() < 1e-12:
		return (a + b + c) / 3.0
	return a + (n.cross(ab) * ac.length_squared() + ac.cross(n) * ab.length_squared()) / (2.0 * n.length_squared())


## Transform du haut de la poignée (os du bâton) dans le repère du golfeur, au temps t de l'élan,
## avec la posture donnée.
func _club_at(t: float, bend: float, lie: float, hinge := 0.0) -> Transform3D:
	var cur := _anim.current_animation_position
	_anim.seek(t, true)
	_apply_posture(bend, lie, hinge)
	var to_golfer := Transform3D.IDENTITY
	var n: Node = _skel
	while n != null and n != self:
		if n is Node3D:
			to_golfer = (n as Node3D).transform * to_golfer
		n = n.get_parent()
	var tr := to_golfer * _skel.get_bone_global_pose(_club_bone)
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
