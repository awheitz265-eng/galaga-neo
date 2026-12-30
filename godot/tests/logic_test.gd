extends SceneTree
## Spiellogik ohne Grafik: godot --headless -s tests/logic_test.gd

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		printerr("FEHLER: ", msg)


func run(g: Game, sec: float, until := Callable()) -> void:
	var t := 0.0
	while t < sec and not (until.is_valid() and until.call()):
		g.frame(1.0 / 60.0)
		t += 1.0 / 60.0


func started(wave := 1, god := false, bot := false) -> Game:
	var g := Game.new()
	g.start_wave = wave
	g.god = god
	g.bot = bot
	g.new_game()
	return g


func _init() -> void:
	# Bot spielt mehrere Wellen inklusive Boss
	var g := started(1, true, true)
	run(g, 1500.0, func() -> bool:
		for e: Enemy in g.enemies:
			if not (is_finite(e.x) and is_finite(e.y) and is_finite(e.heading)):
				check(false, "NaN bei %s" % e.def.name)
				return true
		return g.wave >= 8)
	check(g.wave == 8, "Welle 8 nicht erreicht (Welle %d nach %.0f s)" % [g.wave, g.t])
	check(g.kills > 200, "zu wenige Abschüsse: %d" % g.kills)
	print("Wellen 1-7: %.0f s Spielzeit, %d Abschüsse, %d Punkte" % [g.t, g.kills, g.score])

	# Jede spätere Welle läuft stabil
	for w in range(9, 17):
		var gw := started(w, true, true)
		run(gw, 600.0, func() -> bool: return gw.wave > w)
		check(gw.wave == w + 1, "Welle %d nicht beendet" % w)

	# Ohne Unverwundbarkeit endet das Spiel und speichert den Rekord
	var saver := SaveProbe.new()
	var g2 := Game.new(saver)
	g2.start_wave = 6
	g2.bot = true
	g2.new_game()
	run(g2, 1200.0, func() -> bool: return g2.state == C.GS.OVER)
	check(g2.state == C.GS.OVER, "kein Spielende")
	check(saver.saved == g2.score, "Rekord nicht gespeichert")
	run(g2, 2.0)
	g2.press(C.Btn.TAP)
	g2.frame(0.016)
	check(g2.state == C.GS.PLAY and g2.lives == 3, "Neustart")

	# Pause friert ein, Tippen setzt fort
	var g3 := started()
	run(g3, 3.0)
	g3.pause()
	var t0 := g3.t
	run(g3, 5.0)
	check(g3.t == t0, "Pause läuft weiter")
	g3.press(C.Btn.TAP)
	g3.frame(0.016)
	check(g3.state == C.GS.PLAY and g3.t > t0, "Fortsetzen")

	# Finger steuert relativ, Dash springt nicht zurück
	var g4 := started(1, true)
	run(g4, 0.5)
	g4.begin_steer()
	g4.steer(100.0, 0.0)
	run(g4, 1.0)
	check(absf(g4.player.x - 400.0) < 3.0, "Steuern: x=%.1f" % g4.player.x)
	check(g4.shots > 0, "Autofeuer beim Ziehen")
	g4.steer(-60.0, 0.0)
	run(g4, 0.05)
	g4.press(C.Btn.DASH)
	run(g4, 0.3)
	var x := g4.player.x
	check(x < 260.0, "Dash nach links: %.1f" % x)
	run(g4, 1.0)
	check(absf(g4.player.x - x) < 25.0, "Dash springt zurück: %.1f -> %.1f" % [x, g4.player.x])

	# Bombe löscht Geschosse und ist begrenzt
	var g5 := started(1, true)
	g5.add_e_bullet(300.0, 100.0, 0.0, 1.0)
	g5.press(C.Btn.BOMB)
	g5.frame(0.01)
	check(g5.e_bullets.is_empty() and g5.player.bombs == 0, "Bombe")
	g5.add_e_bullet(300.0, 100.0, 0.0, 1.0)
	g5.press(C.Btn.BOMB)
	g5.frame(0.01)
	check(g5.e_bullets.size() == 1, "Bombe ohne Vorrat")

	check(C.fmt(0) == "0" and C.fmt(999) == "999" and C.fmt(1234567) == "1’234’567", "Zahlenformat")

	print("LOGIK: %s" % ("OK" if fails == 0 else "%d FEHLER" % fails))
	quit(1 if fails > 0 else 0)


class SaveProbe extends Events:
	var saved := -1
	func save_hi(v: int) -> void:
		saved = v
