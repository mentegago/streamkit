# Exercise the built Windows helper with a tiny, unprivileged Inno fixture.
param([string]$Compiler = 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe')
$ErrorActionPreference = 'Stop'
$root = (New-Item -ItemType Directory -Path "build/helper test $([guid]::NewGuid())").FullName
Copy-Item build/windows/x64/runner/Release/StreamKitUpdate.exe $root
New-Item -ItemType File -Path "$root/per-user.install" | Out-Null
@'
[Setup]
AppName=StreamKit fixture
AppVersion=1
CreateAppDir=no
Uninstallable=no
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=commandline
OutputDir=.
OutputBaseFilename=fixture
[Code]
procedure CurStepChanged(Step: TSetupStep);
begin
  if Step = ssPostInstall then
    SaveStringToFile(ExpandConstant('{src}\ran'), 'ok', False);
end;
'@ | Set-Content -LiteralPath "$root/fixture.iss" -Encoding ascii
& $Compiler /Q "$root/fixture.iss"
if ($LASTEXITCODE) { throw 'Fixture build failed' }
$hash = (Get-FileHash "$root/fixture.exe").Hash.ToLowerInvariant()
$size = (Get-Item "$root/fixture.exe").Length
foreach ($changed in $true, $false) {
    $dir = (New-Item -ItemType Directory -Path "$root/update-$changed").FullName
    $file = "$dir\Setup.exe"
    Copy-Item "$root/fixture.exe" $file
    if ($changed) {
        $bytes = [IO.File]::ReadAllBytes($file)
        $bytes[100] = $bytes[100] -bxor 1
        [IO.File]::WriteAllBytes($file, $bytes)
    }
    $marker = "$root\update.pending"
    Set-Content -LiteralPath $marker -Value '1'
    $parent = Start-Process -FilePath "$env:SystemRoot\System32\whoami.exe" -WindowStyle Hidden -PassThru
    $parent.WaitForExit()
    $process = Start-Process -FilePath "$root/StreamKitUpdate.exe" -ArgumentList @(
        $parent.Id, ('"' + $file + '"'), $hash, $size, ('"' + $marker + '"')
    ) -WindowStyle Hidden -Wait -PassThru
    if (($process.ExitCode -eq 0) -eq $changed -or
        (Test-Path -LiteralPath $file) -or
        (Test-Path -LiteralPath $marker) -ne $changed -or
        (Test-Path -LiteralPath "$dir/ran") -eq $changed) {
        throw "Helper failed (tampered=$changed, exit=$($process.ExitCode))"
    }
    Write-Output "Helper passed (tampered=$changed)"
}
