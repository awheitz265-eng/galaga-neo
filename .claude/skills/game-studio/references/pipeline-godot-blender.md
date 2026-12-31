# Pipeline Godot 4 + Blender ohne Bildschirm

Erprobt im Dezember 2026 in einem Linux-Cloud-Container ohne GPU mit Godot 4.7.2, `bpy` 5.3.1 (Python 3.13), numpy, scipy, soundfile, Pillow, Android-SDK. Andere Versionen können abweichen: Optionsnamen im Zweifel mit `godot --help` und der Doku der installierten Version prüfen statt aus dem Gedächtnis.

## Inhalt

1. Grundaufbau eines Projekts
2. Modelle aus Blender per Skript
3. Material und Bewegung im Shader
4. Texturen und Hintergründe
5. Klang erzeugen und einbinden
6. Tests ohne Bildschirm
7. Prüfbilder ohne GPU
8. Android-Export und Emulator
9. Fallstricke

## 1 Grundaufbau

```
spiel/
  project.godot
  scripts/     Logik als reine Klassen (RefCounted) + Darstellung (Node3D), getrennt
  shaders/     .gdshader (die erzeugten .gdshader.uid mit einchecken)
  models/      .glb + .import (erzeugt von tools/)
  textures/ audio/ fonts/ icons/
  tools/       build_models.py, build_audio.py, build_icon.py  – erzeugen alle Inhalte neu
  tests/       logic_test.gd
  screenshots/ Prüfbilder für README und Auftraggeber
```

Erzeugte Inhalte liegen im Repository, damit das Projekt ohne Blender baut; die Skripte in `tools/` sind die Quelle. `.gitignore`: `.godot/`, `build/`, `*.apk`, `__pycache__/`, Zugangsdaten.

Die Spiellogik rechnet in einem festen 2D- oder 3D-Spielfeld mit fester Schrittweite (`frame(dt)`), die Darstellung liest nur den Zustand. Das macht Logiktests, Bots und Prüfbilder zu einem bestimmten Spielzeitpunkt möglich.

## 2 Modelle aus Blender per Skript

`pip install bpy` liefert Blender als Python-Modul; kein Fenster nötig. Bewährt hat sich ein kleiner Baukasten über `bmesh`:

- **Rotationskörper** mit elliptischem Querschnitt und Profilkurve für Rümpfe, Körpersegmente, Hörner.
- **Ellipsoide**, **Röhren entlang von Punktfolgen** (Beine, Fühler, Kabel), **flache Polygone** (Flügel, Flossen), **Lofts** zwischen Querschnitten, gespiegelt über die Mittelachse.
- Glätten per Normalen, harte Kanten gezielt; Facettenaugen o. Ä. bewusst flach schattiert.
- Export: `bpy.ops.export_scene.gltf(filepath=…, export_format="GLB")`, je Modell eine Datei.

Verwendete Grössenordnung im Referenzprojekt: 1'000–2'000 Dreiecke je Standardfigur, 4'000–5'000 für einen Boss, Dutzende Figuren gleichzeitig. Ob das auf dem Zielgerät flüssig läuft, wurde nicht gemessen – als Startwert nehmen und vom Auftraggeber auf dem Gerät bestätigen lassen. `scripts/glb_stats.py` zeigt die Zahlen.

**Paletten-UV statt Texturen je Modell.** Eine 64×1-Pixel-Palette, die UV-x-Koordinate jeder Fläche zeigt auf eine Farbzelle, die UV-y-Koordinate wählt in Bändern die Materialklasse (z. B. Chitin, Chrom, Leuchtend, Matt). Ergebnis: ein einziges Material für alle Figuren, wenige Draw-Calls, Farben zentral änderbar. Achtung: glTF spiegelt V; in Blender `v = 1 - …` setzen.

**Zusatzdaten je Ecke** (z. B. Abstand zum Flügelgelenk, Schlagfrequenz) in einer zweiten UV-Ebene ablegen; sie kommt in Godot als `UV2` im Shader an. Eigene JSON-Dateien neben dem Modell werden nicht mit importiert.

Ausrichtung festlegen und überall gleich halten (z. B. Nase nach −Z, Y oben), sonst wird jede Figur einzeln gedreht.

Nach jedem neuen Modell: Nahaufnahme im Spiel rendern und ansehen (Abschnitt 7). Proportionen stimmen selten beim ersten Mal.

## 3 Material und Bewegung im Shader

Ein `shader_type spatial`-Shader für alle Figuren:

- Farbe aus der Palette (`uniform sampler2D palette : source_color, filter_nearest`), Materialklasse aus `UV.y`.
- **Metallischer Glanz**: hohe `METALLIC`, niedrige `ROUGHNESS`, dazu `CLEARCOAT`; Schillern (Dünnschicht) über Fresnel-Term und Kosinus-Farbpalette.
- **Leuchtende Teile** über `EMISSION`, mit leichtem Pulsieren.
- **Varianten ohne neue Modelle**: `uniform float hue` dreht den Farbton (Grautöne ausnehmen). So entstehen aus einem Boss fünf.
- Spiegelungen brauchen etwas zum Spiegeln: farbiger Himmel/Umgebung im `Environment`, auch wenn der Hintergrund eigene Geometrie ist.

**Bewegung im Vertex-Shader** statt Skelettanimation, wo es reicht: Flügelschlag als Drehung um das Gelenk (`UV2.x` = Abstand, `UV2.y` = Frequenz), Atmen, Wackeln. Kostet nichts auf der CPU und läuft für hundert Figuren gleichzeitig. Durchscheinende Flächen: `render_mode cull_disabled, depth_draw_never`.

**Trefferblitz** als zweites, additives Material (`material_overlay`), das Flügel per `discard` auslässt.

Gemeinsame Materialien teilen; nur wer eigene Parameter braucht (Boss-Farbton), bekommt ein Duplikat.

## 4 Texturen und Hintergründe

- Nebel, Planeten, Icons lassen sich mit Blender-Cycles auf der CPU rendern (wenige Samples reichen für weiche Motive) oder direkt mit numpy/Pillow erzeugen.
- Farbvarianten je Abschnitt über einen Farbton-Parameter im Hintergrund-Shader und weiches Überblenden beim Abschnittswechsel.
- Helligkeiten summieren sich: Hintergrundobjekte im Shader deutlich abdunkeln und am Prüfbild kontrollieren, sonst überstrahlen sie das Spielgeschehen.
- App-Icon: 512er-Bild plus adaptive Ebenen (Vordergrund mit Motiv in den mittleren zwei Dritteln, Hintergrundfläche).

## 5 Klang

Erzeugung mit Python, ohne Audiogerät:

- Oszillatoren mit Bandbegrenzung (PolyBLEP), Rauschen, Hüllkurven, gleitende Filter (`scipy.signal`), Hall per Faltung mit synthetischer Impulsantwort, Echo, Sättigung (`tanh`).
- Effekte als WAV schreiben (`soundfile`), Stille am Ende abschneiden; Musik als Ogg Vorbis.
- Musikschleifen im Ringpuffer rechnen (Hall und Echo laufen über die Naht), dann ist die Schleife nahtlos.
- Abmischen: Bass nicht zu tief und nicht zu laut (Handy-Lautsprecher geben unter etwa 150 Hz wenig wieder – Erfahrungswert, nicht gemessen), Hochpass gegen Rumpeln, Spitzen knapp unter 0 dB.
- Prüfen: `scripts/audio_check.py audio/*.wav` und `scripts/audio_check.py --loop audio/*.ogg`.

Einbindung in Godot 4:

- WAV wird beim Import komprimiert (in den `.import`-Dateien dieses Projekts `compress/mode=2`, QOA). Ogg-Schleifen: `stream.loop = true` zur Laufzeit setzen oder im Import aktivieren.
- Busse zur Laufzeit anlegen (`AudioServer.add_bus`, `set_bus_name`, `set_bus_send`), auf dem Master ein `AudioEffectHardLimiter`.
- Mehrere `AudioStreamPlayer` als Pool für Effekte; häufige Klänge in der Rate begrenzen, leichte Tonhöhenstreuung gegen Maschinengewehr-Effekt.
- Musikwechsel mit kurzem Aus- und Einblenden.

## 6 Tests ohne Bildschirm

```bash
godot --headless --path . --import                 # einmal nach neuen Dateien
godot --headless --path . -s tests/logic_test.gd   # Skript: extends SceneTree, Tests in _init(), am Ende quit(Fehlerzahl)
```

Bewährte Prüfungen:

- Aufbau: Sonderlevel an den richtigen Stellen, Abschnittsgrenzen, Schwierigkeitsgrössen steigen monoton.
- **Durchspiel-Bot**: einfache Steuerregel, wahlweise unverwundbar, spielt alle Level mit fester Schrittweite. Misst Spielzeit je Level, findet endlose oder unschaffbare Level und Abstürze im späten Spiel.
- Spielende, Rekord speichern und laden, Neustart, Pause, jede Eingabeart.
- Rauchtest der Darstellung: `godot --headless --path . -- --shot=- --smoke --time=240` (siehe `assets/shot_hook.gd`). Fängt Skriptfehler in der Darstellung, die der Logiktest nicht sieht.

Ausgabe nach `SCRIPT ERROR`, `Parse Error`, `ERROR` durchsuchen; Exit-Code prüfen.

## 7 Prüfbilder ohne GPU

`scripts/shot.sh <projekt> <bild.png> <BxH> [Argumente]` startet Godot unter Xvfb mit Software-Vulkan (lavapipe) und dem Renderer «Mobile». Das Spiel wertet die Argumente nach `--` aus (`assets/shot_hook.gd`), stellt den gewünschten Zustand her, rechnet die Spielzeit mit fester Schrittweite vor und speichert das Bild.

Nützliche eigene Argumente: `--scene=` (Titel, Spiel, Ende, Sieg), `--level=`, `--time=`, `--seed=`, `--demo` (alle Sonderfälle gleichzeitig zeigen), `--zoom=`/`--look=` (Nahaufnahme einer Stelle, Oberfläche ausgeblendet), `--dp=` (Pixeldichte des Zielgeräts).

- Jedes Zielformat rendern (bei Faltgeräten zu- und aufgeklappt).
- Bilder mit `scripts/contact_sheet.py` bündeln und mit dem Read-Werkzeug **ansehen**. Auf Lesbarkeit, Überstrahlung, abgeschnittene Oberfläche, leere Flächen, Stilbrüche achten.
- Software-Rendering ist langsam (ein Bild kann über eine Minute brauchen) und sagt nichts über die Bildrate auf dem Gerät.
- Die Prüfläufe schreiben in den lokalen Spielstand der Testumgebung; das betrifft nicht das Gerät des Auftraggebers.

## 8 Android-Export und Emulator

Voraussetzungen: Exportvorlagen passend zur Godot-Version, Android-SDK (platform-tools, build-tools), JDK. In den Editor-Einstellungen (`~/.config/godot/editor_settings-4.x.tres`) `export/android/android_sdk_path` und `export/android/java_sdk_path` setzen.

```bash
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=…  GODOT_ANDROID_KEYSTORE_RELEASE_USER=…  GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=…
godot --headless --path . --export-release "Android" build/spiel.apk
aapt2 dump badging build/spiel.apk | grep -E "^package|native-code"     # Paketname, Version, Architektur
apksigner verify --print-certs build/spiel.apk | head -1                 # Signatur
```

- Gleicher Paketname, gleiche Signatur und höherer `version/code` → die App installiert sich als Update. Jede ausgelieferte Fassung zählt `version/code` hoch.
- Der Debug-Schlüssel genügt zum Installieren von Hand; für einen Store braucht es einen eigenen Schlüssel des Auftraggebers. Schlüssel und Passwörter nie einchecken.
- Tests, Werkzeuge und Prüfbilder vom Export ausschliessen.
- Zweite Exportvorgabe für den Emulator: Architektur x86_64 und `command_line/extra_args="--rendering-driver opengl3 --rendering-method gl_compatibility"`.

**Emulator ohne Hardware-Beschleunigung** (kein KVM): startete nur mit `ANDROID_I_WANT_MY_TCG=yes emulator -avd <name> -no-window -no-audio -no-snapshot -accel off -gpu swiftshader_indirect -no-boot-anim`, Start dauert Minuten, eine Installation über eine Minute. Brauchbar für: App startet, erreicht Titel, reagiert auf Tipp (`adb shell input tap x y`), kein Absturz (`adb logcat -d -s godot:V`). Nicht brauchbar für die Bildbeurteilung: Vulkan-Bilder werden nicht angezeigt, und unter dem Software-OpenGL scheiterten aufwendige Shader an `GL_MAX_FRAGMENT_UNIFORM_VECTORS`. Emulator am Ende wieder beenden (`adb emu kill`).

## 9 Fallstricke

- **GDScript-Lambdas** erfassen lokale Variablen als Wert: Zuweisungen an erfasste Variablen wirken aussen nicht. Stattdessen Elemente eines Arrays oder Dictionary ändern.
- **Pausierter Baum** dunkelt je nach Oberfläche das Bild ab – für Nahaufnahmen die Kamera verstellen statt zu pausieren.
- **Helligkeit** addiert sich aus Umgebungslicht, Emission und Glow; ein Objekt wirkt im Spiel oft viel heller als im Modell. Immer am Prüfbild einstellen.
- **Farbdrehung** kann einzelne Abschnitte schmutzig wirken lassen (Oliv, Braun). Alle Varianten nebeneinander rendern und die Farbtöne von Hand wählen.
- **Balance per Bot** vor der Auslieferung neu messen, wenn Lebenspunkte oder Schaden geändert wurden; ein Boss, der den Bot fast drei Minuten kostet, ist zu zäh.
- **Headless-Warnungen** der Engine (z. B. zu Linien-Kantenglättung) von echten Fehlern unterscheiden; echte Fehler tragen `SCRIPT ERROR` oder kommen aus eigenen Dateien.
- **Web-Export** in Godot 4 läuft nur mit dem Renderer «Compatibility» (WebGL 2); Shader und Effekte dafür eigens prüfen.
