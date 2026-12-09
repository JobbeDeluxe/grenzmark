# Versionsstände

## Noch unveröffentlicht

- Landträger laufen mit acht Phasen, schauen und strecken sich gelegentlich beim
  Warten und zeigen die tatsächliche Ware an der Hand (#12, #74).

## v0.0.4 — Alpha (2026-12-05)

- Unvollständige Spielstände werden vor dem Weltaufbau abgewiesen. Die laufende
  Partie bleibt bei einem solchen Ladefehler erhalten (#94).
- Die Minikarte verwendet ihren Geländehintergrund erneut. Das beseitigt das
  periodische Neuzeichnen aller sichtbaren Geländeknoten auf großen Karten (#30).
- Größere Rangabzeichen in Militärfenstern, mit zweiter Reihe für große Garnisonen
  und Rang-Tooltips, die beim Sprachwechsel aktualisiert werden (#85).

## v0.0.3 — Alpha (2026-12-04)

- Fehlende UI-Rangabzeichen und bestehende Rang-Sprites 1–4 in Blau/Rot ins
  Repository aufgenommen; verhindert Ersatzflächen im Wachhaus-UI.
- Planierer, Bauarbeiter und Produktionsarbeiter haben Laufgrafiken in sechs
  Blickrichtungen. Auf dem An- und Rückmarsch bleibt der Bauberuf sichtbar (#74).
- Zivile Figuren verlassen das HQ sichtbar durch die Tür. Planierer und
  Bauarbeiter laufen bei ihrer Rückkehr von der Flagge bis zur HQ-Tür (#82).
- Planierer und Bauarbeiter laufen auch zwischen Baustellenflagge und Arbeitsplatz.
  Produktionsarbeiter betreten ihr Gebäude sichtbar durch den Eingang (#82).
- Deutsche und englische README mit Sprachlinks und Mitmach-Anleitung.
- Deutsch/Englisch in Menü und Spiel umschaltbar, dauerhaft gespeichert; Katalog
  für Menüs, Waren, Gebäude, Berufe, Ränge, Status und Meldungen (#76).
- Spielerhandbuch DE/EN mit Einstieg, Mechanik, Menüwegen, Steuerung und FAQ;
  offline aus Hauptmenü und Spieleinstellungen erreichbar (#77).
- Beim Verlassen ungespeicherte Änderungen speichern/verwerfen oder abbrechen;
  Speicherfehler verhindert das Schließen (#71).
- Die Bauhilfe bereitet Bauplätze bei ruhender Kamera vor. Beim Schwenken und
  Zoomen ergänzt sie neue Marker ausgehend von der Bildschirmmitte (#72).
- Weit herausgezoomt zeigt die Bauhilfe einen begrenzten mittleren Bereich.
  Marker prüfen bei Verdeckung nur noch nahe Bäume (#72).
- Escape öffnet ein Spielmenü mit Pause, Speichern, Laden und Beenden.
- Höhen und Terrain werden auf größeren Karten parallel berechnet. Große
  Gebietsgrenzen werden auch während der Partie parallel vorbereitet.
- Der Hafenmarker der Bauhilfe und der Mausvorschau ist goldfarben.
- Fortschrittsanzeige beim Erstellen einer Karte und beim Laden eines Spielstands.
  Die Karte wird im Hintergrund berechnet, während der Balken sichtbar bleibt.

## v0.0.1 — Alpha (2026-12-01)

Erster veröffentlichter, versionierter Teststand für Windows x64.

- Aufbau, Straßennetz, Warenfluss, Produktionsketten, Militär, KI und Save/Load.
- Soldaten laufen durch Gebäudetüren und bei Überbesatzung/Abriss zurück zum HQ.
  Ränge und laufende Versorgungs-/Rückmärsche bleiben beim Speichern erhalten (#73).
- Neuer Gefreiter mit vier Laufphasen in sechs Richtungen, hellblauer Spieler-
  und roter Gegnervariante. Fehlende Rang-Sheets nutzen diese Grundfigur (#74).
- Versionsnummer im Hauptmenü und wiederholbarer Windows-Export.

### Bekannte Grenzen

- Frühe Alpha; Balancing, KI, Darstellung und Animationen sind noch in Arbeit.
- Die übrigen Figuren und Soldatenränge brauchen weitere Animationsarbeit (#74).
- Bauplatz-Overlay bei großen Gebieten noch langsam (#72).
- Beim Verlassen des Spiels fehlt die Speicherabfrage (#71); vorher speichern.
- Kein Multiplayer, noch kein vollständiger Sound-/Musikumfang.
- Kompatibilität von Spielständen über zukünftige Versionen ist noch nicht zugesichert.

Feedback bitte mit Versionsnummer, Welt-Code/Seed, Reproduktionsschritten und
gegebenenfalls Spielstand als GitHub-Issue melden.
