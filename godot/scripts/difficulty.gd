class_name Difficulty
extends RefCounted
## Schwierigkeitskurve über die 50 Level (p = 0 bei Level 1, 1 bei Level 50).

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
	var p := clampf((n - 1) / float(C.LEVELS - 1), 0.0, 1.0)
	var q := pow(p, 0.75)   # steigt am Anfang etwas schneller
	dive_every = lerpf(2.6, 0.5, q)
	max_divers = 2 + int(q * 10.0)
	bullet_speed = lerpf(200.0, 440.0, q)
	speed_mul = lerpf(1.0, 1.7, q)
	fire_mul = lerpf(1.0, 2.6, q)
	lead = minf(1.0, 0.12 + q * 1.1)
	dodge = 0.0 if n < 8 else minf(0.55, (n - 7) * 0.016)
	elite = 0.0 if n < 6 else minf(0.42, (n - 5) * 0.012)
	entry_fire = 0.0 if n < 4 else minf(0.5, (n - 3) * 0.014)
	form_fire = 0.0 if n < 5 else minf(1.7, (n - 4) * 0.045)
	group_gap = lerpf(1.7, 0.85, q)
