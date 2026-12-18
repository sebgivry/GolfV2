class_name RoundStats
extends RefCounted
## La ronde en cours et les records du joueur, gardés sur le téléphone.
##   - La ronde est sauvegardée au début de chaque trou et à chaque trou terminé : si l'application
##     est fermée (ou tuée par Android), « Continuer » reprend au début du trou en cours.
##   - Statistiques par trou, comme une vraie carte : putts, allée touchée au départ (normales 4 et 5),
##     green en régulation (sur le green en normale moins 2 coups ou mieux), pénalités.
##   - Records : rondes jouées, meilleure ronde par parcours, meilleur score par trou, trous d'un coup.
## Rien ici ne touche aux règles ni à la physique (core/) : seulement l'affichage et la sauvegarde.

const ROUND_PATH := "user://ronde_en_cours.cfg"
const RECORDS_PATH := "user://records.cfg"
const HISTORY_MAX := 20

var course_id := ""
var pin_seed := 0
var hole_no := 1 ## trou en cours (ou dernier trou joué)
## Trous terminés : numéro -> {strokes, par, putts, fairway (-1 = sans objet, 0, 1), gir (0, 1), penalties}
var holes := {}
var _cur := {} ## suivi du trou en cours (avant qu'il soit terminé)

var round_path := ROUND_PATH
var records_path := RECORDS_PATH


# ---------------------------------------------------------------- la ronde

func reset(p_course_id: String, p_pin_seed: int) -> void:
	course_id = p_course_id
	pin_seed = p_pin_seed
	hole_no = 1
	holes.clear()
	_cur = {}


## Un trou commence (ou recommence).
func begin_hole(n: int, par: int) -> void:
	hole_no = n
	_cur = {"par": par, "fairway": -1, "gir": 0, "gir_known": false, "penalties": 0}


## Après chaque coup du trou, la balle arrêtée. shots : coups joués sur ce trou (sans les pénalités);
## strokes : coups comptés (pénalités comprises); surface : Course.Surface où la balle repose.
func note_shot(shots: int, strokes: int, surface: int, penalty: bool) -> void:
	if _cur.is_empty():
		return
	var par: int = _cur.par
	if penalty:
		_cur.penalties += 1
	if shots == 1 and par >= 4:
		_cur.fairway = 1 if (surface == Course.Surface.FAIRWAY and not penalty) else 0
	if not _cur.gir_known and surface == Course.Surface.GREEN and not penalty:
		_cur.gir_known = true
		_cur.gir = 1 if strokes <= par - 2 else 0


## Balle dans le trou.
func finish_hole(strokes: int, putts: int) -> void:
	var par: int = _cur.get("par", 4)
	var gir: int = _cur.get("gir", 0)
	if not _cur.get("gir_known", false): # entrée directement de hors du green
		gir = 1 if strokes <= par - 2 else 0
	holes[hole_no] = {"strokes": strokes, "par": par, "putts": putts, "fairway": int(_cur.get("fairway", -1)),
		"gir": gir, "penalties": int(_cur.get("penalties", 0))}


## Le prochain trou à jouer : le trou en cours s'il n'est pas terminé, sinon le suivant.
func next_hole() -> int:
	return hole_no + 1 if holes.has(hole_no) else hole_no


func strokes_by_hole() -> Dictionary:
	var out := {}
	for n in holes:
		out[n] = int(holes[n].strokes)
	return out


## Les totaux de la ronde.
func totals() -> Dictionary:
	var t := {"holes": 0, "strokes": 0, "par": 0, "putts": 0, "fairways": 0, "fairway_holes": 0,
		"gir": 0, "penalties": 0, "aces": 0, "eagles": 0, "birdies": 0, "pars": 0, "bogeys": 0, "doubles": 0}
	for n in holes:
		var h: Dictionary = holes[n]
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


func save_round() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ronde", "parcours", course_id)
	cfg.set_value("ronde", "drapeaux", pin_seed)
	cfg.set_value("ronde", "trou", hole_no)
	cfg.set_value("ronde", "trous", holes)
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
	pin_seed = int(cfg.get_value("ronde", "drapeaux", 0))
	hole_no = maxi(1, int(cfg.get_value("ronde", "trou", 1)))
	holes.clear()
	for k in saved:
		var h = saved[k]
		if typeof(h) == TYPE_DICTIONARY and h.has("strokes") and h.has("par"):
			holes[int(k)] = h
	_cur = {}
	return true


func clear_round() -> void:
	if FileAccess.file_exists(round_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(round_path))


# ---------------------------------------------------------------- les records

func load_records() -> Dictionary:
	var cfg := ConfigFile.new()
	var r := {"rounds": 0, "best": {}, "best_hole": {}, "aces": 0, "history": []}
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


## Meilleur score sur un trou de ce parcours (-1 : jamais joué).
func best_on_hole(n: int) -> int:
	return int(load_records().best_hole.get("%s:%d" % [course_id, n], -1))


## Trou terminé : met à jour le meilleur score du trou et les trous d'un coup.
## Rend vrai si c'est un nouveau record sur ce trou.
func record_hole() -> bool:
	if not holes.has(hole_no):
		return false
	var r := load_records()
	var key := "%s:%d" % [course_id, hole_no]
	var s := int(holes[hole_no].strokes)
	var before := int(r.best_hole.get(key, -1))
	if s == 1:
		r.aces = int(r.aces) + 1
	var better := before < 0 or s < before
	if better:
		r.best_hole[key] = s
	_save_records(r)
	return better and before >= 0


## Ronde complète : l'ajoute à l'historique. Rend {new_best, best_total, best_diff, rounds}.
func record_round(date: String) -> Dictionary:
	var t := totals()
	var r := load_records()
	r.rounds = int(r.rounds) + 1
	var diff := int(t.strokes) - int(t.par)
	var prev = r.best.get(course_id, null)
	var new_best := prev == null or int(t.strokes) < int(prev.total)
	if new_best:
		r.best[course_id] = {"total": t.strokes, "diff": diff, "date": date}
	var hist: Array = r.history
	hist.push_front({"date": date, "course": course_id, "total": t.strokes, "diff": diff, "putts": t.putts})
	while hist.size() > HISTORY_MAX:
		hist.pop_back()
	r.history = hist
	_save_records(r)
	var best: Dictionary = r.best[course_id]
	return {"new_best": new_best and prev != null, "first": prev == null, "best_total": int(best.total),
		"best_diff": int(best.diff), "rounds": int(r.rounds)}
