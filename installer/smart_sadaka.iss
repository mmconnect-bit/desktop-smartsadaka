; Inno Setup script for the Smart Sadaka Windows app.
; Build the app first:  flutter build windows --release
; Then compile this file with Inno Setup 6 (https://jrsoftware.org/isinfo.php).

#define AppName "Smart Sadaka"
#define AppVersion "1.0.0"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{6F1C2B9E-6C1A-4C55-9E64-5A0D2B7C3E11}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Smart Sadaka
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
OutputDir=output
OutputBaseFilename=SmartSadakaSetup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\smart_sadaka_desktop.exe
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
PrivilegesRequired=admin

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\smart_sadaka_desktop.exe"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\smart_sadaka_desktop.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\smart_sadaka_desktop.exe"; Description: "Open {#AppName}"; Flags: nowait postinstall skipifsilent
