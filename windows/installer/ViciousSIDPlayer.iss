; Aus Mucke Baby, Copyright (c) 2026 Daniel Müller, MIT (LICENSE-MIT.txt).
#ifndef BuildVersion
#error BuildVersion is required.
#endif
#ifndef RuntimeDir
#error RuntimeDir is required.
#endif
#ifndef LauncherExe
#error LauncherExe is required.
#endif
#ifndef OutputDir
#error OutputDir is required.
#endif
#ifndef InstallName
#define InstallName "ViciousSIDPlayer"
#endif
#ifndef DisplayName
#define DisplayName "Vicious SID Player"
#endif

[Setup]
AppId={#InstallName}.Windows
AppName={#DisplayName}
ChangesAssociations=yes
AppVersion={#BuildVersion}
VersionInfoVersion={#BuildVersion}
DefaultDirName={localappdata}\Programs\{#InstallName}
DisableDirPage=yes
DefaultGroupName={#DisplayName}
DisableProgramGroupPage=yes
OutputDir={#OutputDir}
OutputBaseFilename={#InstallName}-{#BuildVersion}-windows-x64
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
SetupMutex={#InstallName}.Windows.Setup
CloseApplications=no
RestartApplications=no
UninstallDisplayIcon={app}\ViciousSIDPlayerLauncher.exe
Compression=lzma2/fast
SetupIconFile={#IconFile}
#ifdef Signing
SignTool=vicious
SignedUninstaller=yes
#endif
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"; LicenseFile: "VC-Runtime-en.txt"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"; LicenseFile: "VC-Runtime-de.txt"

[CustomMessages]
english.Preview=Preview in Vicious SID Player
german.Preview=Vorschau mit Vicious SID Player
english.ExistingVersion=This version already runs, is prepared, or is older than the installed version.
german.ExistingVersion=Diese Version läuft bereits, ist vorbereitet oder älter als die installierte Version.
english.VersionDirectoryFailed=Setup could not create a new folder for this version.
german.VersionDirectoryFailed=Setup konnte keinen neuen Ordner für diese Version anlegen.
english.StageFailed=The new version could not be prepared for the next start.
german.StageFailed=Die neue Version konnte nicht für den nächsten Start vorbereitet werden.
english.CloseBeforeUninstall=Quit Vicious SID Player before uninstalling.
german.CloseBeforeUninstall=Beende Vicious SID Player vor der Deinstallation.

[Dirs]
Name: "{code:PackageDirectory}"; Flags: uninsalwaysuninstall

[Files]
Source: "{#LauncherExe}"; DestName: "ViciousStageCheck.exe"; Flags: dontcopy noencryption
Source: "{#LauncherExe}"; DestDir: "{app}"; DestName: "ViciousSIDPlayerLauncher.exe"; Flags: onlyifdoesntexist
Source: "{#LauncherExe}"; DestDir: "{code:PackageDirectory}"; DestName: "ViciousLauncherUpdate.exe"; Flags: ignoreversion
; Die Versionskopie gehört wie der Helfer genau zu diesem Paket. Inno räumt
; den Marker auch bei einem Abbruch oder einer Deinstallation mit auf.
Source: "{#RuntimeDir}\VERSION"; DestDir: "{code:PackageDirectory}"; DestName: "launcher.pending"; Flags: ignoreversion
Source: "{#RuntimeDir}\*"; DestDir: "{code:PackageDirectory}"; Flags: ignoreversion recursesubdirs createallsubdirs

#ifndef TestInstall
[Icons]
Name: "{autoprograms}\{#DisplayName}"; Filename: "{app}\ViciousSIDPlayerLauncher.exe"; WorkingDir: "{app}"; AppUserModelID: "ViciousSIDPlayer.Windows"

[Registry]
Root: HKCU; Subkey: "Software\Classes\SystemFileAssociations\.sid\shell\ViciousSIDPreview"; ValueType: string; ValueData: "{cm:Preview}"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\SystemFileAssociations\.sid\shell\ViciousSIDPreview\command"; ValueType: string; ValueData: """{app}\ViciousSIDPlayerLauncher.exe"" --preview ""%1"""
Root: HKCU; Subkey: "Software\Classes\ViciousSIDPlayer.SID"; ValueType: string; ValueData: "Commodore 64 SID"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\ViciousSIDPlayer.SID\DefaultIcon"; ValueType: string; ValueData: """{app}\ViciousSIDPlayerLauncher.exe"",0"
Root: HKCU; Subkey: "Software\Classes\ViciousSIDPlayer.SID\shell\open\command"; ValueType: string; ValueData: """{app}\ViciousSIDPlayerLauncher.exe"" ""%1"""
Root: HKCU; Subkey: "Software\Classes\.sid\OpenWithProgids"; ValueName: "ViciousSIDPlayer.SID"; ValueType: string; ValueData: ""; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Classes\vicioussid"; ValueType: string; ValueData: "URL:Vicious SID Player"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\vicioussid"; ValueName: "URL Protocol"; ValueType: string; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\vicioussid\shell\open\command"; ValueType: string; ValueData: """{app}\ViciousSIDPlayerLauncher.exe"" ""%1"""
#endif

[UninstallDelete]
Type: files; Name: "{app}\vicious-update.lock"
Type: files; Name: "{app}\vicious-failed-version"
Type: files; Name: "{app}\vicious-preview.lock"
Type: files; Name: "{app}\vicious-install.state"
Type: files; Name: "{app}\vicious-install.state.new"
Type: files; Name: "{app}\vicious-install.lock"
Type: files; Name: "{app}\vicious-launch.lock"
Type: dirifempty; Name: "{app}\versions"
Type: dirifempty; Name: "{app}"

[Code]
var
  StageFailed: Boolean;
  PackageFolder: String;
  UninstallLease, PreviewLease: THandle;

function OpenLaunchLease(FileName: String; DesiredAccess, ShareMode: LongWord;
  SecurityAttributes: THandle; CreationDisposition, Flags: LongWord;
  TemplateFile: THandle): THandle;
  external 'CreateFileW@kernel32.dll stdcall uninstallonly';
function CloseLaunchLease(Handle: THandle): LongInt;
  external 'CloseHandle@kernel32.dll stdcall uninstallonly';

function ReplaceLauncher(Source, Destination: String; Flags: LongWord): LongInt;
  external 'MoveFileExW@kernel32.dll stdcall setuponly';
function PathAttributes(FileName: String): LongWord;
  external 'GetFileAttributesW@kernel32.dll stdcall setuponly';
function CreatePackageFolder(FileName: String; SecurityAttributes: THandle): LongInt;
  external 'CreateDirectoryW@kernel32.dll stdcall setuponly';

function PackageDirectory(Param: String): String;
begin
  if PackageFolder = '' then
    Result := ExpandConstant('{app}\versions\{#BuildVersion}')
  else
    Result := ExpandConstant('{app}\versions\') + PackageFolder;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode, Attempt: Integer;
  Versions, Candidate: String;
  Attributes: LongWord;
begin
  Result := CustomMessage('ExistingVersion');
  if not FileExists(ExpandConstant('{tmp}\ViciousStageCheck.exe')) then
    ExtractTemporaryFile('ViciousStageCheck.exe');
  if not Exec(ExpandConstant('{tmp}\ViciousStageCheck.exe'),
    '--can-stage {#BuildVersion} "' + ExpandConstant('{app}') + '"',
    ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    Exit;
  if ResultCode <> 0 then
    Exit;
  Result := '';
  if PackageFolder <> '' then
    Exit;

  Result := CustomMessage('VersionDirectoryFailed');
  Versions := ExpandConstant('{app}\versions');
  if not ForceDirectories(Versions) then
    Exit;
  Attributes := PathAttributes(Versions);
  if (Attributes = $FFFFFFFF) or ((Attributes and $00000400) <> 0) then
    Exit;

  { Dateireste eines Abbruchs bleiben unberührt. Jeder Versuch besitzt einen
    frisch angelegten Ordner, bevor Inno die erste Paketdatei installiert. }
  for Attempt := 0 to 9999 do
  begin
    Candidate := '{#BuildVersion}';
    if Attempt <> 0 then
      Candidate := Candidate + '-retry-' + IntToStr(Attempt);
    if CreatePackageFolder(Versions + '\' + Candidate, 0) <> 0 then
    begin
      PackageFolder := Candidate;
      Result := '';
      Exit;
    end;
    if PathAttributes(Versions + '\' + Candidate) = $FFFFFFFF then
      Exit;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  Installed, Candidate: String;
  Deferred: Boolean;
begin
  if CurStep <> ssPostInstall then
    Exit;
  StageFailed := not Exec(PackageDirectory('') + '\ViciousSIDPlayer.exe', '--self-test',
    PackageDirectory(''), SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if not StageFailed then
    StageFailed := ResultCode <> 0;
  if StageFailed then
  begin
    SuppressibleMsgBox(CustomMessage('StageFailed'), mbError, MB_OK, IDOK);
    Exit;
  end;
  Installed := ExpandConstant('{app}\ViciousSIDPlayerLauncher.exe');
  Candidate := PackageDirectory('') + '\ViciousSIDPlayerLauncher.new';
  { Nur ein unbenutzter Starter kann atomar ersetzt werden. Bei laufender
    App schreibt der bisherige Starter selbst den kompatiblen Zustand. }
  Deferred := True;
  if FileCopy(ExpandConstant('{tmp}\ViciousStageCheck.exe'), Candidate, True) then
  begin
    Deferred := ReplaceLauncher(Candidate, Installed, $00000009) = 0;
    if Deferred then
      DeleteFile(Candidate);
  end;
  if not Deferred then
    DeleteFile(PackageDirectory('') + '\launcher.pending');
  StageFailed := not Exec(Installed, '--stage ' + PackageFolder,
    ExpandConstant('{app}'), SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if not StageFailed then
    StageFailed := ResultCode <> 0;
  if Deferred and not StageFailed then
    StageFailed := not Exec(PackageDirectory('') + '\ViciousLauncherUpdate.exe',
      '--finish-launcher', PackageDirectory(''), SW_HIDE, ewNoWait, ResultCode);
  if StageFailed then
    SuppressibleMsgBox(CustomMessage('StageFailed'), mbError, MB_OK, IDOK);
end;

function GetCustomSetupExitCode: Integer;
begin
  Result := 0;
  if StageFailed then
    Result := 23;
end;

procedure DeinitializeSetup;
begin
  if PackageFolder <> '' then
    RemoveDir(PackageDirectory(''));
end;

function InitializeUninstall: Boolean;
begin
  { Die Deinstallation löscht nur protokollierte Paketdateien und diese Zustandsdaten.
    Die Sperre gilt bis zum Ende. FILE_SHARE_DELETE gestattet das Entfernen der Sperrdatei. }
  UninstallLease := OpenLaunchLease(ExpandConstant('{app}\vicious-launch.lock'),
    $C0000000, $00000004, 0, 4, $00200000, 0);
  { CreateFileW meldet einen Fehler mit einheitlich gesetzten unteren 32 Handle-Bits. }
  PreviewLease := OpenLaunchLease(ExpandConstant('{app}\vicious-preview.lock'),
    $C0000000, $00000004, 0, 4, $00200000, 0);
  Result := (LongWord(UninstallLease) <> $FFFFFFFF) and (LongWord(PreviewLease) <> $FFFFFFFF);
  if not Result then
    SuppressibleMsgBox(CustomMessage('CloseBeforeUninstall'), mbError, MB_OK, IDOK);
end;

procedure DeinitializeUninstall;
begin
  if (PreviewLease <> 0) and (LongWord(PreviewLease) <> $FFFFFFFF) then
    CloseLaunchLease(PreviewLease);
  if (UninstallLease <> 0) and (LongWord(UninstallLease) <> $FFFFFFFF) then
    CloseLaunchLease(UninstallLease);
end;
