class_name LandingPreview
extends RefCounted
## Où la balle va finir si le coup est parfait, pour les repères de visée : le roulement après la chute, et l'eau
## dans la zone d'arrivée. La vraie physique est rejouée sur le vrai terrain, depuis le vrai lie, mais SANS vent,
## sans arbres et sans drapeau : au joueur de les lire. Purement informatif, ne décide jamais où va la balle.

enum Water { NONE, NEAR, IN } ## rien ; de l'eau juste à côté de l'arrivée ; la balle finit dans l'eau

const SHORT := 0.05 ## marge autour du coup parfait : 5 % trop court ou trop long,
const WIDE := 0.05 ## et 5 % de chaque côté


## Coup parfait (3e touche et tracé) avec les réglages de « shot ». Renvoie :
##   along, side : du point de chute au point d'arrêt (m), dans l'axe de la visée et vers la droite;
##   water : voir Water.
static func predict(course: Course, x: float, y: float, shot: Shot) -> Dictionary:
	var s := Shot.from_dict(shot.to_dict())
	s.down_us = s.down_time_us()
	s.line = PackedInt32Array()
	s.trace = PackedInt32Array()
	var f := FlightSim.new(course, x, y)
	f.ghost = true
	f.start(s, Golfer.new())
	while f.phase == FlightSim.Phase.AIR and f.bounces == 0:
		f.step()
	var land := Vector2(f.x, f.y)
	f.run_to_end()
	var end := Vector2(f.x, f.y)
	var d := Vector2(cos(s.aim()), sin(s.aim()))
	var right := Vector2(-d.y, d.x)
	var roll := end - land
	return {"along": roll.dot(d), "side": roll.dot(right),
		"water": Water.IN if f.in_water else (Water.NEAR if _water_near(course, Vector2(x, y), land, end) else Water.NONE)}


static func _water_near(course: Course, from: Vector2, land: Vector2, end: Vector2) -> bool:
	var reach := from.distance_to(land)
	if reach < 1.0:
		return false
	var d := (land - from) / reach
	var right := Vector2(-d.y, d.x)
	var a := land - d * reach * SHORT
	var b := end + d * reach * SHORT
	var n := maxi(ceili(a.distance_to(b) / 2.0), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		for k: float in [0.0, -1.0, 1.0]:
			var q := p + right * k * reach * WIDE
			if course.water_q(q.x, q.y) < 1.0:
				return true
	return false
