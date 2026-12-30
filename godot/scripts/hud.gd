class_name Hud
extends Control
## Anzeigen, Titel-/Pause-/Ende-Bildschirm und Touch-Knöpfe als 2D-Ebene über der 3D-Szene.
## Koordinaten wie im Spiel (600 × 800); gezeichnet wird in Pixeln, damit die Schrift scharf bleibt.

const HELP := [
	["ZIEHEN", "Schiff steuern, feuert automatisch"],
	["DASH", "Knopf oder Doppeltipp, kurz unverwundbar"],
	["NOVA", "Bombe: löscht Geschosse, trifft alle"],
	["FALTEN", "Pausiert und passt das Layout an"],
]
const SHIP := [0.0, -11.0, 2.5, -3.0, 10.0, 5.0, 10.0, 8.0, 3.0, 7.0, 2.0, 9.0, -2.0, 9.0, -3.0, 7.0, -10.0, 8.0, -10.0, 5.0, -2.5, -3.0]
const L := HORIZONTAL_ALIGNMENT_LEFT
const R := HORIZONTAL_ALIGNMENT_RIGHT
const M := HORIZONTAL_ALIGNMENT_CENTER

var g: Game
var world: World
var layout: ScreenLayout
var muted := false
var touch_ui := true
var _bold: Font
var _black: Font
var _sc := 1.0
var _o := Vector2.ZERO
var _vignette: GradientTexture2D


func _ready() -> void:
	_bold = load("res://fonts/nunito_sans_bold.ttf")
	_black = load("res://fonts/nunito_sans_black.ttf")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Randabdunklung: lenkt den Blick aufs Spielfeld und gibt dem Bild Tiefe
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.01, 0.0, 0.04, 0.6)])
	_vignette = GradientTexture2D.new()
	_vignette.gradient = grad
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.0, 0.5)
	_vignette.width = 128
	_vignette.height = 128
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

# --- Zeichenhilfen -----------------------------------------------------------

func _px(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _sc


## Text an einer Pixelposition; «size» in Spielfeld-Einheiten, senkrecht auf Versalhöhe zentriert.
func _txt_at(t: String, p: Vector2, size: float, col := C.WHITE, align := M, heavy := true, glow := 0.0, alpha := 1.0) -> void:
	if alpha <= 0.0 or t.is_empty():
		return
	var font := _black if heavy else _bold
	var fs := maxi(6, roundi(size * _sc))
	var w := font.get_string_size(t, L, -1, fs).x
	var at := Vector2(p.x - (w * 0.5 if align == M else (w if align == R else 0.0)), p.y + fs * 0.355)
	var c := Color(col, minf(1.0, alpha))
	if glow > 0.0:
		draw_string_outline(font, at, t, L, -1, fs, maxi(2, roundi(glow * _sc * 0.55)), Color(col, c.a * 0.16))
	draw_string_outline(font, at, t, L, -1, fs, maxi(2, roundi(fs * 0.14)), Color(C.DEEP, c.a * 0.55))
	draw_string(font, at, t, L, -1, fs, c)


func _txt(t: String, x: float, y: float, size: float, col := C.WHITE, align := M, heavy := true, glow := 0.0, alpha := 1.0) -> void:
	_txt_at(t, _px(x, y), size, col, align, heavy, glow, alpha)


func _box(x: float, y: float, w: float, h: float, col: Color) -> void:
	draw_rect(Rect2(_px(x, y), Vector2(w, h) * _sc), col)

# --- Gesamtbild --------------------------------------------------------------

func _draw() -> void:
	if g == null or layout == null:
		return
	_sc = layout.scale
	_o = Vector2(layout.ox, layout.oy)
	draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false)
	# feine Feldbegrenzung entlang der perspektivischen Spielfeldkanten
	var edge := Color(C.CYAN, 0.2)
	var tl := world.to_screen(0, 0)
	var tr := world.to_screen(C.W, 0)
	var bl := world.to_screen(0, C.H)
	var br := world.to_screen(C.W, C.H)
	if layout.mode == ScreenLayout.Mode.SIDE:
		draw_line(tl, bl, edge, 1.0, true)
		draw_line(tr, br, edge, 1.0, true)
	else:
		draw_line(bl, br, edge, 1.0, true)

	if g.state != C.GS.TITLE:
		for p: Game.Toast in g.popups:
			_txt_at(p.text, world.to_screen(p.x, p.y, 0.6) - Vector2(0.0, p.t * 34.0 * _sc), p.size, p.col, M, true, 6.0, 1.2 - p.t)
		var pl := g.player
		if pl.alive and pl.jam > 0.0:
			_txt_at("GESTÖRT", world.to_screen(pl.x, pl.y + 38.0), 11.0, C.ORANGE, M, true, 0.0, 0.6 + 0.4 * sin(g.t * 20.0))
	if g.flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, minf(g.flash, 0.6)))
	if g.state == C.GS.TITLE:
		_title()
	else:
		_hud()
		_banner()
		if g.state == C.GS.PAUSED:
			draw_rect(Rect2(Vector2.ZERO, size), Color(C.DEEP, 0.6))
			_txt("PAUSE", C.W / 2, C.H / 2 - 10.0, 44.0, C.WHITE, M, true, 14.0)
			_txt("TIPPEN ZUM FORTSETZEN", C.W / 2, C.H / 2 + 34.0, 14.0, C.CYAN, M, false)
		if g.state == C.GS.OVER:
			_over()
	if touch_ui:
		_controls()


func _hud() -> void:
	var p := g.player
	var top := Vector2(0.0, _o.y)
	var w := size.x
	var h := 70.0 * _sc
	var c0 := Color(C.DEEP, 0.8)
	var c1 := Color(C.DEEP, 0.0)
	draw_polygon([top, top + Vector2(w, 0), top + Vector2(w, h), top + Vector2(0, h)], [c0, c0, c1, c1])
	_txt("PUNKTE", 16.0, 14.0, 11.0, C.CYAN, L, false)
	_txt(C.fmt(g.score), 16.0, 32.0, 20.0, C.WHITE, L)
	_txt("REKORD", C.W / 2, 14.0, 11.0, C.CYAN, M, false)
	_txt(C.fmt(maxi(g.hi, g.score)), C.W / 2, 32.0, 16.0, C.ORANGE)
	_txt("LEVEL", C.W - 16.0, 14.0, 11.0, C.CYAN, R, false)
	_txt("%d/%d" % [g.wave, C.LEVELS], C.W - 16.0, 32.0, 20.0, C.WHITE, R)
	_txt(C.ZONES[C.zone_of(g.wave)].name, C.W - 16.0, 50.0, 9.0, C.TAUPE, R, false)
	if g.chain >= 5:
		_txt("x%d  KETTE %d" % [g.multiplier(), g.chain], 16.0, 54.0, 12.0, C.ORANGE, L, true, 8.0, g.chain_t)
	var b := g.boss
	if b != null and not b.dead:
		var bw := 360.0
		var bx := (C.W - bw) / 2
		_txt(C.BOSSES[clampi(b.level - 1, 0, C.BOSSES.size() - 1)].name, C.W / 2, 52.0, 10.0, C.ORANGE)
		_box(bx, 60.0, bw, 6.0, Color(C.SLATE, 0.9))
		_box(bx, 60.0, bw * b.hp / b.max_hp, 6.0, C.CYAN if b.turrets_alive() > 0 else C.ORANGE)
	var y := C.H - 22.0
	var lives := mini(g.lives, 7)
	for i in lives:
		var pts := PackedVector2Array()
		for k in range(0, SHIP.size(), 2):
			pts.append(_px(22.0 + i * 24.0 + SHIP[k] * 0.85, y + SHIP[k + 1] * 0.85))
		draw_colored_polygon(pts, C.WHITE)
		draw_polyline(pts + PackedVector2Array([pts[0]]), C.ORANGE, maxf(1.0, _sc))
	var x := 30.0 + lives * 24.0
	for i in p.bombs:
		draw_circle(_px(x + i * 18.0, y), 6.0 * _sc, C.SLATE)
		draw_arc(_px(x + i * 18.0, y), 6.0 * _sc, 0.0, TAU, 24, C.TAUPE, 2.0 * _sc, true)
		_txt("B", x + i * 18.0, y, 8.0)
	_txt("WAFFE", C.W - 160.0, y - 8.0, 10.0, C.CYAN, L, false)
	for i in 5:
		_box(C.W - 160.0 + i * 9.0, y, 7.0, 6.0, C.ORANGE if i < p.weapon else Color(C.SLATE, 0.9))
	var od := g.od_t > 0.0
	_txt("OVERDRIVE", C.W - 105.0, y - 8.0, 10.0, C.ORANGE if od else C.CYAN, L, false)
	_box(C.W - 105.0, y, 90.0, 6.0, Color(C.SLATE, 0.9))
	_box(C.W - 105.0, y, 90.0 * g.od, 6.0, C.WHITE if od and sin(g.t * 20.0) <= 0.0 else C.ORANGE)
	if g.ticker_t > 0.0:
		_txt(g.ticker, C.W / 2, 92.0 if b != null else 78.0, 15.0, C.ORANGE, M, true, 10.0, g.ticker_t * 2.0)


func _banner() -> void:
	if g.banner_t >= g.banner_dur:
		return
	var t := g.banner_t
	var k := clampf(t / 0.3 if t < 0.3 else ((g.banner_dur - t) / 0.4 if t > g.banner_dur - 0.4 else 1.0), 0.0, 1.0)
	var y := C.H * 0.42
	_box(0.0, y - 46.0, C.W, 92.0, Color(C.DEEP, 0.55 * k))
	var o := Color(C.ORANGE, k)
	_box(0.0, y - 46.0, C.W * k, 2.0, o)
	_box(C.W * (1.0 - k), y + 44.0, C.W * k, 2.0, o)
	_txt(g.banner_title, C.W / 2 + (1.0 - k) * 40.0, y - 10.0, 38.0, C.WHITE, M, true, 16.0, k)
	_txt(g.banner_sub, C.W / 2, y + 26.0, 15.0, C.CYAN, M, false, 0.0, k)


func _title() -> void:
	var pulse := 0.85 + 0.15 * sin(g.t * 2.0)
	_txt("NOVA", C.W / 2, 110.0, 66.0, C.WHITE, M, true, 20.0 * pulse)
	_txt("SWARM", C.W / 2, 172.0, 66.0, C.ORANGE, M, true, 24.0 * pulse)
	_box(C.W / 2 - 150.0, 212.0, 300.0, 2.0, C.CYAN)
	_txt("50 LEVEL  ·  5 KÖNIGINNEN  ·  ADAPTIVE SCHWARM-KI", C.W / 2, 230.0, 13.0, C.CYAN, M, false)
	for i in C.ETYPES.size():
		var et: Dictionary = C.ETYPES[i]
		var at := world.to_screen(74.0 + (i % 2) * 262.0, 292.0 + (i / 2) * 56.0)
		var col: Color = et.col
		_txt_at(et.name, at + Vector2(32.0, -9.0) * _sc, 15.0, col, L)
		_txt_at(et.desc, at + Vector2(32.0, 10.0) * _sc, 13.0, C.WHITE, L, false, 0.0, 0.8)
	var y := 520.0
	_box(50.0, y, C.W - 100.0, 132.0, Color(C.SLATE, 0.6))
	draw_rect(Rect2(_px(50.0, y), Vector2(C.W - 100.0, 132.0) * _sc), Color(C.CYAN, 0.4), false, 1.0)
	for i in HELP.size():
		_txt(HELP[i][0], 70.0, y + 24.0 + i * 28.0, 14.0, C.ORANGE, L)
		_txt(HELP[i][1], 200.0, y + 24.0 + i * 28.0, 14.0, C.WHITE, L, false)
	if int(g.t * 2.0) % 2 == 0:
		_txt("TIPPEN ZUM START", C.W / 2, 700.0, 22.0, C.WHITE, M, true, 12.0)
	_txt("REKORD  " + C.fmt(g.hi), C.W / 2, 746.0, 15.0, C.CYAN)


func _over() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(C.DEEP, 0.7))
	if g.won:
		_txt("SIEG!", C.W / 2, 200.0, 64.0, C.ORANGE, M, true, 24.0)
		_txt("DER SCHWARM IST BESIEGT", C.W / 2, 262.0, 20.0, C.CYAN, M, true, 8.0)
	else:
		_txt("SPIEL VORBEI", C.W / 2, 250.0, 48.0, C.ORANGE, M, true, 20.0)
	_txt(C.fmt(g.score), C.W / 2, 330.0, 40.0, C.WHITE, M, true, 10.0)
	if g.new_hi and int(g.t * 3.0) % 2 == 0:
		_txt("NEUER REKORD!", C.W / 2, 378.0, 20.0, C.CYAN, M, true, 10.0)
	var acc := g.hits * 100 / g.shots if g.shots > 0 else 0
	var rows := [["ERREICHTES LEVEL", "%d / %d" % [g.wave, C.LEVELS]], ["ABSCHÜSSE", str(g.kills)], ["TREFFERQUOTE", "%d%%" % acc]]
	for i in rows.size():
		_txt(rows[i][0], C.W / 2 - 130.0, 430.0 + i * 32.0, 16.0, C.CYAN, L, false)
		_txt(rows[i][1], C.W / 2 + 130.0, 430.0 + i * 32.0, 16.0, C.WHITE, R)
	if g.over_t > 1.2 and int(g.t * 2.0) % 2 == 0:
		_txt("TIPPEN FÜR NEUSTART", C.W / 2, 600.0, 22.0, C.WHITE, M, true, 12.0)

# --- Bedienelemente (Pixelkoordinaten) ---------------------------------------

func _controls() -> void:
	var dp := layout.dp
	var playing := g.state == C.GS.PLAY
	var p := g.player
	var keep := _sc
	for b: Dictionary in layout.controls:
		if b.id != ScreenLayout.Ctl.PAUSE and not playing:
			continue
		var on: bool
		match b.id:
			ScreenLayout.Ctl.DASH: on = p.dash_cd <= 0.0
			ScreenLayout.Ctl.BOMB: on = p.bombs > 0
			_: on = playing or not muted
		var col: Color = C.TAUPE if not on else (C.ORANGE if b.id == ScreenLayout.Ctl.BOMB else C.CYAN)
		var c := Vector2(b.x, b.y)
		var r: float = b.r
		draw_circle(c, r, Color(C.NAVY_DARK, 0.6))
		draw_arc(c, r, 0.0, TAU, 48, Color(col, 0.9 if on else 0.45), 2.0 * dp, true)
		_sc = 1.0   # Beschriftung in Pixeln
		match b.id:
			ScreenLayout.Ctl.DASH:
				if not on:
					draw_arc(c, r, -PI / 2, -PI / 2 + TAU * (1.0 - p.dash_cd / 0.9), 48, C.CYAN, 3.0 * dp, true)
				_txt_at("DASH", c, r * 0.42, col)
			ScreenLayout.Ctl.BOMB:
				_txt_at("NOVA", c - Vector2(0.0, r * 0.12), r * 0.42, col)
				for i in 3:
					draw_circle(c + Vector2((i - 1) * r * 0.32, r * 0.42), r * 0.1, C.ORANGE if i < p.bombs else Color(C.TAUPE, 0.4))
			_:
				if playing:
					var w := r * 0.2
					var h := r * 0.8
					draw_rect(Rect2(c.x - w * 1.6, c.y - h / 2, w, h), col)
					draw_rect(Rect2(c.x + w * 0.6, c.y - h / 2, w, h), col)
				else:
					_speaker(c, r, col, dp)
		_sc = keep


func _speaker(c: Vector2, r: float, col: Color, dp: float) -> void:
	var u := r * 0.12
	var x := c.x - u
	var y := c.y
	draw_colored_polygon([Vector2(x - 3 * u, y - 1.3 * u), Vector2(x - 1.4 * u, y - 1.3 * u), Vector2(x + 0.6 * u, y - 3 * u),
			Vector2(x + 0.6 * u, y + 3 * u), Vector2(x - 1.4 * u, y + 1.3 * u), Vector2(x - 3 * u, y + 1.3 * u)], col)
	if muted:
		draw_line(c + Vector2(-4 * u, 4 * u), c + Vector2(4 * u, -4 * u), col, 2.0 * dp, true)
	else:
		for rr: float in [2.2, 3.8]:
			draw_arc(Vector2(x + u, y), rr * u, -PI / 4, PI / 4, 12, col, 2.0 * dp, true)
