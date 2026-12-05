# Alpha-Releases erstellen

Releases bekommen einen festen Git-Tag auf `main`, beginnend mit `v0.0.1`.
Frühe Versionen werden auf GitHub als **Pre-release** markiert. Bestehende Tags
und veröffentlichte Downloads nicht überschreiben; Korrekturen bekommen eine
neue Versionsnummer.

## Windows x64

Voraussetzungen: Godot **4.6.3 stable**, passende Export-Templates und PowerShell.
Templates: offizielles `Godot_v4.6.3-stable_export_templates.tpz` aus
[Godot-Builds](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable).
SHA-512 mit der dort veröffentlichten `SHA512-SUMS.txt` prüfen. Templates lassen
sich über Godots Export-Template-Verwaltung installieren.

1. Version in `project.godot`, Windows-Metadaten in `export_presets.cfg` und
   `CHANGELOG.md` aktualisieren.
2. Änderungen testen und per PR nach `main` übernehmen.
3. Für den Build einen sauberen Checkout des freizugebenden Commits verwenden;
   keine lokalen/unversionierten Entwürfe mit exportieren.
4. Im Checkout ausführen:

```powershell
.\scripts\build_windows.ps1 -GodotExe 'C:\Pfad\zu\Godot_v4.6.3-stable_win64_console.exe'
```

Das Skript importiert Ressourcen, führt Kerntests aus, exportiert, prüft den
Start des Windows-Builds und erstellt ZIP und SHA256-Datei unter `build/`.
Die ZIP enthält EXE, PCK, Startanleitung, Changelog und Lizenzhinweise.

Anschließend Git-Tag setzen und die Dateien mit den Versionshinweisen als
GitHub-Pre-release veröffentlichen. Die Versionshinweise sollen geprüfte
Funktionen und verbleibende Alpha-Grenzen nennen.

Der Workflow `Windows Alpha` führt denselben Build auf GitHub aus: bei neuen
`v*`-Tags oder manuell über Actions. Er stellt ZIP, SHA256 und Prüfprotokolle als
Artefakte bereit. Die Veröffentlichung als Release erfolgt bewusst separat.

Grundlage des Presets: [Godot-Exportdokumentation](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_projects.html).
