#requires -Version 7.2
param([Parameter(Mandatory)][string]$Destination,
      [string]$Cache = "$env:LOCALAPPDATA\ViciousSidBuild\Downloads")
$ErrorActionPreference = 'Stop'
# .NET löst relative Pfade sonst gegen das ursprüngliche Prozessverzeichnis auf.
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$Cache = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache)
if (Test-Path -LiteralPath $Destination) { throw 'Ein neues Python-Zielverzeichnis angeben.' }
[void][IO.Directory]::CreateDirectory($Cache)
[void][IO.Directory]::CreateDirectory($Destination)
foreach ($package in (Get-Content "$PSScriptRoot\python.json" -Raw | ConvertFrom-Json)) {
    $file = Join-Path $Cache $package.file
    if (-not (Test-Path -LiteralPath $file)) {
        $temporary = "$file.$PID.tmp"
        try {
            Invoke-WebRequest $package.url -OutFile $temporary
            if ((Get-FileHash $temporary).Hash -ne $package.sha256) { throw "Fehlerhafter Download $file" }
            Move-Item -LiteralPath $temporary -Destination $file
        } finally { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
    if ((Get-FileHash $file).Hash -ne $package.sha256) { throw "Prüfsumme falsch für $file" }
    [IO.Compression.ZipFile]::ExtractToDirectory($file, $Destination)
}
# Isoliert von Python auf dem Zielrechner. Nur das eigene Paket ist zusätzlich sichtbar.
Set-Content "$Destination\python313._pth" -Encoding ascii -Value @('python313.zip', '.', '..\app')

# Essentials enthält auch Designer, QML, Importbibliotheken und Header.
# Der Player braucht nur Widgets und die dafür benutzten Plugins. Die
# Lizenztexte und Wheel-Metadaten liegen außerhalb dieser Modulordner.
$qt = "$Destination\PySide6"
foreach ($folder in 'doc','glue','include','lib','metatypes','qml','resources','scripts','typesystems') {
    if (Test-Path "$qt\$folder") { Remove-Item -LiteralPath "$qt\$folder" -Force -Recurse }
}
$modules = @('Core','Gui','Network','Widgets','Test','Svg','SvgWidgets')
$plugins = @('iconengines','imageformats','networkinformation','platforminputcontexts','platforms','styles','tls')
Get-ChildItem "$qt\plugins" -Directory | Where-Object Name -NotIn $plugins | Remove-Item -Recurse -Force
Get-ChildItem "$qt\translations" -File | Where-Object Name -NotMatch '^qt(base)?_(de|en)\.qm$' | Remove-Item
Get-ChildItem $qt, "$Destination\shiboken6" -File | Where-Object {
    $_.Extension -in '.lib','.exe','.pyi' -or $_.Name -eq 'pyside6qml.abi3.dll' -or
    ($_.Name -match '^Qt6?(\w+)\.(dll|pyd)$' -and $Matches[1] -notin $modules)
} | Remove-Item
