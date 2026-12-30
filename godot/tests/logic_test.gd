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
	# Aufbau: Boss genau alle zehn Level, fünf Zonen, Schwierigkeit steigt monoton
	for n in range(1, C.LEVELS + 1):
		check(C.is_boss_level(n) == (n % 10 == 0), "Boss-Level %d" % n)
		check(C.zone_of(n) == (n - 1) / 10, "Zone von Level %d" % n)
		if n > 1:
			var a := Difficulty.new(n - 1)
			var b := Difficulty.new(n)
			check(b.dive_every <= a.dive_every and b.max_divers >= a.max_divers and b.bullet_speed >= a.bullet_speed
					and b.speed_mul >= a.speed_mul and b.fire_mul >= a.fire_mul and b.lead >= a.lead and b.dodge >= a.dodge
					and b.elite >= a.elite and b.group_gap <= a.group_gap, "Schwierigkeit fällt bei Level %d" % n)
	check(C.BOSSES.size() == C.LEVELS / C.BOSS_EVERY and C.ZONES.size() == C.BOSSES.size(), "Anzahl Bosse/Zonen")

	# Bot (unverwundbar) spielt alle 50 Level bis zum Sieg
	var g := started(1, true, true)
	var seen_boss := {}
	var last := [1, 0.0]
	var slowest := [0, 0.0]
	run(g, 9000.0, func() -> bool:
		for e: Enemy in g.enemies:
			if not (is_finite(e.x) and is_finite(e.y) and is_finite(e.heading)):
				check(false, "NaN bei %s" % e.def.name)
				return true
		if g.boss != null:
			seen_boss[g.wave] = g.boss.level
		if g.wave != last[0]:   # Felder einzeln setzen: Lambdas kopieren lokale Variablen
			if g.t - last[1] > slowest[1]:
				slowest[0] = last[0]
				slowest[1] = g.t - last[1]
			last[0] = g.wave
			last[1] = g.t
		return g.state == C.GS.OVER)
	check(g.won and g.wave == C.LEVELS, "kein Sieg (Level %d nach %.0f s)" % [g.wave, g.t])
	check(seen_boss == {10: 1, 20: 2, 30: 3, 40: 4, 50: 5}, "Bosse: %s" % str(seen_boss))
	check(g.kills > 1500, "zu wenige Abschüsse: %d" % g.kills)
	print("Level 1-50: %.0f s Spielzeit, %d Abschüsse, %d Punkte, längstes Level %d (%.0f s)" % [g.t, g.kills, g.score, slowest[0], slowest[1]])
	run(g, 2.0)
	g.press(C.Btn.TAP)
	g.frame(0.016)
	check(g.state == C.GS.PLAY and g.wave == 1 and not g.won, "Neustart nach Sieg")

	# Ohne Unverwundbarkeit endet das Spiel und speichert den Rekord
	var saver := SaveProbe.new()
	var g2 := Game.new(saver)
	g2.start_wave = 12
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
