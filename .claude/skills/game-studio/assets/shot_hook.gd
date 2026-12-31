extends Node
## Prüf-Haken für Godot-4-Spiele: Bild speichern oder Rauchtest fahren, gesteuert über Argumente nach "--".
## Als Autoload eintragen (Projekt → Projekteinstellungen → Autoload, Name z. B. "ShotHook") oder
## die Funktionen in das eigene Hauptskript übernehmen. Ohne --shot tut der Knoten nichts.
##
##   godot --path . -- --shot=bild.png --time=6 --seed=3 [eigene Argumente …]
##   godot --headless --path . -- --shot=- --smoke --time=120        # ohne Bild, läuft auch headless
##
## Eigene Argumente (z. B. --scene=boss --level=7) liest das Spiel über ShotHook.args.
## Signal "prepare" kommt vor dem ersten Bild: dort Szene, Level, Zufallszahl usw. einstellen.
## Signal "report" kommt vor dem Beenden: dort eine Zeile mit Spielzustand ausgeben.

signal prepare(args: Dictionary)
signal report(args: Dictionary)

var args := {}
var active := false


func _enter_tree() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	active = args.has("shot")


func _ready() -> void:
	if not active:
		return
	seed(int(args.get("seed", "1")))
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	prepare.emit(args)
	var secs := float(args.get("time", "5"))
	var smoke := args.has("smoke")
	# Feste Schrittweite statt Echtzeit: Software-Rendering ist langsam, das Ergebnis soll trotzdem
	# dem Zustand nach "secs" Spielsekunden entsprechen. Dazu das Spiel über step(dt) treiben, wenn es
	# eine solche Funktion anbietet (Gruppe "shot_step"); sonst läuft es in Echtzeit.
	var steppers := get_tree().get_nodes_in_group("shot_step")
	if steppers.is_empty():
		await get_tree().create_timer(secs).timeout
	else:
		var dt := 1.0 / 60.0
		var n := int(secs / dt)
		for i in n:
			for s in steppers:
				s.step(dt)
			if smoke or n - i < 120:   # nur am Ende Bilder rechnen, davor nur Logik
				await get_tree().process_frame
	report.emit(args)
	if smoke:
		print("SMOKE OK time=", secs)
		get_tree().quit()
		return
	for i in int(args.get("frames", "4")):
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(args["shot"])
	print("SHOT ", args["shot"], " ", img.get_size(), " err=", err)
	get_tree().quit(0 if err == OK else 1)
