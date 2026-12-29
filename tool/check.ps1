# Run after flutter pub get. Use the same Dart SDK as Flutter, including on
# machines that have a standalone Dart installation earlier in PATH.
param([switch]$Format)
$ErrorActionPreference = 'Stop'
$flutter = (Get-Command flutter -CommandType Application | Select-Object -First 1).Source
$dart = Join-Path (Split-Path -Parent $flutter) 'dart.bat'
if (-not (Test-Path -LiteralPath $dart)) { $dart = 'dart' }

Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    & $flutter gen-l10n
    if ($LASTEXITCODE) { throw 'Generating localizations failed.' }

    if ($Format) {
        & $dart format lib test tool
    } else {
        & $dart format --output=none --set-exit-if-changed lib test tool
    }
    if ($LASTEXITCODE) { throw 'Dart formatting failed. Run ./tool/check.ps1 -Format to apply formatting.' }

    & $flutter analyze --no-pub
    if ($LASTEXITCODE) { throw 'Flutter analysis failed.' }

    & $flutter test --no-pub --reporter expanded
    if ($LASTEXITCODE) { throw 'Flutter tests failed.' }

    node --test tool/release.test.mjs
    if ($LASTEXITCODE) { throw 'Release tooling tests failed.' }
} finally {
    Pop-Location
}
