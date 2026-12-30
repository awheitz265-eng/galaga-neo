class_name C
extends RefCounted
## Grundlagen: Konstanten, Farbpalette des Spiels, Hilfsfunktionen.

## Logische Spielfeldgrösse (3:4), identisch zur Browser-Version.
const W := 600.0
const H := 800.0

# Oberfläche und eigenes Schiff
const UI := Color("9db4ff")          # Beschriftungen, Linien, eigene Schüsse
const ACCENT := Color("ffd83d")      # Hervorhebungen
const BOLT := Color("5c9dff")        # eigene Schüsse, Triebwerksschein der Drohnen
const JET := Color("d86bff")         # Triebwerk
const DIM := Color("8f86b8")
const PANEL := Color("241a4a")
const PANEL_DARK := Color("140c33")
const WHITE := Color("f7f4ff")
const DEEP := Color("07041a")

# Spielwelt (Insekten, Geschosse, Effekte)
const HONEY := Color("ffc93d")
const GOLD := Color("ffe14d")
const VENOM := Color("9dff2a")
const PLASMA := Color("ff3df2")
const SKYBLUE := Color("3d8bff")
const CRIMSON := Color("ff2e63")
const VIOLET := Color("b36bff")

const LEVELS := 50          # danach ist das Spiel gewonnen
const BOSS_EVERY := 10

enum ET { MITE, DART, WEAVER, GUARD, BOMBER, LANCER, WARDEN, COMMANDER }
const ETYPES := [
	{"key": "fly", "name": "FLIEGE", "hp": 1, "r": 13.0, "score": 50, "dive": 100, "col": Color("3dff8a"), "desc": "Sturzflug & Schwarm"},
	{"key": "wasp", "name": "WESPE", "hp": 1, "r": 13.0, "score": 80, "dive": 160, "col": Color("ffd400"), "desc": "Tiefflug mit Salven"},
	{"key": "dragonfly", "name": "LIBELLE", "hp": 1, "r": 13.0, "score": 100, "dive": 200, "col": Color("4d8dff"), "desc": "Zickzack-Sturz"},
	{"key": "beetle", "name": "KÄFER", "hp": 3, "r": 15.0, "score": 150, "dive": 300, "col": Color("c9ff3d"), "desc": "Gepanzert, Fächerfeuer"},
	{"key": "bumblebee", "name": "HUMMEL", "hp": 2, "r": 16.0, "score": 150, "dive": 300, "col": Color("ff5a36"), "desc": "Legt Splitterminen"},
	{"key": "mosquito", "name": "MOSKITO", "hp": 2, "r": 14.0, "score": 200, "dive": 400, "col": CRIMSON, "desc": "Stechstrahl nach Warnlinie"},
	{"key": "mantis", "name": "MANTIS", "hp": 3, "r": 17.0, "score": 300, "dive": 600, "col": Color("ff5ad1"), "desc": "Fangkegel stiehlt Waffen"},
	{"key": "hornet", "name": "HORNISSE", "hp": 2, "r": 18.0, "score": 250, "dive": 500, "col": Color("ffb300"), "desc": "Führt Eskorten an"},
]

## Die fünf Königinnen (Level 10, 20, 30, 40, 50); «hue» dreht die Farben des Modells.
const BOSSES := [
	{"name": "VESPA REGINA", "hue": 0.0, "col": Color("ffb300")},
	{"name": "SMARAGD-KÖNIGIN", "hue": 0.27, "col": Color("5dff6a")},
	{"name": "SAPHIR-KÖNIGIN", "hue": 0.58, "col": Color("4d8dff")},
	{"name": "AMETHYST-KÖNIGIN", "hue": 0.78, "col": Color("d06bff")},
	{"name": "IMPERATRIX", "hue": 0.93, "col": Color("ff3d6a")},
]

## Fünf Zonen zu je zehn Leveln; «hue» färbt den Nebel, «planet» den Planeten, «fill» das Gegenlicht.
const ZONES := [
	{"name": "BLÜTENNEBEL", "hue": 0.0, "planet": 0.0, "fill": Color("5a7dff"), "atmo": Color("ff7ad9")},
	{"name": "HONIGSTROM", "hue": 0.4, "planet": 0.9, "fill": Color("ff6a3d"), "atmo": Color("ffd23d")},
	{"name": "SMARAGDHAIN", "hue": 0.68, "planet": 0.68, "fill": Color("ffe14d"), "atmo": Color("6aff9a")},
	{"name": "AMETHYSTSCHLUCHT", "hue": 0.15, "planet": 0.15, "fill": Color("5aa0ff"), "atmo": Color("d06bff")},
	{"name": "KÖNIGINNENSTOCK", "hue": 0.3, "planet": 0.3, "fill": Color("ffb300"), "atmo": Color("ff5a5a")},
]

enum PU { WEAPON, SHIELD, DRONE, BOMB }
const PUPS := [
	{"col": PLASMA, "label": "W", "title": "WAFFE+"},
	{"col": SKYBLUE, "label": "S", "title": "SCHILD"},
	{"col": Color("5dff6a"), "label": "D", "title": "DROHNE"},
	{"col": GOLD, "label": "B", "title": "NOVA-BOMBE"},
]

enum Snd {
	SHOOT, ENEMY_SHOOT, HIT, ARMOR, EXPLODE, EXPLODE_BIG, PLAYER_DIE, POWERUP, STEAL, REGAIN, BOMB, DASH,
	CHARGE, BEAM, TETHER, WAVE_CLEAR, EXTRA_LIFE, WARN, OVERDRIVE, SELECT, BUZZ, SCREECH, VICTORY,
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


static func is_boss_level(n: int) -> bool:
	return n % BOSS_EVERY == 0


static func zone_of(n: int) -> int:
	return clampi((n - 1) / BOSS_EVERY, 0, ZONES.size() - 1)
