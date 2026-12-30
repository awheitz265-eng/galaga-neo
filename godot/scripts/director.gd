class_name Director
extends RefCounted
## KI-Direktor: wählt Angriffe nach Spielerverhalten (Camping, Randlage, Dominanz).

enum T { SWOOP, ESCORT, PINCER, STRAFE, WEAVE, KAMIKAZE, SWARM, GUARD, BOMBER, BEAM, TETHER }

const W := C.W
var g: Game
var _dive_t := 0.0
var _sample_t := 0.0
var _samples: Array[float] = []
var camp := 0.0
var edge := 0.0
var dom := 0.0


func _init(game: Game) -> void:
	g = game


func reset() -> void:
	_dive_t = 2.2
	_samples.clear()
	_sample_t = 0.0


func _update_profile(dt: float) -> void:
	_sample_t -= dt
	if _sample_t > 0.0:
		return
	_sample_t = 0.25
	_samples.append(g.player.x)
	if _samples.size() > 24:
		_samples.pop_front()
	var n := _samples.size()
	var mean := 0.0
	for s in _samples:
		mean += s
	mean /= n
	var v := 0.0
	var at_edge := 0
	for s in _samples:
		v += (s - mean) * (s - mean)
		if s < 90.0 or s > W - 90.0:
			at_edge += 1
	camp = 1.0 - clampf(sqrt(v / n) / 110.0, 0.0, 1.0) if n > 8 else 0.0
	edge = at_edge / float(n)
	var acc := float(g.hits) / g.shots if g.shots > 20 else 0.3
	dom = clampf((0.4 if g.wave_deaths == 0 else 0.0) + acc - 0.3, 0.0, 1.0)


func update(dt: float) -> void:
	_update_profile(dt)
	var form: Array = []
	var divers := 0
	for e: Enemy in g.enemies:
		if e.dead:
			continue
		if e.state == C.ES.FORM:
			form.append(e)
		elif e.state == C.ES.DIVE or e.state == C.ES.ESCORT or e.state == C.ES.EXIT or e.state == C.ES.RETURN:
			divers += 1
	var total := g.enemies.size() + g.pending
	var assembled := g.pending == 0 and (form.size() >= total * 0.65 or g.wave_t > 9.0)
	if not assembled or not g.player.alive:
		return
	# Je weniger Gegner übrig sind, desto aggressiver
	var remain := total / float(maxi(1, g.wave_total))
	var d := g.d
	if d.form_fire > 0.0 and not form.is_empty() and randf() < dt * d.form_fire * 0.5:
		var s: Enemy = form.pick_random()
		if s.y < g.player.y - 200.0:
			g.enemy_shoot(s.x, s.y + 10.0, 1, 0.0, 0.75)
	_dive_t -= dt
	if _dive_t > 0.0:
		return
	if divers >= (d.max_divers + 3 if remain < 0.25 else d.max_divers) or form.is_empty():
		_dive_t = 0.3
		return
	_launch(form)
	_dive_t = d.dive_every * (0.35 + 0.65 * remain) * randf_range(0.75, 1.25)


func _of(form: Array, t: int) -> Array:
	return form.filter(func(e: Enemy) -> bool: return e.type == t)


func _launch(form: Array) -> void:
	var w := g.wave
	var o: Array = [[T.SWOOP, 3.0]]
	var left := form.filter(func(e: Enemy) -> bool: return e.x < W / 2).size()
	if w >= 2 and not _of(form, C.ET.COMMANDER).is_empty():
		o.append([T.ESCORT, 2.2])
	if w >= 3 and left >= 2 and form.size() - left >= 2:
		o.append([T.PINCER, 1.6 + camp * 3.0 + edge * 1.5])
	if not _of(form, C.ET.DART).is_empty():
		o.append([T.STRAFE, 1.5 + camp * 2.0])
	if not _of(form, C.ET.WEAVER).is_empty():
		o.append([T.WEAVE, 1.6])
	var mites := _of(form, C.ET.MITE).size()
	if w >= 2 and mites > 0:
		o.append([T.KAMIKAZE, 1.0 + dom * 1.5])
	if w >= 6 and mites >= 4:
		o.append([T.SWARM, 1.4 + dom])
	if not _of(form, C.ET.GUARD).is_empty():
		o.append([T.GUARD, 1.3])
	if not _of(form, C.ET.BOMBER).is_empty():
		o.append([T.BOMBER, 1.5 + camp])
	if not _of(form, C.ET.LANCER).is_empty() and not g.has_hazard(C.HK.BEAM):
		o.append([T.BEAM, 1.5 + camp * 2.5])
	if not _of(form, C.ET.WARDEN).is_empty() and not g.has_hazard(C.HK.TETHER) \
			and (g.player.weapon > 1 or g.player.drones > 0 or w >= 5):
		o.append([T.TETHER, 1.7])
	var pick: Variant = C.weighted_pick(o)
	_exec(T.SWOOP if pick == null else int(pick), form)


func _nearest(l: Array, x: float) -> Array:
	var out := l.duplicate()
	out.sort_custom(func(a: Enemy, b: Enemy) -> bool: return absf(a.x - x) < absf(b.x - x))
	return out


func _bottom_first(l: Array) -> Array:
	var out := l.duplicate()
	out.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.row > b.row)
	return out


func _exec(t: int, form: Array) -> void:
	var tac := g.tactics
	match t:
		T.SWOOP:
			var c := _bottom_first(form).slice(0, 8)
			for i in (2 if (g.wave >= 4 and randf() < 0.5) else 1):
				if c.is_empty():
					break
				var e: Enemy = c.pop_at(randi() % c.size())
				tac.start_dive(e, tac.guard(e) if e.type == C.ET.GUARD else tac.swoop(e))
		T.KAMIKAZE:
			var e: Enemy = _nearest(_of(form, C.ET.MITE), g.player.x)[0]
			tac.start_dive(e, tac.kamikaze(e))
		T.STRAFE:
			var darts := _of(form, C.ET.DART)
			darts.shuffle()
			tac.start_dive(darts[0], tac.strafe(darts[0]))
			if g.wave >= 6 and darts.size() > 1:
				tac.start_dive(darts[1], tac.strafe(darts[1]), 0.6)
		T.WEAVE:
			var e: Enemy = _of(form, C.ET.WEAVER).pick_random()
			tac.start_dive(e, tac.weave(e))
		T.GUARD:
			var e: Enemy = _of(form, C.ET.GUARD).pick_random()
			tac.start_dive(e, tac.guard(e))
		T.BOMBER:
			var e: Enemy = _of(form, C.ET.BOMBER).pick_random()
			tac.start_dive(e, tac.bomber(e))
			g.tick("MINENTEPPICH", 1.4)
		T.BEAM:
			tac.start_dive(_of(form, C.ET.LANCER).pick_random(), tac.beam())
		T.TETHER:
			var e: Enemy = _of(form, C.ET.WARDEN).pick_random()
			tac.start_dive(e, tac.tether(e))
			g.tick("WARDEN: TRAKTORKEGEL", 1.6)
		T.ESCORT:
			var l: Enemy = _of(form, C.ET.COMMANDER).pick_random()
			var mates := _nearest(form.filter(func(e: Enemy) -> bool:
				return e != l and e.type != C.ET.COMMANDER and e.type != C.ET.WARDEN and absi(e.row - l.row) <= 2), l.x)
			mates = mates.slice(0, 3 if g.wave >= 6 else 2)
			var plan := tac.swoop(l)
			var st: Step = plan[2]
			st.fire = 2
			st.n = 3
			st.spread = 0.2
			tac.start_dive(l, plan)
			var offs := [Vector2(-34.0, -26.0), Vector2(34.0, -26.0), Vector2(0.0, -50.0)]
			for i in mates.size():
				var m: Enemy = mates[i]
				m.state = C.ES.ESCORT
				m.leader = l
				m.esc = offs[i]
				m.fire_q.append([1.6 + i * 0.1, 1, 0.0, 1.0])
			g.tick("ESKORTE-ANGRIFF", 1.4)
		T.PINCER:
			var n := mini(3, 1 + g.wave / 4)
			var ls := _nearest(form.filter(func(e: Enemy) -> bool: return e.x < W / 2), 0.0).slice(0, n)
			var rs := _nearest(form.filter(func(e: Enemy) -> bool: return e.x >= W / 2), W).slice(0, n)
			for i in ls.size():
				tac.start_dive(ls[i], tac.pincer(-1.0), i * 0.18)
			for i in rs.size():
				tac.start_dive(rs[i], tac.pincer(1.0), i * 0.18)
			g.tick("ZANGENANGRIFF", 1.4)
		T.SWARM:
			var pts := tac.swarm_points()
			var ms := _bottom_first(_of(form, C.ET.MITE)).slice(0, mini(7, 3 + g.wave / 3))
			for i in ms.size():
				tac.start_dive(ms[i], tac.swarm(pts, i), i * 0.22)
			g.tick("SCHWARMKETTE", 1.4)
