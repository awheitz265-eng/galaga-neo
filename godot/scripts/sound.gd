class_name Sound
extends Node
## Spielt die vorab gerenderten Klänge und Musikschleifen ab (siehe tools/build_audio.py).

# Reihenfolge wie C.Snd
const FILES := ["shoot", "enemy_shoot", "hit", "armor", "explode", "explode_big", "player_die", "powerup", "steal", "regain",
	"bomb", "dash", "charge", "beam", "tether", "wave_clear", "extra_life", "warn", "overdrive", "select"]
const NORMAL_LOOPS := 6
const BOSS_LOOPS := 4

var muted := false
var _sfx: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _loops := {}
var _want := ""
var _playing := false
var _fade: Tween


func _ready() -> void:
	for f: String in FILES:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/%s.wav" % f)
		p.max_polyphony = 4 if f in ["shoot", "hit", "explode", "enemy_shoot"] else 2
		add_child(p)
		_sfx.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)


func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)


func play(snd: int) -> void:
	if not muted:
		_sfx[snd].play()


func _loop(name: String) -> AudioStreamWAV:
	if not _loops.has(name):
		var s: AudioStreamWAV = load("res://audio/%s.wav" % name)
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = roundi(s.get_length() * s.mix_rate)
		_loops[name] = s
	return _loops[name]


## Tempo steigt mit der Welle (112 + 2.2 je Welle, in Stufen); Bosswellen haben eine eigene Harmoniefolge.
func set_wave(wave: int, boss: bool) -> void:
	var tempo := 112.0 + minf(wave, 20.0) * 2.2
	if boss:
		_want = "boss_%d" % clampi(roundi((tempo - 123.0) / 11.0), 0, BOSS_LOOPS - 1)
	else:
		_want = "music_%d" % clampi(roundi((tempo - 116.0) / 8.0), 0, NORMAL_LOOPS - 1)
	if _playing:
		_switch()


func start_music() -> void:
	_playing = true
	if _want.is_empty():
		_want = "music_0"
	_switch()


func stop_music() -> void:
	_playing = false
	if _fade != null:
		_fade.kill()
	_music.stop()


func set_paused(p: bool) -> void:
	_music.stream_paused = p


func _switch() -> void:
	var s := _loop(_want)
	if _music.stream == s and _music.playing:
		return
	if _fade != null:
		_fade.kill()
	if not _music.playing:
		_start(s)
		return
	_fade = create_tween()
	_fade.tween_property(_music, "volume_db", -40.0, 0.25)
	_fade.tween_callback(_start.bind(s))


func _start(s: AudioStreamWAV) -> void:
	_music.stream = s
	_music.volume_db = 0.0
	_music.play()
