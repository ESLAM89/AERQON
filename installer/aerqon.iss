; AERQON Windows installer (Inno Setup 6: https://jrsoftware.org/isdl.php)
; Built by installer\build_windows.ps1 — do not run directly before "flutter build windows".
#define AppName "AERQON"
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{6B7B6C2E-4F0D-4E5B-9A8E-AE20C0A11001}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=AERQON
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
UninstallDisplayIcon={app}\aerqon.exe
SetupIconFile=..\windows\runner\resources\app_icon.ico
OutputDir=..\build\installer
OutputBaseFilename=AERQON-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequiredOverridesAllowed=dialog
WizardStyle=modern

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\aerqon.exe"
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\aerqon.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\aerqon.exe"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
