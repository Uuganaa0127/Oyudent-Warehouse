#ifndef AppVersion
  #error AppVersion is required
#endif

[Setup]
AppId=Oyudent.Warehouse.Desktop
AppName=Oyudent Warehouse
AppPublisher=Oyudent
AppVersion={#AppVersion}
VersionInfoVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\Oyudent Warehouse
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
WizardStyle=modern
SetupIconFile=..\..\build\warehouse.ico
UninstallDisplayIcon={app}\Oyudent-Warehouse.exe
OutputDir=..\..\build\installers
OutputBaseFilename=Oyudent-Warehouse-{#AppVersion}-Setup-x64
Compression=lzma2/fast

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"

[Files]
Source: "..\..\build\Oyudent-Warehouse-{#AppVersion}-Windows-x64.exe"; DestDir: "{app}"; DestName: "Oyudent-Warehouse.exe"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Oyudent Warehouse"; Filename: "{app}\Oyudent-Warehouse.exe"
Name: "{userdesktop}\Oyudent Warehouse"; Filename: "{app}\Oyudent-Warehouse.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Oyudent-Warehouse.exe"; Description: "Launch Oyudent Warehouse"; Flags: nowait postinstall skipifsilent
