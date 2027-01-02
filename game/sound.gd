class_name Sound
extends Node
## Musique, ambiance de plein air et bruitages (tools/make_audio.py et tools/make_sfx.py, sources dans
## CREDITS.md). Purement pour l'oreille : rien ici n'a d'effet sur le jeu.
## Dans les menus : la musique. Sur le parcours : les oiseaux et le vent (plus fort quand il vente).

const MUSIC := preload("res://audio/music_ambiance.ogg")
const BIRDS := preload("res://audio/ambiance_oiseaux.ogg")
const WIND := preload("res://audio/ambiance_vent.ogg")
## Chaque bruitage a plusieurs prises : on ne rejoue jamais deux fois de suite la même.
const SFX := {
	"bois1": [preload("res://audio/sfx/frappe_bois1_0.ogg"), preload("res://audio/sfx/frappe_bois1_1.ogg"), preload("res://audio/sfx/frappe_bois1_2.ogg"), preload("res://audio/sfx/frappe_bois1_3.ogg")],
	"bois": [preload("res://audio/sfx/frappe_bois_0.ogg"), preload("res://audio/sfx/frappe_bois_1.ogg"), preload("res://audio/sfx/frappe_bois_2.ogg")],
	"hybride": [preload("res://audio/sfx/frappe_hybride_0.ogg"), preload("res://audio/sfx/frappe_hybride_1.ogg"), preload("res://audio/sfx/frappe_hybride_2.ogg")],
	"fer": [preload("res://audio/sfx/frappe_fer_0.ogg"), preload("res://audio/sfx/frappe_fer_1.ogg"), preload("res://audio/sfx/frappe_fer_2.ogg"), preload("res://audio/sfx/frappe_fer_3.ogg")],
	"cocheur": [preload("res://audio/sfx/frappe_cocheur_0.ogg"), preload("res://audio/sfx/frappe_cocheur_1.ogg"), preload("res://audio/sfx/frappe_cocheur_2.ogg"), preload("res://audio/sfx/frappe_cocheur_3.ogg")],
	"ratee": [preload("res://audio/sfx/frappe_ratee_0.ogg"), preload("res://audio/sfx/frappe_ratee_1.ogg"), preload("res://audio/sfx/frappe_ratee_2.ogg")],
	"sable": [preload("res://audio/sfx/frappe_sable_0.ogg"), preload("res://audio/sfx/frappe_sable_1.ogg"), preload("res://audio/sfx/frappe_sable_2.ogg")],
	"putt": [preload("res://audio/sfx/frappe_putt_0.ogg"), preload("res://audio/sfx/frappe_putt_1.ogg"), preload("res://audio/sfx/frappe_putt_2.ogg")],
	"elan": [preload("res://audio/sfx/elan_0.ogg"), preload("res://audio/sfx/elan_1.ogg")],
	"sol_green": [preload("res://audio/sfx/sol_green_0.ogg"), preload("res://audio/sfx/sol_green_1.ogg"), preload("res://audio/sfx/sol_green_2.ogg")],
	"sol_allee": [preload("res://audio/sfx/sol_allee_0.ogg"), preload("res://audio/sfx/sol_allee_1.ogg"), preload("res://audio/sfx/sol_allee_2.ogg")],
	"sol_rough": [preload("res://audio/sfx/sol_rough_0.ogg"), preload("res://audio/sfx/sol_rough_1.ogg"), preload("res://audio/sfx/sol_rough_2.ogg")],
	"sol_sable": [preload("res://audio/sfx/sol_sable_0.ogg"), preload("res://audio/sfx/sol_sable_1.ogg"), preload("res://audio/sfx/sol_sable_2.ogg")],
	"coupe_paroi": [preload("res://audio/sfx/coupe_paroi_0.ogg"), preload("res://audio/sfx/coupe_paroi_1.ogg"), preload("res://audio/sfx/coupe_paroi_2.ogg")],
	"coupe_fond": [preload("res://audio/sfx/coupe_fond_0.ogg"), preload("res://audio/sfx/coupe_fond_1.ogg"), preload("res://audio/sfx/coupe_fond_2.ogg")],
	"poteau": [preload("res://audio/sfx/poteau_0.ogg"), preload("res://audio/sfx/poteau_1.ogg")],
	"tronc": [preload("res://audio/sfx/tronc_0.ogg"), preload("res://audio/sfx/tronc_1.ogg")],
	"feuilles": [preload("res://audio/sfx/feuilles_0.ogg"), preload("res://audio/sfx/feuilles_1.ogg"), preload("res://audio/sfx/feuilles_2.ogg")],
	"splash": [preload("res://audio/sfx/plouf_0.ogg"), preload("res://audio/sfx/plouf_1.ogg")],
	"click": [preload("res://audio/sfx/clic.ogg")],
}
const VOICES := 8
const MUSIC_DB := -9.0
const BIRDS_DB := -11.0
const WIND_DB := [-36.0, -17.0] ## sans vent, puis à 8 m/s et plus
const SILENCE_DB := -60.0
const FADE_DB_S := 45.0 ## vitesse des fondus entre menu et parcours
## L'impact arrive à 0,30 s dans le sifflement de l'élan : on le lance un peu avant la frappe.
const SWISH_LEAD := 0.30

var music_on := true
var sfx_on := true
var on_course := false ## vrai quand on joue, faux dans les menus
var wind_ms := 0.0 ## vent du trou (m/s)
var _music := AudioStreamPlayer.new()
var _birds := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var _players: Array[AudioStreamPlayer] = []
var _last := {}


func _ready() -> void:
	for pair in [[_music, MUSIC], [_birds, BIRDS], [_wind, WIND]]:
		var s: AudioStreamOggVorbis = pair[1].duplicate()
		s.loop = true
		pair[0].stream = s
		pair[0].volume_db = SILENCE_DB
		add_child(pair[0])
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func _process(delta: float) -> void:
	_fade(_music, MUSIC_DB if music_on and not on_course else SILENCE_DB, delta)
	var nature := sfx_on and on_course
	_fade(_birds, BIRDS_DB if nature else SILENCE_DB, delta)
	_fade(_wind, wind_db(wind_ms) if nature else SILENCE_DB, delta)


## Fondu vers le volume voulu ; une boucle devenue muette est mise en pause (aucun décodage pour rien).
func _fade(p: AudioStreamPlayer, target: float, delta: float) -> void:
	if target > SILENCE_DB and not p.playing:
		p.play()
	if p.playing:
		p.volume_db = move_toward(p.volume_db, target, FADE_DB_S * delta)
		p.stream_paused = target <= SILENCE_DB and p.volume_db <= SILENCE_DB


static func wind_db(ms: float) -> float:
	return lerpf(WIND_DB[0], WIND_DB[1], sqrt(clampf(ms / 8.0, 0.0, 1.0)))


func set_music(on: bool) -> void:
	music_on = on


func play(sfx: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not sfx_on or not SFX.has(sfx):
		return
	var takes: Array = SFX[sfx]
	var i := randi() % takes.size()
	if takes.size() > 1 and i == _last.get(sfx, -1):
		i = (i + 1) % takes.size()
	_last[sfx] = i
	var voice := _players[0]
	for p in _players:
		if not p.playing:
			voice = p
			break
		if p.get_playback_position() > voice.get_playback_position():
			voice = p # toutes occupées : on reprend la plus ancienne
	voice.stream = takes[i]
	voice.volume_db = volume_db
	voice.pitch_scale = pitch * randf_range(0.98, 1.02)
	voice.play()


## La frappe : le bâton, le lie, la force et la qualité du contact changent le son.
func strike(shot: Shot, lie: int) -> void:
	if shot.kind == Shot.Kind.PUTT:
		play("putt", putt_db(shot.power_m()))
		return
	var db := lerpf(-13.0, -2.0, clampf(shot.level(), 0.0, 1.0))
	if lie == Course.Surface.SAND:
		play("sable", db - 3.0)
		return
	var good := FlightSim.contact(HolePlay.swing_for(shot))
	if shot.club == 0:
		play("putt", -4.0)
	elif good < 0.9:
		play("ratee", db - 3.0)
	else:
		# Un contact plein sonne clair ; un peu décentré, légèrement plus sourd
		play(club_sound(shot.club), db, lerpf(0.94, 1.0, (good - 0.9) / 0.1))
	if lie == Course.Surface.ROUGH or lie == Course.Surface.DEEP_ROUGH:
		play("sol_rough", db - (4.0 if lie == Course.Surface.ROUGH else 0.0), 0.9) # l'herbe haute fauchée


static func club_sound(club: int) -> String:
	if club == 1:
		return "bois1"
	if club <= 3:
		return "bois"
	if club == 4:
		return "hybride"
	return "fer" if club <= 10 else "cocheur"


static func putt_db(meters: float) -> float:
	return clampf(-18.0 + 5.0 * log(maxf(meters, 0.3) / 0.3) / log(3.0), -18.0, -3.0)


## Volume d'un choc selon sa vitesse (m/s) : 0 dB à `full`, puis 20 dB de moins par facteur 10.
static func impact_db(speed: float, full: float) -> float:
	return clampf(20.0 * log(maxf(speed, 0.001) / full) / log(10.0), -40.0, 0.0)
