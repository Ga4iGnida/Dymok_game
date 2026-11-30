param(
    [string]$BuildDir = (Join-Path (Split-Path -Parent $PSScriptRoot) "build\web")
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Index = Join-Path $BuildDir "index.html"

if (-not (Test-Path $Index)) {
    throw "Web build not found: $Index. Run the Godot Web export first."
}

New-Item -ItemType Directory -Path (Join-Path $BuildDir "assets\generated") -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot "manifest.webmanifest") (Join-Path $BuildDir "manifest.webmanifest") -Force
Copy-Item (Join-Path $PSScriptRoot "sw.js") (Join-Path $BuildDir "sw.js") -Force
Copy-Item (Join-Path $ProjectRoot "assets\generated\pwa_icon*.png") (Join-Path $BuildDir "assets\generated") -Force

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Html = [System.IO.File]::ReadAllText($Index, [System.Text.Encoding]::UTF8)
$Html = $Html -replace '<link rel="manifest" href="index\.manifest\.json">', '<link rel="manifest" href="manifest.webmanifest">'
$Html = $Html -replace '"serviceWorker":"index\.service\.worker\.js"', '"serviceWorker":"sw.js"'
$Html = $Html -replace '<link rel="apple-touch-icon" href="index\.apple-touch-icon\.png"/>', '<link rel="apple-touch-icon" href="assets/generated/pwa_icon_180.png"/>'
[System.IO.File]::WriteAllText($Index, $Html, $Utf8NoBom)

Remove-Item (Join-Path $BuildDir "index.manifest.json") -ErrorAction SilentlyContinue
Remove-Item (Join-Path $BuildDir "index.service.worker.js") -ErrorAction SilentlyContinue
Write-Output "PWA files applied to $BuildDir"
