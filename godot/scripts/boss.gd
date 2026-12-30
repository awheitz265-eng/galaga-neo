class_name Boss
extends RefCounted
## Boss: die Hornissenkönigin mit zwei Wächterwespen (alle zehn Level, fünf Stufen).

enum Part { NONE, CORE, HULL, TURRET_L, TURRET_R }

class Turret:
	var dx: float
	var dy: float
	var hp: float
	var max_hp: float
	var cd: float
	var flash := 0.0
	func _init(p_dx: float, p_dy: float, p_hp: float, p_cd: float) -> void:
		dx = p_dx
		dy = p_dy
		hp = p_hp
		max_hp = p_hp
		cd = p_cd

var g: Game
var level: int
var x := C.W / 2
var y := -160.0
var max_hp: float
var hp: float
var turrets: Array = []
var t := 0.0
var phase := 1
var entering := true
var dead := false
var dying := 0.0
var r := 40.0
var flash := 0.0
const TY := 150.0
var _spiral_a := 0.0
var _spiral_on := 0.0
var _spiral_t := 0.0
var _cd_aim := 2.2
var _cd_ring := 3.5
var _cd_sweep := 6.0
var _cd_spiral := 4.0
var _cd_summon := 5.0
var _sweep: Hazard = null


func _init(game: Game, p_level: int) -> void:
	g = game
	level = p_level
	max_hp = 180.0 + level * 140.0
	hp = max_hp
	var thp := 40.0 + level * 20.0
	turrets = [Turret.new(-84.0, 20.0, thp, 1.2), Turret.new(84.0, 20.0, thp, 1.8)]


func turrets_alive() -> int:
	var n := 0
	for tu: Turret in turrets:
		if tu.hp > 0.0:
			n += 1
	return n


func vulnerable() -> bool:
	return not entering and dying <= 0.0 and not dead


func update(dt: float) -> void:
	if dead:
		return
	t += dt
	flash = maxf(0.0, flash - dt)
	for tu: Turret in turrets:
		tu.flash = maxf(0.0, tu.flash - dt)
		if tu.hp <= 0.0 and randf() < dt * 9.0:
			g.ev.spark(x + tu.dx, y + tu.dy, C.HONEY, 1)
	if dying > 0.0:
		dying -= dt
		if randf() < dt * 14.0:
			var big := randf() < 0.3
			g.ev.explode(x + randf_range(-110.0, 110.0), y + randf_range(-40.0, 45.0), [C.HONEY, C.PLASMA, C.VENOM].pick_random(), big)
			g.ev.play(C.Snd.EXPLODE_BIG if big else C.Snd.EXPLODE)
			g.shake = maxf(g.shake, 6.0)
		if dying <= 0.0:
			dead = true
			g.ev.explode(x, y, C.HONEY, true)
			g.ev.explode(x - 60.0, y + 10.0, C.PLASMA, true)
			g.ev.explode(x + 60.0, y + 10.0, C.PLASMA, true)
			g.ev.ring(x, y, C.WHITE, 260.0, 0.8)
			g.shake = 18.0
			g.ev.play(C.Snd.EXPLODE_BIG)
			g.ev.haptic(C.Haptic.HEAVY)
		return
	if entering:
		y = lerpf(y, TY, minf(1.0, dt * 1.2))
		if absf(y - TY) < 3.0:
			entering = false
		return
	var frac := hp / max_hp
	var np := 3 if frac < 0.3 else (2 if frac < 0.62 or turrets_alive() == 0 else 1)
	if np != phase:
		phase = np
		g.tick("KÖNIGIN: PHASE 2" if np == 2 else "KÖNIGIN: RASEREI", 2.0)
		g.ev.play(C.Snd.SCREECH)
		g.ev.ring(x, y, C.HONEY, 160.0, 0.6)
		g.ev.play(C.Snd.WARN)
	x = C.W / 2 + sin(t * (0.4 + phase * 0.08)) * (130.0 if phase == 1 else 165.0)
	y = TY + sin(t * 0.9) * 14.0
	var d := g.d
	_cd_aim -= dt
	_cd_ring -= dt
	_cd_sweep -= dt
	_cd_spiral -= dt
	_cd_summon -= dt

	for tu: Turret in turrets:
		if tu.hp <= 0.0:
			continue
		tu.cd -= dt
		if tu.cd <= 0.0:
			tu.cd = (1.3 if phase == 1 else 1.0) / d.fire_mul + randf_range(0.0, 0.4)
			g.enemy_shoot(x + tu.dx, y + tu.dy + 14.0, 1 if phase == 1 else 2, 0.25, 0.9)
	if _cd_aim <= 0.0:  # gezielter Fächer
		_cd_aim = (1.3 if phase == 3 else 1.7) / sqrt(d.fire_mul)
		g.enemy_shoot(x, y + 30.0, 5 if phase == 1 else 7, 0.17, 1.0)
	if phase >= 2 and _cd_ring <= 0.0:
		_cd_ring = 2.6 if phase == 3 else 2.2
		g.ring_shot(x, y + 10.0, 14 + level * 2, 170.0)
		g.ev.play(C.Snd.ENEMY_SHOOT)
	if _sweep != null and _sweep.dead:
		_sweep = null
	if phase >= 2 and _cd_sweep <= 0.0 and _sweep == null:
		_cd_sweep = 7.5
		var ltr := randf() < 0.5
		_sweep = Hazard.new(C.HK.SWEEP, 2.2, 1.0, null, PI * (0.82 if ltr else 0.18), PI * (0.18 if ltr else 0.82))
		g.hazards.append(_sweep)
		g.ev.play(C.Snd.CHARGE)
	if phase == 3:
		if _cd_spiral <= 0.0:
			_spiral_on = 2.6
			_cd_spiral = 5.0
		if _spiral_on > 0.0:
			_spiral_on -= dt
			_spiral_t -= dt
			if _spiral_t <= 0.0:
				_spiral_t = 0.075
				_spiral_a += 0.42
				for k in 2:
					var a := _spiral_a + k * PI
					g.add_e_bullet(x, y + 6.0, cos(a) * 150.0, sin(a) * 150.0, C.BK.RING)
	if _cd_summon <= 0.0:
		_cd_summon = 7.0 if phase == 1 else 5.5
		var n := (4 if phase == 3 else 3) + (1 if level >= 4 else 0)
		for i in n:
			var e := Enemy.new(g, C.ET.DART if (phase == 3 and i % 2 == 1) else C.ET.MITE, 0, 0)
			e.no_slot = true
			e.x = x + (i - (n - 1) / 2.0) * 50.0
			e.y = y + 30.0
			e.spd = 150.0
			g.tactics.start_dive(e, g.tactics.kamikaze(e) if phase == 3 else g.tactics.swoop(e), i * 0.25)
			g.enemies.append(e)


func hit_test(bx: float, by: float, br: float) -> int:
	for i in turrets.size():
		var tu: Turret = turrets[i]
		if tu.hp > 0.0 and C.d2(bx, by, x + tu.dx, y + tu.dy) < (16.0 + br) * (16.0 + br):
			return Part.TURRET_L if i == 0 else Part.TURRET_R
	if C.d2(bx, by, x, y + 4.0) < (r + br) * (r + br):
		return Part.CORE
	# Rumpf blockt Schüsse (ohne Schaden)
	if absf(bx - x) < 115.0 and by > y - 30.0 and by < y + 30.0:
		return Part.HULL
	return Part.NONE
