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
var music_vol := 0.8
var sfx_vol := 0.8


func _ready() -> void:
	_load_settings()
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
		var target := _music_db() if i == idx and not muted else -80.0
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
	p.volume_db = -4.0 + linear_to_db(maxf(sfx_vol, 0.001))
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()


func _music_db() -> float:
	return MUSIC_DB + linear_to_db(maxf(music_vol, 0.001))


func set_music_vol(v: float) -> void:
	music_vol = v
	if current >= 0 and not muted:
		music[current].volume_db = _music_db()
	_save_settings()


func set_sfx_vol(v: float) -> void:
	sfx_vol = v
	_save_settings()


func _save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("audio", "music", music_vol)
	c.set_value("audio", "sfx", sfx_vol)
	c.save("user://settings.cfg")


func _load_settings() -> void:
	var c := ConfigFile.new()
	if c.load("user://settings.cfg") == OK:
		music_vol = float(c.get_value("audio", "music", 0.8))
		sfx_vol = float(c.get_value("audio", "sfx", 0.8))
