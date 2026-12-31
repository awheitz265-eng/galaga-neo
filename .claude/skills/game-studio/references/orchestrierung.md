# Agenten, Konnektoren, Plugins, MCP

**Stand: 31.12.2026.** Was verbunden oder installiert ist, ändert sich; zu Beginn einer Sitzung mit den Listen-Werkzeugen (Konnektoren, Plugins, Skills) nachsehen statt dieser Datei zu glauben. Belegstufen wie in `werkzeuge.md`: **[P]** Primärquelle geöffnet, **[S]** nur Suchtreffer, **[K]** aus dem Katalog der Organisation abgelesen.

## 1 Was Claude selbst mitbringt

| Fähigkeit | Nutzen im Spielprojekt |
|---|---|
| Shell, Dateien, Git | ganze Pipeline: Modelle, Klang, Import, Tests, Export, Versionierung |
| Bilder ansehen | Prüfbilder, Nahaufnahmen, Übersichtsblätter beurteilen; Skizzen und Fotos des Auftraggebers als Vorlage lesen |
| Unteragenten | parallele Recherche, Stapel von Modellen oder Klängen, unabhängige Kritik an Prüfbildern |
| Workflows (viele Agenten nach Skript) | grosse Stapel; **nur wenn der Auftraggeber es ausdrücklich verlangt**, weil teuer |
| Hintergrundprozesse | lange Renderings, Bot-Durchläufe, Parameter-Reihen laufen weiter, während anderes entsteht |
| Weitere Cloud-Sitzungen, geplante Aufgaben (wo vorhanden) | z. B. nächtlicher Lauf von Logiktest und Prüfbildern; nur auf Wunsch einrichten |
| Browser ohne Fenster (Chromium/Playwright, wo installiert) | Web-Builds laden, bedienen, abbilden |
| Websuche | Lizenzen, Doku, Vorbilder aus der Natur |
| Skills | Begleitdokumente (Word, PDF, Folien – diese im Corporate Design), Plakate und Titelbilder (`canvas-design`), Recherche (`deep-research`), eigene MCP-Server bauen (`mcp-builder`) |
| Artefakte und Dokumente | Konzeptseite, Balancing-Übersicht, Testbericht zum Teilen |

## 2 Konnektoren der Organisation [K]

| Konnektor | Zustand am Stichtag | Nutzen |
|---|---|---|
| Canva | verbunden | Bilderzeugung und Layout für Titelbilder, Stimmungstafeln, Store-Grafik; Kontingente hängen vom Canva-Tarif ab (nicht geprüft) |
| Microsoft 365 | verbunden | Builds und Bilder in SharePoint/OneDrive ablegen, Rückmeldungen aus Teams lesen |
| Meetings | verbunden | Besprechungen zum Spiel nachlesen |
| **Notion** | **begonnen, nicht fertig verbunden** | siehe Abschnitt 6; der Auftraggeber schliesst die Verbindung in den Konnektor-Einstellungen von claude.ai ab |
| Linear, Atlassian, Asana, monday.com, Slack, Figma, Google-Dienste | vorhanden, nicht verbunden | Aufgabenverwaltung und Abstimmung, falls dort gearbeitet wird |

Kosten der Dienste selbst: Notion-MCP «auf allen Tarifen inklusive Gratis» und Linear gratis bis 250 Vorgänge nur **[S]**. Figma im Gratis-Sitz: höchstens 6 Werkzeugaufrufe pro Monat **[P]** (github.com/figma/mcp-server-guide) – praktisch unbrauchbar.

## 3 Plugins aus dem Verzeichnis [K]

Keines war am Stichtag aktiviert. Aktivieren kann nur der Auftraggeber (claude.ai, Bereich Plugins). «Gratis installierbar» heisst nicht «gratis nutzbar».

| Plugin | Herausgeber | Was es bringt | Kosten / Vorbehalt |
|---|---|---|---|
| **3D Models for Roblox, Unity, Unreal and Godot** | Mint (Community) | Suche in rund 2'000 CC0-Modellen, passend skaliert für die Engine | gratis, ohne Konto; Modelle CC0, teils KI-erzeugt **[P]** (github.com/mintdotgg/free-3d-models) |
| **Meshy** | Meshy (Partner) | Skills für Text/Bild → 3D, Texturen, Rigging, Animation über die Meshy-API | API-Schlüssel setzt Pro-Tarif voraus **[P]** (README von meshy-dev/meshy-mcp-server); ohne bezahlten Tarif nutzlos |
| Godot Game Design, Mobile Game Design, 3D Level Design, Realistic 3D Game Design u. a. | Pagespool (Partner) | bauen Godot-Spiele auf einem Server des Anbieters | 5 Läufe gratis, dann 2 pro Tag, Pro 9 USD/Monat; Projektdateien gehen an den Anbieter und liegen dort bis 7 Tage **[P]** (github.com/pagespool-com/pagespool). Bringt wenig, wo Godot ohnehin lokal läuft |
| huggingface-skills | Hugging Face (Partner) | `hf`-Kommandozeile, Spaces, Modelle | Kosten und Kontingente nicht geprüft; Host muss erreichbar sein |
| SpriteCook, Microsprite | Community | Sprites, Kachelsätze, UI-Sätze, Pixel-Art | Kosten nicht geprüft |
| ApkRunner, CodeDroid, Android Emulator QA | Community | APK auf Cloud-Gerät, eigenem Telefon oder Emulator bedienen und Log lesen | Kosten und Datenschutz nicht geprüft; wäre der Weg zu Tests auf echter Hardware |
| Adobe | Adobe (Partner) | Bildbearbeitung, Firefly | braucht Adobe-Konto; nicht geprüft |

Plugins von Drittanbietern laufen mit den Rechten der Sitzung und senden je nach Bauart Daten nach aussen. Vor dem Aktivieren Herkunft und Bedingungen lesen; Community-Einträge sind nicht von Anthropic inhaltlich geprüft **[P]** (code.claude.com/docs, Plugin-Marktplätze).

## 4 MCP-Server für Blender und Godot

Diese Server steuern einen **laufenden Editor auf dem Rechner des Auftraggebers**. In einer Cloud-Sitzung ohne angebundenen Rechner sind sie nicht nutzbar; dort bleibt der Skriptweg (`pipeline-godot-blender.md`), der ohnehin wiederholbarer ist. Sinnvoll werden sie, wenn der Auftraggeber in der Desktop-App arbeitet und Modelle gemeinsam im Editor nachformen will.

| Server | Lizenz | Braucht | Hinweis | Beleg |
|---|---|---|---|---|
| Blender (offizieller Konnektor, Blender Lab) | nicht geprüft | Add-on, aktuelle Blender-Fassung | im Konnektor-Verzeichnis gelistet | teilweise: claude.com/connectors/blender |
| ahujasid/blender-mcp | GPL-3 (ab 2.4.0) | Blender ≥ 3.0, Add-on, laufende Sitzung | führt beliebigen Python-Code über einen Socket ohne Anmeldung aus – nur auf vertrauenswürdigem Rechner; bindet Poly Haven (ohne Schlüssel) und kostenpflichtige Generatoren an | [P] |
| Coding-Solo/godot-mcp | MIT | Godot, Node ≥ 18 | Projekt starten, Debug-Ausgabe, Szenen anlegen; letzter Commit April 2026 | [P] |
| tomyud1/godot-mcp, hi-godot/godot-ai | MIT | laufender Godot-Editor mit Add-on | viele Editor-Werkzeuge | [P] |
| Meshy MCP | – | Pro-Tarif; gehostete Fassung | lokales Paket wird laut README im März 2027 eingestellt | [P] |

Sammlungen von Godot-Skills aus der Community (z. B. htdt/godogen, jame581/GodotPrompter; beide MIT **[P]**) sind inhaltlich nicht geprüft – vor einer Übernahme lesen.

## 5 Wo Skills und Einstellungen leben [P] (code.claude.com/docs)

- `.claude/skills/<name>/` **im Repository** kommt in jede Cloud-Sitzung dieses Repositorys mit. Persönliche Skills unter `~/.claude/skills/` und lokal installierte Plugins kommen dort **nicht** mit.
- Skills, die in claude.ai hochgeladen sind, gelten kontoweit.
- `.claude/agents/` (eigene Unteragenten) und `.mcp.json` (MCP-Server) im Repository kommen ebenfalls mit.
- Cloud-Umgebung: Netzwerk «None / Limited / Full» mit Liste erlaubter Domains; ein Setup-Skript installiert Werkzeuge vor Sitzungsbeginn. Godot und Blender gehören nicht zur Grundausstattung, also per Setup-Skript einrichten.

## 6 Notion als Gedächtnis des Projekts

Sobald verbunden und gewünscht:

- **Spielkonzept** als eine Seite: Kernschleife, Bildsprache (Palette, Material, Licht), Klangbild, Umfang.
- **Aufgaben** als Datenbank: Titel, Bereich (Grafik, Sound, Mechanik, Level, Technik), Zustand, Version.
- **Spieltest-Protokoll** als Datenbank: Datum, Version, Gerät, Beobachtung, Folge. Rückmeldungen des Auftraggebers landen hier wörtlich.
- **Balancing-Tabelle**: Stellgrössen je Level; als Quelle für die Daten im Spiel oder als Spiegel davon.

Zu Sitzungsbeginn offene Aufgaben und letzte Rückmeldungen lesen, am Ende Stand und Prüfergebnisse eintragen. Ohne Notion erfüllt das README im Repository («Stand der Prüfung») dieselbe Aufgabe. Keine Zugangsdaten und keine personenbezogenen Daten Dritter in Notion ablegen.

## 7 Wann sich Arbeitsteilung lohnt

Der Normalfall ist ein Agent, der alles im Zusammenhang hält. Arbeitsteilung kostet Übergaben und Geld; sie lohnt sich hier:

| Lage | Muster |
|---|---|
| Viele gleichartige Inhalte (zwölf Gegnermodelle, dreissig Klänge) | Erst Baukasten und ein Musterstück selbst fertigstellen. Dann je Familie ein Unteragent mit demselben Stilbrief; jeder schreibt nur eigene Dateien. Hauptagent baut zusammen und sieht jedes Ergebnis am Prüfbild an. |
| Blick von aussen | Ein frischer Unteragent bekommt nur Prüfbilder und die Liste aus `SKILL.md` Abschnitt 2 – nicht die eigene Einschätzung – und nennt die drei grössten Schwächen. |
| Recherche neben dem Bauen | Unteragenten für Lizenzen, Doku, Vorbilder; Ergebnis mit Belegstufe zurück. |
| Balancing | Kein Agent nötig: Parameter-Reihen mit dem Bot als Hintergrundprozess, Ergebnis als Tabelle. |
| Sehr grosse Vorhaben (mehrere Welten, viele Systeme) | Workflow mit festen Phasen – nur auf ausdrücklichen Wunsch. |

Ein guter Auftrag an einen Unteragenten enthält: Ziel und Abnahmekriterium, Stilbrief (Palette als Konstanten, Formensprache, Dreiecksgrenzen), Koordinaten- und Namenskonventionen, welche Dateien ihm gehören, welche Prüfung er selbst ausführen muss. Berichte von Unteragenten sind Behauptungen, bis sie am Prüfbild oder im Test bestätigt sind.
