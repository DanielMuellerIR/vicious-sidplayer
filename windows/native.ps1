#requires -Version 7.2
param([Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
[void][IO.Directory]::CreateDirectory($Destination)
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $locator = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'Visual Studio C++ für x64 fehlt.' }
    & "$vs\Common7\Tools\Launch-VsDevShell.ps1" -SkipAutomaticLocation -Arch amd64 -HostArch amd64 | Out-Null
}
Push-Location $Destination
try {
    & "$PSScriptRoot\installer\icon.ps1" -Source "$root\src\AppIcon.png" -Destination "$Destination\player.ico"
    $version = (Get-Content "$root\VERSION" -Raw).Trim()
    if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Ungültige Version.' }
    $numbers = $version.Replace('.', ',')
    @"
1 ICON "player.ico"
1 VERSIONINFO
FILEVERSION $numbers,0
PRODUCTVERSION $numbers,0
FILETYPE 1
BEGIN
  BLOCK "StringFileInfo"
  BEGIN
    BLOCK "040904B0"
    BEGIN
      VALUE "FileDescription", "Vicious SID Player"
      VALUE "FileVersion", "$version"
      VALUE "ProductName", "Vicious SID Player"
      VALUE "ProductVersion", "$version"
    END
  END
  BLOCK "VarFileInfo"
  BEGIN
    VALUE "Translation", 0x409, 1200
  END
END
"@ | Set-Content player.rc -Encoding ascii
    & rc /nologo player.rc
    if ($LASTEXITCODE) { throw 'Ressource fehlt.' }
    $flags = @('/nologo','/std:c++20','/utf-8','/EHsc','/MT','/O2','/DUNICODE','/D_UNICODE','/W4')
    $manifest = "/MANIFESTINPUT:$PSScriptRoot\native\player.manifest"
    # WinRT übernimmt __FILE__ in Fehlermeldungen. Relative Quelldateien
    # vermeiden private absolute Pfade in der ausführbaren Datei.
    Set-Location $PSScriptRoot
    $flags += "/Fo$Destination/"
    & cl @flags native\player.cpp native\media.cpp "$Destination\player.res" "/Fe:$Destination\ViciousSIDPlayer.exe" /link /MANIFEST:EMBED $manifest /SUBSYSTEM:WINDOWS shell32.lib user32.lib windowsapp.lib
    if ($LASTEXITCODE) { throw 'Windows-Oberfläche konnte nicht gebaut werden.' }
    & cl @flags installer\launcher.cpp installer\installstate.cpp "$Destination\player.res" "/Fe:$Destination\ViciousSIDPlayerLauncher.exe" /link /MANIFEST:EMBED $manifest /SUBSYSTEM:WINDOWS shell32.lib user32.lib
    if ($LASTEXITCODE) { throw 'Starter konnte nicht gebaut werden.' }
} finally { Pop-Location }
