# Nova Swarm

Moderner Arcade-Shooter im Stil der klassischen 80er-Jahre-Formationsshooter. Eigenständiges Spiel mit eigenen Figuren, eigener Grafik und neuen Mechaniken. Läuft komplett im Browser: HTML5 Canvas und WebAudio, ohne Build-Schritt, ohne externe Grafik- oder Audiodateien.

## Starten

`index.html` im Browser öffnen. Wer lieber einen lokalen Server nutzt: `python3 -m http.server` ausführen und dann `http://localhost:8000` öffnen.

## Android-Apps

- [`godot/`](godot/README.md) – **Nova Swarm 3D**: 3D-Fassung mit Godot 4, Modelle und Texturen aus Blender. Der Schwarm besteht hier aus Insekten; Kampagne mit 50 Leveln und einer Königin alle zehn Level.
- [`android/`](android/README.md) – native 2D-Fassung in Kotlin (inklusive Tabletop-Modus für halb gefaltete Geräte).

Beide sind für Faltgeräte ausgelegt und lassen sich nebeneinander installieren.

## Steuerung

| Taste | Aktion |
|---|---|
| Pfeile / WASD | Bewegen (auch begrenzt vertikal) |
| Leertaste | Feuer, `F` schaltet Autofeuer |
| Shift | Dash – kurzer Sprint, dabei unverwundbar |
| X | Nova-Bombe (löscht Geschosse, Flächenschaden) |
| P / Esc | Pause |
| M | Ton an/aus |
| Touch | Ziehen bewegt, Doppeltipp = Dash, 2. Finger = Bombe, Autofeuer |

## Was ist neu gegenüber den Klassikern

**Grafik:** Neon-Vektorgrafik mit Glow, Parallax-Sternfeld und Nebel, Partikel-Explosionen, Screenshake, Warp-Effekt zwischen den Wellen. Farben im PVCOMP Corporate Design.

**8 Gegnertypen mit eigenen Taktiken:**
- **Mite:** Sturzflug, Kamikaze, Schwarmkette
- **Dart:** Tiefflug quer über den Bildschirm mit Salven
- **Weaver:** Zickzack-Sturz
- **Guard:** gepanzert, Fächerfeuer
- **Bomber:** Splitterminen
- **Lancer:** Strahl nach Warnlinie
- **Warden:** Traktorkegel, der Waffenstufe, Drohne oder Schild stiehlt (abschiessen = Beute zurück)
- **Commander:** führt Eskorte-Angriffe an

**Adaptive KI (Direktor):** Wählt Angriffe nach Spielerverhalten. Wer stillsteht („campt“), bekommt mehr Zangenangriffe, Strahlen und Strafing. Wer am Rand klebt, wird in die Zange genommen. Wer dominiert, bekommt mehr Kamikaze- und Schwarmangriffe. Gezielte Schüsse halten vor (Lead-Targeting).

**Steigender Schwierigkeitsgrad:** Mit jeder Welle steigen Angriffsfrequenz, Zahl gleichzeitiger Angreifer, Geschoss- und Fluggeschwindigkeit sowie Zielgenauigkeit. Ab Welle 4 gibt es Elite-Gegner mit Extra-Panzerung, ab Welle 5 weichen Angreifer Schüssen aus. Sind nur noch wenige Gegner übrig, greifen sie aggressiver an. Alle 5 Wellen kommt der Boss **KOLOSS** mit Geschütztürmen, Kernschild und drei Phasen (Fächer, Ringsalven, Schwenklaser, Spiralen).

**Progression:** Waffenstufen 1–5, Schild, Drohnen-Wingmen, Nova-Bomben, Kettenmultiplikator bis x8, Overdrive (Schnellfeuer und durchschlagende Schüsse), Extra-Leben, Bonus für Trefferquote und für eine Welle ohne Treffer, lokaler Rekord.

## Projektstruktur

```
index.html        Einstieg
js/gfx.js         Palette, Sprites, Partikel, Hintergrund
js/audio.js       Synthesizer-Soundeffekte und Musik-Sequencer
js/entities.js    Spieler, Gegner, Formation, Boss
js/director.js    Schwierigkeitskurve, Wellenaufbau, Taktiken, KI-Direktor
js/game.js        Spielschleife, Eingabe, Kollisionen, HUD, Screens
```

## Debug-Parameter (für Tests)

`?wave=7` startet in Welle 7, `?god` macht unverwundbar, `?bot` aktiviert einen einfachen Autopiloten, `?speed=3` lässt das Spiel schneller laufen und `?autostart` überspringt den Titelbildschirm.
