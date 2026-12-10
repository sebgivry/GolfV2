class_name Sound
extends Node
## Musique d'ambiance et bruitages. Les sons sont générés par tools/make_audio.py (synthèse,
## aucun échantillon extérieur). Purement pour l'ambiance : rien ici n'a d'effet sur le jeu.

const MUSIC := preload("res://audio/music_ambiance.ogg")
const SFX := {
	"hit": preload("res://audio/sfx_hit.ogg"),
	"cup": preload("res://audio/sfx_cup.ogg"),
	"splash": preload("res://audio/sfx_splash.ogg"),
	"click": preload("res://audio/sfx_click.ogg"),
}

var music_on := true
var sfx_on := true
var _music := AudioStreamPlayer.new()
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	var m: AudioStreamOggVorbis = MUSIC.duplicate()
	m.loop = true
	_music.stream = m
	_music.volume_db = -9.0
	add_child(_music)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func set_music(on: bool) -> void:
	music_on = on
	if on and not _music.playing:
		_music.play()
	elif not on:
		_music.stop()


func play(name: String, volume_db := 0.0) -> void:
	if not sfx_on or not SFX.has(name):
		return
	for p in _players:
		if not p.playing:
			p.stream = SFX[name]
			p.volume_db = volume_db
			p.play()
			return
