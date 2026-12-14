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
static var LENGTH: float = _info.club_len

var club_index := -1
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _club_root := Node3D.new()
var _swing_t := -1.0 ## temps dans l'élan (-1 = à l'adresse, -2 = fin d'élan tenue)
var _at_address := false
var ball_local := Vector3.ZERO ## où est la balle dans le repère du golfeur (selon le bâton)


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
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	set_club(Clubs.DRIVER + 7)


func is_swinging() -> bool:
	return _swing_t >= 0.0


## Lance l'élan; renvoie le temps avant l'impact (s).
func swing() -> float:
	_at_address = false
	_swing_t = 0.0
	_anim.play("Elan")
	_anim.seek(0.0, true)
	return T_IMPACT


## Remet le golfeur à l'adresse.
func address() -> void:
	if _swing_t == -1.0 and _at_address:
		return
	_at_address = true
	_swing_t = -1.0
	_anim.play("Elan")
	_anim.seek(0.0, true)
	_anim.pause()


func _process(delta: float) -> void:
	if _swing_t < 0.0:
		return
	_swing_t += delta
	if _swing_t >= T_END:
		_anim.pause() # la fin d'élan reste tenue jusqu'au coup suivant
		_swing_t = -2.0


## Le golfeur se place pour frapper la balle (position 3D) vers l'angle aim (radians, repère du parcours).
func place(ball: Vector3, aim: float) -> void:
	var d := Vector3(cos(aim), 0.0, sin(aim))
	basis = Basis.looking_at(d, Vector3.UP)
	position = ball - basis * ball_local


func set_club(i: int) -> void:
	if i == club_index:
		return
	club_index = i
	var length := LENGTH
	ball_local = GRIP_IMPACT + SHAFT_IMPACT * length
	ball_local.y = 0.0
	for c in _club_root.get_children():
		c.queue_free()
	_build_club(i, length)


# ---------------------------------------------------------------- le bâton (simple, à personnaliser plus tard)

func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


func _build_club(i: int, length: float) -> void:
	# L'os du bâton part du haut de la poignée et suit le manche (+Y) vers la tête.
	var grip := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.0125
	gm.bottom_radius = 0.0095
	gm.height = 0.26
	gm.radial_segments = 8
	gm.rings = 1
	grip.mesh = gm
	grip.position = Vector3(0, 0.13, 0)
	grip.material_override = _mat(Color("#1d1d1f"), 0.0, 0.8)
	_club_root.add_child(grip)
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.0075
	sm.bottom_radius = 0.0045
	sm.height = length - 0.26
	sm.radial_segments = 6
	sm.rings = 1
	shaft.mesh = sm
	shaft.position = Vector3(0, 0.26 + (length - 0.26) * 0.5, 0)
	shaft.material_override = _mat(Color("#c9ced6"), 0.9, 0.25)
	_club_root.add_child(shaft)
	var head := MeshInstance3D.new()
	var wood := i >= Clubs.DRIVER and i <= Clubs.DRIVER + 3
	if wood:
		var sp := SphereMesh.new()
		sp.radius = 0.06 if i == Clubs.DRIVER else 0.045
		sp.height = sp.radius * 1.1
		sp.radial_segments = 12
		sp.rings = 6
		head.mesh = sp
		head.material_override = _mat(Color("#202226"), 0.6, 0.35)
	else:
		var bx := BoxMesh.new()
		bx.size = Vector3(0.075, 0.045, 0.02)
		head.mesh = bx
		head.material_override = _mat(Color("#d4d8de"), 0.9, 0.3)
	# la tête est au bout du manche, décalée vers l'extérieur (pointe vers la balle)
	head.position = Vector3(0.035, length, 0)
	_club_root.add_child(head)
