class_name HoleReplay
extends RefCounted
## Rejoue un trou complet à partir du numéro et de la liste des coups.
## C'est exactement ce que fera le serveur anti-triche : il ignore le score envoyé
## par le téléphone et recalcule tout lui-même à partir des gestes du joueur.

## À augmenter chaque fois qu'un changement dans core/ ou data/ peut déplacer la balle : une ronde gardée avec un
## autre numéro ne se rejoue plus à l'identique (RoundStats note ce numéro avec les coups).
const PHYSICS_VERSION := 1


## Putting seulement. Résultat : { ok, error, holed, putts, x, y }
static func replay(p_seed: int, shots: Array) -> Dictionary:
	return _run(HolePlay.putting(p_seed), shots)


## Putting sur un green donné (tests).
static func replay_on(g: Green, shots: Array) -> Dictionary:
	var h := HolePlay.new()
	h.green = g
	h.x = g.start_x
	h.y = g.start_y
	return _run(h, shots)


## Trou complet. Résultat : { ok, error, holed, putts (= coups), x, y }
static func replay_full(p_seed: int, shots: Array, golfer: Golfer = null, pin_seed := 0) -> Dictionary:
	var h := HolePlay.full_hole(p_seed, pin_seed)
	if golfer != null:
		if not golfer.is_valid():
			return {"ok": false, "error": "talents invalides"}
		h.golfer = golfer
	return _run(h, shots)


## Rejoue un trou d'un parcours du catalogue (généré ou vrai), à partir de CourseCatalog.make_hole.
static func replay_entry(entry: Dictionary, n: int, shots: Array, pin_seed := 0, golfer: Golfer = null) -> Dictionary:
	var h := CourseCatalog.make_hole(entry, n, pin_seed)
	if h == null:
		return {"ok": false, "error": "parcours inconnu"}
	if golfer != null:
		if not golfer.is_valid():
			return {"ok": false, "error": "talents invalides"}
		h.golfer = golfer
	return _run(h, shots)


static func _run(h: HolePlay, shots: Array) -> Dictionary:
	for i in shots.size():
		var err := h.play(shots[i])
		if err != "":
			return {"ok": false, "error": "coup n° %d : %s" % [i + 1, err]}
	return {"ok": true, "error": "", "holed": h.holed, "putts": h.strokes, "x": h.x, "y": h.y}
