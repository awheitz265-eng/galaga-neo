# Handwerk: Grafik, Sound, Mechanik, Level

Arbeitsregeln und Prüflisten. Es sind Erfahrungswerte und Faustregeln, keine Messwerte; wo ein Spiel etwas anderes verlangt, gewinnt das Spiel. Zahlen sind Startwerte zum Einstellen am Prüfbild und im Test.

## Grafik

**Bildsprache festlegen (vor dem ersten Modell)**

- Palette: 1 Grundton für die Welt, 1–2 Akzentfarben mit fester Bedeutung (Gefahr, Belohnung), 1 Farbe für den Spieler, die sonst nirgends vorkommt. Als benannte Konstanten im Code, nie als verstreute Hex-Werte.
- Wertkontrast vor Farbkontrast: Das Bild muss auch in Graustufen lesbar sein. Spielgeschehen heller und gesättigter als der Hintergrund.
- Materialfamilien (2–4) und wofür sie stehen. Formensprache (rund = harmlos, spitz = gefährlich ist eine gängige Konvention).
- Eine Schrift mit klaren Ziffern für die Oberfläche; Lizenz prüfen (z. B. SIL OFL) und Lizenztext beilegen.

**Modelle**

- Silhouettentest: Figur einfarbig schwarz vor Weiss – noch erkennbar und von den anderen unterscheidbar?
- Vorbild studieren und die drei, vier Merkmale übertreiben, die es ausmachen (bei einer Wespe: Taille, gestreifter Hinterleib, Facettenaugen, Stachel).
- Details dort, wo die Kamera hinsieht. Unterseiten und Rückseiten, die nie im Bild sind, bleiben einfach.
- Gliedmassen, Fühler, Flügel bringen mehr Wiedererkennung als fein unterteilte Rümpfe.
- Grössenverhältnisse am Spielfeld prüfen, nicht am Einzelmodell.

**Licht und Material**

- Dreiklang: Hauptlicht, schwächeres Fülllicht in Gegenfarbe, Kantenlicht von hinten. Abschnitte der Welt über die Farbe des Fülllichts unterscheiden.
- Glow sparsam: nur Emissives über einer Schwelle. Wenn alles leuchtet, leuchtet nichts.
- Sättigung und Kontrast leicht anheben, eine sanfte Vignette bündelt den Blick.
- Durchscheinendes (Flügel, Schilde, Strahlen) additiv oder mit weicher Kante; harte Alphakanten wirken billig.

**Effekte und Bewegung**

- Jeder Treffer: Blitz am Ziel, Partikel in der Farbe des Ziels, kurzer Kamerastoss; grosse Ereignisse zusätzlich eine Schockwelle und ein Sekundenbruchteil Zeitlupe oder Standbild.
- Geschosse in Flugrichtung gestreckt, mit Leuchtkern; gegnerische Geschosse in einer Farbe, die sonst nichts trägt.
- Leerlauf-Bewegung für alles Lebendige; Formationen atmen, schwanken, reagieren.
- Übergänge (Levelwechsel, Boss-Auftritt) inszenieren: Musikwechsel, Farbwechsel, Ansage.

**Oberfläche im Spiel**

- Wichtige Werte an den Rändern, gross genug für das kleinste Zielformat; Daumenzonen bei Touch frei von Anzeigen.
- Jede Schaltfläche reagiert sichtbar; Zustände (aktiv, gesperrt, Abklingzeit) sind ohne Text erkennbar.
- Sichere Bereiche beachten (Kameraloch, runde Ecken, Falz bei Faltgeräten); Layout bei Format- oder Lagewechsel neu berechnen.
- Zahlen im Format des Auftraggebers (z. B. Tausendertrennung nach Landessitte).

**Leistung auf Mobilgeräten**

- Wenige Materialien und Shader, geteilte Instanzen; Partikel und Lichter begrenzen und wiederverwenden (Pools).
- Transparenz und Glow sind die teuersten Posten; im Zweifel dort sparen, nicht an der Geometrie.
- Bildrate lässt sich nur auf dem Gerät messen. Vor grossen Sprüngen in der Detailtiefe darauf hinweisen und Stellschrauben benennen.

## Sound

**Klangbild**

- Jede Klangfamilie hat ihren Frequenzplatz: Spieler-Schüsse kurz und mittig-hoch, Gegner tiefer oder rauer, Belohnungen hell und tonal, Warnungen schneidend. So bleibt das Getümmel lesbar.
- Lautheit nach Wichtigkeit, nicht nach Grösse des Ereignisses: Was der Spieler wissen muss (Schaden, Warnung), setzt sich durch.
- Häufige Klänge kurz und leise, mit leichter Zufallsstreuung in Tonhöhe und Lautstärke; seltene dürfen gross sein.
- Stereo für Breite, aber das Wesentliche muss auch auf einem einzelnen Handy-Lautsprecher tragen.

**Musik**

- Tempo und Tonart je Abschnitt, gemeinsames Motiv für Zusammenhalt; Boss-Musik dichter und schneller.
- Schleifen nahtlos (Hall und Echo über die Naht rechnen), Länge so, dass die Wiederholung nicht nach Sekunden auffällt.
- Musik macht Platz für Effekte (Ducking) und wechselt mit kurzem Überblenden.

**Abnahme**

- `scripts/audio_check.py` ohne Warnungen; Musik untereinander ähnlich laut, Effekte nach Rang gestaffelt.
- Dem Auftraggeber sagen, worauf er hören soll: Übersteuerung, nervende Wiederholung, zu laute Musik, fehlende Rückmeldung.

## Mechanik

- **Die ersten zehn Sekunden** erklären das Spiel ohne Text: bewegen, handeln, Wirkung sehen.
- **Eingabe**: keine spürbare Verzögerung, Puffer für knapp zu frühe Eingaben, grosszügige Trefferflächen für den Spieler, knappe für Gegner.
- **Risiko und Belohnung** koppeln: Wer näher herangeht, mehr wagt, Ketten hält, bekommt mehr.
- **Aufbau über das Spiel**: neue Fähigkeit → sofort eine Lage, in der sie nützt → später eine Lage, die sie verlangt.
- **Gegnerverhalten** aus wenigen klaren Mustern, die sich kombinieren; jeder Gegnertyp stellt eine eigene Frage an den Spieler. Verhalten, das auf den Spieler reagiert, wirkt lebendiger als feste Bahnen.
- **Scheitern** ist schnell, klar begründet und lädt zum Neuversuch ein; Fortschritt (Rekord, Freischaltungen) bleibt erhalten.
- **Zufall** nur dort, wo er Abwechslung bringt; mit festem Startwert reproduzierbar machen, damit Tests und Prüfbilder stabil sind.
- **Stellgrössen als Daten** (Tabellen, Kurven), nicht im Code verstreut – sonst wird Balancing zur Sucharbeit.

## Level

**Schwierigkeit**

- Mehrere Stellgrössen statt einer: Tempo, Menge, Zielgenauigkeit, Ausdauer, Dichte der Geschosse, Zeit zwischen Angriffen. Über den Spielfortschritt p = (n−1)/(N−1) als Kurven führen; eine leicht bauchige Kurve (z. B. p hoch 0.75) bringt früh Bewegung und lässt hinten Luft.
- Sägezahn statt Rampe: nach jedem Höhepunkt ein leichteres Level mit etwas Neuem.
- Neue Elemente gestaffelt einführen und im Vorfeld ankündigen; nie zwei neue Dinge gleichzeitig.
- Spätestens ab dem letzten Drittel wachsen nicht nur Zahlen, sondern Kombinationen.

**Aufbau**

- Abschnitte (z. B. 5 × 10 Level) mit eigenem Namen, Farbe, Musik, Gegnermischung und Finale.
- Bosse: Auftritt mit Ansage, zwei bis drei Phasen mit sichtbarem Wechsel, lesbare Schwachstelle, Helfer oder Umgebung als zweite Bedrohung; spätere Bosse variieren Muster, nicht nur Lebenspunkte. Dauer im Bot-Test messen.
- Sieg und Ende eigens gestalten (Bildschirm, Musik, Zusammenfassung); ein Spiel mit festem Umfang braucht einen Schluss.

**Nachweis**

- Test für Monotonie der Stellgrössen und Lage der Sonderlevel.
- Bot-Durchlauf mit Zeit je Level; Ausreisser ansehen.
- Offen sagen, dass Fairness für Menschen erst der Spieltest zeigt; dem Auftraggeber eine einfache Stellschraube nennen (z. B. Startleben, Kurvenfaktor).
