#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{8F5E3A91-6D4B-4E12-9F8A-7B2C1D904E61}
AppName=PQC-Kybe
AppVersion={#AppVersion}
AppVerName=PQC-Kybe {#AppVersion}
AppPublisher=TimBlane
AppPublisherURL=https://github.com/TimBlane/pqc-kybe
AppSupportURL=https://github.com/TimBlane/pqc-kybe/issues
DefaultDirName={autopf}\PQC-Kybe
DefaultGroupName=PQC-Kybe
AllowNoIcons=yes
LicenseFile=..\LICENSE
OutputDir=..\dist
OutputBaseFilename=PQC-Kybe-{#AppVersion}-windows-x64-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\pqc_kybe.exe
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\PQC-Kybe"; Filename: "{app}\pqc_kybe.exe"
Name: "{group}\{cm:UninstallProgram,PQC-Kybe}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\PQC-Kybe"; Filename: "{app}\pqc_kybe.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pqc_kybe.exe"; Description: "{cm:LaunchProgram,PQC-Kybe}"; Flags: nowait postinstall skipifsilent
