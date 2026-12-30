class_name Hazard
extends RefCounted
## Gefahrenzone: Lancer-Strahl, Traktorkegel oder Boss-Schwenklaser.

var kind: int
var dur: float
var charge: float
var owner: Enemy
var a0 := 0.0
var a1 := 0.0
var t := 0.0
var fired := false
var done := false
var dead := false
var placed := false
var x := 0.0
var y := 0.0
var a := 0.0
var exposure := 0.0


func _init(p_kind: int, p_dur: float, p_charge: float, p_owner: Enemy, p_a0 := 0.0, p_a1 := 0.0) -> void:
	kind = p_kind
	dur = p_dur
	charge = p_charge
	owner = p_owner
	a0 = p_a0
	a1 = p_a1
	a = p_a0
