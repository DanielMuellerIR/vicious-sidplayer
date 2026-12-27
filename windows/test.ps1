#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][string]$Evidence,
    [switch]$LargeLibrary,
    [switch]$Soak
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$Bundle = (Resolve-Path $Bundle).ProviderPath
$Evidence = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Evidence)
$python = "$Bundle\python\python.exe"
$oldPath = $env:PATH
$oldPlatform = $env:QT_QPA_PLATFORM
$oldScale = $env:QT_SCALE_FACTOR
$oldEncoding = $env:PYTHONUTF8

function Invoke-PlayerTest([string]$Script, [string[]]$Parameters) {
    & $python -B -X utf8 "$PSScriptRoot\$Script" @Parameters
    if ($LASTEXITCODE) { throw "Fehler in $Script ($LASTEXITCODE)" }
}
Push-Location $root
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $env:PYTHONUTF8 = '1'
    Invoke-PlayerTest 'tests\updates.py' @()
    Invoke-PlayerTest 'tests\feed.py' @()
    Invoke-PlayerTest 'tests\console.py' @($Bundle)
    Invoke-PlayerTest 'tests\engine.py' @($Bundle)
    $suites = @('gui_smoke','desktop_regressions','update_gui')
    if ($LargeLibrary) { $suites += 'large_library' }
    foreach ($suite in $suites) {
        Invoke-PlayerTest 'tests-smoke.py' @($Bundle,$Evidence,$suite)
    }
    # SSH-Sitzungen haben keinen angemeldeten Compositor. Für Paint-Ereignisse
    # und die Skalierung einen explizit dimensionierten Qt-Bildschirm verwenden.
    $env:QT_QPA_PLATFORM = 'offscreen:configfile=windows/tests/screen.json'
    Invoke-PlayerTest 'tests-smoke.py' @($Bundle,$Evidence,'scope_animation')
    foreach ($scale in '1','1.25','1.5','2') {
        $env:QT_SCALE_FACTOR = $scale
        foreach ($language in 'de','en') {
            Invoke-PlayerTest 'tests\layout.py' @($Bundle,$Evidence,$language)
        }
    }
    $env:QT_QPA_PLATFORM = $oldPlatform
    $env:QT_SCALE_FACTOR = $oldScale
    if ($Soak) { Invoke-PlayerTest 'tests\soak.py' @($Bundle) }
} finally {
    $env:PATH = $oldPath
    $env:QT_QPA_PLATFORM = $oldPlatform
    $env:QT_SCALE_FACTOR = $oldScale
    $env:PYTHONUTF8 = $oldEncoding
    Pop-Location
}
