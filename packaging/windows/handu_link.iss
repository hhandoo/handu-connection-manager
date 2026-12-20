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
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Installs per user without elevation by default.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SourceDir=..\..
OutputDir=dist
OutputBaseFilename=handu-link-{#AppVersion}-windows-x64-setup
SetupIconFile=windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[InstallDelete]
; The program file of releases up to 0.3.1, when upgrading one of them.
Type: files; Name: "{app}\handu_connection_manager.exe"

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; An update started from the app runs silently: start the new version afterwards.
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: WizardSilent
