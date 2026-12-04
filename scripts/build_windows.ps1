param(
    [Parameter(Mandatory = $true)][string]$GodotExe
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$enginePath = (Resolve-Path -LiteralPath $GodotExe).Path
Set-Location -LiteralPath $repoRoot
if ((git status --porcelain).Length -gt 0) {
    throw 'Release nur aus einem sauberen Checkout bauen.'
}
$engineVersion = & $enginePath --version
if ($engineVersion -notmatch '^4\.6\.3\.stable') { throw 'Godot 4.6.3 stable erforderlich.' }
$configText = Get-Content -LiteralPath (Join-Path $repoRoot 'project.godot') -Raw
$version = [regex]::Match($configText, 'config/version="([^"]+)"').Groups[1].Value
if (-not $version) { throw 'Versionsnummer fehlt.' }
$buildRoot = Join-Path $repoRoot 'build'
$packageName = "Grenzmark-v$version-windows-x64"
$packageDir = Join-Path $buildRoot $packageName
if (Test-Path -LiteralPath $packageDir) { throw "Buildziel existiert bereits: $packageDir" }
New-Item -ItemType Directory -Path $packageDir -Force | Out-Null

function Invoke-GodotStep([string]$LogName, [string[]]$EngineArgs) {
    $log = Join-Path $buildRoot $LogName
    & $enginePath @EngineArgs *> $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:|^ERROR:' -Quiet)) {
        Get-Content -LiteralPath $log -Tail 35
        throw "Godot-Schritt fehlgeschlagen: $LogName"
    }
}

Invoke-GodotStep 'import.log' @('--headless', '--path', $repoRoot, '--editor', '--import')
Invoke-GodotStep 'tests.log' @('--headless', '--path', $repoRoot, '--script', 'res://tests/test_core.gd')
Get-Content -LiteralPath (Join-Path $buildRoot 'tests.log') -Tail 1
Invoke-GodotStep 'localization.log' @('--headless', '--path', $repoRoot, '--script', 'res://tests/test_localization.gd')
Invoke-GodotStep 'ui-tests.log' @('--headless', '--path', $repoRoot, '--script', 'res://tests/test_ui_languages.gd')
Invoke-GodotStep 'loading.log' @('--headless', '--path', $repoRoot, '--script', 'res://tests/test_loading.gd')
Invoke-GodotStep 'build-spots.log' @('--headless', '--path', $repoRoot, '--script', 'res://tests/bench_buildspots.gd')
Invoke-GodotStep 'licenses.log' @('--headless', '--path', $repoRoot, '--script', 'res://scripts/export_licenses.gd', '--', (Join-Path $packageDir 'GODOT-LICENSES.txt'))
Invoke-GodotStep 'export.log' @('--headless', '--path', $repoRoot, '--export-release', 'Windows Desktop', (Join-Path $packageDir 'Grenzmark.exe'))

Copy-Item -LiteralPath (Join-Path $repoRoot 'LICENSE') -Destination (Join-Path $packageDir 'LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $repoRoot 'CHANGELOG.md') -Destination $packageDir
$sourceCommit = git rev-parse HEAD
@"
Grenzmark v$version - Alpha (Windows x64)
Quellstand: $sourceCommit

ZIP komplett entpacken, dann Grenzmark.exe starten.
Grenzmark.pck muss neben der EXE bleiben. Godot muss nicht installiert werden.
Speichern: F2 (schnell), F5 (Dialog); Laden: F3/F9.
Escape öffnet das Spielmenü. Die Ladeanzeige meldet den Fortschritt beim Kartenstart.
Beim Verlassen einer geänderten Partie können Sie speichern, verwerfen oder abbrechen.

Feedback mit Version, Welt-Code/Seed und Reproduktionsschritten:
https://github.com/JobbeDeluxe/grenzmark/issues
Bekannte Grenzen: siehe CHANGELOG.md.
"@ | Set-Content -LiteralPath (Join-Path $packageDir 'LIESMICH.txt') -Encoding utf8

$smokeLog = Join-Path $buildRoot 'export-smoke.log'
$process = Start-Process -FilePath (Join-Path $packageDir 'Grenzmark.exe') -ArgumentList @('--headless', '--quit-after', '30', '--log-file', "`"$smokeLog`"") -WorkingDirectory $packageDir -WindowStyle Hidden -PassThru
if (-not $process.WaitForExit(60000)) {
    Stop-Process -Id $process.Id
    throw 'Exportierter Build beendet den Starttest nicht.'
}
if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $smokeLog) -or (Select-String -LiteralPath $smokeLog -Pattern 'SCRIPT ERROR:|^ERROR:' -Quiet)) {
    throw 'Starttest des exportierten Builds fehlgeschlagen.'
}
$zipPath = Join-Path $buildRoot "$packageName.zip"
Compress-Archive -LiteralPath $packageDir -DestinationPath $zipPath
$checksum = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
"$checksum  $packageName.zip" | Set-Content -LiteralPath (Join-Path $buildRoot 'SHA256SUMS.txt') -Encoding ascii
Write-Output "Fertig: $zipPath"
Write-Output "SHA256: $checksum"
