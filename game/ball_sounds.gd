class_name BallSounds
extends RefCounted
## Écoute la physique d'un coup, pas après pas, et joue le bruit de chaque choc : sol (selon la surface et
## la vitesse), feuillage, tronc, poteau, bord du trou. Ne fait que LIRE la simulation : le résultat est le même.

const MIN_GAP := 24 ## au moins 24 pas (0,04 s) entre deux bruits d'arbre
const GROUND := {
	Course.Surface.TEE: "sol_allee", Course.Surface.FAIRWAY: "sol_allee", Course.Surface.FRINGE: "sol_allee",
	Course.Surface.ROUGH: "sol_rough", Course.Surface.DEEP_ROUGH: "sol_rough",
	Course.Surface.SAND: "sol_sable", Course.Surface.GREEN: "sol_green",
}

var sound: Sound
var _flight: FlightSim = null
var _putt: PuttSim = null
var _v := Vector3.ZERO
var _bounces := 0
var _tree_hits := 0
var _leaves := false
var _pin := false
var _lip := false
var _tree_step := -MIN_GAP


func _init(p_sound: Sound) -> void:
	sound = p_sound


## Avant chaque pas de la physique.
func before(play: HolePlay) -> void:
	var f := play.flight
	if f != _flight or play.putt != _putt: # nouveau coup
		_flight = f
		_putt = play.putt
		_tree_step = -MIN_GAP
	if f != null:
		_v = Vector3(f.vx, f.vy, f.vz)
		_bounces = f.bounces
		_tree_hits = f.tree_hits
		_leaves = f.in_leaves
		_pin = f.pin_hit
		_lip = f.lip
	elif _putt != null:
		_lip = _putt.lip


## Juste après ce pas.
func after() -> void:
	if _flight == null:
		if _putt != null and _putt.lip and not _lip:
			sound.play("coupe_paroi", -12.0)
		return
	var f := _flight
	if f.bounces > _bounces:
		var surf := f.course.surface_at(f.x, f.y)
		if GROUND.has(surf):
			sound.play(GROUND[surf], Sound.impact_db(absf(_v.z), 22.0) - 2.0)
	if f.pin_hit and not _pin:
		sound.play("poteau", Sound.impact_db(_v.length(), 15.0) - 6.0)
	if f.lip and not _lip:
		sound.play("coupe_paroi", -12.0)
	if (f.tree_hits > _tree_hits or (f.in_leaves and not _leaves)) and f.steps - _tree_step >= MIN_GAP:
		_tree_step = f.steps
		var db := Sound.impact_db(_v.length(), 35.0)
		# Un tronc renvoie la balle ; une branche la laisse passer
		if f.tree_hits > _tree_hits and _v.x * f.vx + _v.y * f.vy < 0.5 * Vector2(_v.x, _v.y).length() * Vector2(f.vx, f.vy).length():
			sound.play("tronc", db)
		else:
			sound.play("feuilles", db - 3.0)
