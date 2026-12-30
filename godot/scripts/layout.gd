class_name ScreenLayout
extends RefCounted
## Berechnet aus der Fenstergrösse die Lage von Spielfeld und Bedienelementen (in Pixeln).
## Das Spielfeld bleibt immer 600 × 800, damit Rekorde auf beiden Displays vergleichbar sind.

## TALL: schmal und hoch (Aussendisplay) – Spielfeld oben, Daumenzone darunter.
## SIDE: breit oder fast quadratisch (aufgeklappt) – Spielfeld mittig, Knöpfe an beiden Rändern.
enum Mode { TALL, SIDE }
enum Ctl { DASH, BOMB, PAUSE }

var w: float
var h: float
var dp: float
var mode: int
var scale: float
var ox: float
var oy: float
var controls: Array = []   # Einträge: {id, x, y, r}


func _init(p_w: float, p_h: float, p_dp: float, safe: Rect2) -> void:
	w = p_w
	h = p_h
	dp = p_dp
	var side := (safe.size.x - safe.size.y * C.W / C.H) / 2.0
	var big := 38.0 * dp
	var small := 24.0 * dp
	var pad := 12.0 * dp
	if side >= 64.0 * dp:
		mode = Mode.SIDE
		scale = safe.size.y / C.H
		ox = safe.position.x + side
		oy = safe.position.y
		var r := minf(big, side / 2.0 - 4.0 * dp)
		var inset := minf(side / 2.0, r + 28.0 * dp)
		var y := minf(safe.position.y + safe.size.y * 0.62, safe.end.y - 3.0 * r - 36.0 * dp)
		for x: float in [safe.position.x + inset, safe.end.x - inset]:
			controls.append({"id": Ctl.BOMB, "x": x, "y": y, "r": r})
			controls.append({"id": Ctl.DASH, "x": x, "y": y + 2.0 * r + 24.0 * dp, "r": r})
		controls.append({"id": Ctl.PAUSE, "x": safe.end.x - inset, "y": safe.position.y + small + pad, "r": small})
	else:
		mode = Mode.TALL
		var field_h := minf(safe.size.x * C.H / C.W, safe.size.y - 100.0 * dp)
		scale = field_h / C.H
		ox = safe.position.x + (safe.size.x - C.W * scale) / 2.0
		oy = safe.position.y
		var x := big + 20.0 * dp
		var zone_top := safe.position.y + field_h
		var y := (zone_top + safe.end.y) / 2.0
		controls.append({"id": Ctl.DASH, "x": safe.position.x + x, "y": y, "r": big})
		controls.append({"id": Ctl.BOMB, "x": safe.end.x - x, "y": y, "r": big})
		controls.append({"id": Ctl.PAUSE, "x": safe.get_center().x, "y": safe.end.y - small - pad, "r": small})


func field() -> Rect2:
	return Rect2(ox, oy, C.W * scale, C.H * scale)


## Liefert die Kennung des getroffenen Knopfs oder -1.
func hit(px: float, py: float) -> int:
	for c: Dictionary in controls:
		if C.d2(px, py, c.x, c.y) < c.r * c.r * 1.5:
			return c.id
	return -1
