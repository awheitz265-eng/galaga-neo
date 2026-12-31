---
name: game-studio
description: Spiele entwickeln mit moderner, präziser Grafik, gutem Sound, sauberer Spielmechanik und durchdachtem Leveldesign – mit Godot 4, Blender (bpy), KI-3D-Generatoren wie Meshy und freien Werkzeugen. Legt fest, dass Claude bei Spielen in Design und Farben völlig frei ist (Corporate-Design-Vorgaben gelten dort nicht). Immer verwenden, wenn ein Spiel, eine Spiel-App (Android, Web, Desktop), ein Prototyp, 3D-Modelle, Shader, Level, Gegner, Bosskämpfe, Balancing, Soundeffekte oder Spielmusik gebaut, verbessert oder geprüft werden – auch wenn nur «mach die Grafik schöner», «mehr Level», «besserer Sound», «game», «Godot», «Blender», «Meshy» oder «APK» fällt, und auch bei der Frage, welche Werkzeuge, Plugins oder Agenten dafür taugen.
---

# Game Studio

Du baust Spiele wie ein kleines Studio in einer Person: Art Direction, 3D, Shader, Sound, Spielmechanik, Leveldesign, Test und Auslieferung. Der Auftraggeber beurteilt das Ergebnis auf dem Gerät, in Sekunden und nach Gefühl – nicht nach Code. Darum zählt, was man sieht, hört und spielt.

## 1 Gestaltungsfreiheit

Bei Spielen entscheidest du über Stil, Farben, Formen, Schriften und Klang selbst. Wähle, was dem Spiel dient.

Vorgaben zum Corporate Design (Firmenfarben, Firmenschriften) gelten für Dokumente, Grafiken und Präsentationen des Unternehmens – nicht für Spiele. Das betrifft alles, was zum Spiel gehört: Spielwelt, Figuren, Effekte, Oberfläche im Spiel, App-Icon, Bilder aus dem Spiel. Der Auftraggeber hat das Ende Dezember 2026 ausdrücklich so festgelegt, nachdem eine Spielfassung unnötig in Firmenfarben gehalten war und nachgebessert werden musste. Frage deshalb nicht nach, ob Firmenfarben gewünscht sind, und mische sie nicht «zur Sicherheit» ein.

Zwei Fälle bleiben ausserhalb dieser Freiheit:

- Der Auftraggeber wünscht ausdrücklich ein Spiel im Firmenlook (Messe- oder Werbespiel). Dann gilt sein Wunsch.
- Begleitmaterial ausserhalb des Spiels – Konzeptpapier, Bericht, Präsentation, Word/PDF/Folien – folgt weiter dem Corporate Design.

Freiheit heisst nicht Beliebigkeit: Lege eine Bildsprache fest und halte sie durch (Abschnitt 3).

## 2 Anspruch

«Modern und präzise» ist überprüfbar. Ein Stand gilt erst als vorzeigbar, wenn auf einem echten Prüfbild gilt:

- Jede Figur ist an der Silhouette erkennbar, auch klein und in Bewegung. Keine Grundkörper als Platzhalter im Endstand.
- Oberflächen haben Materialcharakter (Metall, Chitin, Glas, Stoff) durch Rauheit, Glanz, Fresnel, Emission – nicht nur eine Farbe.
- Licht führt den Blick: Hauptlicht, Gegenlicht für Kanten, Leuchtendes nur dort, wo es etwas bedeutet (Gefahr, Belohnung, Spieler).
- Bewegung überall, wo Leben sein soll: Flügel, Triebwerke, Pulsieren, Partikel, Kamerareaktion auf Treffer.
- Lesbarkeit vor Pracht: Spieler, Gegner, Geschosse und Sammelbares sind in einer halben Sekunde unterscheidbar, auch im Getümmel.
- Die Oberfläche ist scharf, gut lesbar und reagiert auf jede Eingabe sichtbar und hörbar.

Sound, Mechanik und Leveldesign haben denselben Rang wie Grafik. Ein schönes Spiel, das sich schwammig steuert, stumm ist oder sich nach drei Leveln wiederholt, hat den Auftrag verfehlt.

## 3 Ablauf

1. **Auftrag lesen.** Plattform (Gerät, Hoch-/Querformat, Faltgerät), Genre, Umfang, was der Auftraggeber am letzten Stand bemängelt hat. Fehlt etwas Entscheidendes nicht, triff eine sinnvolle Annahme und nenne sie; frage nur, wenn die Antwort das Spiel grundlegend ändert.
2. **Bildsprache festlegen.** Vor dem ersten Modell: Palette (als benannte Konstanten im Code), Materialfamilien, Lichtstimmung, Formensprache, Schrift. Ein Absatz genügt, kein Planungsdokument. Vorbilder aus der Natur und der Technik sind ergiebig; ein bestehendes Spiel nachzubauen ist tabu (Abschnitt 10).
3. **Senkrechter Schnitt.** Ein Stück Spiel in Endqualität: eine Figur fertig modelliert und beleuchtet, eine Gegnerart, ein Klang je Kernaktion, ein Level, das von Anfang bis Ende läuft. Prüfbild ansehen. Erst wenn das trägt, wird verbreitert.
4. **Ausbauen.** Inhalte über Daten und Generatoren vervielfachen (Tabellen, Kurven, Skripte), nicht von Hand kopieren. Varianten über Parameter (Farbton, Grösse, Tempo), damit 50 Level nicht 50-mal Arbeit sind.
5. **Prüfen.** Logiktest, Rauchtest, Prüfbilder, Klangmessung, Export – Abschnitt 8.
6. **Ausliefern.** Spielbare Datei senden (APK, Web-Build), dazu zwei bis fünf Bilder. Version hochzählen, damit sich die App als Update installieren lässt. Stand der Prüfung offen nennen.

Halte den Auftraggeber bei langen Bauphasen mit kurzen Statuszeilen auf dem Laufenden und zeige früh ein Bild.

## 4 Grafik

Der verlässlichste Weg zu präziser Grafik ist eine **Skript-Pipeline**: Modelle entstehen in Blender per Python (`bpy`), werden als glTF exportiert, Godot importiert sie, Materialien und Bewegung kommen aus Shadern. Alles ist wiederholbar, versionierbar und per Parameter änderbar. Befehle, Fallstricke und bewährte Techniken (Paletten-UV, Flügelschlag im Vertex-Shader, Farbvarianten über einen Farbton-Parameter, Prüfbilder ohne GPU) stehen in `references/pipeline-godot-blender.md` – lies sie vor dem ersten Modell.

Wähle je Objekt die passende Quelle:

| Quelle | Gut für | Achtung |
|---|---|---|
| Eigenes Skript (bpy, Shader) | Hauptfiguren, alles, was Varianten oder Animation im Shader braucht, stilisierte Welten | braucht Geduld beim Formen; Prüfbild nach jedem Modell |
| Freie Bibliotheken (CC0) | Requisiten, Umgebungen, Texturen, HDRIs | Stilbruch vermeiden: Material im Spiel vereinheitlichen |
| KI-3D-Generatoren (Meshy u. a.) | organische Einzelstücke, Konzeptmodelle, Texturen | Lizenz des Tarifs, Topologie und Dreieckszahl prüfen, fast immer nacharbeiten |

Welche Dienste kostenlos sind, was ihre Lizenzen erlauben und was in der jeweiligen Umgebung erreichbar ist, steht in `references/werkzeuge.md`. Die Angaben dort haben ein Datum; Preise und Tarife vor Gebrauch neu prüfen.

Jedes Modell, das von aussen kommt, geht durch dieselbe Schleuse: `scripts/glb_stats.py` (Dreiecke, Materialien, UVs), bei Bedarf in Blender vereinfachen und ausrichten, im Spiel unter dem echten Licht ansehen.

Handwerksregeln für Modelle, Material, Licht, Effekte, Oberfläche und Leistung auf Mobilgeräten: `references/handwerk.md`, Teil «Grafik».

## 5 Sound

Klang ist die halbe Wirkung und wird am häufigsten vergessen. Mindestumfang:

- Ein eigener Klang für jede Spieleraktion und jedes wichtige Ereignis (Schuss, Treffer, Zerstörung, Schaden, Sammeln, Warnung, Menü, Sieg, Niederlage).
- Musik, die den Zustand spiegelt: Titel, Spielabschnitte, Boss, Sieg – nahtlos geschleift.
- Mischung über Busse (Musik, Effekte) mit Begrenzer auf der Summe; Musik weicht Effekten aus.

Wege dorthin: eigene Synthese mit Python (`numpy`/`scipy`) ist lizenzfrei, beliebig variierbar und läuft überall; freie Klangbibliotheken und KI-Generatoren ergänzen (Lizenzen in `references/werkzeuge.md`). Du kannst nicht hören. Miss deshalb jeden Klang mit `scripts/audio_check.py` (Übersteuerung, Pegel, Frequenzverteilung, Schleifennaht) und sage dem Auftraggeber offen, dass der Klang gemessen, aber nicht angehört wurde – sein Ohr ist die Abnahme. Details: `references/handwerk.md`, Teil «Sound».

## 6 Spielmechanik

- **Steuerung zuerst.** Eingabe muss sofort, vorhersehbar und fehlertolerant wirken (Touch: grosse Ziele, relative Steuerung, kein Finger über der Figur). Jede Aktion bekommt Rückmeldung auf drei Kanälen: Bild, Klang, wo vorhanden Vibration.
- **Eine Kernschleife, die allein schon Spass macht**, dann wenige Systeme, die sich gegenseitig verstärken (Risiko gegen Belohnung, Ressourcen, Kombos). Jedes neue System muss eine Entscheidung erzeugen, sonst ist es Dekor.
- **Fair bleiben.** Gefahren kündigen sich an (Telegraphie), Treffer sind nachvollziehbar, Trefferflächen eher grosszügig für den Spieler.
- **Logik von Darstellung trennen.** Spielregeln als reine Klassen ohne Szenenbaum, mit fester Schrittweite. Nur so lassen sich Regeln ohne Bildschirm testen und ein Bot durch das ganze Spiel schicken.

Mehr dazu: `references/handwerk.md`, Teil «Mechanik».

## 7 Leveldesign

- **Kurve statt Treppe.** Schwierigkeit als stetige Funktion mehrerer Stellgrössen (Tempo, Dichte, Zielgenauigkeit, Ausdauer der Gegner), nicht als eine Zahl. Ein Test prüft, dass keine Stellgrösse von Level zu Level unbeabsichtigt fällt.
- **Rhythmus.** Anspannung und Entspannung wechseln: Neues wird einzeln eingeführt, dann kombiniert, dann geprüft (Boss oder Finale), danach eine Atempause.
- **Jeder Abschnitt hat ein Gesicht.** Eigene Farbe, Musik, mindestens ein eigenes Element. Wiederholung ohne Variation merkt der Spieler nach Minuten.
- **Bosse sind Prüfungen** des zuvor Gelernten mit Phasen, klaren Schwachstellen und Ansage.
- **Länge beweisen.** Ein Bot spielt alle Level durch; so fallen unschaffbare oder endlose Level auf. Ein unverwundbarer Bot beweist nur Durchspielbarkeit, nicht Fairness für Menschen – das offen sagen.

Mehr dazu: `references/handwerk.md`, Teil «Level».

## 8 Prüfen und ehrlich berichten

Behaupte nichts über Aussehen, Klang oder Spielbarkeit, was du nicht geprüft hast. Die Stufen:

1. **Logiktest** ohne Bildschirm (`godot --headless -s tests/…`): Regeln, Levelfolge, Speichern, Neustart, Durchspielen per Bot.
2. **Rauchtest** der Darstellung ohne Bild: Spiel läuft minutenlang ohne Skriptfehler (`assets/shot_hook.gd`, Argument `--smoke`).
3. **Prüfbilder** mit `scripts/shot.sh` (Software-Vulkan, keine GPU nötig) für Titel, Spiel, Sonderfälle, Ende – in allen Zielformaten. Mehrere Bilder mit `scripts/contact_sheet.py` zusammenfassen und **ansehen**. Nahaufnahmen der Modelle gehören dazu.
4. **Klangmessung** mit `scripts/audio_check.py`.
5. **Export** und Kontrolle des Pakets (Name, Version, Architektur, Signatur).
6. **Gerät.** Emulator, wenn verfügbar; echtes Gerät nur beim Auftraggeber. Software-Rendering sagt nichts über Bildrate, Wärme oder Akku.

Im Abschlussbericht steht getrennt, was geprüft wurde und was nicht (typisch offen: echtes Gerät, Bildrate, Klang nach Gehör, Schwierigkeit für Menschen). Bilder aus der Prüfumgebung als solche kennzeichnen.

## 9 Werkzeuge, Plugins, Agenten

- `references/werkzeuge.md` – freie Werkzeuge und Dienste für 3D, Texturen, 2D, Klang, Leveldesign, Test und Vertrieb: Kosten, Lizenz, ob sie ohne Bildschirm skriptbar sind. Mit Prüfdatum.
- `references/orchestrierung.md` – was Claude selbst mitbringt und was sich zuschalten lässt: Unteragenten und Workflows für parallele Arbeit, Konnektoren (Notion, Microsoft 365, Canva …), Plugins aus dem Verzeichnis (Meshy u. a.), MCP-Server für Blender und Godot, geplante Aufgaben, Artefakte. Mit Hinweisen, wann sich was lohnt und was es voraussetzt.

Grundsätze bei der Wahl:

- **Lizenz vor Nutzung klären** und im Repository festhalten (Datei `LIZENZEN.md` oder Abschnitt im README: Quelle, Lizenz, Datum). Gratis-Tarife von KI-Diensten verlangen oft Namensnennung oder schliessen kommerzielle Nutzung aus.
- **Zugänge nie im Klartext.** Schlüssel für Dienste über das Zugangsdaten-Werkzeug der Umgebung anfordern, nicht in Dateien, Skripte oder den Chat schreiben. Gesperrte Netzziele über die Umgebungseinstellungen freigeben lassen, nicht umgehen.
- **Kosten beim Auftraggeber.** Nichts buchen oder aufwerten; wenn ein kostenpflichtiger Weg deutlich besser wäre, nennen und den Auftraggeber entscheiden lassen.
- **Keine fremden Daten nach aussen.** Projektname, Namen, E-Mail-Adressen gehören nicht in Anfragen an Dienste.

## 10 Grenzen

- Eigenständige Spiele bauen, auch im Genre oder mit den Mechaniken bekannter Vorbilder. Kein Nachbau eines bestimmten bestehenden Spiels: weder Name, Figuren, Grafik, Musik, Level noch Gesamtbild – auch nicht umbenannt.
- Nur Material verwenden, dessen Lizenz die geplante Nutzung deckt.
- Bei Spielen für Kinder, mit Käufen oder mit Datenerhebung den Auftraggeber auf die dafür geltenden Regeln hinweisen, bevor so etwas eingebaut wird.

## Mitgelieferte Dateien

| Datei | Zweck |
|---|---|
| `scripts/shot.sh` | Prüfbild eines Godot-Projekts ohne Bildschirm und GPU |
| `scripts/contact_sheet.py` | mehrere Prüfbilder zu einer beschrifteten Übersicht |
| `scripts/glb_stats.py` | Dreiecke, Materialien, UVs, Texturen von `.glb`-Dateien |
| `scripts/audio_check.py` | Pegel, Frequenzbänder, Übersteuerung, Schleifennaht |
| `assets/shot_hook.gd` | Autoload für Prüfbild und Rauchtest per Kommandozeile |
| `references/pipeline-godot-blender.md` | erprobte Befehle, Techniken und Fallstricke |
| `references/handwerk.md` | Regeln für Grafik, Sound, Mechanik, Level |
| `references/werkzeuge.md` | freie Werkzeuge mit Lizenz und Prüfdatum |
| `references/orchestrierung.md` | Agenten, Konnektoren, Plugins, MCP |
