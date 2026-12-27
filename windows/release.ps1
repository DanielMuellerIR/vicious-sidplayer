#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][string]$NativeDirectory,
    [Parameter(Mandatory)][string]$Output,
    [Parameter(Mandatory)][string]$Iscc,
    [Parameter(Mandatory)][ValidatePattern('^[0-9A-Fa-f]{40}$')][string]$Thumbprint,
    [switch]$TestInstall
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$Bundle = (Resolve-Path $Bundle).ProviderPath
$NativeDirectory = (Resolve-Path $NativeDirectory).ProviderPath
$Output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$version = (Get-Content "$Bundle\VERSION" -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Ungültige Version.' }
$name = if ($TestInstall) { 'ViciousSIDPlayerTest' } else { 'ViciousSIDPlayer' }
if (-not $TestInstall) {
    if ($Thumbprint -ne (Get-Content "$root\config\windows-publisher.txt" -Raw).Trim()) {
        throw 'Das Zertifikat stimmt nicht mit dem für Updates erwarteten Herausgeber überein.'
    }
    if ($version -cne (Get-Content "$root\VERSION" -Raw).Trim()) { throw 'Abweichende Paketversion.' }
    if ((Get-FileHash "$root\config\sparkle-public-key.txt").Hash -ne
        (Get-FileHash "$Bundle\update-public-key.txt").Hash) { throw 'Falscher Updateschlüssel.' }
}
$setup = "$Output\$name-$version-windows-x64.exe"
if (Test-Path -LiteralPath $setup) { throw 'Vorhandenes Setup bleibt erhalten.' }
$launcher = "$NativeDirectory\ViciousSIDPlayerLauncher.exe"
& "$Bundle\python\python.exe" -B -X utf8 "$PSScriptRoot\tests\package.py" $Bundle $launcher
if ($LASTEXITCODE) { throw 'Prüfung der Paketdateien fehlgeschlagen.' }
$sign = "$PSScriptRoot\installer\sign.ps1"
$programs = @($launcher, "$Bundle\ViciousSIDPlayer.exe", "$Bundle\bin\vicious-sid.exe",
              "$Bundle\bin\sidcheck.exe", "$Bundle\bin\vicious-sid-desktop-engine.exe")
& $sign -Thumbprint $Thumbprint -Files $programs
Set-Content "$Bundle\publisher.txt" -Encoding ascii -Value $Thumbprint
$probe = Start-Process "$Bundle\ViciousSIDPlayer.exe" -ArgumentList '--self-test' -PassThru
if (-not $probe.WaitForExit(45000)) { $probe.Kill($true); throw 'Zeitüberschreitung beim Starttest.' }
if ($probe.ExitCode) { throw "Paketstart fehlgeschlagen ($($probe.ExitCode))." }
# Der Compiler signiert den erzeugten Deinstaller und danach das vollständige Setup.
$pwsh = (Get-Command pwsh).Source
$signCommand = '/Svicious=$q{0}$q -NoProfile -File $q{1}$q -Thumbprint {2} -Files $f' -f $pwsh, $sign, $Thumbprint
$flags = @('/Q', "/DBuildVersion=$version", "/DRuntimeDir=$Bundle", "/DLauncherExe=$launcher",
           "/DOutputDir=$Output", "/DIconFile=$NativeDirectory\player.ico", '/DSigning', $signCommand)
if ($TestInstall) { $flags += @('/DTestInstall', "/DInstallName=$name", '/DDisplayName=Vicious SID Player Test') }
& $Iscc @flags "$PSScriptRoot\installer\ViciousSIDPlayer.iss"
if ($LASTEXITCODE -or -not (Test-Path $setup)) { throw 'Setup-Bau fehlgeschlagen.' }
if ((Get-AuthenticodeSignature $setup).SignerCertificate.Thumbprint -ne $Thumbprint) { throw 'Falsche Setupsignatur.' }
Write-Output "BUILD OK: $setup"
