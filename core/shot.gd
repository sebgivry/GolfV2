class_name Shot
extends RefCounted
## UN COUP = seulement ce que le joueur a fait, en nombres entiers :
##   - l'angle de visée (en micro-radians)
##   - le mode de la jauge (10, 50 ou 120 pieds)
##   - le temps entre la 1re et la 2e touche (force), en microsecondes
##   - le temps entre la 2e et la 3e touche (timing), en microsecondes
## Un serveur qui reçoit ces 4 nombres peut rejouer le coup et calculer lui-même le résultat :
## le joueur n'envoie jamais son score, seulement ses gestes.

const FT := 0.3048
const MODES := [10, 50, 120] ## portée de la jauge, en pieds
const UP_US := 1_700_000 ## temps pour monter de 0 à la force maximale
const DOWN_US := 800_000 ## temps pour redescendre jusqu'à la ligne
const OVER_US := 300_000 ## temps permis après la ligne avant de rater
const TIMING_GAIN := 0.35 ## radians d'erreur par seconde de retard (50 ms = 1°)
const FULL_TIMING_GAIN := 0.5 ## coup complet : 50 ms de retard = face ouverte de 1,4°
## Coup complètement raté : la face s'ouvre (ou se ferme) jusqu'à cet angle (degrés) selon le niveau,
## atteint quand la 3e touche tombe à MISS_AT de la zone permise après la ligne (ou autant avant).
const MISS_FACE_DEG := [4.0, 5.5, 7.0, 8.0]
const MISS_AT := 0.4
## Coup puissant : plus loin, mais la jauge redescend beaucoup plus vite.
const BOOST_SPEED := 1.10
const BOOST_TIMING := 1.5 ## et l'erreur de timing compte une fois et demie
## Distance perdue quand la frappe n'est pas au bon moment (par seconde d'erreur).
const MISS_SPEED_LOSS := 0.5
## Coup complet : au-dessus de 96 % à la 2e touche, la force compte pour 100 %.
const FULL_SNAP := 0.96

## Niveau de difficulté choisi par le joueur (coups complets) :
## plus le niveau est haut, plus la balle part loin, mais la jauge redescend plus vite,
## une erreur de timing compte davantage, et le tracé est plus serré et plus court.
const LEVEL_NAMES := ["Débutant", "Amateur", "Pro", "Élite"]
const LEVEL_DETAILS := ["Jauge lente, tracé large · balle moins loin", "Un bon équilibre",
	"Distances des pros · jauge rapide", "Plus loin que les pros · aucune erreur permise"]
## [vitesse de balle, vitesse de la jauge (1 = normal, plus petit = plus rapide), poids de l'erreur de timing,
##  largeur du tracé permis, temps pour tracer]
const LEVELS := [[0.90, 1.30, 0.75, 1.45, 1.30], [0.95, 1.12, 0.90, 1.20, 1.15],
	[1.00, 1.00, 1.00, 1.00, 1.00], [1.05, 0.80, 1.25, 0.80, 0.85]]
const DEFAULT_LEVEL := 1

enum Kind { PUTT, FULL }
## Type de coup complet
## (l'ordre ne change jamais : il est enregistré dans les coups rejoués par le serveur)
## Les types de coups usuels des jeux de golf actuels : complet, punch (sous les branches, sous le
## vent), rasant (bois ou long fer très bas), pitch (approche haute qui mord), lob (très haute),
## chip, roulé (bump and run) et explosion (sortie de fosse).
enum Style { FULL, PUNCH, LOB, CHIP, BUMP, PITCH, SPLASH, STINGER }
const STYLE_NAMES := ["Complet", "Punch", "Lob", "Chip", "Roulé", "Pitch", "Explosion", "Rasant"]
const STYLE_DETAILS := ["Élan complet", "Balle basse sous le vent ou les branches", "Très haute et molle, s'arrête vite",
	"Petit coup près du green : vole un peu, roule", "Balle rasante qui roule jusqu'au trou",
	"Approche haute avec effet : se pose et mord", "Dans le sable : la balle sort avec le sable, haute et courte",
	"Bois ou long fer très bas et perçant : roule loin"]
## Portées de la jauge pour les coups courts autour du green (%) : la même montée de 1,7 s couvre moins de distance, donc
## un mini chip se dose. À pleine portée, un chip de 3 verges tombait dans le premier dixième de la jauge (vidéo du 26 déc.).
const REACHES := [100, 50, 25]
const CTL_MAX := 2 ## réglage de l'effet : de -2 à +2

var kind := Kind.PUTT
var club := 0 ## index dans Clubs.LIST (coup complet seulement)
var boost := false ## coup puissant (ancien réglage, plus proposé dans le jeu)
var difficulty := 2 ## niveau de difficulté (0 à 3, voir LEVELS); 2 = Pro, la référence de la physique
var style := Style.FULL
var reach := 100 ## portée de la jauge, en % de la distance du coup (REACHES)
var spin_ctl := 0 ## rétro-effet : -2 (moins) à +2 (plus)
var side_ctl := 0 ## effet de côté : -2 (draw, courbe à gauche) à +2 (fade, courbe à droite)
## Mode expert : le tracé de la ligne (x, y, t en ms, dans un carré de 0 à 1000). Vide = mode simple.
var trace := PackedInt32Array()
var line := PackedInt32Array() ## la ligne qu'il fallait tracer : ax, ay, bx, by
var touch := false ## tracé fait au doigt (tolérance plus large qu'à la souris)
var aim_urad := 0
var mode_ft := 50
var up_us := 0
var down_us := 0
## Choix du joueur si ce coup finit dans l'eau (Relief.AUTO, REPLAY, LATERAL, LINE), noté après le coup.
var relief := 0


static func make_full(p_aim_rad: float, p_club: int, p_up_us: int, p_down_us: int, p_boost := false,
		p_style := Style.FULL, p_spin := 0, p_side := 0) -> Shot:
	var s := Shot.new()
	s.kind = Kind.FULL
	s.club = p_club
	s.boost = p_boost
	s.style = p_style
	s.spin_ctl = p_spin
	s.side_ctl = p_side
	s.aim_urad = roundi(p_aim_rad * 1_000_000.0)
	s.mode_ft = 0
	s.up_us = p_up_us
	s.down_us = p_down_us
	return s


static func make(p_aim_rad: float, p_mode_ft: int, p_up_us: int, p_down_us: int) -> Shot:
	var s := Shot.new()
	s.aim_urad = roundi(p_aim_rad * 1_000_000.0)
	s.mode_ft = p_mode_ft
	s.up_us = p_up_us
	s.down_us = p_down_us
	return s


## Le coup respecte-t-il les règles de la jauge ?
func is_valid() -> bool:
	if difficulty < 0 or difficulty >= LEVELS.size():
		return false
	if relief < Relief.AUTO or relief > Relief.LINE:
		return false
	if up_us <= 0 or up_us >= UP_US or down_us < 0 or down_us - down_time_us() > over_us():
		return false
	if kind == Kind.PUTT:
		return mode_ft in MODES and not boost and style == Style.FULL and reach == 100 and spin_ctl == 0 and side_ctl == 0 and line.is_empty()
	if club <= 0 or club >= Clubs.count() or absi(spin_ctl) > CTL_MAX or absi(side_ctl) > CTL_MAX:
		return false
	if not reach in REACHES or reach != 100 and not short_style(style):
		return false
	if not line.is_empty() and (not SwingTrace.line_is_valid(line) or not SwingTrace.is_valid(trace)):
		return false
	return style_allowed(style, club)


## Quel bâton pour quel coup : le lob et l'explosion avec un cocheur, le pitch avec un fer 9 ou un
## cocheur, le rasant avec un bois, l'hybride ou un long fer, le punch pas avec un bois.
static func style_allowed(p_style: Style, p_club: int) -> bool:
	match p_style:
		Style.LOB, Style.SPLASH:
			return Clubs.is_wedge(p_club)
		Style.PITCH:
			return p_club >= 10
		Style.STINGER:
			return p_club >= 1 and p_club <= 6
		Style.PUNCH:
			return p_club >= 4
		Style.CHIP: # fers et cocheurs
			return p_club >= 5
		Style.BUMP: # fers moyens et courts, cocheur d'allée
			return p_club >= 5 and p_club <= 11
	return true


## Petits coups dont la jauge a plusieurs portées.
static func short_style(p_style: Style) -> bool:
	return p_style in [Style.CHIP, Style.BUMP, Style.PITCH, Style.LOB]


## Les coups qui ont du sens ici, selon la distance au drapeau (m) et le lie (comme dans les jeux
## de golf actuels : pas de roulé à 150 m, pas de rasant dans le rough, l'explosion dans le sable).
## Le premier est celui qu'on propose d'office.
static func styles_for(dist_m: float, lie: int) -> Array:
	match lie:
		Course.Surface.SAND:
			return [Style.SPLASH, Style.FULL] if dist_m < 60.0 else [Style.FULL]
		Course.Surface.ROUGH, Course.Surface.DEEP_ROUGH:
			# Dans l'herbe haute, la balle ne roule pas bien : pas de roulé ni de rasant
			if dist_m < 35.0:
				return [Style.CHIP, Style.PITCH, Style.LOB, Style.FULL]
			if dist_m < 100.0:
				return [Style.FULL, Style.PITCH, Style.PUNCH, Style.LOB]
			return [Style.FULL, Style.PUNCH]
		Course.Surface.FRINGE:
			return [Style.CHIP, Style.BUMP, Style.PITCH, Style.LOB] if dist_m < 35.0 \
				else [Style.FULL, Style.PITCH, Style.PUNCH, Style.LOB]
	if dist_m < 35.0:
		return [Style.CHIP, Style.BUMP, Style.PITCH, Style.LOB, Style.FULL]
	if dist_m < 100.0:
		return [Style.FULL, Style.PITCH, Style.PUNCH, Style.LOB]
	return [Style.FULL, Style.PUNCH, Style.STINGER]


## Difficulté de la jauge : plus le coup est difficile, plus elle redescend vite.
## 1 = normal; 0,5 = deux fois plus vite.
func speed_factor() -> float:
	if kind == Kind.PUTT:
		return 1.0
	var k: float = LEVELS[difficulty][1]
	if boost:
		k *= 0.45
	if style == Style.PUNCH:
		k *= 0.85
	elif style == Style.LOB:
		k *= 0.55
	elif style == Style.STINGER:
		k *= 0.8 # balle basse avec un long bâton : délicat
	elif style == Style.PITCH:
		k *= 0.85
	elif style == Style.SPLASH:
		k *= 0.85
	elif style == Style.CHIP or style == Style.BUMP:
		k *= 0.95 # petit geste : à peine plus difficile qu'un putt
	# Effet demandé : la jauge va plus vite, encore plus avec un long bâton (qui donne plus d'effet)
	var lg := ctl_long()
	k *= pow(0.9 - 0.06 * lg, absi(spin_ctl)) * pow(0.88 - 0.06 * lg, absi(side_ctl))
	return k


## 0 (cocheur, fer court) à 1 (bois 1) : un long bâton peut donner plus d'effet voulu, mais c'est
## plus difficile (jauge plus rapide). Tiré du loft : rien d'analogique, le serveur rejoue pareil.
func ctl_long() -> float:
	if kind == Kind.PUTT:
		return 0.0
	return clampf((40.0 - Clubs.loft(club)) / 30.0, 0.0, 1.0)


## Facteur de vitesse de balle du niveau.
func level_speed() -> float:
	return 1.0 if kind == Kind.PUTT else float(LEVELS[difficulty][0])


## Temps pour que la jauge redescende jusqu'à la ligne.
func down_time_us() -> int:
	return roundi(DOWN_US * speed_factor())


## Temps permis après la ligne.
func over_us() -> int:
	return roundi(OVER_US * speed_factor())


func aim() -> float:
	return float(aim_urad) / 1_000_000.0


## Niveau de la jauge à la 2e touche (0 à 1).
func level() -> float:
	var lv := float(up_us) / float(UP_US)
	if kind == Kind.FULL:
		if reach != 100:
			return lv * reach / 100.0
		if lv >= FULL_SNAP:
			return 1.0
	return lv


## Force = distance que la balle roulerait SUR UN GREEN PLAT (m).
func power_m() -> float:
	return float(mode_ft) * FT * level()


## Retard de la 3e touche par rapport à la ligne (s). Négatif = trop tôt.
func late_s() -> float:
	return float(down_us - down_time_us()) / 1_000_000.0


## Erreur de face de putter (radians). Trop tôt = à gauche, trop tard = à droite.
func face_error() -> float:
	if kind == Kind.PUTT:
		return late_s() * TIMING_GAIN
	# Petite erreur : 50 ms = 1,4° (niveau Pro), comme avant. Plus l'erreur grossit, plus la face
	# tourne vite (courbe u + u³), jusqu'à l'angle du coup raté du niveau, puis elle n'ira pas plus loin.
	var gain := FULL_TIMING_GAIN * (BOOST_TIMING if boost else 1.0) * float(LEVELS[difficulty][2])
	var late := late_s()
	var ref := MISS_AT * float(over_us()) / 1_000_000.0
	var target := deg_to_rad(float(MISS_FACE_DEG[difficulty]))
	var u := minf(absf(late) / ref, 1.0)
	var a := minf(gain * ref, target)
	return signf(late) * (a * u + (target - a) * u * u * u)


func to_dict() -> Dictionary:
	return {"kind": kind, "club": club, "boost": boost, "difficulty": difficulty, "style": style, "reach": reach, "spin_ctl": spin_ctl, "side_ctl": side_ctl,
		"aim_urad": aim_urad, "mode_ft": mode_ft, "trace": Array(trace), "line": Array(line), "touch": touch,
		"up_us": up_us, "down_us": down_us, "relief": relief}


static func from_dict(d: Dictionary) -> Shot:
	var s := Shot.new()
	s.kind = int(d.get("kind", Kind.PUTT)) as Kind
	s.club = int(d.get("club", 0))
	s.boost = bool(d.get("boost", false))
	s.difficulty = int(d.get("difficulty", 2))
	s.style = int(d.get("style", Style.FULL)) as Style
	s.reach = int(d.get("reach", 100))
	s.spin_ctl = int(d.get("spin_ctl", 0))
	s.side_ctl = int(d.get("side_ctl", 0))
	s.trace = PackedInt32Array(d.get("trace", []))
	s.line = PackedInt32Array(d.get("line", []))
	s.touch = bool(d.get("touch", false))
	s.aim_urad = int(d.get("aim_urad", 0))
	s.mode_ft = int(d.get("mode_ft", 0))
	s.up_us = int(d.get("up_us", 0))
	s.down_us = int(d.get("down_us", 0))
	s.relief = int(d.get("relief", 0))
	return s
