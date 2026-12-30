class_name C
extends RefCounted
## Grundlagen: Konstanten, Farbpalette (PVCOMP Corporate Design), Hilfsfunktionen.

## Logische Spielfeldgrösse (3:4), identisch zur Browser-Version.
const W := 600.0
const H := 800.0

const NAVY := Color("005064")
const ORANGE := Color("f07c01")
const SLATE := Color("253c48")
const TAUPE := Color("918277")
const TEAL := Color("027987")
const CYAN := Color("46bdcf")
const WHITE := Color("eef7f9")
const NAVY_DARK := Color("06303c")
const SLATE_DARK := Color("141f26")
const DEEP := Color("060f14")

enum ET { MITE, DART, WEAVER, GUARD, BOMBER, LANCER, WARDEN, COMMANDER }
const ETYPES := [
	{"key": "mite", "name": "MITE", "hp": 1, "r": 13.0, "score": 50, "dive": 100, "col": CYAN, "desc": "Sturzflug & Schwarm"},
	{"key": "dart", "name": "DART", "hp": 1, "r": 13.0, "score": 80, "dive": 160, "col": ORANGE, "desc": "Tiefflug mit Salven"},
	{"key": "weaver", "name": "WEAVER", "hp": 1, "r": 13.0, "score": 100, "dive": 200, "col": TEAL, "desc": "Zickzack-Sturz"},
	{"key": "guard", "name": "GUARD", "hp": 3, "r": 15.0, "score": 150, "dive": 300, "col": TAUPE, "desc": "Gepanzert, Fächerfeuer"},
	{"key": "bomber", "name": "BOMBER", "hp": 2, "r": 16.0, "score": 150, "dive": 300, "col": TEAL, "desc": "Legt Splitterminen"},
	{"key": "lancer", "name": "LANCER", "hp": 2, "r": 14.0, "score": 200, "dive": 400, "col": CYAN, "desc": "Strahl nach Warnlinie"},
	{"key": "warden", "name": "WARDEN", "hp": 3, "r": 17.0, "score": 300, "dive": 600, "col": ORANGE, "desc": "Kegel stiehlt Waffen"},
	{"key": "commander", "name": "COMMANDER", "hp": 2, "r": 18.0, "score": 250, "dive": 500, "col": ORANGE, "desc": "Führt Eskorten an"},
]

enum PU { WEAPON, SHIELD, DRONE, BOMB }
const PUPS := [
	{"col": ORANGE, "label": "W", "title": "WAFFE+"},
	{"col": CYAN, "label": "S", "title": "SCHILD"},
	{"col": TEAL, "label": "D", "title": "DROHNE"},
	{"col": TAUPE, "label": "B", "title": "NOVA-BOMBE"},
]

enum Snd {
	SHOOT, ENEMY_SHOOT, HIT, ARMOR, EXPLODE, EXPLODE_BIG, PLAYER_DIE, POWERUP, STEAL, REGAIN, BOMB, DASH,
	CHARGE, BEAM, TETHER, WAVE_CLEAR, EXTRA_LIFE, WARN, OVERDRIVE, SELECT,
}
enum Haptic { TICK, CLICK, HEAVY }
enum GS { TITLE, PLAY, PAUSED, OVER }
enum Btn { TAP, PAUSE, DASH, BOMB, AUTOFIRE }
enum ES { ENTER, SETTLE, RETURN, FORM, DIVE, ESCORT, EXIT }
enum HK { BEAM, TETHER, SWEEP }
enum BK { ORB, RING, MINE }
enum Act { NONE, MINES, BEAM, TETHER }


static func d2(ax: float, ay: float, bx: float, by: float) -> float:
	var dx := ax - bx
	var dy := ay - by
	return dx * dx + dy * dy


static func rot_toward(cur: float, target: float, step: float) -> float:
	var d := wrapf(target - cur, -PI, PI)
	if absf(d) <= step:
		return target
	return cur + signf(d) * step


static func ang_diff(a: float, b: float) -> float:
	return absf(wrapf(b - a, -PI, PI))


## items: [[wert, gewicht], ...]
static func weighted_pick(items: Array) -> Variant:
	var sum := 0.0
	for it in items:
		sum += maxf(0.0, it[1])
	if sum <= 0.0:
		return null
	var r := randf() * sum
	var last: Variant = null
	for it in items:
		if it[1] <= 0.0:
			continue
		last = it[0]
		r -= it[1]
		if r <= 0.0:
			return last
	return last


## Zahl mit Schweizer Tausendertrennzeichen.
static func fmt(v: int) -> String:
	var s := str(v)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "’"
		out += s[i]
	return out
