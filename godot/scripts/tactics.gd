class_name Tactics
extends RefCounted
## Jede Taktik liefert einen Plan aus Wegpunkten mit Aktionen.

const W := C.W
const H := C.H
var g: Game


func _init(game: Game) -> void:
	g = game


func _fix(x: float, y: float) -> Callable:
	var p := Vector2(x, y)
	return func(_e: Enemy) -> Vector2: return p


func pred_x(t: float) -> float:
	return clampf(g.player.x + g.player.vx * t * g.d.lead, 24.0, W - 24.0)


func _out(e: Enemy) -> float:
	return -1.0 if e.x < W / 2 else 1.0


func _loop(e: Enemy, s: float) -> Array:
	return [
		Step.mk(_fix(e.x + s * 36.0, e.y - 34.0), 170.0, 6.5, {"time": 0.7}),
		Step.mk(_fix(e.x + s * 60.0, e.y + 22.0), 210.0, 6.5, {"time": 0.7}),
	]


func start_dive(e: Enemy, plan: Array, delay := 0.0) -> void:
	e.state = C.ES.DIVE
	e.plan = plan
	e.step = -1
	e.arrived = false
	e.spd = maxf(e.spd, 120.0)
	e.leader = null
	e.delay = delay
	if g.buzz_cd <= 0.0:   # Anflugsummen, aber nicht für jedes Tier einzeln
		g.buzz_cd = 0.45
		g.ev.play(C.Snd.BUZZ)
	if delay <= 0.0:
		e.next_step()  # sonst startet Enemy.update den Plan nach der Verzögerung


func swoop(e: Enemy) -> Array:
	return _loop(e, _out(e)) + [
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(pred_x(0.9), H * 0.6), 290.0, 3.2,
			{"fire": 2 if g.wave > 7 else 1, "fire_gap": 0.22}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x + (g.player.x - en.x) * 0.6 + randf_range(-40.0, 40.0), H + 90.0),
			330.0, 2.2, {"time": 3.0}),
	]


func kamikaze(e: Enemy) -> Array:
	return _loop(e, _out(e)) + [
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(pred_x(0.5), g.player.y), 360.0, 2.6,
			{"track": true, "until_y": func() -> float: return g.player.y - 120.0}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x + cos(en.heading) * 260.0, H + 120.0), 430.0, 1.0, {"time": 3.0}),
	]


func strafe(e: Enemy) -> Array:
	var s := 1.0 if g.player.x < W / 2 else -1.0
	var y := clampf(g.player.y - 250.0, H * 0.42, H * 0.58)
	return _loop(e, _out(e)) + [
		Step.mk(_fix(W / 2 + s * (W / 2 - 50.0), y), 330.0, 3.6),
		Step.mk(_fix(W / 2 - s * (W / 2 - 30.0), y + 30.0), 270.0, 4.0, {"fire": 3, "fire_gap": 0.3}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x - s * 60.0, H + 90.0), 320.0, 2.5),
	]


func weave(e: Enemy) -> Array:
	var cx := pred_x(1.0)
	var steps := _loop(e, _out(e))
	for i in 5:
		steps.append(Step.mk(_fix(clampf(cx + (95.0 if i % 2 == 1 else -95.0), 30.0, W - 30.0), H * 0.28 + i * 105.0),
			280.0, 5.2, {"fire": 1 if i == 2 else 0}))
	steps.append(Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x, H + 90.0), 320.0, 3.0))
	return steps


func guard(e: Enemy) -> Array:
	return _loop(e, _out(e)) + [
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(pred_x(0.8), H * 0.45), 220.0, 3.0, {"fire": 1, "n": 3, "spread": 0.24}),
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(pred_x(0.8), H * 0.7), 230.0, 2.6, {"fire": 1, "n": 3, "spread": 0.3}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x, H + 90.0), 280.0, 2.0),
	]


func bomber(e: Enemy) -> Array:
	var from_left := e.x > W / 2
	var y := H * 0.4 + randf_range(-30.0, 30.0)
	return [
		Step.mk(_fix(50.0 if from_left else W - 50.0, y - 70.0), 250.0, 4.0),
		Step.mk(_fix(W - 40.0 if from_left else 40.0, y), 190.0, 3.0, {"time": 4.0, "act": C.Act.MINES}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x + (60.0 if from_left else -60.0), -100.0), 260.0, 3.0),
	]


func beam() -> Array:
	return [
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(pred_x(0.7), H * 0.26 + randf_range(0.0, 60.0)), 300.0, 5.0,
			{"wait": 1.75, "act": C.Act.BEAM}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x, -100.0), 300.0, 3.0),
	]


func tether(e: Enemy) -> Array:
	return _loop(e, _out(e)) + [
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(clampf(g.player.x, 70.0, W - 70.0), H * 0.4), 230.0, 4.0,
			{"wait": 2.6, "act": C.Act.TETHER}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x, -100.0), 250.0, 3.0),
	]


func pincer(s: float) -> Array:
	return [
		Step.mk(_fix(W / 2 + s * (W / 2 - 40.0), H * 0.3 + randf_range(-25.0, 25.0)), 310.0, 4.5),
		Step.mk(func(_e: Enemy) -> Vector2: return Vector2(clampf(g.player.x + s * 45.0, 20.0, W - 20.0), g.player.y - 150.0),
			350.0, 3.4, {"fire": 1, "fire_gap": 0.15}),
		Step.mk(func(en: Enemy) -> Vector2: return Vector2(en.x - s * 140.0, H + 90.0), 370.0, 2.2),
	]


## Kette: alle fliegen dieselben Wegpunkte, versetzt gestartet.
func swarm_points() -> Array:
	var s := 1.0 if g.player.x < W / 2 else -1.0
	return [
		Vector2(W / 2 + s * (W / 2 - 50.0), H * 0.32), Vector2(pred_x(1.2), H * 0.62),
		Vector2(W / 2 - s * (W / 2 - 60.0), H * 0.78), Vector2(W / 2 - s * (W / 2 + 80.0), H * 0.95),
	]


func swarm(pts: Array, i: int) -> Array:
	var steps: Array = []
	for k in pts.size():
		var p: Vector2 = pts[k]
		steps.append(Step.mk(_fix(p.x, p.y), 320.0, 4.2, {"time": 3.2, "fire": 1 if (k == 1 and i % 2 == 0) else 0}))
	return steps
