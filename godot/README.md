# Nova Swarm 3D (Godot 4 + Blender)

3D-Fassung von **Nova Swarm** für Faltgeräte (und alle anderen Android-Geräte ab Android 7). Spielregeln, Gegner, Wellen und die adaptive Schwarm-KI stammen 1:1 aus der Browser-Version; neu ist die Darstellung: echte 3D-Modelle, PBR-Materialien, Echtzeitlicht, Bloom, Partikel und ein Weltraum-Hintergrund mit Tiefe.

| | |
|---|---|
| Engine | Godot 4.7.2 (Renderer «Mobile», Vulkan) |
| Modelle & Texturen | Blender 5.3 – vollständig per Skript erzeugt (`tools/build_models.py`) |
| App-Icon | Blender/Cycles-Rendering des Spielerschiffs (`tools/build_icon.py`) |
| Klang | vorab gerenderter Synthesizer (`tools/build_audio.py`), gleiche Rezepte wie die Browser-Version |
| Paket | `ch.pvcomp.novaswarm3d` – lässt sich neben der Kotlin-App aus `../android` installieren |

Farben nach PVCOMP Corporate Design (#005064, #f07c01, #253c48, #918277, #027987, #46bdcf), Schrift Nunito Sans (SIL OFL, siehe `fonts/NunitoSans-OFL.txt`).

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
shaders/                     Nebel, Sterne, Leuchtpunkte, Strahlen, Schild, Flammen
models/, textures/, audio/   erzeugte Dateien (aus tools/ reproduzierbar)
tools/                       Blender- und Audio-Skripte
tests/logic_test.gd          Test der Spiellogik mit Autopilot
```

## Bauen

Voraussetzungen: Godot 4.7.x mit Android-Exportvorlagen, Android SDK (platform-tools, build-tools), JDK 17+. In Godot unter *Editor → Editor-Einstellungen → Export → Android* SDK- und Java-Pfad eintragen.

```bash
# Erzeugte Dateien neu bauen (optional; sie liegen im Repository)
pip install bpy numpy pillow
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
```

## Stand der Prüfung

Geprüft (ohne echtes Gerät):

- `tests/logic_test.gd`: Autopilot spielt Wellen 1–16 inklusive Boss, Spielende, Neustart, Pause, Steuerung, Bombe.
- Rauchtest der Darstellung über 240 s Spielzeit ohne Skriptfehler.
- Prüfbilder mit Software-Vulkan (Renderer «Mobile») für Titel, Spiel, Boss, Gefahrenzonen, Pause und Spielende in beiden Layouts.
- Android-Emulator (Android 12, x86_64): Die Vulkan-APK startet mit «Vulkan – Forward Mobile» bis zum Titel; der Test-Build mit OpenGL bestätigt Tippen zum Start, Pause-Knopf, Layoutwechsel beim Ändern der Displaygrösse (pausiert, kein Neustart), Zurück-Taste und Home/Fortsetzen. Das Bild selbst liess sich im Emulator nicht beurteilen.

Nicht geprüft: Ausführung auf einem echten Faltgerät, Bildrate, Wärme und Akkuverbrauch, Vibration, Ton auf dem Gerät.
