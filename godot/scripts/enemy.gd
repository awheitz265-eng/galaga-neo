class_name Enemy
extends RefCounted

var g: Game
var type: int
var def: Dictionary
var col: int
var row: int
var hp: int
var r: float
var x := -200.0
var y := -200.0
var heading := PI / 2
var spd := 0.0
var state: int = C.ES.ENTER
var flash := 0.0
var anim := 0.0
var fire_q: Array = []      # Einträge: [t, n, spread, spd]
var loot: Array = []
var elite := false
var juke_v := 0.0
var juke_cd := 0.0
var dead := false
var leader: Enemy = null
var esc := Vector2.ZERO
var no_slot := false
var delay := 0.0
var act: Hazard = null
var plan: Array = []
var step := -1
var arrived := false
var entry_shot_at := -1.0
var _mine_t := 0.0
var _st_t := 0.0
var _hold_t := 0.0
var _tgt := Vector2.ZERO
var _path := PackedVector2Array()
var _cum := PackedFloat32Array()
var _pd := 0.0
var _pi := 0


func _init(game: Game, p_type: int, p_col: int, p_row: int) -> void:
	g = game
	type = p_type
	def = C.ETYPES[p_type]
	col = p_col
	row = p_row
	hp = def.hp
	r = def.r
	anim = randf() * 10.0


func make_elite() -> void:
	elite = true
	hp += 1


func slot_x() -> float:
	return g.formation.sx(col)


func slot_y() -> float:
	return g.formation.sy(row)


func set_path(pts: PackedVector2Array) -> void:
	_path = pts
	_cum.resize(pts.size())
	_cum[0] = 0.0
	for i in range(1, pts.size()):
		_cum[i] = _cum[i - 1] + pts[i].distance_to(pts[i - 1])
	_pd = 0.0
	_pi = 0
	state = C.ES.ENTER
	x = pts[0].x
	y = pts[0].y


func _fly(speed: float, dt: float) -> void:
	x += cos(heading) * speed * dt
	y += sin(heading) * speed * dt


func update(dt: float) -> void:
	anim += dt
	flash = maxf(0.0, flash - dt)
	juke_cd -= dt
	var d := g.d
	match state:
		C.ES.ENTER:
			var total := _cum[_cum.size() - 1]
			spd = 330.0 * minf(1.35, d.speed_mul)
			_pd += spd * dt
			if _pd >= total:
				state = C.ES.SETTLE
			else:
				while _pi < _path.size() - 2 and _cum[_pi + 1] < _pd:
					_pi += 1
				var a := _path[_pi]
				var b := _path[_pi + 1]
				var seg := _cum[_pi + 1] - _cum[_pi]
				var u := (_pd - _cum[_pi]) / seg if seg > 0.0 else 0.0
				x = lerpf(a.x, b.x, u)
				y = lerpf(a.y, b.y, u)
				if seg > 0.0:
					heading = atan2(b.y - a.y, b.x - a.x)
				if entry_shot_at >= 0.0 and _pd > total * entry_shot_at:
					entry_shot_at = -1.0
					if y < g.player.y - 160.0:
						g.enemy_shoot(x, y, 1, 0.0, 0.85)
		C.ES.SETTLE, C.ES.RETURN:
			var sx := slot_x()
			var sy := slot_y()
			var dist := Vector2(sx - x, sy - y).length()
			if dist < 40.0:
				var k := minf(1.0, dt * 7.0)
				x = lerpf(x, sx, k)
				y = lerpf(y, sy, k)
				heading = C.rot_toward(heading, PI / 2, dt * 6.0)
				if dist < 2.5:
					state = C.ES.FORM
			else:
				heading = C.rot_toward(heading, atan2(sy - y, sx - x), dt * 7.0)
				_fly(260.0 * d.speed_mul, dt)
		C.ES.FORM:
			x = slot_x()
			y = slot_y() + sin(anim * 2.0 + col) * 1.5
			heading = C.rot_toward(heading, PI / 2, dt * 6.0)
		C.ES.DIVE:
			if delay > 0.0:  # Kette: wartet in der Formation
				delay -= dt
				if not no_slot:
					x = slot_x()
					y = slot_y()
				if delay <= 0.0:
					next_step()
			else:
				_update_dive(dt)
		C.ES.ESCORT:
			var l := leader
			if l == null or l.dead:
				g.tactics.start_dive(self, g.tactics.kamikaze(self))
			elif l.state != C.ES.DIVE:
				state = C.ES.EXIT
			else:
				var k2 := minf(1.0, dt * 6.0)
				x = lerpf(x, l.x + esc.x, k2)
				y = lerpf(y, l.y + esc.y, k2)
				heading = l.heading
				spd = l.spd
		C.ES.EXIT:
			_fly(maxf(spd, 260.0), dt)
	# Ausweichmanöver (nur im Angriff)
	if juke_v != 0.0:
		x += juke_v * dt
		juke_v *= exp(-6.0 * dt)
		if absf(juke_v) < 5.0:
			juke_v = 0.0
	# Ausserhalb -> zurück in die Formation (oben einfliegen)
	if (state == C.ES.DIVE or state == C.ES.EXIT or state == C.ES.ESCORT) \
			and (x < -70.0 or x > C.W + 70.0 or y < -80.0 or y > C.H + 60.0):
		var short_excursion := state == C.ES.DIVE and step < plan.size() - 1 and y < C.H + 60.0 and y > -80.0
		if not short_excursion:
			end_act()
			if no_slot:
				dead = true
			else:
				x = clampf(slot_x() + randf_range(-60.0, 60.0), 20.0, C.W - 20.0)
				y = -40.0
				heading = PI / 2
				state = C.ES.RETURN
				leader = null
	# Feuerwarteschlange
	if not fire_q.is_empty():
		var keep: Array = []
		for f in fire_q:
			f[0] -= dt
			if f[0] <= 0.0:
				if y > -10.0 and y < g.player.y - 70.0:
					g.enemy_shoot(x, y + 8.0, f[1], f[2], f[3])
			else:
				keep.append(f)
		fire_q = keep


func _queue_fire(count: int, gap: float, n: int, spread: float) -> void:
	var mul := g.d.fire_mul
	var extra := 1 if randf() < (mul - 1.0) * 0.5 else 0
	for i in count + extra:
		fire_q.append([i * gap / minf(1.5, mul), n, spread, 1.0])


func next_step() -> void:
	step += 1
	arrived = false
	if step >= plan.size():
		state = C.ES.EXIT
		end_act()
		return
	var st: Step = plan[step]
	_st_t = 0.0
	_tgt = st.to.call(self)
	if st.fire > 0:
		_queue_fire(st.fire, st.fire_gap, st.n, st.spread)
	if st.act == C.Act.MINES:
		_mine_t = 0.25


func _update_dive(dt: float) -> void:
	if step < 0 or step >= plan.size():
		state = C.ES.EXIT
		return
	var st: Step = plan[step]
	_st_t += dt
	var d := g.d
	if not arrived:
		if st.track:
			_tgt = st.to.call(self)
		var dx := _tgt.x - x
		var dy := _tgt.y - y
		var dist := sqrt(dx * dx + dy * dy)
		var want := atan2(dy, dx)
		spd = lerpf(spd, st.speed * d.speed_mul, minf(1.0, dt * 3.0))
		var turn := st.turn * (minf(1.3, d.speed_mul) if st.track else 1.0)
		if dist < spd / turn * 1.3 and C.ang_diff(heading, want) > 1.4:
			turn *= 2.2
		heading = C.rot_toward(heading, want, turn * dt)
		_fly(spd, dt)
		if st.act == C.Act.MINES:
			_mine_t -= dt
			if _mine_t <= 0.0 and y > 40.0 and y < C.H * 0.6:
				g.drop_mine(self)
				_mine_t = maxf(0.28, 0.5 / d.fire_mul)
		var past := st.until_y.is_valid() and y >= float(st.until_y.call())
		if dist < maxf(16.0, spd * 0.09) or _st_t > st.time or past:
			if st.wait > 0.0:
				arrived = true
				_hold_t = 0.0
				if st.act == C.Act.BEAM or st.act == C.Act.TETHER:
					_start_act(st.act, st.wait)
			else:
				next_step()
	else:
		_hold_t += dt
		spd = lerpf(spd, 0.0, minf(1.0, dt * 6.0))
		_fly(spd, dt)
		heading = C.rot_toward(heading, PI / 2, dt * 6.0)
		if _hold_t >= st.wait:
			end_act()
			next_step()


func _start_act(kind: int, dur: float) -> void:
	end_act()
	var h: Hazard
	if kind == C.Act.BEAM:
		g.ev.play(C.Snd.CHARGE)
		h = Hazard.new(C.HK.BEAM, dur, maxf(0.6, 1.0 - g.wave * 0.008), self)
	else:
		g.ev.play(C.Snd.TETHER)
		h = Hazard.new(C.HK.TETHER, dur, 0.0, self)
	act = h
	g.hazards.append(h)


func end_act() -> void:
	if act != null:
		act.dead = true
		act = null
