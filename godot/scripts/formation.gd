class_name Formation
extends RefCounted
## Formation: schwingt seitlich, «atmet» sobald vollständig.

var t := 0.0
var ox := 0.0
var spread := 1.0
var breathe := 0.0
var cols := 10


func reset(c: int) -> void:
	t = 0.0
	ox = 0.0
	spread = 1.0
	breathe = 0.0
	cols = c


func update(dt: float, assembled: bool) -> void:
	t += dt
	breathe = lerpf(breathe, 1.0 if assembled else 0.0, minf(1.0, dt * 0.8))
	ox = sin(t * 0.55) * 34.0 * (1.0 - breathe * 0.6)
	spread = 1.0 + 0.085 * sin(t * 1.25) * breathe


func sx(col: int) -> float:
	return C.W / 2 + ox + (col - (cols - 1) / 2.0) * 44.0 * spread


func sy(row: int) -> float:
	return 108.0 + row * 40.0 * (1.0 + (spread - 1.0) * 0.5)
