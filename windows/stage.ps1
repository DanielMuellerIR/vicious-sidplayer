#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Destination,
    [Parameter(Mandatory)][string]$AudioDirectory,
    [string]$VCRuntime,
    [string]$Cache = "$env:LOCALAPPDATA\ViciousSidBuild\Downloads",
    [Parameter(Mandatory)][string]$NativeDirectory,
    [string]$SwiftRuntime = "$env:LOCALAPPDATA\Programs\Swift\Runtimes\6.4.4\usr\bin"
)
$ErrorActionPreference = 'Stop'
# .NET löst relative Pfade sonst gegen das ursprüngliche Prozessverzeichnis auf.
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$Cache = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache)
$root = Split-Path -Parent $PSScriptRoot
$products = "$root\.build\windows-distribution\x86_64-unknown-windows-msvc\release"
if (!$VCRuntime) {
    $locator = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    $VCRuntime = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
        Sort-Object FullName | Select-Object -Last 1 -ExpandProperty FullName
}
if (!$VCRuntime -or !(Test-Path "$SwiftRuntime\swiftCore.dll")) {
    throw 'Laufzeitbibliotheken für Swift oder Visual C++ fehlen.'
}
if (Test-Path -LiteralPath $Destination) { throw 'Ein neues Paketverzeichnis angeben.' }
$bundle = [IO.Directory]::CreateDirectory($Destination).FullName
foreach ($dir in 'app','bin','resources','licenses') { [void][IO.Directory]::CreateDirectory("$bundle\$dir") }
& "$PSScriptRoot\python.ps1" -Destination "$bundle\python" -Cache $Cache
Copy-Item "$root\desktop\vicious_sid" "$bundle\app" -Recurse
Get-ChildItem "$bundle\app","$bundle\python" -Directory -Recurse -Filter __pycache__ | Remove-Item -Recurse -Force
Copy-Item "$root\src\AppIcon.png" "$bundle\resources"
Copy-Item "$root\VERSION","$root\LICENSE" $bundle
Copy-Item "$root\config\sparkle-public-key.txt" "$bundle\update-public-key.txt"
foreach ($program in 'vicious-sid-desktop-engine','vicious-sid','sidcheck') {
    Copy-Item "$products\$program.exe" "$bundle\bin"
}
Copy-Item "$root\Sources\ViciousSIDPlayerCore\Resources" "$bundle\bin\ViciousSIDPlayer_ViciousSIDPlayerCore.resources" -Recurse
# Nur Swift-Bibliotheken aus dem Toolchain-Verzeichnis übernehmen. Die
# VC-Laufzeit kommt geschlossen aus dem offiziellen Redist-Ordner.
foreach ($pattern in 'swift*.dll','Foundation*.dll','_FoundationICU.dll','dispatch.dll','BlocksRuntime.dll') {
    Copy-Item "$SwiftRuntime\$pattern" "$bundle\bin"
}
foreach ($dll in 'vcruntime140.dll','vcruntime140_1.dll','msvcp140.dll') {
    Copy-Item "$VCRuntime\$dll" "$bundle\bin"
    Copy-Item "$VCRuntime\$dll" "$bundle\python" -Force
}
$audio = Get-Content "$PSScriptRoot\audio.json" -Raw | ConvertFrom-Json -AsHashtable
foreach ($file in $audio.Keys) {
    $source = Join-Path $AudioDirectory $file
    if ((Get-FileHash $source).Hash -ne $audio[$file]) { throw "Falsche Prüfsumme für $file" }
    if ($file.StartsWith('bin/')) { Copy-Item $source "$bundle\bin" }
    else { Copy-Item $source ([IO.Directory]::CreateDirectory("$bundle\licenses\audio").FullName) }
}
Copy-Item "$root\linux\licenses\*.txt" "$bundle\licenses"
Copy-Item "$NativeDirectory\ViciousSIDPlayer.exe" $bundle
Copy-Item "$PSScriptRoot\Swift-LICENSE.txt","$PSScriptRoot\installer\LICENSE-MIT.txt","$PSScriptRoot\installer\VC-Runtime-*.txt","$PSScriptRoot\THIRD_PARTY.md" "$bundle\licenses"
