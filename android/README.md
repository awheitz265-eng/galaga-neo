# Nova Swarm für Android (Fold)

Native Kotlin-App ohne WebView und ohne Spiel-Engine. Spielregeln und Gegner entsprechen der Browser-Version im Hauptverzeichnis. Läuft ab Android 10 (API 29), braucht kein Internet und nur die Berechtigung für Vibration.

## Displays

| Haltung | Layout |
|---|---|
| Aussendisplay | Spielfeld oben, Daumenzone mit DASH, NOVA und Pause darunter |
| Aufgeklappt | Spielfeld in voller Höhe, Knöpfe an beiden Rändern |
| Halb geklappt auf dem Tisch | Spielfeld über dem Scharnier, Steuerung darunter |

Auf- oder Zuklappen pausiert das laufende Spiel und ordnet es neu an. Das Spielfeld bleibt immer 600 × 800 Einheiten, Rekorde sind also auf allen Displays vergleichbar.

## Steuerung

- **Ziehen** (irgendwo): Schiff bewegen, feuert automatisch
- **DASH** oder Doppeltipp: Sprint, kurz unverwundbar
- **NOVA**: Bombe
- **Zurück**: Pause
- **Tastatur**: Pfeile/WASD, Leertaste, Shift (Dash), X (Bombe), F (Autofeuer), P, M
- **Gamepad**: Stick/Steuerkreuz, A (Feuer), X (Dash), B (Bombe), Y (Autofeuer), Start (Pause)

## Bauen

Benötigt JDK 17 oder neuer und das Android SDK 36 (`ANDROID_HOME` setzen oder den Ordner in Android Studio öffnen).

```
./gradlew assembleRelease      # APK: app/build/outputs/apk/release/app-release.apk
./gradlew testDebugUnitTest    # Tests, Bildschirmfotos landen in app/build/shots
```

Die APK wird mit dem Debug-Schlüssel des jeweiligen Rechners signiert. Ein Update lässt sich nur über eine App mit demselben Schlüssel installieren, sonst muss sie zuerst deinstalliert werden (der Rekord geht dabei verloren).

## Aufbau

```
Core, Fx, Entities, Director, Game   Spiellogik, frei von Android-Abhängigkeiten
Synth, AudioOut                      Synthesizer und Tonausgabe
ScreenLayout                         Anordnung je Display und Klappzustand
Sprites, Renderer                    Grafik
GameView, MainActivity               Spielschleife, Eingabe, Falt-Erkennung
```

Schrift: Nunito Sans, SIL Open Font License (`licenses/NunitoSans-OFL.txt`).
