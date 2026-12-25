class_name Fmt
extends RefCounted
## Petites fonctions d'affichage. Sur le green, les distances sont en pieds.


## Mètres -> « 7,5 pi » ou « 23 pi ».
static func feet(m: float) -> String:
	var ft := m / Shot.FT
	if ft < 10.0:
		return comma("%.1f" % ft) + " pi"
	return "%d pi" % roundi(ft)


## Petite distance sur le green : « 7 po » sous un pied, sinon en pieds.
static func short(m: float) -> String:
	if m < 11.5 * 0.0254:
		return "%d po" % roundi(m / 0.0254)
	return feet(m)


## Virgule décimale à la française.
static func comma(s: String) -> String:
	return s.replace(".", ",")


## Mètres -> « 152 v » (verges).
static func yards(m: float) -> String:
	return "%d v" % roundi(m / 0.9144)


## Écart par rapport à la normale : « Oiselet », « Boguey »...
static func score_name(strokes: int, par: int) -> String:
	if strokes == 1:
		return "Trou d'un coup !"
	var names := {-3: "Albatros", -2: "Aigle", -1: "Oiselet", 0: "Normale", 1: "Boguey", 2: "Double boguey", 3: "Triple boguey"}
	var d := strokes - par
	return names.get(d, "+%d" % d)


## Vent : force en km/h et flèche par rapport à la direction visée (↑ = dans le dos).
static func wind(wx: float, wy: float, aim: float) -> String:
	var speed := Vector2(wx, wy).length() * 3.6
	if speed < 1.0:
		return "Calme"
	var rel := wrapf(atan2(wy, wx) - aim, -PI, PI) # 0 = souffle vers la cible
	var arrows := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
	var i := posmod(roundi(rel / (PI / 4.0)), 8)
	return "%d km/h %s" % [roundi(speed), arrows[i]]
