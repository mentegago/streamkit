# Build and launch the offline test on a Windows desktop. The release variant
# uses the release output directory, so rebuild lib/main.dart before packaging.
param([switch]$Release, [switch]$Audio)
$ErrorActionPreference = 'Stop'
$mode = if ($Release) { 'release' } else { 'debug' }
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    flutter build windows "--$mode" --no-pub -t tool/windows_smoke.dart
    if ($LASTEXITCODE) { throw 'Could not build the Windows smoke test.' }

    $exe = (Resolve-Path "build/windows/x64/runner/$mode/streamkit.exe").Path
    $dir = (New-Item -ItemType Directory -Path "build/windows-test-$([guid]::NewGuid())").FullName
    $log = Join-Path $dir 'build/window-test/test.log'
    $settings = Join-Path $dir 'build/window-test/settings.json'
    if ($Audio) { Copy-Item -LiteralPath 'tool/fixtures/silence.mp3' -Destination $dir }
    $err = Join-Path $dir 'stderr.log'
    $app = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru -WindowStyle Hidden -RedirectStandardError $err
    try {
        if (!$app.WaitForExit(35000)) { throw "Test hung. See $log" }
        if ($app.ExitCode) { throw "Reader exited with $($app.ExitCode). See $log" }
        $result = Get-Content -LiteralPath $log -Raw
        if ($result -match 'ERROR' -or $result -notmatch 'Closing reader from Settings' -or $result -notmatch 'Playback continued in one window') {
            throw "Window checks failed. See $log"
        }
        if (Select-String -LiteralPath $err -SimpleMatch 'Failed to update ui::AXTree') {
            throw "Native accessibility tree update failed. See $err"
        }
        if ($Audio) {
            $clips = Join-Path $dir 'build/window-test/StreamKit'
            if ($result -notmatch 'Windows decoder warmed and paused' -or
                $result -notmatch 'First clip completed' -or
                (Get-ChildItem -LiteralPath $clips -Filter *.mp3) -or
                (Select-String -LiteralPath $err -SimpleMatch 'non-platform thread')) {
                throw "Audio regression. See $log and $err"
            }
        }
        $saved = Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json
        if ($saved.appearance.language -ne 'ja' -or $saved.speech.volume -ne 37 -or !$saved.session.twitchWasRunning -or
            !$saved.session.youtubeWasRunning) {
            throw "The reader lost an edit or a resume preference. See $settings"
        }
        Write-Output 'Windows smoke test passed. The reader and Settings shared one window and closed cleanly.'
    } finally {
        if (!$app.HasExited) { Stop-Process -InputObject $app -Force }
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -TotalCount 60 }
    }
} finally {
    Pop-Location
}
