class_name Step
extends RefCounted
## Ein Wegpunkt eines Angriffsplans samt Aktionen.

var to: Callable          # func(e: Enemy) -> Vector2
var speed := 250.0
var turn := 3.0
var time := 2.6
var fire := 0
var fire_gap := 0.2
var n := 1
var spread := 0.22
var track := false
var until_y := Callable()  # func() -> float
var wait := 0.0
var act: int = C.Act.NONE


static func mk(p_to: Callable, p_speed := 250.0, p_turn := 3.0, opts := {}) -> Step:
	var s := Step.new()
	s.to = p_to
	s.speed = p_speed
	s.turn = p_turn
	for k in opts:
		s.set(k, opts[k])
	return s
