# Grenzmark-Spielerhandbuch

[English](README.md) · **Deutsch**

Dokumentierter Entwicklungsstand nach v0.0.4 Alpha, 2026-12-09.

## Inhalt

1. Die erste Siedlung
2. Straßen, Arbeiter und Waren
3. Produktionsketten
4. Militär und Gebiet
5. Wasserwege und Schiffe
6. Menüs und Steuerung
7. Sprache, Speichern und Verlassen
8. Problemlösung und Begriffe

## 1. Die erste Siedlung

Du verwaltest Gebäude und Transportwege. Arbeiter gehen automatisch zum Arbeitsplatz und führen ihre Aufgaben aus; einzelne Laufbefehle sind nicht nötig.

1. Neues Spiel wählen. Kartengröße, Typ und Gegner einstellen. Zum Einstieg eignet sich eine flache Karte ohne Gegner. Der teilbare Welt-Seed beschreibt die erzeugte Welt; DEVMAP ist eine besondere Testkarte.
2. Spiel starten. Der Ladebalken zeigt, welcher Schritt der Kartenerstellung gerade läuft. Das Hauptquartier (HQ) enthält anfängliche Waren, Arbeiter und Soldaten. Wenn Arbeiter und Träger ausrücken, laufen sie durch die HQ-Tür zur Flagge. H zentriert die Kamera auf dem HQ. Rechts/Mitte ziehen verschiebt die Karte, das Mausrad zoomt.
3. Leertaste drücken oder die Bauhilfe unten wählen. Marker zeigen Plätze für Flaggen, kleine/mittlere/große Gebäude, Minen und Häfen. Den goldfarbenen Hafenmarker erkennst du am Steg und Anker. Bei ruhender Kamera bereitet das Spiel die Marker vor. Weit herausgezoomt zeigt es die Bauhilfe nur rund um die Bildschirmmitte. Schwenke zur gewünschten Stelle oder zoome näher heran, um dort mehr zu sehen. Bauen erfordert eigenes Gebiet; ein Grenzknoten allein reicht nicht aus.
4. Einen geeigneten Bauplatz anklicken: Das Baufenster filtert passende Gebäude. Mit Holzfäller nahe Bäumen und Sägewerk beginnen. Tooltips zeigen Baukosten und Ein-/Ausgangswaren. Genug Bretter und Steine für diese Versorgungskette zurückhalten.
5. Jedes Gebäude erhält eine Eingangsflagge. Diese anklicken, Weg bauen wählen und eine mit dem HQ verbundene Flagge anklicken. Das Spiel sucht einen Weg; belegtes oder ungeeignetes Gelände kann die Verbindung verhindern.
6. Auf Materialien und Arbeiter warten. Auf unebenem Gelände kommt bei größeren Bauplätzen zuerst der Planierer mit der Schaufel. Danach baut der Bauarbeiter mit dem Hammer. Beide laufen von der Flagge zur Arbeitsstelle und nach getaner Arbeit zurück zur Flagge. Produktionsarbeiter wie der Müller laufen von der Flagge bis zum Gebäudeeingang, bevor sie ihre Arbeit aufnehmen. Ein Gebäudeklick zeigt Status, gelieferte Baustoffe und Warnungen.
7. Förster für neue Bäume, Steinbruch nahe Steinen und Nahrung ergänzen. Schrittweise erweitern: Gleichzeitige Baustellen konkurrieren um Material.

![Bauarbeiter zwischen Flagge und Tür des Hauptquartiers](hq-door.png)

![Ladebalken während der Kartenerstellung](ladeanzeige-de.png)

![Bauarbeiter auf dem Weg von der Flagge zur Baustelle](site-builder.png)

![Müller auf dem Weg von der Flagge zum Mühleneingang](site-miller.png)

![Bauplatzmarker erscheinen bei maximaler Zoomdistanz zuerst in der Mitte einer flachen Testkarte](bauhilfe-fokus.png)

![Goldfarbener Hafenmarker neben den übrigen Bauplatzsymbolen auf einem von Hand gesetzten Testufer](bauhilfe-hafen.png)

## 2. Straßen, Arbeiter und Waren

Flaggen sind Transportknoten und Warenpuffer. Straßen verbinden Flaggen; Träger bewegen Waren entlang der Abschnitte. Eine Flagge in einer Straße teilt den Abschnitt und erlaubt weitere Anschlüsse. Flaggen-/Straßenfenster bieten Entfernen und Wegeaktionen.

Ein Straßenträger zeigt die tatsächlich getragene Ware an seiner Hand. Er kann zum Beispiel einen Stamm vom Hauptquartier zum Sägewerk bringen und Bretter zurücktragen. Wartet er mit freien Händen, schaut er ab und zu die Straße entlang und streckt sich.

![Träger mit einem Holzstamm auf der Straße zwischen Hauptquartier und Sägewerk](traeger-ware.png)

Gebäude bestellen Waren über das Netz. Arbeiter benötigen einen erreichbaren Arbeitsplatz und je nach Beruf ein passendes Werkzeug. HQ-/Lagerfenster zeigen Waren und Berufe einschließlich Nullbeständen. Die Inventur unterscheidet Soldatenränge in der Reserve.

Die Warenverteilung gewichtet Abnehmer knapper Eingänge: Höheres Gewicht bedeutet einen größeren Anteil. Transport-Priorität bestimmt dagegen, welche Waren bei Stau zuerst bewegt werden. Die Werkzeugproduktion besitzt gewichtete Dauerproduktion und einmalige Sofortbestellungen; ausschließlich Nullgewichte können die automatische Auswahl stoppen.

Die Ressourcen-Outbox-Hausregel bestimmt den Transport vom Haus zur Flagge. Standardmäßig liefert der Arbeiter/Türträger. Bei eingeschalteter Regel in den Einstellungen holen Straßenträger die Waren im Gebäude ab.

## 3. Produktionsketten

- Holzfäller → Holz; Sägewerk → Bretter. Förster pflanzen neue Bäume. Steinbrüche bauen oberirdische Steine ab.
- Bauernhof → Getreide; Mühle → Mehl; Bäckerei verarbeitet Mehl und Wasser zu Brot. Brunnen liefern Wasser. Fischer/Jäger liefern weitere Nahrung, Schweinefarm und Schlachterei liefern Fleisch.
- Minen benötigen ein passendes Vorkommen und Nahrung. Fisch, Fleisch und Brot sind Alternativen, nicht drei gleichzeitig nötige Zutaten. Per Hausregel kann auch Bier gelten.
- Eisenerz + Kohle → Eisen in der Schmelze. Eisen + Bretter → Werkzeuge beim Werkzeugmacher. Eisen + Kohle → Schwerter und Schilde in der Schmiede.
- Getreide + Wasser → Bier in der Brauerei. Gold + Kohle → Münzen in der Münzprägerei. Waffen und Bier ermöglichen Rekrutierung, Münzen ermöglichen Beförderungen.

Gebäudefenster zeigen Anforderungen, Ausgangspuffer und Produktivität. Produktivität misst Aktivität, garantiert aber keinen aktuellen Ausstoß. Fehlende Eingänge/Arbeiter, erschöpfte Ressourcen oder volle Ausgänge können die Arbeit stoppen. P oder Stop schaltet die Produktion des ausgewählten eigenen Gebäudes um.

## 4. Militär und Gebiet

Besetzte Militärgebäude erweitern das Gebiet. Wachhäuser fassen 3 Soldaten, Wachtürme 6 und Festungen 9. Häfen haben ebenfalls Garnisonen. Fertigbauen allein reicht nicht: Soldaten müssen eintreffen. Bauen direkt auf dem Grenzsaum ist eingeschränkt.

Militär über die Verwaltungsleiste öffnen. Rekrutierung, Verteidiger-/Angriffsstärke und Besatzung für Inneres, Mitte und Grenze haben eigene Regler. Niedrigere Ziele können überzählige Soldaten zurückschicken. Soldaten laufen durch Türen und behalten bei Rückkehr ihren Rang; Abriss ohne Straße hat einen Rückbuchungs-Fallback, damit niemand verloren geht.

Klicke auf ein Militärgebäude, um seine Garnison zu sehen. Für jeden stationierten Soldaten erscheint ein Rangabzeichen. Die höchsten Ränge stehen zuerst. Größere Garnisonen nutzen eine zweite Reihe. Wenn du auf ein Abzeichen zeigst, siehst du den Rangnamen und die Zahl der besetzten Plätze. Gedimmte Plätze sind frei. Die fünf Ränge sind Gefreiter, Unteroffizier, Leutnant, Major und Brigadegeneral. Aktiviere im Gebäudefenster die Münzanforderung, damit die Soldaten befördert werden können. Die HQ-Inventur unterscheidet Reserve und stationierte Soldaten.

![Festungsgarnison mit neun Soldaten und allen fünf Rangabzeichen in zwei Reihen](garnison-de.png)

Zum Angriff ein gegnerisches Militärgebäude auswählen und Angriff wählen. Ein eigenes Gebäude mit verfügbaren Soldaten muss in Reichweite sein; fehlende Truppen oder Angriffseinstellungen können den Befehl verhindern. Der Kampf ist vereinfacht. Einzelduelle, Verteidigerverhalten und Eroberung von Landgebäuden bleiben Aufgabe von Issue #17; nicht alle Siedler-II-Regeln sind umgesetzt.

## 5. Wasserwege und Schiffe

Wasserstraßen verbinden geeignete Küstenflaggen. Wasserträger benötigen Boote aus der Werft; die Verbindung wartet gegebenenfalls darauf. Wasserweg-Boote und Seeschiffe sind unterschiedliche Systeme.

Häfen passen nur auf ausgewiesene Hafenpunkte. Im Werftfenster Boote oder Schiffe wählen. Expedition im Hafen bestellt Material und Schiff und startet, sobald alles bereit ist; erneuter Klick bricht die Vorbereitung ab. Seeangriff bereitet ein Schiff mit Soldaten für einen erreichbaren gegnerischen Hafen vor. Tooltips nennen fehlendes Material, Schiff oder Ziel. Diese Systeme sind frühe Alpha-Funktionen.

Nebel verdeckt unerforschte Bereiche und lässt sich umschalten. Geologe und Späher im Flaggenfenster sind deaktivierte Platzhalter, noch keine nutzbaren Erkundungsbefehle (Issue #21).

## 6. Menüs und Steuerung

Hauptmenü: Neues Spiel, Spiel laden, Einstellungen, Handbuch, Beenden. Einstellungen enthält Sprache, UI-Größe, Startoptionen, Hausregeln und Design-Editor.

Im Spiel gruppiert die untere Leiste Bauen, Verwaltung und System. Auswahl öffnet Gebäude-, Flaggen- und Straßenfenster. Titel lassen sich ziehen; Schaltflächen klappen Fenster ein oder schließen sie. Rechtsklick im Fenster schließt es. Minimap-Klick zentriert die Kamera.

- B: Baufenster. Leertaste: Bauplätze. 1: Flaggenmodus. 2: Straßenmodus. 9/Entf: Abriss. 0: Fenster schließen und zur Auswahl zurückkehren.
- Escape: Spielmenü öffnen oder fortsetzen. Speichern-/Ladendialoge, Einstellungen und aktive Baumodi werden zuerst geschlossen.
- S: Einstellungen. I: Inventur. M: Minimap. H: HQ. Y: Oberfläche aus/ein.
- F: Nebel. K: KI an/aus. J: Gegner-KI wechseln. P: Produktion des ausgewählten Gebäudes stoppen/fortsetzen.
- Pause: Simulation pausieren/fortsetzen. + / -: Geschwindigkeit (0,25×–8×).
- F2: Schnellspeichern. F3: jüngsten Stand laden. F5: Speicherdialog. F9: Ladebrowser.
- Linksklick: auswählen oder aktuelle Aktion ausführen. Rechts/Mitte ziehen: Karte verschieben. Mausrad: Zoom.

Verwaltung bietet Gebäude, Statistik, Werkzeuge, Militär, Verteilung und Transport. System öffnet Einstellungen mit Speichern, Laden, Handbuch und Hauptmenü. Die dauerhafte Warenleiste ist optional. Der Design-Editor verändert Asset-Layouts und schreibt Projekt-Designdateien; er ist ein Entwicklungs-/Anpassungswerkzeug, kein Karteneditor.

## 7. Sprache, Speichern und Verlassen

Im Hauptmenü Einstellungen öffnen oder im Spiel S drücken. Bei Sprache / Language Deutsch oder English wählen. Die Texte wechseln sofort, die Wahl bleibt nach Neustart erhalten. Spielstandnamen und Welt-Codes werden nicht übersetzt. Andere Einstellungen/Startoptionen können andere Speicherregeln haben.

Escape pausiert die Partie und öffnet das Spielmenü mit Fortsetzen, Speichern, Laden, Einstellungen, Hauptmenü und Beenden. Speichern im Spielmenü oder F5 während der Partie öffnet die Namenswahl; derselbe Name überschreibt denselben Slot. F2 nutzt den letzten Namen oder den Schnellspeicher. Laden/F9 zeigt vorhandene Stände. Bei erfolgreichem Laden wird die aktuelle Partie ersetzt. Vorher speichern, wenn der Fortschritt erhalten bleiben soll. Weist das Spiel einen Stand ab, erscheint „Spielstand nicht lesbar.“ Während des Spiels bleibt die laufende Partie offen. Nach einem Ladeversuch aus dem Hauptmenü führt die Bestätigung dorthin zurück. Löschen im Browser entfernt diesen Spielstand.

![Fehlermeldung nach Auswahl eines unvollständigen Spielstands im Hauptmenü](ladefehler-de.png)

![Das Spielmenü nach Escape](pause-de.png)

Beim Wechsel ins Hauptmenü oder Schließen des Fensters mit ungespeicherten Änderungen pausiert die Simulation und fragt nach. Speichern und verlassen sichert im letzten Slot oder Schnellspeicher und verlässt anschließend die Partie. Nicht speichern verwirft Fortschritt seit dem letzten Speichern. Abbrechen stellt Spiel und vorherigen Pausenzustand wieder her. Scheitert Speichern, bleibt das Spiel offen. Ein unveränderter gespeicherter Stand benötigt keine Rückfrage. Erzwungenes Prozessende oder Stromausfall können keinen Dialog anzeigen.

Handbuch ist im Hauptmenü und in den Spieleinstellungen erreichbar. Der Text wird für Offline-Nutzung mitgeliefert; die Repository-Fassungen enthalten zusätzlich Screenshots.

## 8. Problemlösung und Begriffe

- Bau wird nicht fertig: durchgehenden HQ-Anschluss, Bretter/Steine, geliefertes Material, Planierung und Bauarbeiter prüfen. Startbretter nicht vor einem funktionierenden Sägewerk verbrauchen.
- Gebäude produziert nicht: Warnung lesen; Arbeiter/Werkzeug, Eingänge, Ressourcen, Ausgangspuffer und Stop-Zustand prüfen.
- Waren kommen nicht: Wege, Träger, Flaggenstau, Verteilung und Transportprioritäten prüfen; Wasserwege benötigen auch Boote.
- Militärgebäude leer: Reserve, Wege und Besatzungsregler prüfen. Münzen befördern Soldaten, ersetzen aber keine Rekruten.
- Bauen unmöglich: Gebiet, Gelände, Bauplatzgröße, Objekte, Flaggenabstand und Eingang prüfen. Häfen benötigen Hafenpunkte.
- Fehler melden: Version, Welt-Seed, Schritte und erwartetes/tatsächliches Ergebnis nennen; passende Screenshots oder Spielstände beilegen.

HQ = Hauptquartier und Anfangslager. Flagge = Straßenknoten mit Warenpuffer. Garnison = stationierte Soldaten. Reserve = Soldaten im Lager. Eingang/Ausgang = verbrauchte/erzeugte Waren. Vorkommen = abbaubarer Rohstoff der Mine. Welt-Seed = wiederholbare Anfangswelt, kein Spielstand.

Bekannte Grenzen: frühes Alpha-Balancing, KI und Animationen; kein Multiplayer; unvollständiger Ton; keine garantierte künftige Spielstandkompatibilität. Die Bauhilfe lädt Markierungen beim Schwenken in den sichtbaren Kartenausschnitt nach.

## Bildbeispiele

Screenshots: Einstellungen, Spieleinstellungen und Speicherabfrage (0.0.2-dev).

![settings — de](settings_de.png)

![game — de](game_de.png)

![leave — de](leave_de.png)
