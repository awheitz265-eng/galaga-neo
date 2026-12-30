class_name Game
extends RefCounted
## Kompletter Spielzustand samt Regeln, unabhängig von der Darstellung.

const W := C.W
const H := C.H

class PBullet:
	var x: float
	var y: float
	var vx: float
	var vy: float
	var r: float
	var pierce: int
	var small: bool
	var ang: float
	var dead := false
	var hit: Enemy = null

class EBullet:
	var x: float
	var y: float
	var vx: float
	var vy: float
	var r: float
	var kind: int
	var fuse := 0.0
	var t := 0.0
	var dead := false

class PowerUp:
	var x: float
	var y: float
	var type: int
	var t := 0.0
	var dead := false

class Toast:
	var x: float
	var y: float
	var text: String
	var col: Color
	var size: float
	var t := 0.0

const DROPS := [[C.PU.WEAPON, 40.0], [C.PU.SHIELD, 22.0], [C.PU.DRONE, 18.0], [C.PU.BOMB, 16.0]]
const WEAPON_CD := [0.0, 0.17, 0.155, 0.14, 0.13, 0.12]
# je Waffenstufe: x-Versatz, Winkel, x-Versatz, Winkel, ...
const PATTERNS := [
	[],
	[0.0, 0.0],
	[-6.0, 0.0, 6.0, 0.0],
	[-6.0, 0.0, 6.0, 0.0, -11.0, -0.13, 11.0, 0.13],
	[0.0, 0.0, -9.0, 0.0, 9.0, 0.0, -12.0, -0.14, 12.0, 0.14],
	[0.0, 0.0, -9.0, 0.0, 9.0, 0.0, -12.0, -0.12, 12.0, 0.12, -15.0, -0.27, 15.0, 0.27],
]

var ev: Events
var formation := Formation.new()
var tactics: Tactics
var director: Director
var start_wave := 1
var god := false
var bot := false

# Eingaben, die zwischen den Frames gehalten werden
var key_x := 0.0
var key_y := 0.0
var fire_held := false
var steer_active := false
var steer_x := 0.0
var steer_y := 0.0
var _steering := false
var _pressed := {}
# je Frame aufbereitet
var in_ax := 0.0
var in_ay := 0.0
var in_fire := false
var in_dash := false
var in_bomb := false

var state: int = C.GS.TITLE
var clearing := false
var t := 0.0
var score := 0
var hi := 0
var lives := 3
var wave := 0
var player: Player
var enemies: Array = []
var p_bullets: Array = []
var e_bullets: Array = []
var hazards: Array = []
var powerups: Array = []
var popups: Array = []
var groups: Array = []
var pending := 0
var wave_total := 1
var wave_t := 0.0
var wave_deaths := 0
var boss: Boss = null
var shake := 0.0
var flash := 0.0
var warp := 0.0
var d := Difficulty.new(1)
var banner_title := ""
var banner_sub := ""
var banner_t := 0.0
var banner_dur := 0.0
var ticker := ""
var ticker_t := 0.0
var chain := 0
var chain_t := 0.0
var od := 0.0
var od_t := 0.0
var next_life := 30000
var respawn_t := 0.0
var clear_t := 0.0
var over_t := 0.0
var shots := 0
var hits := 0
var kills := 0
var _shots0 := 0
var _hits0 := 0
var new_hi := false
var won := false           # alle 50 Level geschafft
var buzz_cd := 0.0
var autofire := false


func _init(events: Events = null, hi_score := 0) -> void:
	ev = events if events != null else Events.new()
	hi = hi_score
	tactics = Tactics.new(self)
	director = Director.new(self)
	player = Player.new(self)

# --- Eingabe -----------------------------------------------------------------

func press(b: int) -> void:
	_pressed[b] = true


func begin_steer() -> void:
	_steering = true


func end_steer() -> void:
	_steering = false
	steer_active = false


## Relative Fingerbewegung in logischen Einheiten.
func steer(dx: float, dy: float) -> void:
	if not _steering or state != C.GS.PLAY or not player.alive:
		return
	if not steer_active:
		steer_active = true
		steer_x = player.x
		steer_y = player.y
	steer_x = clampf(steer_x + dx, 22.0, W - 22.0)
	steer_y = clampf(steer_y + dy, H - 240.0, H - 48.0)


func pause() -> void:
	if state == C.GS.PLAY:
		state = C.GS.PAUSED


func frame(dt_in: float) -> void:
	var dt := minf(0.05, dt_in)
	in_ax = key_x
	in_ay = key_y
	in_fire = fire_held or _steering or autofire
	in_dash = _pressed.has(C.Btn.DASH)
	in_bomb = _pressed.has(C.Btn.BOMB)
	if bot and state == C.GS.PLAY:
		_bot_input()
	var n := maxi(1, ceili(dt / 0.0125))
	for i in n:
		_update(dt / n)
		if i == 0:
			in_dash = false
			in_bomb = false
			_pressed.clear()


## Einfacher Autopilot, nur für automatisierte Tests.
func _bot_input() -> void:
	var p := player
	var target := W / 2
	if boss != null:
		target = boss.x
	else:
		var best := INF
		var any_diver := false
		for e: Enemy in enemies:
			var diver := e.state != C.ES.FORM and e.y > 0.0 and e.y < p.y
			if any_diver and not diver:
				continue
			if diver and not any_diver:
				any_diver = true
				best = INF
			if absf(e.x - p.x) < best:
				best = absf(e.x - p.x)
				target = e.x
	var dodge := 0
	for b: EBullet in e_bullets:
		if b.y < p.y and b.y > p.y - 140.0 and absf(b.x - p.x) < 26.0:
			dodge += 1 if b.x < p.x else -1
	if dodge != 0:
		in_ax = 1.0 if dodge > 0 else -1.0
	elif target < p.x - 8.0:
		in_ax = -1.0
	elif target > p.x + 8.0:
		in_ax = 1.0
	else:
		in_ax = 0.0
	in_ay = 1.0 if p.y < H - 80.0 else 0.0
	in_fire = true

# --- Ablauf ------------------------------------------------------------------

func new_game() -> void:
	score = 0
	lives = 3
	next_life = 30000
	new_hi = false
	won = false
	shots = 0
	hits = 0
	kills = 0
	player = Player.new(self)
	enemies.clear()
	p_bullets.clear()
	e_bullets.clear()
	hazards.clear()
	powerups.clear()
	popups.clear()
	chain = 0
	chain_t = 0.0
	od = 0.0
	od_t = 0.0
	boss = null
	warp = 0.0
	over_t = 0.0
	steer_active = false
	state = C.GS.PLAY
	_begin_wave(start_wave)
	ev.start_music()


func _intro(n: int) -> String:
	if C.is_boss_level(n):
		return "WARNUNG: %s IM ANFLUG" % C.BOSSES[clampi(n / C.BOSS_EVERY - 1, 0, C.BOSSES.size() - 1)].name
	if n == 2: return "NEU: LIBELLE – Zickzack-Sturzflug"
	if n == 4: return "NEU: KÄFER – gepanzert, Fächerfeuer"
	if n == 5: return "NEU: MANTIS – Vorsicht Fangkegel!"
	if n == 7: return "NEU: HUMMEL – Splitterminen"
	if n == 8: return "Gegner weichen jetzt aus"
	if n == 9: return "NEU: MOSKITO – Stechstrahl"
	if n % C.BOSS_EVERY == 1: return "ZONE %d: %s" % [C.zone_of(n) + 1, C.ZONES[C.zone_of(n)].name]
	if n == 21: return "Panzer werden dicker"
	if n % C.BOSS_EVERY == C.BOSS_EVERY - 1: return "Nächstes Level: die Königin"
	return "Bereit machen"


func _begin_wave(n: int) -> void:
	wave = n
	d = Difficulty.new(n)
	wave_t = 0.0
	wave_deaths = 0
	clearing = false
	_shots0 = shots
	_hits0 = hits
	hazards.clear()
	groups.clear()
	pending = 0
	director.reset()
	var is_boss := C.is_boss_level(n)
	if is_boss:
		boss = Boss.new(self, n / C.BOSS_EVERY)
		formation.reset(10)
		wave_total = 1
		ev.play(C.Snd.WARN)
	else:
		boss = null
		groups = Waves.build(self, n)
		for gr: Waves.Group in groups:
			pending += gr.list.size()
		wave_total = pending
	set_banner("LEVEL %d" % n, _intro(n), 3.0 if is_boss or n % C.BOSS_EVERY == 1 else 2.6)
	ev.set_wave(n, is_boss)


func set_banner(title: String, sub: String, dur: float) -> void:
	banner_title = title
	banner_sub = sub
	banner_t = 0.0
	banner_dur = dur


func tick(text: String, time: float) -> void:
	ticker = text
	ticker_t = time


func popup(x: float, y: float, text: String, col := C.WHITE, size := 13.0) -> void:
	var p := Toast.new()
	p.x = x
	p.y = y
	p.text = text
	p.col = col
	p.size = size
	popups.append(p)


func add_score(v: int) -> void:
	score += v
	if score >= next_life:
		lives += 1
		next_life += 50000 if next_life < 50000 else 80000
		popup(player.x, player.y - 40.0, "EXTRA-LEBEN!", C.CYAN, 18.0)
		ev.play(C.Snd.EXTRA_LIFE)


func has_hazard(kind: int) -> bool:
	for h: Hazard in hazards:
		if h.kind == kind:
			return true
	return false

# --- Geschosse ---------------------------------------------------------------

func add_e_bullet(x: float, y: float, vx: float, vy: float, kind: int = C.BK.ORB) -> void:
	if e_bullets.size() > 420:
		return
	var b := EBullet.new()
	b.x = x
	b.y = y
	b.vx = vx
	b.vy = vy
	b.r = 4.5 if kind == C.BK.RING else 4.0
	b.kind = kind
	e_bullets.append(b)


func ring_shot(x: float, y: float, n: int, sp: float) -> void:
	var off := randf() * TAU
	for i in n:
		var a := off + i / float(n) * TAU
		add_e_bullet(x, y, cos(a) * sp, sin(a) * sp, C.BK.RING)


func enemy_shoot(x: float, y: float, n := 1, spread := 0.2, spd_mul := 1.0) -> void:
	var p := player
	var sp := d.bullet_speed * spd_mul
	var px := p.x + p.vx * (Vector2(p.x - x, p.y - y).length() / sp) * d.lead  # Vorhalt
	var base := atan2(p.y - y, px - x)
	for i in n:
		var a := base + (i - (n - 1) / 2.0) * spread
		add_e_bullet(x, y, cos(a) * sp, sin(a) * sp)
	ev.play(C.Snd.ENEMY_SHOOT)


func drop_mine(e: Enemy) -> void:
	var b := EBullet.new()
	b.x = e.x
	b.y = e.y + 10.0
	b.vx = e.spd * cos(e.heading) * 0.15
	b.vy = 70.0
	b.r = 7.0
	b.kind = C.BK.MINE
	b.fuse = randf_range(1.4, 1.9)
	e_bullets.append(b)


func _burst_mine(m: EBullet) -> void:
	ring_shot(m.x, m.y, 8 + mini(4, wave / 9), 165.0)
	ev.ring(m.x, m.y, C.PLASMA, 34.0, 0.3)
	ev.spark(m.x, m.y, C.PLASMA, 6)


func _add_p_bullet(x: float, y: float, a: float, small := false) -> void:
	var b := PBullet.new()
	b.x = x
	b.y = y
	b.vx = sin(a) * 920.0
	b.vy = -cos(a) * 920.0
	b.r = 3.0 if small else 4.0
	b.pierce = 1 if od_t > 0.0 else 0
	b.small = small
	b.ang = a
	p_bullets.append(b)
	shots += 1


func _player_fire() -> void:
	var p := player
	if not p.alive or p.jam > 0.0:
		return
	var over := od_t > 0.0
	if p.fire_cd <= 0.0:
		p.fire_cd = WEAPON_CD[p.weapon] * (0.55 if over else 1.0)
		var pat: Array = PATTERNS[p.weapon]
		for i in range(0, pat.size(), 2):
			_add_p_bullet(p.x + pat[i], p.y - 16.0, pat[i + 1])
		ev.play(C.Snd.SHOOT)
	if p.drones > 0 and p.drone_cd <= 0.0:
		p.drone_cd = 0.3 * (0.6 if over else 1.0)
		for i in p.drones:
			_add_p_bullet(p.drone_x[i], p.drone_y[i] - 8.0, 0.0, true)


func _drop_enemy_acts() -> void:
	for h: Hazard in hazards:
		if h.owner != null:
			h.owner.end_act()


func _use_bomb() -> void:
	var p := player
	if not p.alive or p.bombs <= 0:
		return
	p.bombs -= 1
	ev.play(C.Snd.BOMB)
	ev.haptic(C.Haptic.HEAVY)
	flash = 0.35
	shake = maxf(shake, 12.0)
	ev.ring(p.x, p.y, C.CYAN, 700.0, 0.7)
	ev.ring(p.x, p.y, C.WHITE, 450.0, 0.5)
	for b: EBullet in e_bullets:
		ev.spark(b.x, b.y, C.CYAN, 2)
	e_bullets.clear()
	_drop_enemy_acts()
	for e: Enemy in enemies:
		if not e.dead and e.y > -10.0 and e.y < H:
			_damage_enemy(e, 3)
	if boss != null and boss.vulnerable():
		for tu: Boss.Turret in boss.turrets:
			if tu.hp > 0.0:
				_damage_turret(boss, tu, tu.max_hp * 0.4)
		_damage_boss(boss, boss.max_hp * 0.06)
	p.inv = maxf(p.inv, 0.6)


func _hit_player() -> void:
	var p := player
	if not p.alive or p.invulnerable() or god:
		return
	if p.shield:
		p.shield = false
		p.inv = 1.2
		ev.ring(p.x, p.y, C.CYAN, 70.0, 0.4)
		ev.spark(p.x, p.y, C.CYAN, 14)
		ev.play(C.Snd.ARMOR)
		ev.haptic(C.Haptic.CLICK)
		popup(p.x, p.y - 30.0, "SCHILD WEG", C.CYAN)
		return
	p.alive = false
	lives -= 1
	wave_deaths += 1
	ev.explode(p.x, p.y, C.ORANGE, true)
	ev.explode(p.x, p.y, C.CYAN, false)
	ev.play(C.Snd.PLAYER_DIE)
	ev.haptic(C.Haptic.HEAVY)
	shake = 16.0
	flash = 0.15
	p.drones = 0
	p.weapon = maxi(1, p.weapon - 1)
	od_t = 0.0
	od = 0.0
	chain = 0
	respawn_t = 2.0
	if lives <= 0:
		over_t = 2.6


func _damage_enemy(e: Enemy, dmg: int) -> void:
	if e.dead:
		return
	e.hp -= dmg
	e.flash = 0.08
	if e.hp <= 0:
		_kill_enemy(e)
	else:
		ev.play(C.Snd.ARMOR)
		ev.spark(e.x, e.y, e.def.col, 4)


func multiplier() -> int:
	return mini(8, 1 + chain / 5)


func _kill_enemy(e: Enemy) -> void:
	e.dead = true
	e.end_act()
	var diving := e.state != C.ES.FORM and e.state != C.ES.ENTER and e.state != C.ES.SETTLE
	var base: int = e.def.dive if diving else e.def.score
	if e.elite:
		base = roundi(base * 1.5)
	chain += 1
	chain_t = 2.2
	var mult := multiplier()
	var pts := base * mult
	if e.type == C.ET.COMMANDER and diving:
		var escorts := 0
		for o: Enemy in enemies:
			if o.leader == e and o.state == C.ES.ESCORT:
				escorts += 1
		if escorts > 0:
			pts += 400 * escorts
			popup(e.x, e.y - 22.0, "ESKORTE GESPRENGT", C.ORANGE, 12.0)
	add_score(pts)
	popup(e.x, e.y, str(pts), C.ORANGE if mult > 1 else C.WHITE, 14.0 if mult > 1 else 12.0)
	ev.explode(e.x, e.y, e.def.col, e.type == C.ET.WARDEN or e.type == C.ET.COMMANDER)
	ev.play(C.Snd.EXPLODE)
	shake = maxf(shake, 2.5)
	kills += 1
	if od_t <= 0.0:
		od = minf(1.0, od + (0.06 if diving else 0.035))
		if od >= 1.0:
			od_t = 7.0
			ev.play(C.Snd.OVERDRIVE)
			ev.haptic(C.Haptic.CLICK)
			tick("OVERDRIVE!", 1.5)
			ev.ring(player.x, player.y, C.ORANGE, 120.0, 0.5)
	if not e.loot.is_empty():  # Beute zurückholen
		for l: int in e.loot:
			_add_powerup(e.x + randf_range(-20.0, 20.0), e.y, l)
		var bonus := 1000 * e.loot.size()
		add_score(bonus)
		popup(e.x, e.y - 24.0, "ZURÜCKGEHOLT! +%d" % bonus, C.CYAN, 14.0)
		ev.play(C.Snd.REGAIN)
	elif not e.no_slot:
		var chance := (0.22 if e.elite else 0.04) + (0.02 if diving else 0.0) + (0.12 if e.type == C.ET.WARDEN else 0.0)
		if randf() < chance:
			_add_powerup(e.x, e.y, C.weighted_pick(DROPS))


func _add_powerup(x: float, y: float, type: int) -> void:
	var u := PowerUp.new()
	u.x = x
	u.y = y
	u.type = type
	powerups.append(u)


func _damage_turret(b: Boss, tu: Boss.Turret, dmg: float) -> void:
	tu.hp -= dmg
	tu.flash = 0.08
	if tu.hp > 0.0:
		return
	ev.explode(b.x + tu.dx, b.y + tu.dy, C.VIOLET, true)
	ev.play(C.Snd.EXPLODE_BIG)
	add_score(1500)
	popup(b.x + tu.dx, b.y + tu.dy, "1500", C.ORANGE, 15.0)
	shake = 8.0
	if b.turrets_alive() == 0:
		tick("WÄCHTER GEFALLEN – HERZ OHNE SCHILD", 1.8)


func _damage_boss(b: Boss, dmg: float) -> void:
	if b.dying > 0.0 or b.dead:
		return
	b.hp -= dmg * 0.5 if b.turrets_alive() > 0 else dmg
	b.flash = 0.06
	if b.hp > 0.0:
		return
	b.hp = 0.0
	b.dying = 2.2
	for h: Hazard in hazards:
		h.dead = true
	var pts := 5000 * b.level
	add_score(pts)
	popup(b.x, b.y - 60.0, "KÖNIGIN BESIEGT +%d" % pts, C.ORANGE, 18.0)
	ev.play(C.Snd.SCREECH)
	for e: Enemy in enemies:
		if not e.dead:
			e.dead = true
			ev.explode(e.x, e.y, C.ETYPES[e.type].col, false)
	e_bullets.clear()
	_add_powerup(b.x - 30.0, b.y, C.PU.WEAPON)
	_add_powerup(b.x + 30.0, b.y, [C.PU.SHIELD, C.PU.DRONE, C.PU.BOMB].pick_random())


func _collect(u: PowerUp) -> void:
	var p := player
	var used := true
	match u.type:
		C.PU.WEAPON:
			if p.weapon < 5: p.weapon += 1
			else: used = false
		C.PU.SHIELD:
			p.shield = true
		C.PU.DRONE:
			if p.drones < 2: p.drones += 1
			else: used = false
		C.PU.BOMB:
			if p.bombs < 3: p.bombs += 1
			else: used = false
	if not used:
		add_score(2500)
	var def: Dictionary = C.PUPS[u.type]
	popup(p.x, p.y - 34.0, def.title if used else "+2500", def.col, 14.0)
	ev.ring(p.x, p.y, def.col, 50.0, 0.35)
	ev.play(C.Snd.POWERUP)
	ev.haptic(C.Haptic.TICK)

# --- Gefahrenzonen -----------------------------------------------------------

func _update_hazards(dt: float) -> void:
	var p := player
	for h: Hazard in hazards:
		if h.dead:
			continue
		h.t += dt
		match h.kind:
			C.HK.BEAM:
				var o := h.owner
				if o.dead:
					h.dead = true
					continue
				h.x = o.x
				h.y = o.y + 14.0
				h.placed = true
				if h.t >= h.charge and not h.fired:
					h.fired = true
					ev.play(C.Snd.BEAM)
					shake = maxf(shake, 4.0)
				if h.fired and h.t < h.dur - 0.05 and p.alive and p.y > h.y and absf(p.x - h.x) < 10.0 + p.r:
					_hit_player()
				if h.t >= h.dur:
					h.dead = true
			C.HK.TETHER:
				var o := h.owner
				if o.dead:
					h.dead = true
					continue
				h.x = o.x
				h.y = o.y + 12.0
				h.placed = true
				if h.t > 0.45 and not h.done and p.alive and not p.invulnerable() and p.y > h.y \
						and absf(p.x - h.x) < 10.0 + (p.y - h.y) * 0.17:
					h.exposure += dt
					p.x = lerpf(p.x, h.x, minf(1.0, dt * 1.2))  # leichter Sog
					if h.exposure > 0.42:
						_steal(h, o)
				if h.t >= h.dur:
					h.dead = true
			C.HK.SWEEP:
				var b := boss
				if b == null or b.dead or b.dying > 0.0:
					h.dead = true
					continue
				h.x = b.x
				h.y = b.y + 10.0
				h.placed = true
				var k := clampf((h.t - h.charge) / h.dur, 0.0, 1.0)
				h.a = lerpf(h.a0, h.a1, k * k * (3.0 - 2.0 * k))
				if h.t >= h.charge and not h.fired:
					h.fired = true
					ev.play(C.Snd.BEAM)
				if h.fired and p.alive:
					var dx := p.x - h.x
					var dy := p.y - h.y
					var along := dx * cos(h.a) + dy * sin(h.a)
					if along > 0.0 and absf(-dx * sin(h.a) + dy * cos(h.a)) < 9.0 + p.r:
						_hit_player()
				if h.t >= h.charge + h.dur:
					h.dead = true
	hazards = hazards.filter(func(h: Hazard) -> bool: return not h.dead)


func _steal(h: Hazard, o: Enemy) -> void:
	var p := player
	h.done = true
	h.t = maxf(h.t, h.dur - 0.25)
	var what: String
	if p.weapon > 1:
		p.weapon -= 1
		o.loot.append(C.PU.WEAPON)
		what = "WAFFE GESTOHLEN!"
	elif p.drones > 0:
		p.drones -= 1
		o.loot.append(C.PU.DRONE)
		what = "DROHNE GESTOHLEN!"
	elif p.shield:
		p.shield = false
		o.loot.append(C.PU.SHIELD)
		what = "SCHILD GESTOHLEN!"
	else:
		p.jam = 2.2
		what = "WAFFEN GESTÖRT!"
	popup(p.x, p.y - 36.0, what, C.ORANGE, 15.0)
	ev.play(C.Snd.STEAL)
	ev.haptic(C.Haptic.CLICK)
	ev.spark(p.x, p.y, C.ORANGE, 14)
	if not o.loot.is_empty():
		tick("WARDEN ABSCHIESSEN = BEUTE ZURÜCK", 2.2)

# --- Update ------------------------------------------------------------------

func _update(dt: float) -> void:
	if state == C.GS.PAUSED:  # eingefroren
		if _pressed.has(C.Btn.TAP) or _pressed.has(C.Btn.PAUSE):
			state = C.GS.PLAY
		return
	t += dt
	shake = maxf(0.0, shake - dt * 30.0)
	flash = maxf(0.0, flash - dt)
	for pp: Toast in popups:
		pp.t += dt
	if not popups.is_empty() and popups[0].t >= 1.1:
		popups = popups.filter(func(q: Toast) -> bool: return q.t < 1.1)
	if ticker_t > 0.0:
		ticker_t -= dt
	if banner_t < banner_dur:
		banner_t += dt

	if state == C.GS.TITLE:
		if _pressed.has(C.Btn.TAP):
			ev.play(C.Snd.SELECT)
			new_game()
		return
	if state == C.GS.OVER:
		over_t += dt
		if over_t > 1.2 and _pressed.has(C.Btn.TAP):
			ev.play(C.Snd.SELECT)
			new_game()
		return
	if _pressed.has(C.Btn.PAUSE):
		state = C.GS.PAUSED
		return
	if _pressed.has(C.Btn.AUTOFIRE):
		autofire = not autofire
		tick("AUTOFEUER AN" if autofire else "AUTOFEUER AUS", 1.0)
	wave_t += dt
	buzz_cd -= dt
	var p := player

	if p.alive:
		p.update(dt)
		if in_fire:
			_player_fire()
		if in_bomb:
			_use_bomb()
	else:
		respawn_t -= dt
		if lives <= 0:
			over_t -= dt
			if over_t <= 0.0:
				_game_over()
				return
		elif respawn_t <= 0.0:
			p.reset()
			steer_active = false
			e_bullets.clear()
			_drop_enemy_acts()
	if od_t > 0.0:
		od_t -= dt
		od = maxf(0.0, od_t / 7.0)
	if chain_t > 0.0:
		chain_t -= dt
		if chain_t <= 0.0:
			chain = 0

	# Gruppen einfliegen lassen
	if not groups.is_empty():
		var open := false
		for gr: Waves.Group in groups:
			while gr.idx < gr.list.size() and wave_t >= gr.next_t:
				var e: Enemy = gr.list[gr.idx]
				e.set_path(Waves.entry_path(gr.path, gr.mirror, Vector2(formation.sx(e.col), formation.sy(e.row))))
				if randf() < d.entry_fire:
					e.entry_shot_at = randf_range(0.25, 0.6)
				enemies.append(e)
				gr.idx += 1
				gr.next_t += 0.12
				pending -= 1
			if gr.idx < gr.list.size():
				open = true
		if not open:
			groups.clear()

	var assembled := pending == 0
	if assembled:
		for e: Enemy in enemies:
			if e.state == C.ES.ENTER or e.state == C.ES.SETTLE:
				assembled = false
				break
	formation.update(dt, assembled)
	if not clearing:
		director.update(dt)
	# Index statt Iterator: der Boss hängt während der Schleife Begleiter an
	var i := 0
	while i < enemies.size():
		enemies[i].update(dt)
		i += 1
	if boss != null:
		boss.update(dt)
	if d.dodge > 0.0:
		_dodge_shots()

	for b: PBullet in p_bullets:
		b.x += b.vx * dt
		b.y += b.vy * dt
	# Index statt Iterator: explodierende Minen hängen neue Geschosse an
	i = 0
	while i < e_bullets.size():
		var b: EBullet = e_bullets[i]
		i += 1
		b.t += dt
		b.x += b.vx * dt
		b.y += b.vy * dt
		if b.kind == C.BK.MINE:
			b.vx *= 1.0 - dt
			b.vy = lerpf(b.vy, 30.0, dt)
			if p.alive and C.d2(b.x, b.y, p.x, p.y) < 85.0 * 85.0:
				b.fuse = minf(b.fuse, b.t + 0.25)
			if b.t >= b.fuse:
				b.dead = true
				_burst_mine(b)

	_update_hazards(dt)
	_collisions()
	p_bullets = p_bullets.filter(func(b: PBullet) -> bool: return not (b.dead or b.y <= -30.0 or b.x <= -20.0 or b.x >= W + 20.0))
	e_bullets = e_bullets.filter(func(b: EBullet) -> bool:
		return not (b.dead or b.y >= H + 20.0 or b.y <= -40.0 or b.x <= -30.0 or b.x >= W + 30.0))

	if not powerups.is_empty():
		for u: PowerUp in powerups:
			u.t += dt
			u.y += 75.0 * dt
			u.x += sin(u.t * 2.5) * 30.0 * dt
			if p.alive and C.d2(u.x, u.y, p.x, p.y) < 26.0 * 26.0:
				u.dead = true
				_collect(u)
		powerups = powerups.filter(func(u: PowerUp) -> bool: return not (u.dead or u.y >= H + 30.0))
	enemies = enemies.filter(func(e: Enemy) -> bool: return not e.dead)

	if not clearing:
		if warp > 0.0:
			warp = maxf(0.0, warp - dt * 0.9)
		if (boss == null or boss.dead) and pending == 0 and enemies.is_empty() and lives > 0:
			_wave_cleared()
	else:
		clear_t -= dt
		warp = clampf((2.2 - clear_t) / 0.8, 0.0, 1.0) if clear_t < 2.2 else 0.0
		if clear_t <= 0.0:
			if wave >= C.LEVELS:
				_victory()
			else:
				_begin_wave(wave + 1)


func _dodge_shots() -> void:  # ab Level 8
	for e: Enemy in enemies:
		if e.dead or e.juke_cd > 0.0 or (e.state != C.ES.DIVE and e.state != C.ES.ESCORT):
			continue
		for b: PBullet in p_bullets:
			if b.y > e.y and b.y - e.y < 110.0 and absf(b.x - e.x) < 22.0:
				e.juke_cd = 0.55
				if randf() < d.dodge:
					e.juke_v = (1.0 if b.x < e.x else -1.0) * randf_range(230.0, 310.0)
				break


func _wave_cleared() -> void:
	clearing = true
	clear_t = 3.6
	var s := shots - _shots0
	var acc := float(hits - _hits0) / s if s > 0 else 0.0
	var bonus := roundi(acc * 20.0) * 100
	var sub := "TREFFERQUOTE %d%%  +%d" % [roundi(acc * 100.0), bonus]
	add_score(bonus)
	if wave_deaths == 0:
		add_score(2000)
		sub += "   UNVERSEHRT +2000"
	set_banner("DER SCHWARM IST BESIEGT" if wave >= C.LEVELS else ("KÖNIGIN BESIEGT" if boss != null else "LEVEL GESCHAFFT"), sub, 2.4)
	e_bullets.clear()
	ev.play(C.Snd.WAVE_CLEAR)


## Nach Level 50: Siegbildschirm (gleicher Zustand wie Spielende, aber «won»).
func _victory() -> void:
	won = true
	add_score(lives * 10000)
	_game_over()
	ev.play(C.Snd.VICTORY)


func _game_over() -> void:
	state = C.GS.OVER
	over_t = 0.0
	warp = 0.0
	if score > hi:
		hi = score
		new_hi = true
		ev.save_hi(hi)
	ev.stop_music()


func _collisions() -> void:
	var p := player
	for b: PBullet in p_bullets:
		if b.dead:
			continue
		for e: Enemy in enemies:
			if e.dead or e.y < -20.0 or b.hit == e:
				continue
			var rr := e.r + b.r
			if C.d2(b.x, b.y, e.x, e.y) < rr * rr:
				hits += 1
				_damage_enemy(e, 1)
				ev.spark(b.x, b.y, C.CYAN, 3)
				if b.pierce > 0:
					b.pierce -= 1
					b.hit = e
				else:
					b.dead = true
					break
		if b.dead:
			continue
		for m: EBullet in e_bullets:
			if m.kind != C.BK.MINE or m.dead or C.d2(b.x, b.y, m.x, m.y) >= (m.r + b.r) * (m.r + b.r):
				continue
			m.dead = true
			b.dead = true
			hits += 1
			add_score(30)
			ev.explode(m.x, m.y, C.PLASMA, false)
			ev.play(C.Snd.HIT)
			break
		if b.dead:
			continue
		var bo := boss
		if bo != null and bo.vulnerable():
			var part := bo.hit_test(b.x, b.y, b.r)
			if part == Boss.Part.NONE:
				continue
			b.dead = true
			if part == Boss.Part.HULL:
				ev.spark(b.x, b.y, C.GOLD, 2)
				continue
			hits += 1
			ev.play(C.Snd.HIT)
			ev.spark(b.x, b.y, C.SKYBLUE if (part == Boss.Part.CORE and bo.turrets_alive() > 0) else C.PLASMA, 3)
			if part == Boss.Part.CORE:
				_damage_boss(bo, 1.0)
			else:
				_damage_turret(bo, bo.turrets[0 if part == Boss.Part.TURRET_L else 1], 1.0)
	if not p.alive or god:
		return
	for b: EBullet in e_bullets:
		if b.dead or p.invulnerable() or C.d2(b.x, b.y, p.x, p.y) >= (b.r + p.r) * (b.r + p.r):
			continue
		b.dead = true
		_hit_player()
		if not p.alive:
			return
	for e: Enemy in enemies:  # Rammen
		if e.dead or e.state == C.ES.FORM or p.invulnerable():
			continue
		var rr := e.r * 0.75 + p.r + 4.0
		if C.d2(e.x, e.y, p.x, p.y) < rr * rr:
			_kill_enemy(e)
			_hit_player()
			if not p.alive:
				return
