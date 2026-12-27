#requires -Version 7.2
[CmdletBinding()]
param(
    [ValidateSet('build', 'test')][string]$Action = 'build',
    [string]$Product,
    [string]$AudioDirectory,
    [ValidateSet('debug','release')][string]$Configuration = 'release',
    [ValidateRange(1,64)][int]$Jobs = 4
)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'Windows x64 erforderlich.' }
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $locator = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'Visual Studio C++ für x64 fehlt.' }
    & "$vs\Common7\Tools\Launch-VsDevShell.ps1" -SkipAutomaticLocation -Arch amd64 -HostArch amd64 | Out-Null
}
if ($AudioDirectory) {
    if ($Action -ne 'test') { throw 'AudioDirectory ist nur für Encodertests vorgesehen.' }
    $AudioDirectory = (Resolve-Path -LiteralPath $AudioDirectory).ProviderPath
}
Push-Location (Split-Path -Parent $PSScriptRoot)
$temporaryTools = @()
$previousDistribution = $env:VICIOUS_SID_DISTRIBUTION
try {
    $flags = @('--build-system', 'native', '-c', $Configuration, '--triple', 'x86_64-unknown-windows-msvc', '-j', "$Jobs")
    if ($Configuration -eq 'release') { $flags += @('-debug-info-format', 'none') }
    if ($Action -eq 'build' -and $Configuration -eq 'release') {
        $env:VICIOUS_SID_DISTRIBUTION = '1'
        $flags += @('--scratch-path', '.build/windows-distribution')
    } else { $env:VICIOUS_SID_DISTRIBUTION = $null }
    if ($Product) { $flags += @('--product', $Product) }
    if ($AudioDirectory) {
        # Die Engine sucht die Encoder absichtlich nur neben ihrem Programm.
        # Für den Test dieselben geprüften Programme wie im Paket verwenden.
        $hashes = Get-Content "$PSScriptRoot\audio.json" -Raw | ConvertFrom-Json -AsHashtable
        $testBin = "$pwd\.build\x86_64-unknown-windows-msvc\$Configuration"
        [void][IO.Directory]::CreateDirectory($testBin)
        foreach ($tool in 'ffmpeg.exe','ffprobe.exe') {
            $source = "$AudioDirectory\bin\$tool"
            $target = "$testBin\$tool"
            if ((Get-FileHash $source).Hash -ne $hashes["bin/$tool"]) { throw "Falsche Prüfsumme für $tool" }
            [IO.File]::Copy($source, $target, $false)
            $temporaryTools += $target
        }
    }
    & swift $Action @flags
    if ($LASTEXITCODE) { throw "Swift $Action fehlgeschlagen ($LASTEXITCODE)." }
} finally {
    $env:VICIOUS_SID_DISTRIBUTION = $previousDistribution
    Pop-Location
    foreach ($tool in $temporaryTools) { Remove-Item -LiteralPath $tool -Force }
}
