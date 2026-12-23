; Inno Setup script for UniConfig Config Panel.
; Invoked by build-installer.ps1: ISCC /DAppVersion=0.1.1 /DArch=x64 /DSourceDir=... uniconfig.iss
#ifndef AppVersion
  #define AppVersion "0.2.1"
#endif
#ifndef Arch
  #define Arch "x64"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\dist\stage"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\dist"
#endif

[Setup]
AppId={{A4E8C2F1-5B3D-4E91-9A0C-1F2D3E4B5C6D}
AppName=UniConfig Config Panel
AppVersion={#AppVersion}
AppPublisher=DevCentr
AppPublisherURL=https://github.com/dev-centr/uniconfig
AppSupportURL=https://github.com/dev-centr/uniconfig
AppUpdatesURL=https://github.com/dev-centr/uniconfig/releases
DefaultDirName={autopf}\UniConfig Config Panel
DefaultGroupName=UniConfig
DisableProgramGroupPage=yes
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#OutputDir}
OutputBaseFilename=uniconfig-{#AppVersion}-windows-{#Arch}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
LicenseFile=..\..\LICENSE
SetupIconFile=..\..\assets\icons\uniconfig.ico
UninstallDisplayIcon={app}\uniconfig.ico
#if Arch == "arm64"
ArchitecturesAllowed=arm64
ArchitecturesInstallIn64BitMode=arm64
#else
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\uniconfig.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\vello_bridge.dll"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "{#SourceDir}\fallback-catalog\*"; DestDir: "{app}\fallback-catalog"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\assets\icons\uniconfig.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\UniConfig Config Panel"; Filename: "{app}\uniconfig.exe"; IconFilename: "{app}\uniconfig.ico"
Name: "{autodesktop}\UniConfig Config Panel"; Filename: "{app}\uniconfig.exe"; IconFilename: "{app}\uniconfig.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\uniconfig.exe"; Description: "{cm:LaunchProgram,UniConfig Config Panel}"; Flags: nowait postinstall skipifsilent