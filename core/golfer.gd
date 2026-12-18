class_name Golfer
extends RefCounted
## Les talents du golfeur. Pour rester ÉQUITABLE, chaque point gagné quelque part
## doit être payé ailleurs : la somme des talents doit toujours être 0.
## Le putting n'utilise AUCUN talent : seul le joueur compte sur le green.
## Pas encore choisissable dans le jeu : tout le monde joue avec le golfeur neutre.

const MIN := -2
const MAX := 2

var distance := 0 ## +1 = environ +2 % de vitesse de balle
var spin := 0 ## +1 = +8 % d'effet (arrête la balle plus vite, mais plus sensible au vent)
var shaping := 0 ## +1 = courbes voulues (draw, fade) 15 % plus marquées
var control := 0 ## +1 = erreur de timing 8 % moins punie


func is_valid() -> bool:
	for v in [distance, spin, shaping, control]:
		if v < MIN or v > MAX:
			return false
	return distance + spin + shaping + control == 0


func speed_factor() -> float:
	return 1.0 + 0.02 * distance


func spin_factor() -> float:
	return 1.0 + 0.08 * spin


func shaping_factor() -> float:
	return 1.0 + 0.15 * shaping


func timing_factor() -> float:
	return 1.0 - 0.08 * control


func to_dict() -> Dictionary:
	return {"distance": distance, "spin": spin, "shaping": shaping, "control": control}
