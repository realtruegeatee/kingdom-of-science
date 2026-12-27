extends Node
# Autoload "Audio": looping era music with crossfade, plus one-shot sound effects.

const TRACKS := ["dawn", "craft", "future"]
const MUSIC_DB := -9.0

var music: Array = []
var current := -1
var muted := false
var sfx_cache := {}
var sfx_pool: Array = []
var sfx_i := 0


func _ready() -> void:
	for n in TRACKS:
		var w: AudioStreamWAV = load("res://assets/audio/music_%s.wav" % n)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = w.data.size() / 2
		var p := AudioStreamPlayer.new()
		p.stream = w
		p.volume_db = -80.0
		add_child(p)
		music.append(p)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_pool.append(p)


func set_era(era: int) -> void:
	var idx := 0 if era <= 1 else (1 if era <= 3 else 2)
	if idx == current:
		return
	current = idx
	for i in music.size():
		var p: AudioStreamPlayer = music[i]
		var target := MUSIC_DB if i == idx and not muted else -80.0
		if i == idx and not p.playing:
			p.play()
		var tw := create_tween()
		tw.tween_property(p, "volume_db", target, 3.0)


func toggle_mute() -> bool:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	return muted


func sfx(name: String) -> void:
	if not sfx_cache.has(name):
		sfx_cache[name] = load("res://assets/audio/sfx_%s.wav" % name)
	var p: AudioStreamPlayer = sfx_pool[sfx_i]
	sfx_i = (sfx_i + 1) % sfx_pool.size()
	p.stream = sfx_cache[name]
	p.volume_db = -4.0
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()
