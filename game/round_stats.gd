class_name RoundStats
extends RefCounted
## La ronde en cours et les records du joueur, gardés sur le téléphone.
##   - La ronde est sauvegardée à chaque coup : si l'application est fermée (ou tuée par Android),
##     « Continuer » reprend au même endroit, avec le même nombre de coups. Un coup dont la balle
##     n'était pas encore arrêtée est rejoué tel quel : fermer le jeu n'annule jamais un mauvais coup.
##   - Statistiques par trou, comme une vraie carte : putts, allée touchée au départ (normales 4 et 5),
##     green en régulation (sur le green en normale moins 2 coups ou mieux), pénalités.
##   - Records séparés par format (18 trous, aller, retour), par tertre de départ et par niveau : meilleures rondes, meilleur
##     score par trou, plus long départ, plus long putt.
##   - Recommencer un trou reste permis, mais ce trou et cette ronde ne comptent plus pour les records.
##   - Les coups de chaque trou sont gardés (dossier « rondes ») pour pouvoir rejouer une ronde.
## Rien ici ne touche aux règles ni à la physique (core/) : seulement l'affichage et la sauvegarde.

const ROUND_PATH := "user://ronde_en_cours.cfg"
const RECORDS_PATH := "user://records.cfg"
const SHOTS_DIR := "user://rondes"
const HISTORY_MAX := 50
const TOP_MAX := 10
const REPLAYS_MAX := 10 ## rondes récentes dont on garde les coups (en plus des meilleures)
const NO_LEVEL := -1 ## ronde jouée avant que le niveau soit noté

## Format -> [premier trou, dernier trou, nom]
const FORMATS := {"18": [1, 18, "18 trous"], "aller": [1, 9, "Aller"], "retour": [10, 18, "Retour"]}
const SUM_KEYS := ["holes", "strokes", "par", "putts", "fairways", "fairway_holes", "gir", "penalties",
	"aces", "eagles", "birdies", "pars", "bogeys", "doubles"]

var course_id := ""
var first_seed := 0
var pin_seed := 0
var format := "18"
var tee := "blancs" ## tertre de départ (CourseCatalog.TEES), fixé au départ
var level := Shot.DEFAULT_LEVEL ## niveau de la ronde, fixé au départ
var hole_no := 1 ## trou en cours (ou dernier trou joué)
## Trous terminés : numéro -> {strokes, par, putts, fairway (-1 = sans objet, 0, 1), gir (0, 1), penalties,
## drive, putt_m (m, 0 = rien à noter)}
var holes := {}
var restarted := [] ## numéros des trous recommencés
var _cur := {} ## suivi du trou en cours (avant qu'il soit terminé)
var _live := {} ## balle et coups du trou en cours, pour reprendre au même endroit

var round_path := ROUND_PATH
var records_path := RECORDS_PATH
var shots_dir := SHOTS_DIR


# ---------------------------------------------------------------- la ronde

func reset(p_course_id: String, p_pin_seed: int, p_format := "18", p_level := Shot.DEFAULT_LEVEL, p_first_seed := 0, p_tee := "blancs") -> void:
	course_id = p_course_id
	pin_seed = p_pin_seed
	first_seed = p_first_seed
	tee = p_tee
	format = p_format if FORMATS.has(p_format) else "18"
	level = p_level
	hole_no = first_hole()
	holes.clear()
	restarted = []
	_cur = {}
	_live = {}
	_clear_hole_shots()


func first_hole() -> int:
	return FORMATS[format][0]


func last_hole() -> int:
	return FORMATS[format][1]


## Tous les trous du format sont-ils joués ?
func is_complete() -> bool:
	return holes.size() == last_hole() - first_hole() + 1


## La ronde peut-elle devenir un record ?
func is_official() -> bool:
	return is_complete() and restarted.is_empty()


## Un trou commence (ou recommence).
func begin_hole(n: int, par: int) -> void:
	hole_no = n
	_cur = {"par": par, "fairway": -1, "gir": 0, "gir_known": false, "penalties": 0, "drive": 0.0, "putt_m": 0.0}
	_live = {}


## Le joueur recommence le trou après y avoir joué : ce trou et la ronde sortent des records.
func restart_hole() -> void:
	if not hole_no in restarted:
		restarted.append(hole_no)
	holes.erase(hole_no)
	_live = {}


## Après chaque coup du trou, la balle arrêtée. shots : coups joués sur ce trou (sans les pénalités);
## strokes : coups comptés (pénalités comprises); surface : Course.Surface où la balle repose;
## dist : longueur du coup (m), pour le plus long départ.
func note_shot(shots: int, strokes: int, surface: int, penalty: bool, dist := 0.0) -> void:
	if _cur.is_empty():
		return
	var par: int = _cur.par
	if penalty:
		_cur.penalties += 1
	if shots == 1 and par >= 4:
		_cur.fairway = 1 if (surface == Course.Surface.FAIRWAY and not penalty) else 0
		if _cur.fairway == 1:
			_cur.drive = dist
	if not _cur.gir_known and surface == Course.Surface.GREEN and not penalty:
		_cur.gir_known = true
		_cur.gir = 1 if strokes <= par - 2 else 0


## Balle dans le trou. putt_m : longueur du dernier putt (0 : rentrée d'ailleurs que du green).
func finish_hole(strokes: int, putts: int, putt_m := 0.0) -> void:
	var par: int = _cur.get("par", 4)
	var gir: int = _cur.get("gir", 0)
	if not _cur.get("gir_known", false): # entrée directement de hors du green
		gir = 1 if strokes <= par - 2 else 0
	holes[hole_no] = {"strokes": strokes, "par": par, "putts": putts, "fairway": int(_cur.get("fairway", -1)),
		"gir": gir, "penalties": int(_cur.get("penalties", 0)), "drive": float(_cur.get("drive", 0.0)), "putt_m": putt_m}
	_live = {}


## Le prochain trou à jouer : le trou en cours s'il n'est pas terminé, sinon le suivant.
func next_hole() -> int:
	return hole_no + 1 if holes.has(hole_no) else hole_no


func strokes_by_hole() -> Dictionary:
	var out := {}
	for n in holes:
		out[n] = int(holes[n].strokes)
	return out


static func empty_totals() -> Dictionary:
	var t := {}
	for k in SUM_KEYS:
		t[k] = 0
	return t


## Ajoute un trou terminé à des totaux.
static func add_hole(t: Dictionary, h: Dictionary) -> void:
	t.holes += 1
	t.strokes += int(h.strokes)
	t.par += int(h.par)
	t.putts += int(h.putts)
	t.gir += int(h.gir)
	t.penalties += int(h.penalties)
	if int(h.fairway) >= 0:
		t.fairway_holes += 1
		t.fairways += int(h.fairway)
	var d := int(h.strokes) - int(h.par)
	if int(h.strokes) == 1:
		t.aces += 1
	if d <= -2:
		t.eagles += 1
	elif d == -1:
		t.birdies += 1
	elif d == 0:
		t.pars += 1
	elif d == 1:
		t.bogeys += 1
	else:
		t.doubles += 1


## Les totaux de la ronde.
func totals() -> Dictionary:
	var t := empty_totals()
	for n in holes:
		add_hole(t, holes[n])
	return t


## Une ligne de statistiques : « Allées 6/10 · Greens 8/14 · 29 putts ».
static func stats_line(t: Dictionary) -> String:
	if int(t.holes) == 0:
		return ""
	var parts := []
	if int(t.fairway_holes) > 0:
		parts.append("Allées %d/%d" % [t.fairways, t.fairway_holes])
	parts.append("Greens %d/%d" % [t.gir, t.holes])
	parts.append("%d putt%s" % [t.putts, "s" if int(t.putts) > 1 else ""])
	if int(t.penalties) > 0:
		parts.append("%d pénalité%s" % [t.penalties, "s" if int(t.penalties) > 1 else ""])
	return " · ".join(parts)


# ---------------------------------------------------------------- sauvegarde de la ronde

## Note où en est le trou en cours. pending : le coup qui part (la balle n'est pas encore arrêtée);
## à appeler AVANT de le jouer, pour garder la position de départ.
func note_live(play: HolePlay, pending: Shot = null) -> void:
	_live = {"x": play.x, "y": play.y, "last_x": play.last_x, "last_y": play.last_y, "strokes": play.strokes,
		"shots": _dicts(play.shots), "pending": pending.to_dict() if pending != null else {}}
	if play.relief_pending: # balle à l'eau, choix pas encore confirmé
		_live.water = [play.splash_x, play.splash_y, play.entry_x, play.entry_y]


## Un trou à moitié joué attend-il d'être repris ?
func has_live() -> bool:
	return not _live.is_empty()


## Coups déjà comptés sur le trou en cours.
func live_strokes() -> int:
	return int(_live.get("strokes", 0)) + (1 if not _live.get("pending", {}).is_empty() else 0)


## Remet le trou en cours où il était. Rend le coup à rejouer (la balle roulait encore), ou null.
func restore_live(play: HolePlay) -> Shot:
	play.x = float(_live.x)
	play.y = float(_live.y)
	play.last_x = float(_live.last_x)
	play.last_y = float(_live.last_y)
	play.strokes = int(_live.strokes)
	play.shots.clear()
	for d in _live.shots:
		play.shots.append(Shot.from_dict(d))
	var w = _live.get("water", [])
	if typeof(w) == TYPE_ARRAY and w.size() == 4 and play.course != null and not play.shots.is_empty():
		play.splash_x = float(w[0])
		play.splash_y = float(w[1])
		play.entry_x = float(w[2])
		play.entry_y = float(w[3])
		play.relief_pending = true
	var p: Dictionary = _live.pending
	return Shot.from_dict(p) if not p.is_empty() else null


static func _dicts(shots: Array) -> Array:
	return shots.map(func(s: Shot) -> Dictionary: return s.to_dict())


func save_round() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ronde", "parcours", course_id)
	cfg.set_value("ronde", "premier_numero", first_seed)
	cfg.set_value("ronde", "drapeaux", pin_seed)
	cfg.set_value("ronde", "format", format)
	cfg.set_value("ronde", "niveau", level)
	cfg.set_value("ronde", "tertre", tee)
	cfg.set_value("ronde", "trou", hole_no)
	cfg.set_value("ronde", "trous", holes)
	cfg.set_value("ronde", "recommences", restarted)
	cfg.set_value("trou", "suivi", _cur)
	cfg.set_value("trou", "etat", _live)
	cfg.save(round_path)


## Relit la ronde sauvegardée. Faux s'il n'y en a pas (ou si le fichier est abîmé).
func load_round() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(round_path) != OK:
		return false
	var cid = cfg.get_value("ronde", "parcours", "")
	var saved = cfg.get_value("ronde", "trous", {})
	if typeof(cid) != TYPE_STRING or cid == "" or typeof(saved) != TYPE_DICTIONARY:
		return false
	course_id = cid
	first_seed = int(cfg.get_value("ronde", "premier_numero", 0))
	pin_seed = int(cfg.get_value("ronde", "drapeaux", 0))
	format = str(cfg.get_value("ronde", "format", "18"))
	if not FORMATS.has(format):
		format = "18"
	level = clampi(int(cfg.get_value("ronde", "niveau", Shot.DEFAULT_LEVEL)), 0, Shot.LEVELS.size() - 1)
	tee = str(cfg.get_value("ronde", "tertre", "blancs"))
	if not CourseCatalog.TEES.has(tee):
		tee = "blancs"
	hole_no = clampi(int(cfg.get_value("ronde", "trou", 1)), first_hole(), last_hole())
	holes.clear()
	for k in saved:
		var h = saved[k]
		if typeof(h) == TYPE_DICTIONARY and h.has("strokes") and h.has("par"):
			holes[int(k)] = h
	var rs = cfg.get_value("ronde", "recommences", [])
	restarted = rs if typeof(rs) == TYPE_ARRAY else []
	var c = cfg.get_value("trou", "suivi", {})
	_cur = c if typeof(c) == TYPE_DICTIONARY else {}
	var l = cfg.get_value("trou", "etat", {})
	_live = l if typeof(l) == TYPE_DICTIONARY and l.has_all(["x", "y", "last_x", "last_y", "strokes", "shots", "pending"]) else {}
	return true


func clear_round() -> void:
	if FileAccess.file_exists(round_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(round_path))
	_clear_hole_shots()


# ---------------------------------------------------------------- les coups joués (pour rejouer une ronde)

func _hole_shots_path(n: int) -> String:
	return "%s/en_cours_%02d.json" % [shots_dir, n]


func _clear_hole_shots() -> void:
	for n in range(1, 19):
		if FileAccess.file_exists(_hole_shots_path(n)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_hole_shots_path(n)))


## Garde les coups du trou qui vient de finir (un petit fichier par trou, réuni à la fin de la ronde).
func save_hole_shots(shots: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots_dir))
	var f := FileAccess.open(_hole_shots_path(hole_no), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_dicts(shots)))


## Réunit les coups de la ronde dans un fichier compressé. Rend son nom ("" si des coups manquent).
func _save_replay(date: String) -> String:
	var by_hole := {}
	for n in holes:
		var txt := FileAccess.get_file_as_string(_hole_shots_path(n)) if FileAccess.file_exists(_hole_shots_path(n)) else ""
		var shots = JSON.parse_string(txt) if txt != "" else null
		if typeof(shots) != TYPE_ARRAY:
			return ""
		by_hole[str(n)] = {"strokes": holes[n].strokes, "shots": shots}
	var name := "%s_%d.json.zst" % [date, Time.get_ticks_usec()]
	var f := FileAccess.open_compressed("%s/%s" % [shots_dir, name], FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return ""
	f.store_string(JSON.stringify({"physics": HoleReplay.PHYSICS_VERSION, "course": course_id, "tee": tee, "first_seed": first_seed,
		"pin_seed": pin_seed, "format": format, "level": level, "date": date, "holes": by_hole}))
	return name


## Relit une ronde gardée par _save_replay ({} si elle manque).
func load_replay(name: String) -> Dictionary:
	var f := FileAccess.open_compressed("%s/%s" % [shots_dir, name], FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if name != "" else null
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if typeof(d) == TYPE_DICTIONARY else {}


## Efface les coups des rondes qui ne sont plus ni récentes ni parmi les meilleures.
func _prune_replays(r: Dictionary) -> void:
	var keep := {}
	for i in mini(r.history.size(), REPLAYS_MAX):
		keep[str(r.history[i].get("replay", ""))] = true
	for k in r.top:
		if not r.top[k].is_empty():
			keep[str(r.top[k][0].get("replay", ""))] = true
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(shots_dir)):
		return
	for f in DirAccess.get_files_at(shots_dir):
		if f.ends_with(".json.zst") and not keep.has(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [shots_dir, f]))


# ---------------------------------------------------------------- les records

## rounds : rondes terminées; aces : trous d'un coup; history : dernières rondes, la plus récente d'abord;
## top : « parcours|format|niveau » -> meilleures rondes; best_hole : « parcours:trou|niveau » -> coups;
## sums : niveau -> totaux de tous les trous joués; longest : « drive|niveau » et « putt|niveau » -> m.
## best (par parcours) et les clés de best_hole sans niveau viennent des versions d'avant : on les garde
## et on les montre avec « Tous les niveaux ».
func load_records() -> Dictionary:
	var cfg := ConfigFile.new()
	var r := {"rounds": 0, "best": {}, "best_hole": {}, "aces": 0, "history": [], "top": {}, "sums": {}, "longest": {}}
	if cfg.load(records_path) == OK:
		for k in r:
			var v = cfg.get_value("records", k, r[k])
			if typeof(v) == typeof(r[k]):
				r[k] = v
	return r


func _save_records(r: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k in r:
		cfg.set_value("records", k, r[k])
	cfg.save(records_path)


## Les records d'un parcours sont séparés par tertre : on ne compare pas une ronde des bleus à une ronde des avancés.
## Les blancs gardent la clé d'avant (le nom du parcours seul).
static func record_id(cid: String, p_tee: String) -> String:
	return cid if p_tee == "" or p_tee == "blancs" else "%s@%s" % [cid, p_tee]


static func _hole_key(cid: String, n: int, lv: int) -> String:
	return "%s:%d|%d" % [cid, n, lv]


static func _levels(lv: int) -> Array:
	return range(Shot.LEVELS.size()) if lv == NO_LEVEL else [lv]


## Meilleur score sur un trou (-1 : jamais joué). lv = NO_LEVEL : tous les niveaux, anciens records compris.
static func hole_best(r: Dictionary, cid: String, n: int, lv: int) -> int:
	var vals := []
	for l in _levels(lv):
		vals.append(int(r.best_hole.get(_hole_key(cid, n, l), -1)))
	if lv == NO_LEVEL:
		vals.append(int(r.best_hole.get("%s:%d" % [cid, n], -1)))
	vals = vals.filter(func(v: int) -> bool: return v > 0)
	return -1 if vals.is_empty() else vals.min()


## Meilleures rondes d'un format, de la meilleure à la moins bonne.
static func leaderboard(r: Dictionary, cid: String, fmt: String, lv: int) -> Array:
	var out := []
	for l in _levels(lv):
		out.append_array(r.top.get("%s|%s|%d" % [cid, fmt, l], []))
	if lv == NO_LEVEL and fmt == "18" and r.best.has(cid):
		out.append(r.best[cid].merged({"level": NO_LEVEL, "format": "18"}))
	out.sort_custom(_better)
	return out.slice(0, TOP_MAX)


## À score égal, la première réussie reste devant.
static func _better(a: Dictionary, b: Dictionary) -> bool:
	return int(a.total) < int(b.total) or (int(a.total) == int(b.total) and str(a.get("date", "")) < str(b.get("date", "")))


## Totaux de tous les trous joués à un niveau (ou à tous).
static func career_totals(r: Dictionary, lv: int) -> Dictionary:
	var t := empty_totals()
	for l in _levels(lv):
		var s: Dictionary = r.sums.get(l, {})
		for k in SUM_KEYS:
			t[k] += int(s.get(k, 0))
	return t


## Plus long départ (« drive ») ou plus long putt rentré (« putt »), en mètres.
static func longest(r: Dictionary, what: String, lv: int) -> float:
	var m := 0.0
	for l in _levels(lv):
		m = maxf(m, float(r.longest.get("%s|%d" % [what, l], 0.0)))
	return m


## Meilleur score sur un trou de ce parcours, au niveau de la ronde (-1 : jamais joué).
func best_on_hole(n: int) -> int:
	return hole_best(load_records(), record_id(course_id, tee), n, level)


## Trou terminé : met à jour les statistiques et les records du trou.
## Rend vrai si c'est un nouveau record sur ce trou. Un trou recommencé ne compte pas.
func record_hole() -> bool:
	if not holes.has(hole_no) or hole_no in restarted:
		return false
	var r := load_records()
	var h: Dictionary = holes[hole_no]
	var key := _hole_key(record_id(course_id, tee), hole_no, level)
	var s := int(h.strokes)
	var before := int(r.best_hole.get(key, -1))
	if s == 1:
		r.aces = int(r.aces) + 1
	var better := before < 0 or s < before
	if better:
		r.best_hole[key] = s
	var sum := empty_totals()
	sum.merge(r.sums.get(level, {}), true)
	add_hole(sum, h)
	r.sums[level] = sum
	for e in [["drive", "drive"], ["putt", "putt_m"]]:
		var k := "%s|%d" % [e[0], level]
		r.longest[k] = maxf(float(r.longest.get(k, 0.0)), float(h.get(e[1], 0.0)))
	_save_records(r)
	return better and before >= 0


## Ronde complète : l'ajoute à l'historique, et aux meilleures rondes si elle est officielle.
## Rend {official, first, new_best, best_total (-1 : aucune), best_diff, rounds}.
func record_round(date: String) -> Dictionary:
	var t := totals()
	var r := load_records()
	r.rounds = int(r.rounds) + 1
	var official := is_official()
	var card := []
	var nums := holes.keys()
	nums.sort()
	for n in nums:
		card.append([n, int(holes[n].par), int(holes[n].strokes), int(holes[n].putts)])
	var e := {"date": date, "course": course_id, "tee": tee, "format": format, "level": level, "total": t.strokes,
		"diff": int(t.strokes) - int(t.par), "putts": t.putts, "fairways": t.fairways, "fairway_holes": t.fairway_holes,
		"gir": t.gir, "penalties": t.penalties, "official": official, "card": card, "replay": _save_replay(date)}
	r.history.push_front(e)
	r.history = r.history.slice(0, HISTORY_MAX)
	var key := "%s|%s|%d" % [record_id(course_id, tee), format, level]
	var top: Array = r.top.get(key, [])
	var prev: Dictionary = top[0] if not top.is_empty() else {}
	if official:
		top.append(e)
		top.sort_custom(_better)
		r.top[key] = top.slice(0, TOP_MAX)
	_save_records(r)
	_prune_replays(r)
	var best: Dictionary = r.top[key][0] if r.top.has(key) else {}
	return {"official": official, "first": official and prev.is_empty(),
		"new_best": official and not prev.is_empty() and int(t.strokes) < int(prev.total),
		"best_total": int(best.get("total", -1)), "best_diff": int(best.get("diff", 0)), "rounds": int(r.rounds)}
