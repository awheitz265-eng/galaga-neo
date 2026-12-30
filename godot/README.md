# Nova Swarm 3D (Godot 4 + Blender)

3D-Fassung von **Nova Swarm** für Faltgeräte (und alle anderen Android-Geräte ab Android 7). Spielmechanik und adaptive Schwarm-KI stammen aus der Browser-Version. Die Darstellung ist eigenständig: Der Schwarm besteht aus Insekten mit metallisch schillerndem Chitinpanzer und schlagenden Flügeln, dazu Echtzeitlicht, Bloom, Partikel und ein Weltraum-Hintergrund mit Tiefe.

**Kampagne:** 50 Level in fünf Zonen mit stetig steigendem Schwierigkeitsgrad. Alle zehn Level wartet eine Hornissenkönigin mit zwei Wächterwespen; nach der fünften Königin (Level 50) ist das Spiel gewonnen.

| Gegner | Vorbild | Verhalten |
|---|---|---|
| FLIEGE | Goldfliege | Sturzflug und Schwarmketten |
| WESPE | Wespe | Tiefflug mit Salven |
| LIBELLE | Libelle | Zickzack-Sturz |
| KÄFER | Nashornkäfer | gepanzert, Fächerfeuer |
| HUMMEL | Hummel | legt Splitterminen (Eikapseln) |
| MOSKITO | Stechmücke | Stechstrahl nach Warnlinie |
| MANTIS | Gottesanbeterin | Fangkegel stiehlt Waffen |
| HORNISSE | Hornisse | führt Eskorten an |
| Königin (Boss) | Hornissenkönigin | drei Phasen, fünf Farbvarianten |

| | |
|---|---|
| Engine | Godot 4.7.2 (Renderer «Mobile», Vulkan) |
| Modelle & Texturen | Blender 5.3 – vollständig per Skript erzeugt (`tools/build_models.py`, Insekten in `tools/insects.py`) |
| App-Icon | Blender/Cycles-Rendering des Spielerschiffs (`tools/build_icon.py`) |
| Klang | vorab gerenderter Stereo-Synthesizer mit Hall und Echo (`tools/build_audio.py`): 23 Klänge, 8 Musikstücke (Titel, je Zone, zwei für die Königinnen) |
| Paket | `ch.pvcomp.novaswarm3d` – lässt sich neben der Kotlin-App aus `../android` installieren |

**Farben:** Die Spielwelt (Insekten, Geschosse, Effekte, Nebel, Planet) ist bewusst bunt und verwendet keine PVCOMP-Farben. Oberfläche (Anzeigen, Knöpfe), App-Icon und das eigene Schiff bleiben im PVCOMP Corporate Design (#005064, #f07c01, #253c48, #918277, #027987, #46bdcf), Schrift Nunito Sans (SIL OFL, siehe `fonts/NunitoSans-OFL.txt`).

## Technik der Insekten

- Jedes Insekt ist **ein** Mesh mit zwei Materialien (Körper, Flügel), 1’400–2’100 Dreiecke; die Königin hat rund 4’500.
- Körper: Farbe und Oberflächenart stecken in den UV-Koordinaten und werden aus `textures/palette.png` gelesen (`shaders/bug.gdshader`): schillerndes Chitin mit Klarlack, Chrom (Beine, Zangen, Stachel), selbstleuchtende Facettenaugen. Alle Insekten teilen sich so ein Material.
- Flügel: durchscheinende Membran mit berechneten Adern; der Flügelschlag entsteht im Vertex-Shader (`shaders/wing.gdshader`), kostet also keine Rechenzeit auf der CPU.

## Bedienung

- **Ziehen** irgendwo auf dem Bildschirm steuert das Schiff (relativ, der Finger verdeckt es nicht); es feuert dabei automatisch.
- **DASH** (Knopf oder Doppeltipp): kurzer Ausweichsprung, währenddessen unverwundbar.
- **NOVA**: Bombe – löscht alle Geschosse und trifft alle Gegner.
- **Pause**-Knopf bzw. Zurück-Taste; im Titel/Pause schaltet derselbe Knopf den Ton.
- Tastatur/Gamepad: Pfeile/WASD bzw. Steuerkreuz/Stick, Leertaste/A feuern, Shift/X Dash, X/B Bombe, P/Start Pause, F Dauerfeuer, M Ton.

## Faltgeräte

Das Spielfeld bleibt immer 600 × 800 (3:4), damit Rekorde auf beiden Displays vergleichbar sind.

- **Zugeklappt (Aussendisplay, hoch):** Spielfeld oben, Daumenzone mit DASH/NOVA/Pause darunter.
- **Aufgeklappt (fast quadratisch):** Spielfeld mittig in voller Höhe, DASH/NOVA an beiden Rändern.
- **Auf-/Zuklappen im Spiel:** Die App startet nicht neu; das Spiel pausiert, Kamera und Bedienelemente richten sich neu aus.

Nicht umgesetzt: der «Tabletop»-Modus der Kotlin-App (halb gefaltet, Spielfeld über dem Scharnier). Godot liefert die Scharnierlage nicht ohne eigenes Android-Plugin.

## Aufbau

```
project.godot, main.tscn     Projekt; die Szene wird komplett im Code aufgebaut
scripts/game.gd …            Spiellogik (reine Datenklassen, ohne Grafik testbar)
scripts/world.gd             3D-Szene: Kamera, Licht, Modelle, Geschosse, Effekte
scripts/hud.gd               Anzeigen, Titel/Pause/Ende, Touch-Knöpfe
scripts/layout.gd            Bildschirmaufteilung je Fensterform
scripts/sound.gd             Klänge und Musikschleifen
scripts/main.gd              Einstieg, Eingabe, Speichern, Prüfhilfen
shaders/                     Insektenpanzer, Flügel, Nebel, Planet, Sterne, Leuchtpunkte, Strahlen, Schild
models/, textures/, audio/   erzeugte Dateien (aus tools/ reproduzierbar)
tools/                       Blender- und Audio-Skripte
tests/logic_test.gd          Test der Spiellogik mit Autopilot
```

## Bauen

Voraussetzungen: Godot 4.7.x mit Android-Exportvorlagen, Android SDK (platform-tools, build-tools), JDK 17+. In Godot unter *Editor → Editor-Einstellungen → Export → Android* SDK- und Java-Pfad eintragen.

```bash
# Erzeugte Dateien neu bauen (optional; sie liegen im Repository)
pip install bpy numpy pillow scipy soundfile
python3 tools/build_models.py     # Modelle (.glb) und Texturen
python3 tools/build_icon.py       # App-Icon
python3 tools/build_audio.py      # Klänge und Musik

# Import, Tests, Export
godot --headless --path . --import
godot --headless --path . -s tests/logic_test.gd
godot --headless --path . -- --shot=- --smoke --scene=play --time=240     # Rauchtest der Darstellung

export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=…/mein.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=…
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=…
mkdir -p build
godot --headless --path . --export-release "Android" build/nova-swarm-3d.apk
```

Die Vorgabe «Android-Emulator» baut dieselbe App für x86_64 und startet sie mit OpenGL statt Vulkan: Der Android-Emulator ohne GPU kann Vulkan-Bilder nicht anzeigen. Sie dient nur zum Prüfen von Eingabe, Layoutwechsel und Lebenszyklus.

Prüfbilder ohne Gerät (Linux, Vulkan – auch Software-Vulkan «lavapipe»):

```bash
godot --path . --rendering-method mobile --resolution 1080x2520 -- --shot=bild.png --scene=play --wave=6 --time=8 --dp=2.6 --demo
godot --path . --rendering-method mobile --resolution 1200x1200 -- --shot=nah.png --scene=play --wave=10 --time=6 --zoom=2.6 --look=300,130   # Nahaufnahme
```

## Stand der Prüfung

Geprüft (ohne echtes Gerät):

- `tests/logic_test.gd`: Boss genau in Level 10/20/30/40/50, Schwierigkeitswerte steigen von Level zu Level nie ab, ein unverwundbarer Autopilot spielt alle 50 Level bis zum Siegbildschirm; dazu Spielende, Rekord speichern, Neustart, Pause, Steuerung, Bombe.
- Rauchtests der Darstellung (Level 1–10 über 240 s, Level 45–48, Level 50, Spielende) ohne Skriptfehler.
- Prüfbilder mit Software-Vulkan (Renderer «Mobile») für Titel, Spiel, alle Gefahrenzonen, Königin, Sieg und Spielende in beiden Layouts; siehe `screenshots/`.
- Klang: Pegel, Frequenzverteilung und Nahtstelle der Musikschleifen rechnerisch geprüft (`tools/build_audio.py` gibt die Werte aus).
- APK: Paketname, Version 1.1 (Code 2), arm64-v8a, Signatur.
- Android-Emulator (Android 12, x86_64, ohne GPU): Der Test-Build mit OpenGL startet, erreicht den Titel und wechselt nach einem Tipp ins Spiel; kein Absturz, kein Skriptfehler im Log. Das Bild liess sich dort nicht beurteilen (der Software-Renderer des Emulators kann einen Teil der Shader nicht übersetzen). Der Vulkan-Build wurde im Emulator nur in Version 1.0 gestartet.

Nicht geprüft: Ausführung von Version 1.1 auf einem echten Faltgerät, Bildrate mit den aufwendigeren Insektenmodellen, Wärme und Akkuverbrauch, Vibration. Der Klang wurde nicht angehört, nur gemessen. Ob Level 41–50 für Menschen fair spielbar sind, ist nicht erprobt: Der Autopilot im Test ist unverwundbar.
