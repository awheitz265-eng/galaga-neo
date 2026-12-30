class_name Sound
extends Node
## Spielt die vorab gerenderten Klänge und Musikschleifen ab (siehe tools/build_audio.py).
## Zwei Busse («Musik», «Klang») laufen in den Master, dort schützt ein Limiter vor Übersteuern.

# Reihenfolge wie C.Snd
const FILES := ["shoot", "enemy_shoot", "hit", "armor", "explode", "explode_big", "player_die", "powerup", "steal", "regain",
	"bomb", "dash", "charge", "beam", "tether", "wave_clear", "extra_life", "warn", "overdrive", "select", "buzz", "screech", "victory"]
const MANY := ["shoot", "hit", "explode", "enemy_shoot", "buzz"]
const MUSIC_DB := -7.0

var muted := false
var _sfx: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _loops := {}
var _want := ""
var _playing := false
var _fade: Tween


func _ready() -> void:
	for bus: String in ["Musik", "Klang"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	lim.pre_gain_db = 2.0
	AudioServer.add_bus_effect(0, lim)
	for f: String in FILES:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/%s.wav" % f)
		p.max_polyphony = 5 if f in MANY else 2
		p.bus = "Klang"
		add_child(p)
		_sfx.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Musik"
	add_child(_music)


func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)


func play(snd: int) -> void:
	if not muted:
		_sfx[snd].play()


func _loop(name: String) -> AudioStreamOggVorbis:
	if not _loops.has(name):
		var s: AudioStreamOggVorbis = load("res://audio/%s.ogg" % name)
		s.loop = true
		_loops[name] = s
	return _loops[name]


## Jede Zone (zehn Level) hat ihr eigenes Stück; die Königinnen haben zwei eigene (ab der vierten das schnellere).
func set_wave(wave: int, boss: bool) -> void:
	if boss:
		_want = "boss_%d" % (1 if wave / C.BOSS_EVERY >= 4 else 0)
	else:
		_want = "zone_%d" % C.zone_of(wave)
	if _playing:
		_switch()


func start_music() -> void:
	_playing = true
	if _want.is_empty() or _want == "title":
		_want = "zone_0"
	_switch()


## Ruhigeres Stück für den Titelbildschirm.
func title_music() -> void:
	_playing = true
	_want = "title"
	_switch()


func stop_music() -> void:
	_playing = false
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_music, "volume_db", -50.0, 0.6)
	_fade.tween_callback(_music.stop)


func set_paused(p: bool) -> void:
	_music.stream_paused = p


func _switch() -> void:
	var s := _loop(_want)
	if _music.stream == s and _music.playing and (_fade == null or not _fade.is_running()):
		return
	if _fade != null:
		_fade.kill()
	if not _music.playing:
		_start(s)
		return
	_fade = create_tween()
	_fade.tween_property(_music, "volume_db", -40.0, 0.45)
	_fade.tween_callback(_start.bind(s))


func _start(s: AudioStream) -> void:
	_music.stream = s
	_music.volume_db = MUSIC_DB
	_music.play()
