class_name PuttWords
extends RefCounted
## Met en mots l'analyse d'un putt raté (core/putt_report.gd) pour la carte affichée sur le green.

const SMALL := 0.0254 ## moins d'un pouce : rien à dire


static func _side(m: float) -> String:
	return "à droite" if m > 0.0 else "à gauche"


## « 7 po à droite », ou « droit au trou ».
static func _aim(m: float) -> String:
	return "droit au trou" if absf(m) < SMALL else "%s %s" % [Fmt.short(absf(m)), _side(m)]


## Ce qui a manqué le plus, en une phrase.
static func title(r: Dictionary) -> String:
	var dp: float = r.hit_power - r.need
	var da: float = r.aim - r.need_aim
	var force := "Trop fort de %s" % Fmt.short(dp) if dp > 0.0 else "Pas assez fort : il manquait %s" % Fmt.short(-dp)
	match int(r.fault):
		PuttReport.Fault.FORCE:
			return force
		PuttReport.Fault.TIMING:
			return "Frappe %s : la balle est partie %s" % ["trop tard" if r.late_ms > 0 else "trop tôt", _side(r.face)]
		PuttReport.Fault.AIM:
			return "Visée trop %s de %s" % [_side(da), Fmt.short(absf(da))]
	return "%s, et ligne trop %s" % ["Trop fort" if dp > 0.0 else "Pas assez fort", _side(da + r.face)]


## [nom, ce que tu as fait, ce qu'il fallait, en cause]
static func rows(r: Dictionary) -> Array:
	var f := int(r.fault)
	var both := f == PuttReport.Fault.BOTH
	var ms: int = r.late_ms
	var line_timing: bool = absf(r.face) > absf(r.aim - r.need_aim)
	var out := [
		["Force", Fmt.feet(r.power), "bonne force" if absf(r.hit_power - r.need) < maxf(r.need * 0.06, 0.1) else "il fallait environ %s" % Fmt.feet(r.need), both or f == PuttReport.Fault.FORCE],
		["Visée", _aim(r.aim), "bonne ligne" if absf(r.aim - r.need_aim) < SMALL else "il fallait %s" % _aim(r.need_aim), f == PuttReport.Fault.AIM or both and not line_timing],
		["Frappe", "parfaite" if ms == 0 else "%d ms %s" % [absi(ms), "trop tard" if ms > 0 else "trop tôt"],
			"" if absf(r.face) < SMALL else "envoie la balle %s" % _aim(r.face), f == PuttReport.Fault.TIMING or both and line_timing]]
	var turn: float = r.break_m
	var climb: float = r.slope_m
	out.append(["Pente", "presque droit" if absf(turn) < SMALL else "tourne de %s" % Fmt.short(absf(turn)),
		("" if absf(turn) < SMALL else "vers la %s" % ("droite" if turn > 0.0 else "gauche"))
		+ ("" if absf(climb) < 0.15 else "%s%s de %s" % ["" if absf(turn) < SMALL else ", ",
			"à jouer plus long" if climb > 0.0 else "à jouer plus court", Fmt.short(absf(climb))]), false])
	return out
