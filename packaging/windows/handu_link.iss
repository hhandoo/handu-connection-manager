; Inno Setup 6 script. Build from the repository root after
; `flutter build windows --release`:
;   iscc /DAppVersion=1.0.0 packaging\windows\handu_link.iss
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppName "handuLINK"
#define AppExe "handu_link.exe"

[Setup]
; Never change AppId: it identifies the installation for upgrades.
AppId={{6E0D2B0C-2C53-4D0E-9D5B-9C1C6B1D7A44}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Harsh Handoo
AppCopyright=Copyright (C) 2026 Harsh Handoo
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Installs per user without elevation by default.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; The app supports Windows 10 and 11 only; older systems get a clear message.
MinVersion=10.0
SourceDir=..\..
OutputDir=dist
OutputBaseFilename=handu-link-{#AppVersion}-windows-x64-setup
SetupIconFile=windows\runner\resources\app_icon.ico
; Tells Explorer to refresh its icons when Setup ends, so shortcuts of an
; earlier version show the current icon instead of the cached old one.
ChangesAssociations=yes
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[InstallDelete]
; The program file of releases up to 0.3.1, when upgrading one of them.
Type: files; Name: "{app}\handu_connection_manager.exe"
; Shortcuts of releases up to 0.3.0, under their old name; they pointed at the file above.
Type: files; Name: "{group}\Handu Connection Manager.lnk"
Type: files; Name: "{autodesktop}\Handu Connection Manager.lnk"

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "NOTICE"; DestDir: "{app}"; Flags: ignoreversion
Source: "THIRD_PARTY_NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Registry]
; handulink:// links (Settings -> Integrations -> Launch links). The link is
; passed as the program's only argument; the app ignores it unless links are
; turned on, and always asks before opening the saved connection it names.
Root: HKA; Subkey: "Software\Classes\handulink"; ValueType: string; ValueName: ""; ValueData: "URL:handuLINK launch link"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\handulink"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\handulink\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKA; Subkey: "Software\Classes\handulink\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; An update started from the app runs silently: start the new version afterwards,
; as the user who started it (not elevated). Other silent installs, such as
; winget or Intune, do not start the app.
Filename: "{app}\{#AppExe}"; Flags: nowait runasoriginaluser; Check: ShouldRelaunch

[Code]
// The in-app updater passes /CLOSEAPPLICATIONS (0.3.2 and later); /RELAUNCH=1
// asks for the same explicitly.
function ShouldRelaunch: Boolean;
begin
  Result := WizardSilent and
    ((ExpandConstant('{param:RELAUNCH|0}') = '1') or (Pos('/CLOSEAPPLICATIONS', Uppercase(GetCmdTail)) > 0));
end;
