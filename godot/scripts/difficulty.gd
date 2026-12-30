class_name Difficulty
extends RefCounted
## Schwierigkeitskurve je Welle.

var dive_every: float
var max_divers: int
var bullet_speed: float
var speed_mul: float
var fire_mul: float
var lead: float
var dodge: float
var elite: float
var entry_fire: float
var form_fire: float
var group_gap: float


func _init(n: int) -> void:
	var k := float(n - 1)
	dive_every = maxf(0.5, 2.5 - k * 0.15)
	max_divers = mini(12, 2 + int(k * 0.75))
	bullet_speed = minf(440.0, 205.0 + k * 14.0)
	speed_mul = minf(1.7, 1.0 + k * 0.045)
	fire_mul = minf(2.6, 1.0 + k * 0.11)
	lead = minf(1.0, 0.15 + k * 0.085)
	dodge = 0.0 if n < 5 else minf(0.55, (n - 4) * 0.07)
	elite = 0.0 if n < 4 else minf(0.4, (n - 3) * 0.045)
	entry_fire = 0.0 if n < 3 else minf(0.5, (n - 2) * 0.07)
	form_fire = 0.0 if n < 4 else minf(1.6, (n - 3) * 0.18)
	group_gap = maxf(0.9, 1.7 - k * 0.06)
