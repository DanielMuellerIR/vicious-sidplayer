#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][string]$NativeDirectory,
    [Parameter(Mandatory)][string]$Output,
    [Parameter(Mandatory)][string]$Iscc,
    [Parameter(Mandatory)][ValidatePattern('^[0-9A-Fa-f]{40}$')][string]$Thumbprint,
    [string]$SourceCache,
    [string]$SourceLock,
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
    if (!$SourceCache -or !$SourceLock) { throw 'Für das Release -SourceCache und -SourceLock angeben.' }
    $SourceCache = (Resolve-Path -LiteralPath $SourceCache).ProviderPath
    $SourceLock = (Resolve-Path -LiteralPath $SourceLock).ProviderPath
    if ($Thumbprint -ne (Get-Content "$root\config\windows-publisher.txt" -Raw).Trim()) {
        throw 'Das Zertifikat stimmt nicht mit dem für Updates erwarteten Herausgeber überein.'
    }
    if ($version -cne (Get-Content "$root\VERSION" -Raw).Trim()) { throw 'Abweichende Paketversion.' }
    if ((Get-FileHash "$root\config\sparkle-public-key.txt").Hash -ne
        (Get-FileHash "$Bundle\update-public-key.txt").Hash) { throw 'Falscher Updateschlüssel.' }
}
$setup = "$Output\$name-$version-windows-x64.exe"
$sourceName = "$name-$version-windows-x64-sources.zip"
$outputs = @($setup)
if (-not $TestInstall) { $outputs += @("$Output\$sourceName", "$Output\$sourceName.sha256") }
foreach ($file in $outputs) {
    if (Test-Path -LiteralPath $file) { throw "Vorhandene Release-Datei bleibt erhalten: $file" }
}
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
$temporary = $null
$completed = @()
try {
    $destination = $Output
    if (-not $TestInstall) {
        $temporary = [IO.Directory]::CreateDirectory((Join-Path $Output ('.release-' + [guid]::NewGuid()))).FullName
        $destination = $temporary
    }
    $candidate = Join-Path $destination (Split-Path -Leaf $setup)
    # Der Compiler signiert den erzeugten Deinstaller und danach das vollständige Setup.
    $pwsh = (Get-Command pwsh).Source
    $signCommand = '/Svicious=$q{0}$q -NoProfile -File $q{1}$q -Thumbprint {2} -Files $f' -f $pwsh, $sign, $Thumbprint
    $flags = @('/Q', "/DBuildVersion=$version", "/DRuntimeDir=$Bundle", "/DLauncherExe=$launcher",
               "/DOutputDir=$destination", "/DIconFile=$NativeDirectory\player.ico", '/DSigning', $signCommand)
    if ($TestInstall) { $flags += @('/DTestInstall', "/DInstallName=$name", '/DDisplayName=Vicious SID Player Test') }
    & $Iscc @flags "$PSScriptRoot\installer\ViciousSIDPlayer.iss"
    if ($LASTEXITCODE -or -not (Test-Path -LiteralPath $candidate)) { throw 'Setup-Bau fehlgeschlagen.' }
    if ((Get-AuthenticodeSignature $candidate).SignerCertificate.Thumbprint -ne $Thumbprint) {
        throw 'Falsche Setupsignatur.'
    }
    if (-not $TestInstall) {
        & "$Bundle\python\python.exe" -B -X utf8 "$PSScriptRoot\source-bundle.py" pack `
            --bundle $Bundle --source-cache $SourceCache --source-lock $SourceLock --setup $candidate --output $temporary
        if ($LASTEXITCODE) { throw 'Bau des Quellarchivs fehlgeschlagen.' }
        # Das Setup erscheint erst, wenn die zugehörigen Quellen und ihre Prüfsumme vorliegen.
        foreach ($file in @("$sourceName.sha256", $sourceName, (Split-Path -Leaf $setup))) {
            $target = Join-Path $Output $file
            [IO.File]::Move((Join-Path $temporary $file), $target)
            $completed += $target
        }
    }
} catch {
    foreach ($file in $completed) { Remove-Item -LiteralPath $file -Force }
    throw
} finally {
    if ($temporary) { Remove-Item -LiteralPath $temporary -Recurse -Force }
}
Write-Output "BUILD OK: $setup"
