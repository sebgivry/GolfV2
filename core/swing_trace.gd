class_name SwingTrace
extends RefCounted
## Mini-jeu de l'élan (mode expert) : une ligne droite apparaît, il faut la tracer du doigt
## avant la fin du temps. L'écart entre ton tracé et la ligne devient :
##   - le PATH du bâton (tracé tourné dans le sens horaire = de l'intérieur vers l'extérieur);
##   - le POINT D'IMPACT sur la face : où est ton doigt quand le temps se termine (ou quand tu le lèves),
##     par rapport au bout de la ligne. À côté de la ligne = pointe ou talon; plus loin que le bout = haut
##     de la face, avant le bout = bas de la face;
##   - la QUALITÉ du contact (tracé tremblant ou incomplet = smash factor plus faible).
## La ligne est tirée au hasard à chaque coup : elle va toujours du bas vers le haut, comme un élan,
## mais part de la gauche, du centre ou de la droite, avec un angle différent. Elle est enregistrée avec le coup. Tout se calcule ici, à partir de la ligne et des points
## du tracé : le serveur peut refaire le calcul (et plus tard, tirer lui-même la ligne).
##
## Coordonnées : un carré de 0 à 1000 (indépendant de la taille de l'écran). Temps en ms.

const SIZE := 1000
const TOLERANCE := 34.0 ## écart « acceptable » à la souris (3,4 % de la zone)
const TOLERANCE_TOUCH := 50.0 ## au doigt : le doigt cache la ligne et touche plus large
const BASE_TIME_MS := 1600 ## temps pour tracer un coup normal (niveau Pro)
const MIN_TIME_MS := 700
const MAX_POINTS := 240
const STRIKE_RANGE := 150.0 ## écart au bout de la ligne qui donne un impact complètement décentré


const MIN_LEN := 450.0
const MAX_LEN := 750.0
const MAX_TILT_DEG := 40.0 ## angle maximal de la ligne par rapport à la verticale
const MARGIN := 60


## Tire une nouvelle ligne à tracer : [ax, ay, bx, by], toujours du bas (a) vers le haut (b).
## N'importe quel numéro convient.
static func random_line(p_seed: int) -> PackedInt32Array:
	var r := Mulberry32.new(p_seed)
	var length := MIN_LEN + r.next() * (MAX_LEN - MIN_LEN)
	var tilt := deg_to_rad((r.next() * 2.0 - 1.0) * MAX_TILT_DEG)
	var ay := 820.0 + r.next() * 100.0
	length = minf(length, (ay - MARGIN) / cos(tilt))
	var dx := sin(tilt) * length
	var dy := -cos(tilt) * length
	# Départ à gauche, au centre ou à droite : partout où la ligne reste dans la zone
	var lo := MARGIN - minf(dx, 0.0)
	var hi := SIZE - MARGIN - maxf(dx, 0.0)
	var ax := lo + r.next() * (hi - lo)
	return PackedInt32Array([roundi(ax), roundi(ay), roundi(ax + dx), roundi(ay + dy)])


## Temps permis selon la difficulté du coup (type, effet, puissance).
static func time_limit_ms(shot: Shot) -> int:
	# La jauge du niveau ne compte pas ici : c'est le temps de tracé du niveau qui compte
	var lv: Array = Shot.LEVELS[shot.difficulty]
	return maxi(MIN_TIME_MS, roundi(BASE_TIME_MS * shot.speed_factor() / float(lv[1]) * float(lv[4])))


## Largeur du tracé permis selon le niveau du coup (1 = Pro).
static func level_tolerance(shot: Shot) -> float:
	return float(Shot.LEVELS[shot.difficulty][3])


## La ligne est-elle une ligne que le jeu aurait pu tirer ? (dans la zone, longueur permise)
static func line_is_valid(line: PackedInt32Array) -> bool:
	if line.size() != 4:
		return false
	for v in line:
		if v < 0 or v > SIZE:
			return false
	var v := Vector2(line[2] - line[0], line[3] - line[1])
	if v.y >= 0.0 or absf(rad_to_deg(atan2(v.x, -v.y))) > MAX_TILT_DEG + 0.5:
		return false # toujours vers le haut, pas trop penchée
	var l := v.length()
	return l >= MIN_LEN * 0.7 - 2.0 and l <= MAX_LEN + 2.0


## Le tracé est-il bien formé ? (triplets x, y, t croissants, dans la zone)
static func is_valid(trace: PackedInt32Array) -> bool:
	if trace.size() % 3 != 0 or trace.size() > MAX_POINTS * 3:
		return false
	var last_t := -1
	for i in range(0, trace.size(), 3):
		if trace[i] < -SIZE or trace[i] > 2 * SIZE or trace[i + 1] < -SIZE or trace[i + 1] > 2 * SIZE:
			return false
		if trace[i + 2] < last_t:
			return false
		last_t = trace[i + 2]
	return true


## Écart permis selon l'appareil : le doigt cache la ligne et est moins précis que la souris.
static func tolerance(touch: bool, scale := 1.0) -> float:
	return (TOLERANCE_TOUCH if touch else TOLERANCE) * scale


## Résultat : { path_deg, strike (-1 talon à +1 pointe), strike_v (-1 bas à +1 haut), quality (0 à 1),
## coverage (0 à 1), offline (écart moyen / tolérance), zigzag (longueur en trop, 0 = droit),
## backtrack (retours en arrière, en fraction de la ligne), fault (le plus gros défaut, "" si aucun) }
##
## Comment le tracé est jugé (tout est mesuré le long des segments du tracé, pas point par point :
## un doigt lent ou rapide, une souris ou un écran tactile donnent le même résultat pour le même dessin) :
##   - ÉCART : distance moyenne (quadratique) entre ton tracé et la vraie ligne. Jusqu'à 45 % de la tolérance,
##     aucune pénalité : un tracé fidèle a 100 %.
##   - ZIGZAG : longueur de ton tracé comparée au bout de ligne couvert. Un trait droit fait +0 à +8 %;
##     au-delà de +10 %, ça coûte cher.
##   - RETOURS EN ARRIÈRE : tout chemin parcouru vers le point de départ.
##   - SORTIE DE ROUTE : le point le plus éloigné, s'il dépasse 2,5 fois la tolérance.
##   - LIGNE INCOMPLÈTE : la partie de la ligne non couverte avant la fin du temps.
static func evaluate(line: PackedInt32Array, trace: PackedInt32Array, limit_ms: int, touch := false, tol_scale := 1.0) -> Dictionary:
	var tol := tolerance(touch, tol_scale)
	var ax := float(line[0])
	var ay := float(line[1])
	var ux := float(line[2]) - ax
	var uy := float(line[3]) - ay
	var length := sqrt(ux * ux + uy * uy)
	ux /= length
	uy /= length
	var nx := -uy # normale (à droite de la ligne)
	var ny := ux
	var ps := PackedFloat64Array() # position le long de la ligne (0 au départ, 1 au bout)
	var pd := PackedFloat64Array() # écart à la ligne, en unités
	for i in range(0, trace.size(), 3):
		if trace[i + 2] > limit_ms: # le temps compte dès que la ligne apparaît
			break # trop tard : le reste du tracé ne compte pas
		var px := float(trace[i]) - ax
		var py := float(trace[i + 1]) - ay
		ps.append((px * ux + py * uy) / length)
		pd.append(px * nx + py * ny)
	var n := ps.size()
	if n < 2:
		return {"path_deg": 8.0, "strike": 1.0, "strike_v": -1.0, "quality": 0.0, "coverage": 0.0,
			"offline": 0.0, "zigzag": 0.0, "backtrack": 0.0, "fault": "vide"}
	var s_min := INF
	var s_max := -INF
	var w_sum := 0.0 # longueur totale du tracé (unités)
	var d2_sum := 0.0
	var back := 0.0
	var max_d := 0.0
	# Droite des moindres carrés (pondérée par la longueur) : la direction moyenne de ton tracé,
	# qu'un petit crochet au début ou à la fin ne fausse pas
	var m_s := 0.0
	var m_d := 0.0
	var c_ss := 0.0
	var c_sd := 0.0
	for i in n:
		s_min = minf(s_min, ps[i])
		s_max = maxf(s_max, ps[i])
		max_d = maxf(max_d, absf(pd[i]))
	for i in range(1, n):
		var ds := (ps[i] - ps[i - 1]) * length
		var dd := pd[i] - pd[i - 1]
		var w := sqrt(ds * ds + dd * dd)
		if w <= 0.0:
			continue
		if ds < 0.0:
			back -= ds
		var sm := (ps[i] + ps[i - 1]) * 0.5 * length
		var dm := (pd[i] + pd[i - 1]) * 0.5
		# Écart moyen sur le segment (intégrale exacte de d² le long d'un segment droit)
		d2_sum += w * (pd[i - 1] * pd[i - 1] + pd[i - 1] * pd[i] + pd[i] * pd[i]) / 3.0
		w_sum += w
		m_s += w * sm
		m_d += w * dm
		c_ss += w * sm * sm
		c_sd += w * sm * dm
	# Le doigt pose rarement pile sur le point de départ et finit dans le cercle, pas sur son centre :
	# on pardonne les ¾ de la tolérance aux deux bouts (finir court reste compté dans l'impact).
	var slack := tol * 0.75 / length
	var coverage := clampf((s_max + slack) if s_max >= 1.0 - slack else s_max, 0.0, 1.0) \
		- clampf((s_min - slack) if s_min <= slack else s_min, 0.0, 1.0)
	coverage = clampf(coverage, 0.0, 1.0)
	var span := maxf((s_max - s_min) * length, 1.0)
	var ang_deg := 0.0
	var offline := 0.0
	if w_sum > 0.0:
		m_s /= w_sum
		m_d /= w_sum
		var var_s := c_ss / w_sum - m_s * m_s
		var cov_sd := c_sd / w_sum - m_s * m_d
		# > 0 : ton tracé est tourné dans le sens horaire (l'écran a y vers le bas)
		ang_deg = rad_to_deg(atan(cov_sd / var_s)) if var_s > 1.0 else 0.0
		offline = sqrt(d2_sum / w_sum) / tol
	var zigzag := maxf(w_sum / span - 1.0, 0.0)
	var backtrack := back / length
	var miss := 1.0 - coverage
	# Si tu as tracé à l'envers, la direction moyenne compte à l'envers aussi
	if ps[n - 1] < ps[0]:
		ang_deg = -ang_deg
	var path := clampf(ang_deg * 0.6, -10.0, 10.0) + miss * 8.0 * (1.0 if ang_deg >= 0.0 else -1.0)
	# Un tracé qui zigzague donne un élan qui part d'un côté puis de l'autre : le path devient imprévisible,
	# mais le serveur doit pouvoir le refaire, donc on le tire du tracé lui-même (côté du dernier écart)
	if zigzag > 0.12:
		path += clampf((zigzag - 0.12) * 10.0, 0.0, 6.0) * (1.0 if pd[n - 1] >= 0.0 else -1.0)
	# Impact : position du doigt à la fin, par rapport au bout de la ligne
	var ex := (ps[n - 1] - 1.0) * length
	var ey := pd[n - 1]
	# Le centre de la face est plus petit aux niveaux difficiles (même échelle que le couloir)
	var srange := STRIKE_RANGE * tol_scale
	var strike := clampf(ey / srange, -1.0, 1.0)
	var strike_v := clampf(ex / srange, -1.0, 1.0)
	# Pénalités (0 = aucune). Un tracé fidèle reste à 100 %.
	var p_off := maxf(offline - 0.45, 0.0) * 0.5
	var p_zig := maxf(zigzag - 0.10, 0.0) * 1.8
	var p_back := maxf(backtrack - 0.03, 0.0) * 2.0
	var p_out := maxf(max_d / tol - 2.5, 0.0) * 0.15
	var quality := clampf(1.0 - p_off - p_zig - p_back - p_out - miss, 0.0, 1.0)
	var fault := ""
	var worst := 0.08
	for f in [["ecart", p_off], ["zigzag", p_zig], ["retour", p_back], ["sortie", p_out], ["incomplet", miss]]:
		if f[1] > worst:
			worst = f[1]
			fault = f[0]
	if fault == "" and strike * strike + strike_v * strike_v > 0.25:
		fault = "centre" # tracé propre, mais fini loin du centre du cercle : impact décentré
	return {"path_deg": clampf(path, -12.0, 12.0), "strike": strike, "strike_v": strike_v, "quality": quality,
		"coverage": coverage, "offline": offline, "zigzag": zigzag, "backtrack": backtrack, "fault": fault}


## Note du tracé, pour l'affichage.
static func grade_name(quality: float) -> String:
	if quality >= 0.97:
		return "Parfait"
	if quality >= 0.85:
		return "Très bien"
	if quality >= 0.65:
		return "Correct"
	if quality >= 0.4:
		return "Imprécis"
	return "Raté"


## Conseil sur le plus gros défaut du tracé.
static func fault_tip(fault: String) -> String:
	match fault:
		"ecart": return "Reste sur la ligne"
		"zigzag": return "Trace droit, sans zigzag"
		"retour": return "Ne reviens pas en arrière"
		"sortie": return "Tu es sorti de la ligne"
		"incomplet": return "Va jusqu'au bout de la ligne"
		"vide": return "Trace la ligne avant la fin du temps"
		"centre": return "Finis au centre du cercle"
	return ""


## Élan neutre (mode simple, sans tracé).
static func neutral() -> Dictionary:
	return {"path_deg": 0.0, "strike": 0.0, "strike_v": 0.0, "quality": 1.0, "coverage": 1.0,
		"offline": 0.0, "zigzag": 0.0, "backtrack": 0.0, "fault": ""}
