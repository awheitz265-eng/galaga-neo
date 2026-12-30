extends Node
## Einstieg: verbindet Spiellogik, 3D-Szene, Anzeige, Ton und Eingabe.

const SENSITIVITY := 1.4       # Fingerweg zu Schiffsweg
const SAVE := "user://novaswarm.cfg"

## Leitet Ereignisse der Spiellogik an Ton, Effekte, Vibration und Speicher weiter.
class ViewEvents:
	extends Events
	var m: Node
	func play(snd: int) -> void: m.sound.play(snd)
	func start_music() -> void: m.sound.start_music()
	func stop_music() -> void: m.sound.stop_music()
	func set_wave(wave: int, boss: bool) -> void: m.sound.set_wave(wave, boss)
	func explode(x: float, y: float, col: Color, big: bool) -> void: m.world.explode(x, y, col, big)
	func spark(x: float, y: float, col: Color, n: int) -> void: m.world.spark(x, y, col, n)
	func ring(x: float, y: float, col: Color, r: float, life: float) -> void: m.world.ring(x, y, col, r, life)
	func haptic(kind: int) -> void: Input.vibrate_handheld([12, 28, 70][kind])
	func save_hi(v: int) -> void: m.save(v)

var game: Game
var world: World
var hud: Hud
var sound: Sound
var layout: ScreenLayout
var _cfg := ConfigFile.new()
var _steer_id := -1
var _last_tap := 0
var _held := {}
var _dp_override := 0.0
var _shot := {}
var _state := -1


func _ready() -> void:
	_cfg.load(SAVE)
	var ev := ViewEvents.new()
	ev.m = self
	game = Game.new(ev, int(_cfg.get_value("game", "hi", 0)))
	world = World.new()
	add_child(world)
	sound = Sound.new()
	add_child(sound)
	sound.set_muted(bool(_cfg.get_value("game", "muted", false)))
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.g = game
	hud.world = world
	hud.muted = sound.muted
	layer.add_child(hud)
	for a: String in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_shot[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_dp_override = float(_shot.get("dp", "0"))
	get_viewport().size_changed.connect(_relayout.bind(true))
	_relayout(false)
	if _shot.has("shot"):
		_run_shot()


func save(hi: int) -> void:
	_cfg.set_value("game", "hi", hi)
	_cfg.set_value("game", "muted", sound.muted)
	_cfg.save(SAVE)

# --- Layout (auch beim Auf- und Zuklappen) -----------------------------------

func _relayout(pause: bool) -> void:
	var vp := Vector2(get_viewport().size)
	if vp.x < 8.0 or vp.y < 8.0:
		return
	var dp := _dp_override if _dp_override > 0.0 else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	var safe := Rect2(Vector2.ZERO, vp)
	if OS.has_feature("mobile"):
		var area := Rect2(DisplayServer.get_display_safe_area()).intersection(safe)
		if area.size.x > vp.x * 0.5 and area.size.y > vp.y * 0.5:
			safe = area
	layout = ScreenLayout.new(vp.x, vp.y, dp, safe)
	print("Layout %dx%d dp=%.2f %s" % [vp.x, vp.y, dp, "SIDE" if layout.mode == ScreenLayout.Mode.SIDE else "TALL"])
	world.fit(vp, layout.field())
	hud.layout = layout
	if pause:
		_reset_input()
		game.pause()


func _process(delta: float) -> void:
	game.frame(delta)
	if game.state != _state:
		_state = game.state
		print("Zustand ", ["TITEL", "SPIEL", "PAUSE", "ENDE"][_state])
		if _state == C.GS.TITLE:
			sound.title_music()
	world.sync(game, 0.0 if game.state == C.GS.PAUSED else minf(delta, 0.05))
	sound.set_paused(game.state == C.GS.PAUSED)
	hud.queue_redraw()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if game != null and game.state == C.GS.PLAY:
				game.pause()
			else:
				get_tree().quit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			if game != null and not _shot.has("shot"):
				_reset_input()
				game.pause()

# --- Eingabe -----------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		hud.touch_ui = true
		if e.pressed:
			_down(e.index, e.position)
		elif e.index == _steer_id:
			_end_steer()
	elif e is InputEventScreenDrag:
		if e.index == _steer_id:
			var k := SENSITIVITY / layout.scale
			game.steer(e.relative.x * k, e.relative.y * k)
	elif e is InputEventKey:
		if not e.echo:
			_key(e.physical_keycode, e.pressed)
	elif e is InputEventJoypadButton:
		_pad(e.button_index, e.pressed)
	elif e is InputEventJoypadMotion:
		if e.axis == JOY_AXIS_LEFT_X or e.axis == JOY_AXIS_LEFT_Y:
			var v: float = e.axis_value if absf(e.axis_value) > 0.18 else 0.0
			if e.axis == JOY_AXIS_LEFT_X:
				game.key_x = v
			else:
				game.key_y = v
			if v != 0.0:
				hud.touch_ui = false


func _down(id: int, at: Vector2) -> void:
	var ctl := layout.hit(at.x, at.y)
	var playing := game.state == C.GS.PLAY
	if ctl == ScreenLayout.Ctl.PAUSE:
		if playing:
			game.press(C.Btn.PAUSE)
		else:
			_toggle_mute()
	elif not playing:
		game.press(C.Btn.TAP)
	elif ctl == ScreenLayout.Ctl.DASH:
		game.press(C.Btn.DASH)
	elif ctl == ScreenLayout.Ctl.BOMB:
		game.press(C.Btn.BOMB)
	if ctl >= 0 or _steer_id >= 0:
		return
	_steer_id = id
	var now := Time.get_ticks_msec()
	var double := now - _last_tap < 260
	_last_tap = now
	game.begin_steer()
	if double and playing:
		game.press(C.Btn.DASH)


func _end_steer() -> void:
	if _steer_id < 0:
		return
	_steer_id = -1
	game.end_steer()


func _toggle_mute() -> void:
	sound.set_muted(not sound.muted)
	hud.muted = sound.muted
	save(game.hi)


func _press(btn: int, start_too := false) -> void:
	if game.state != C.GS.PLAY and (start_too or btn == C.Btn.PAUSE):
		game.press(C.Btn.TAP)
	elif btn >= 0:
		game.press(btn)


func _key(code: int, pressed: bool) -> void:
	const MOVE := [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE]
	if code in MOVE:
		if pressed:
			_held[code] = true
			hud.touch_ui = false
			if code == KEY_SPACE:
				_press(-1, true)
		else:
			_held.erase(code)
		_push_held()
		return
	if not pressed:
		return
	match code:
		KEY_SHIFT: _press(C.Btn.DASH)
		KEY_X: _press(C.Btn.BOMB)
		KEY_P, KEY_ESCAPE: _press(C.Btn.PAUSE)
		KEY_F: _press(C.Btn.AUTOFIRE)
		KEY_ENTER, KEY_KP_ENTER: _press(C.Btn.TAP)
		KEY_M: _toggle_mute()


func _pad(button: int, pressed: bool) -> void:
	const DIRS := {JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
		JOY_BUTTON_A: KEY_SPACE}
	if DIRS.has(button):
		_key(DIRS[button], pressed)
		return
	if not pressed:
		return
	hud.touch_ui = false
	match button:
		JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER: _press(C.Btn.DASH)
		JOY_BUTTON_B: _press(C.Btn.BOMB)
		JOY_BUTTON_START: _press(C.Btn.PAUSE)
		JOY_BUTTON_Y: _press(C.Btn.AUTOFIRE)


func _any(codes: Array) -> float:
	for c: int in codes:
		if _held.has(c):
			return 1.0
	return 0.0


func _push_held() -> void:
	game.key_x = _any([KEY_RIGHT, KEY_D]) - _any([KEY_LEFT, KEY_A])
	game.key_y = _any([KEY_DOWN, KEY_S]) - _any([KEY_UP, KEY_W])
	game.fire_held = _held.has(KEY_SPACE)


func _reset_input() -> void:
	_end_steer()
	_held.clear()
	_push_held()

## Stellt für ein Prüfbild gezielt Gefahren, Minen, Power-ups und Ausrüstung auf.
func _demo() -> void:
	var p := game.player
	p.shield = true
	p.drones = 2
	p.weapon = 5
	game.od_t = 5.0
	for i in 4:
		game._add_powerup(120.0 + i * 120.0, 420.0, i)
		game.add_e_bullet(90.0 + i * 140.0, 520.0, 0.0, 0.0, C.BK.MINE)
		game.e_bullets[-1].fuse = 9.0
	if game.boss != null:
		var sw := Hazard.new(C.HK.SWEEP, 2.2, 1.0, null, PI * 0.82, PI * 0.18)
		sw.t = 1.6
		game.hazards.append(sw)
		return
	var form := game.enemies.filter(func(e: Enemy) -> bool: return e.state == C.ES.FORM)
	if form.size() >= 3:
		var kinds := [[C.HK.BEAM, 1.6, 0.8, 1.0], [C.HK.BEAM, 1.6, 0.8, 0.5], [C.HK.TETHER, 2.0, 0.0, 1.0]]
		for i in 3:
			var h := Hazard.new(kinds[i][0], kinds[i][1], kinds[i][2], form[i * (form.size() - 1) / 2])
			h.t = kinds[i][3]
			game.hazards.append(h)

# --- Bildschirmfotos für automatisierte Prüfungen ----------------------------
# Bild:      godot --path . -- --shot=datei.png --scene=play --wave=3 --time=14 --dp=1.3
# Rauchtest: godot --headless --path . -- --shot=- --smoke --scene=play --time=240

func _run_shot() -> void:
	var scene: String = _shot.get("scene", "title")
	var secs := float(_shot.get("time", "6"))
	seed(int(_shot.get("seed", "3")))
	if scene != "title":
		game.start_wave = int(_shot.get("wave", "1"))
		game.bot = scene != "over"
		game.god = scene != "over"
		if scene == "win":
			secs = 900.0
		game.new_game()
		if scene == "over":
			game.lives = 1
		if scene == "win":   # Endkampf mit voller Bewaffnung, damit der Bot ihn zügig gewinnt
			game.player.weapon = 5
			game.player.drones = 2
		var step := 1.0 / 60.0
		var n := int(secs * 60.0)
		for i in n:
			game.frame(step)
			if n - i < 150 or _shot.has("smoke"):
				world.sync(game, step)
			if (scene == "over" or scene == "win") and game.state == C.GS.OVER and game.over_t > 1.5:
				break
		if scene == "pause":
			game.pause()
		if _shot.has("demo"):
			_demo()
			for i in 12:
				game.frame(step)
				world.sync(game, step)
			Engine.time_scale = 0.0   # Standbild
		if _shot.has("freeze"):
			game.state = C.GS.PAUSED
	hud.touch_ui = not _shot.has("keys")
	if _shot.has("zoom"):   # Nahaufnahme: --zoom=Faktor --look=x,y (Spielfeld-Koordinaten)
		var at: PackedStringArray = _shot.get("look", "300,400").split(",")
		world._cam_pos += World.pos(float(at[0]), float(at[1])) - World.pos(C.W / 2, C.H / 2)
		world.cam.fov = World.FOV / float(_shot["zoom"])
		hud.visible = false
	if _shot.has("smoke"):   # Rauchtest ohne Bild: läuft auch mit --headless
		print("SMOKE OK state=", game.state, " wave=", game.wave, " score=", game.score, " kills=", game.kills)
		get_tree().quit()
		return
	for i in int(_shot.get("frames", "6")):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shot["shot"])
	print("SHOT ", _shot["shot"], " ", img.get_size(), " state=", game.state, " wave=", game.wave, " score=", game.score)
	get_tree().quit()
