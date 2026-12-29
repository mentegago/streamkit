; Windows installer for StreamKit Chat Reader.
; For CI use: SourceDir, OutputDir, and MyAppVersion must be passed via /D flags.
; Example:
;   ISCC.exe /DMyAppVersion=0.10.1 /DSourceDir=build\windows\x64\runner\Release /DOutputDir=installer\builds installer\installer.iss

#define MyAppFamily "StreamKit"
#define MyAppProduct "Chat Reader"
#define MyAppName MyAppFamily + " " + MyAppProduct
#define MyAppPublisher "Mentega Goreng"
#define MyAppURL "https://github.com/mentegago/streamkit"
#define MyAppExeName "streamkit.exe"
; Keep the same Windows target across the Inno Setup 6.3 identifier change.
#define MyAppArchitecture (Ver >= EncodeVer(6, 3, 0) ? "x64os" : "x64")

[Setup]
AppId={{FC018FFD-842E-4066-B223-2035036C6E5B}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\Mentega {#MyAppFamily}\{#MyAppProduct}
DisableProgramGroupPage=yes
PrivilegesRequiredOverridesAllowed=commandline
OutputDir={#OutputDir}
OutputBaseFilename=StreamKit_{#MyAppVersion}_Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode={#MyAppArchitecture}
ArchitecturesAllowed={#MyAppArchitecture}
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
SetupIconFile=..\windows\runner\resources\app_icon.ico

[Messages]
SetupAppTitle={#MyAppName} {#MyAppVersion} Setup
SetupWindowTitle=Setup - {#MyAppName} {#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; The previous helper can still be running while Setup installs this version.
Source: "{#SourceDir}\StreamKitUpdate.exe"; DestDir: "{app}"; DestName: "StreamKitUpdate-{#MyAppVersion}.exe"; Flags: ignoreversion
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "StreamKitUpdate.exe"; Flags: ignoreversion recursesubdirs createallsubdirs
; NOTE: Don't use "Flags: ignoreversion" on any shared system files

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; BeforeInstall: MigrateShortcut('{autoprograms}')
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon; BeforeInstall: MigrateShortcut('{autodesktop}')

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
// Previous releases used the family name alone. Only rename the plain shortcut
// to this installation, and only when Setup is about to install its replacement.
procedure MigrateShortcut(Folder: String);
var
  OldPath, NewPath: String;
  Shell, Shortcut: Variant;
begin
  Folder := AddBackslash(ExpandConstant(Folder));
  OldPath := Folder + 'StreamKit.lnk';
  NewPath := Folder + '{#MyAppName}.lnk';
  if not FileExists(OldPath) or FileExists(NewPath) then Exit;
  try
    Shell := CreateOleObject('WScript.Shell');
    Shortcut := Shell.CreateShortcut(OldPath);
    if (CompareText(Shortcut.TargetPath, ExpandConstant('{app}\{#MyAppExeName}')) = 0)
       and (Shortcut.Arguments = '') then
      if not RenameFile(OldPath, NewPath) then Log('Could not rename ' + OldPath);
  except
    Log('Leaving existing shortcut in place: ' + GetExceptionMessage);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    if IsAdminInstallMode then
      DeleteFile(ExpandConstant('{app}\per-user.install'))
    else
      SaveStringToFile(ExpandConstant('{app}\per-user.install'), '', False);
end;

[UninstallDelete]
Type: files; Name: "{app}\per-user.install"
