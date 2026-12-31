# Freie Werkzeuge für Spiele

**Stand: 31.12.2026.** Preise, Kontingente und Lizenzen ändern sich. Vor einer Nutzung, bei der die Lizenz zählt (Veröffentlichung, Verkauf), die Quelle neu öffnen.

**Wie belastbar ist eine Zeile?**

- **[P]** Primärquelle geöffnet (Lizenzdatei, README, Paketindex, offizielle Doku-Quelle).
- **[S]** nur Auszug aus einer Websuche; die Seite selbst war aus der Rechercheumgebung nicht erreichbar. Als Hinweis behandeln, nicht als Tatsache.
- **[T]** in der Cloud-Umgebung selbst ausgeführt (Dezember 2026).

## Inhalt

1. Kurzempfehlung
2. Engine und 3D
3. KI-3D-Generatoren (Dienste)
4. KI-3D-Modelle zum Selbstbetrieb
5. Freie Bibliotheken für Modelle, Texturen, Schriften
6. 2D- und Level-Werkzeuge
7. Godot-Erweiterungen
8. Klang: Synthese und Werkzeuge
9. Klang: Bibliotheken
10. Klang: KI-Dienste und -Modelle
11. Godot-Audiofunktionen
12. Lautheit
13. Test und Vertrieb
14. Netz und Zugänge

## 1 Kurzempfehlung

Ohne Kosten, ohne Lizenzrisiko und vollständig skriptbar:

- **Godot 4** + **Blender als Python-Modul (`bpy`)** für alles Sichtbare, eigene Shader für Material und Bewegung.
- **Eigene Klangsynthese** mit numpy/scipy/soundfile; für Instrumente FluidSynth mit GeneralUser GS; für Retro-Effekte jsfxr.
- **CC0-Bibliotheken** (Poly Haven, ambientCG, Kenney) für Texturen, HDRIs, Requisiten.
- KI-Generatoren nur gezielt: Kein geprüfter Dienst bietet gratis eine API, und viele Gratis-Tarife schliessen kommerzielle Nutzung aus oder verlangen Namensnennung.

## 2 Engine und 3D

| Werkzeug | Lizenz / Kosten | Skriptbar ohne Bildschirm | Beleg |
|---|---|---|---|
| Godot | MIT, gratis. Neueste stabile Fassung laut Releases: 4.8 (10.12.2026); in der Cloud-Umgebung lief 4.7.2 | ja: `--headless`, `--import`, `--export-release` | [P] github.com/godotengine/godot/releases · [T] |
| Blender | GPL, gratis; neueste Tags v5.3.1 (7.12.2026). Dass Erzeugnisse dem Nutzer gehören: [S] | ja: `-b`, `-P skript.py` | [P] github.com/blender/blender/tags |
| `bpy` (PyPI) | GPL-3.0; 5.3.1 verlangt genau Python 3.13 | ja: `pip install bpy` | [P] pypi.org/project/bpy · [T] |
| ImageMagick, Pillow, ffmpeg | frei | ja | [T] installiert |
| Krita | GPLv3 | Export per Kommandozeile im Quellcode vorhanden | [P] |
| GIMP | GPL | `--no-interface`, `--batch` | [P] |
| Material Maker | MIT | Kommandozeile nicht belegt | [P] nur Lizenz |

## 3 KI-3D-Generatoren (Dienste)

Alle Tarifangaben **[S]** – vor Gebrauch auf der Preisseite prüfen.

| Dienst | Gratis-Tarif | Lizenz im Gratis-Tarif | API |
|---|---|---|---|
| **Meshy** | 100 Credits/Monat, wenige Downloads | CC BY 4.0: Nutzung mit Namensnennung; privat erst ab Pro | **nur ab Pro** – das steht auch im README des offiziellen MCP-Servers **[P]** (github.com/meshy-dev/meshy-mcp-server) |
| Tripo | 200–300 Credits/Monat | Angaben widersprüchlich; öffentliche Modelle CC BY 4.0 | separat abgerechnet |
| Rodin / Hyper3D | wenige private Assets | kommerziell laut Hersteller erst ab Bezahltarif | nur teure Tarife |
| Sloyd | Gast-Tarif | nur private Nutzung | separat, Prepaid |

Folgerung: Mit Gratis-Tarifen kann Claude diese Dienste **nicht selbst ansteuern**. Der gangbare Gratis-Weg: Der Auftraggeber erzeugt ein Modell im Browser, lädt es als GLB herunter und gibt es ins Repository; Claude prüft (`scripts/glb_stats.py`), vereinfacht, richtet aus, vereinheitlicht das Material und vermerkt die Namensnennung. Mit einem bezahlten Meshy-Tarif: Schlüssel über das Zugangsdaten-Werkzeug hinterlegen, Host freigeben, dann API oder Meshy-Plugin (siehe `orchestrierung.md`).

## 4 KI-3D-Modelle zum Selbstbetrieb

Lizenzen aus den Lizenzdateien der Repositories **[P]**; die Lizenzen der Gewichte auf Hugging Face wurden nicht geprüft.

| Modell | Lizenz | GPU-Bedarf laut README |
|---|---|---|
| TRELLIS / TRELLIS.2 (Microsoft) | MIT | NVIDIA, mind. 16 GB / 24 GB |
| TripoSR | MIT | etwa 6 GB VRAM; CPU nicht zugesagt |
| InstantMesh | Apache-2.0 | CUDA empfohlen |
| Stable Fast 3D | Stability Community License: gratis bis 1 Mio. USD Jahresumsatz, kommerziell mit Registrierung | **CPU-Betrieb vorgesehen** |
| Hunyuan3D-2 / 2.1 (Tencent) | Tencent Community License: **gilt nicht in EU, UK, Südkorea**, auch nicht für die dortige Nutzung der Erzeugnisse | 6–29 GB VRAM |

In einem Container ohne GPU ist praktisch nur Stable Fast 3D denkbar (nicht ausprobiert), und nur, wenn der Host für die Gewichte freigegeben ist. Hunyuan3D wegen der Gebietsklausel für ein in Europa vertriebenes Spiel meiden; rechtlich nicht beurteilt.

## 5 Freie Bibliotheken

| Quelle | Lizenz | Zugriff per Skript | Beleg |
|---|---|---|---|
| Poly Haven (Modelle, Texturen, HDRIs) | CC0; API gratis ohne Schlüssel, eigener User-Agent verlangt | ja | [P] github.com/Poly-Haven/Public-API (ToS.md) |
| ambientCG (PBR-Texturen) | CC0 | API vorhanden, Details offen | [S] |
| Kenney (Modelle, 2D, Klang) | CC0 | – | [S] |
| Quaternius (Low-Poly-Modelle) | je Paket CC0 oder eigene Lizenz ohne Weiterverkauf als Asset | – | [S] |
| Mint «free-3d-models» (rund 2'000 Modelle, teils KI-erzeugt) | CC0 1.0 | als Claude-Plugin, ohne Konto | [P] github.com/mintdotgg/free-3d-models |
| OpenGameArt | je Asset: CC0, CC-BY, CC-BY-SA, OGA-BY, GPL – **Copyleft beachten** | – | [S] |
| Sketchfab | CC je Modell, Urheber nennen; Download-API nur mit Konto | bedingt | [S] |
| Mixamo (Figuren, Animationen) | gratis mit Adobe-Konto; keine API belegt | nein | [S] |
| Google Fonts | je Schrift, meist SIL OFL 1.1 | ja (Git) | [P] github.com/google/fonts |
| godotshaders.com | je Shader CC0, MIT oder **GPL v3** | – | [S] |

## 6 2D- und Level-Werkzeuge

| Werkzeug | Lizenz | Hinweis | Beleg |
|---|---|---|---|
| Godot TileMapLayer / GridMap | Teil der Engine | Level als Daten oder aus MeshLibrary | [P] godot-docs |
| Tiled | GPL (Bibliothek BSD-2) | Kartenformat als Text, gut per Skript erzeugbar | [P] Lizenz |
| LDtk | MIT | 2D-Level-Editor | [P] Lizenz |
| TrenchBroom + func_godot | GPLv3 / MIT | 3D-Level aus Brushes | [P] Lizenz |
| Pixelorama | MIT | Pixel-Art, Stapel-Export per Kommandozeile | [P] |
| LibreSprite | GPLv2 | `--batch` laut Skript-Doku | [P] |
| Ink / Yarn Spinner | MIT | Godot-Anbindung braucht C#; C#-Projekte lassen sich in Godot 4 nicht ins Web exportieren | [P] |
| draw.io, Excalidraw | Apache-2.0 / MIT | Ablauf- und Levelskizzen als Datei | [P] |
| Machinations (Wirtschafts-Balancing) | Gratis-Tarif nicht geprüft | – | – |

Für Shooter, Arcade und ähnliche Spiele sind Level meist **Daten und Kurven im Code** – dann braucht es keinen Editor, sondern Tests (siehe `handwerk.md`).

## 7 Godot-Erweiterungen (alle MIT, Belege [P] aus den Repositories)

| Erweiterung | Wofür | Stand |
|---|---|---|
| Terrain3D | Gelände | v1.1.0 für Godot 4.5–4.8 |
| Phantom Camera | Kameraführung | Godot 4.4+ |
| LimboAI / Beehave | Verhaltensbäume, Zustandsautomaten | LimboAI 1.9.x für 4.8; Beehave 2.10+ für 4.5+ |
| Dialogic 2 | Dialoge | weiterhin Alpha |
| GUT / gdUnit4 | Testrahmen mit Kommandozeile | GUT 9.7.1 für 4.7; gdUnit4 für 4.7–4.8 |
| Jolt-Physik | – | seit Godot 4.4 eingebaut, Erweiterung überholt |

Erweiterungen nur einbauen, wenn sie eine echte Lücke schliessen; jede ist eine Abhängigkeit, die bei Engine-Updates brechen kann.

## 8 Klang: Synthese und Werkzeuge

| Werkzeug | Lizenz | Ohne Audiogerät nutzbar | Beleg |
|---|---|---|---|
| numpy, scipy, soundfile | BSD | ja – erprobter Standardweg | [T] |
| jsfxr (Retro-Effekte) | Unlicense | ja: npm-Paket mit `sfxr-to-wav` | [P] github.com/chr15m/jsfxr |
| pyfxr | BSD | pip; Stand 2022 | [P] |
| FluidSynth + SoundFont | LGPL | ja: `-F datei.wav -ni` | [P] |
| GeneralUser GS (SoundFont) | frei, auch kommerziell, ohne Namensnennung | über FluidSynth | [P] github.com/mrbumpy409/GeneralUser-GS |
| FluidR3 Mono (SoundFont) | MIT, Hinweis beilegen | über FluidSynth | [P] |
| SuperCollider | GPL-3 | ja: Nicht-Echtzeit-Rendering | [P] |
| pyo | LGPL-3 | ja: Offline-Server | [P] |
| pedalboard (Effekte, VST3-Host) | GPLv3 | ja | [P] |
| DawDreamer | GPLv3 | ja | [P] |
| LMMS | GPL-2 | `lmms render …`; Betrieb ohne Anzeige offen | [P] |
| mido, pretty_midi, librosa | MIT / ISC | ja | [P] |
| pyloudnorm | MIT | Lautheitsmessung nach BS.1770 | [S], Paket auf PyPI vorhanden [T] |
| Audacity | GPLv3 | **nein** – Skripte brauchen das laufende Programm | [P] |

GPL-Werkzeuge sind als Erzeuger unkritisch, dürfen aber nicht ins Spiel eingebaut werden.

## 9 Klang: Bibliotheken

| Quelle | Lizenz | Achtung | Beleg |
|---|---|---|---|
| Kenney Audio | CC0 | – | [S] |
| Sonniss GDC-Pakete | gebührenfrei, kommerziell, ohne Namensnennung | KI-Training untersagt | [S] |
| Pixabay | kommerziell ohne Namensnennung | kein Massen-Download, Content-ID-Ansprüche möglich | [S] |
| Freesound | je Klang CC0, CC BY oder CC BY-NC | **API gratis nur nicht-kommerziell** [P]; je Klang filtern | [P] API-Bedingungen |
| incompetech | CC BY 4.0 | Namensnennung Pflicht | [S] |
| Zapsplat (gratis) | kommerziell mit Nennung | nur MP3, Download-Bremse | [S] |
| BBC Sound Effects | nur privat, Bildung, Forschung | für Spiele im Vertrieb nicht nutzbar | nur Sekundärquellen |

## 10 Klang: KI

| Dienst / Modell | Gratis | Kommerziell im Gratis-Tarif | Beleg |
|---|---|---|---|
| ElevenLabs (Effekte, Musik) | 10'000 Credits/Monat, API vorhanden | **nein**, dazu Namensnennung | [S] |
| Stable Audio (Web) | 50 Credits/Monat | laut Auszug ja | [S] |
| Suno | 50 Credits/Tag | **nein**, auch nicht rückwirkend nach Upgrade | [S] |
| Udio | 10 Credits/Tag | **nein** | [S] |
| ACE-Step (Musik, offen) | – | Apache 2.0; auf GPU ausgelegt | [P] |
| Stable Audio Open | – | Community License bis 1 Mio. USD Umsatz | [S] |
| MusicGen / AudioGen (Meta) | – | **nein**: Gewichte CC-BY-NC | [P] |
| MMAudio, TangoFlux | – | **nein** | [P] |

## 11 Godot-Audiofunktionen (Doku-Quellen der Fassung 4.8, [P])

- Busse mit Effekten: Compressor (mit Sidechain für Ducking), Reverb, Delay, EQ, Filter, Chorus, Distortion, StereoEnhance u. a. **`AudioEffectHardLimiter`** als letzter Effekt auf dem Master empfohlen; der alte `Limiter` ist überholt.
- Adaptive Musik: `AudioStreamInteractive` (Clips mit Übergangstabelle), `AudioStreamSynchronized` (gleichlaufende Schichten), `AudioStreamPlaylist`.
- Variation: `AudioStreamRandomizer` (Zufallswahl mit Tonhöhen- und Lautstärkestreuung), `AudioStreamPolyphonic`.
- Formate: WAV (für kurze Effekte), Ogg Vorbis (für Musik), MP3.

## 12 Lautheit

Eine verbindliche Vorgabe für Mobilspiele wurde nicht gefunden. Häufig genannte Empfehlungen ([S], Sekundärquellen): etwa −16 bis −18 LUFS für mobile Geräte, Spitzen höchstens −1 dBTP. Als Richtwert behandeln und mit `pyloudnorm` oder `ffmpeg` messen.

## 13 Test und Vertrieb

| Weg | Kosten | Hinweis | Beleg |
|---|---|---|---|
| APK direkt senden | gratis | Debug-Signatur genügt für die Installation von Hand | [T] |
| Godot-Web-Export | gratis | nur Renderer «Compatibility» (WebGL 2), HTTPS nötig | [P] godot-docs |
| itch.io | Anteil frei einstellbar | – | [S] |
| Google Play | einmalige Gebühr; neue Privatkonten brauchen einen geschlossenen Test | – | [S] |
| Firebase Test Lab | Tageskontingent gratis; Faltgeräte laut FAQ vorhanden | – | [S] |
| Android-Emulator im Container | gratis | ohne KVM sehr langsam, Bild nicht beurteilbar | [T] |

## 14 Netz und Zugänge

Cloud-Umgebungen lassen oft nur ausgewählte Hosts zu (Paketquellen, GitHub). Dienste wie Poly Haven, ambientCG, Hugging Face, Meshy oder ElevenLabs sind dann gesperrt, bis der Auftraggeber sie in den Umgebungseinstellungen freigibt. Vorgehen: prüfen, ob ein erlaubter Host dasselbe liefert (GitHub-Spiegel, PyPI, npm); sonst genau den benötigten Host nennen und freigeben lassen. Schlüssel nie in Dateien oder den Chat, sondern über das Zugangsdaten-Werkzeug der Umgebung.
