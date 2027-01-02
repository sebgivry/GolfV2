class_name ShotReport
extends RefCounted
## Bilan d'un coup complet : la distance de vol « de base » (bâton et force choisis, frappe parfaite,
## balle bien posée, sans vent ni pente), puis ce que le lie, la précision (tracé, contact, 3e touche)
## et le terrain (vent, pente, altitude) y ont changé. Purement informatif : on refait le vol sur un
## terrain plat, avec la même physique déterministe, en changeant une chose à la fois.


## Vol (m) sur terrain plat et sans vent, depuis le lie donné.
static func _carry(shot: Shot, golfer: Golfer, swing: Dictionary, lie: int) -> float:
	var f := FlightSim.new(Course.flat(), 0.0, 0.0)
	f.lie = lie as Course.Surface
	var s := Shot.from_dict(shot.to_dict())
	s.aim_urad = roundi(PI / 2.0 * 1_000_000.0) # le long du terrain plat
	f.start(s, golfer, swing)
	var n := 0
	while f.phase == FlightSim.Phase.AIR and n < 100000:
		f.step()
		n += 1
	return f.carry


## Le « bon lie » d'où la jauge annonce la distance : l'allée, sauf pour l'explosion, faite pour le sable. Annoncée
## depuis l'allée, elle volait 50 % plus loin que prévu et le bilan y voyait un bonus du sable (capture du 2 janv.).
static func reference_lie(style: int, lie: int) -> int:
	return Course.Surface.SAND if style == Shot.Style.SPLASH and lie == Course.Surface.SAND else Course.Surface.FAIRWAY


## Résultat : { base, lie, precision, terrain, carry } en mètres. base = vol prévu; les trois autres
## sont des écarts (négatif = plus court); carry = le vol réel.
static func breakdown(shot: Shot, golfer: Golfer, swing: Dictionary, lie: int, carry: float) -> Dictionary:
	var clean := Shot.from_dict(shot.to_dict())
	clean.down_us = clean.down_time_us() # 3e touche parfaite
	var good_lie := Course.Surface.TEE if lie == Course.Surface.TEE else reference_lie(shot.style, lie)
	var base := _carry(clean, golfer, SwingTrace.neutral(), good_lie)
	var with_lie := _carry(clean, golfer, SwingTrace.neutral(), lie)
	var with_prec := _carry(shot, golfer, swing, lie)
	return {"base": base, "lie": with_lie - base, "precision": with_prec - with_lie,
		"terrain": carry - with_prec, "carry": carry}


## Vol (m) sur terrain plat avec le vent du trou, tourné dans le sens du coup : sépare l'effet du
## vent de celui de la pente, de l'altitude et des arbres. Purement informatif.
static func wind_carry(shot: Shot, golfer: Golfer, swing: Dictionary, lie: int, wind_x: float, wind_y: float) -> float:
	var c := Course.flat()
	var rot := PI / 2.0 - shot.aim_urad / 1_000_000.0
	var w := Vector2(wind_x, wind_y).rotated(rot)
	c.wind_x = w.x
	c.wind_y = w.y
	var f := FlightSim.new(c, 0.0, 0.0)
	f.lie = lie as Course.Surface
	var s := Shot.from_dict(shot.to_dict())
	s.aim_urad = roundi(PI / 2.0 * 1_000_000.0)
	f.start(s, golfer, swing)
	var n := 0
	while f.phase == FlightSim.Phase.AIR and n < 100000:
		f.step()
		n += 1
	return f.carry
