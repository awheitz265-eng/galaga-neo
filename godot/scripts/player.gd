class_name Player
extends RefCounted

var g: Game
var weapon := 1
var drones := 0
var bombs := 1
var drone_x: Array[float] = [C.W / 2, C.W / 2]
var drone_y: Array[float] = [C.H, C.H]
var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var r := 5.0
var alive := true
var inv := 0.0
var fire_cd := 0.0
var drone_cd := 0.0
var dash_t := 0.0
var dash_cd := 0.0
var dash_dir := 0.0
var tilt := 0.0
var shield := false
var jam := 0.0


func _init(game: Game) -> void:
	g = game
	reset()


func invulnerable() -> bool:
	return inv > 0.0 or dash_t > 0.0


func reset() -> void:
	x = C.W / 2
	y = C.H - 90
	vx = 0.0
	vy = 0.0
	alive = true
	inv = 2.5
	fire_cd = 0.0
	drone_cd = 0.0
	dash_t = 0.0
	dash_cd = 0.0
	dash_dir = 0.0
	tilt = 0.0
	shield = false
	jam = 0.0


func update(dt: float) -> void:
	var sp := 340.0
	var tvx: float
	var tvy: float
	if g.steer_active:
		tvx = clampf((g.steer_x - x) * 12.0, -sp * 1.4, sp * 1.4)
		tvy = clampf((g.steer_y - y) * 12.0, -sp * 1.2, sp * 1.2)
	else:
		tvx = g.in_ax * sp
		tvy = g.in_ay * sp * 0.8
	var k := minf(1.0, dt * 14.0)
	vx = lerpf(vx, tvx, k)
	vy = lerpf(vy, tvy, k)

	dash_cd -= dt
	if g.in_dash and dash_cd <= 0.0:
		if absf(g.in_ax) > 0.3:
			dash_dir = signf(g.in_ax)
		elif absf(vx) > 1.0:
			dash_dir = signf(vx)
		else:
			dash_dir = 1.0 if x < C.W / 2 else -1.0
		dash_t = 0.17
		dash_cd = 0.9
		g.ev.play(C.Snd.DASH)
		g.ev.haptic(C.Haptic.TICK)
	var dashing := dash_t > 0.0
	if dashing:
		dash_t -= dt
		vx = dash_dir * 980.0

	x = clampf(x + vx * dt, 22.0, C.W - 22.0)
	y = clampf(y + vy * dt, C.H - 240.0, C.H - 48.0)
	# Fingerziel mitnehmen, sonst zöge es das Schiff nach dem Dash wieder zurück
	if (dashing or absf(vx) > sp * 1.4) and g.steer_active:
		g.steer_x = x
	tilt = lerpf(tilt, clampf(vx / sp, -1.5, 1.5) * 0.32, minf(1.0, dt * 10.0))
	inv = maxf(0.0, inv - dt)
	jam = maxf(0.0, jam - dt)
	fire_cd -= dt
	drone_cd -= dt
	for i in 2:
		drone_x[i] = lerpf(drone_x[i], x + (36.0 if i == 1 else -36.0), minf(1.0, dt * 9.0))
		drone_y[i] = lerpf(drone_y[i], y + 12.0, minf(1.0, dt * 9.0))
