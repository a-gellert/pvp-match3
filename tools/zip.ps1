# Packs a folder so that index.html is in the root of the archive.
# Not Compress-Archive: PowerShell 5.1 writes "archive\file" with a backslash and folders break on Linux servers.
param([Parameter(Mandatory)][string]$App, [Parameter(Mandatory)][string]$Zip)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$App = (Resolve-Path $App).Path
$Zip = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Zip)
New-Item -ItemType Directory -Force (Split-Path $Zip) | Out-Null
if (Test-Path $Zip) { Remove-Item $Zip }
$pack = [IO.Compression.ZipFile]::Open($Zip, "Create")
try {
    foreach ($f in Get-ChildItem $App -Recurse -File) {
        $name = $f.FullName.Substring($App.Length + 1).Replace("\", "/")
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($pack, $f.FullName, $name, "Optimal")
    }
}
finally { $pack.Dispose() }
"{0}: {1:N2} MB" -f $Zip, ((Get-Item $Zip).Length / 1MB)
