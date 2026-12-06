# Builds AERQON for Windows and packs it into one installer: build\installer\AERQON-Setup-<version>.exe
# Run from the project root in PowerShell:   .\installer\build_windows.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

$version = ((Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value)
if (-not $version) { $version = '1.0.0' }

flutter pub get
# Flutter sometimes skips creating this folder; the Windows install step needs it.
New-Item -ItemType Directory -Force (Join-Path $root 'build\native_assets\windows') | Out-Null
flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build windows failed' }

$rel = Join-Path $root 'build\windows\x64\runner\Release'
# The Visual C++ runtime, so the app starts on PCs that never installed it.
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  $src = Join-Path $env:WINDIR "System32\$dll"
  if (Test-Path $src) { Copy-Item $src $rel -Force }
}

$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) {
  $zip = Join-Path $root "build\AERQON-Windows-$version.zip"
  Compress-Archive -Path "$rel\*" -DestinationPath $zip -Force
  Write-Host "Inno Setup not installed: made a ZIP instead -> $zip" -ForegroundColor Yellow
  exit 0
}
& $iscc "/DAppVersion=$version" (Join-Path $PSScriptRoot 'aerqon.iss')
Write-Host "Installer ready: build\installer\AERQON-Setup-$version.exe" -ForegroundColor Green
