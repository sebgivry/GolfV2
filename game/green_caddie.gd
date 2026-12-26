class_name GreenCaddie
extends RefCounted
## Indice du caddie au putting : une phrase, sans aucun chiffre. Elle dit le sens et l'allure générale de la pente entre
## la balle et le trou ; la force et le point à viser restent au joueur (demande de Sébastien, 26 déc. : « donner au
## moins un indice », sans que ce soit simple à calculer).

const FLAT_ACROSS := 0.005 ## en dessous (0,5 %), on dit « presque droit »
const FLAT_ALONG := 0.006


## Pentes moyennes le long de la ligne balle-trou : [montée, travers 1re moitié, travers 2e moitié].
## Travers positif : le sol monte vers la droite, donc la balle tourne à gauche.
static func slopes(g: Green, x: float, y: float) -> PackedFloat64Array:
	var d := Vector2(g.hole_x - x, g.hole_y - y)
	var u := d.normalized()
	var out := PackedFloat64Array([0.0, 0.0, 0.0])
	const N := 12
	for i in N:
		var t := (i + 0.5) / N
		var gr := g.gradient(x + d.x * t, y + d.y * t)
		out[0] += (gr[0] * u.x + gr[1] * u.y) / N
		out[1 if i < N / 2 else 2] += (gr[0] * -u.y + gr[1] * u.x) / (N * 0.5)
	return out


static func hint(g: Green, x: float, y: float) -> String:
	var s := slopes(g, x, y)
	return "%s, %s" % [_up(s[0]), _break(s[1], s[2])]


static func _up(a: float) -> String:
	if absf(a) < FLAT_ALONG:
		return "Assez plat"
	var strong := absf(a) > 0.025
	if a > 0.0:
		return "Ça monte beaucoup" if strong else "Ça monte un peu"
	return "Ça descend beaucoup" if strong else "Ça descend un peu"


static func _side(a: float) -> String:
	return "à gauche" if a > 0.0 else "à droite"


static func _break(a: float, b: float) -> String:
	if absf(a) < FLAT_ACROSS and absf(b) < FLAT_ACROSS:
		return "presque droit"
	if a * b < 0.0 and absf(a) > FLAT_ACROSS and absf(b) > FLAT_ACROSS:
		return "tourne %s, puis %s près du trou" % [_side(a), _side(b)]
	var m := (a + b) * 0.5
	if absf(m) < FLAT_ACROSS:
		return "presque droit"
	return "tourne %s %s" % ["un peu" if absf(m) < 0.015 else "beaucoup", _side(m)]
