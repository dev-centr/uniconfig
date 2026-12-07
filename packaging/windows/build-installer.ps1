# Builds the windowed release and wraps it in an Inno Setup installer.
# Usage: packaging/windows/build-installer.ps1 [-Version 0.1.1] [-Arch x64|arm64] [-SkipBuild]
param(
  [string]$Version = '',
  [ValidateSet('x64', 'arm64')][string]$Arch = $(if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }),
  [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Set-Location $root

if (-not $Version) {
  $match = Select-String -Path (Join-Path $root 'dub.sdl') -Pattern '^version\s+"([0-9.]+)"'
  if (-not $match) { throw 'Could not read version from dub.sdl' }
  $Version = $match.Matches[0].Groups[1].Value
}

function Find-Iscc {
  @(
    $env:ISCC
    (Get-Command iscc.exe -ErrorAction SilentlyContinue).Source
    foreach ($v in 7, 6) {
      "${env:ProgramFiles(x86)}\Inno Setup $v\ISCC.exe"
      "$env:ProgramFiles\Inno Setup $v\ISCC.exe"
      "$env:LOCALAPPDATA\Programs\Inno Setup $v\ISCC.exe"
    }
  ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}

if (-not $SkipBuild) {
  $bridgeRoot = Resolve-Path (Join-Path $root '..\..\dlang-supplemental\vello-d\vello_bridge')
  Push-Location $bridgeRoot
  try {
    cargo build --release
    if ($LASTEXITCODE -ne 0) { throw 'cargo build vello_bridge failed' }
  } finally {
    Pop-Location
  }
  $bridgeDir = Join-Path $bridgeRoot 'target\release'
  $env:VELLO_BRIDGE_DIR = $bridgeDir
  $env:DFLAGS = "-L=$bridgeDir\vello_bridge.dll.lib"
  dub build --config=windowed --build=release --compiler=ldc2
  if ($LASTEXITCODE -ne 0) { throw 'dub build windowed failed' }
}

$stage = Join-Path $root 'dist\stage'
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

Copy-Item -Force (Join-Path $root 'uniconfig.exe') $stage
$dll = Join-Path $env:VELLO_BRIDGE_DIR 'vello_bridge.dll'
if (-not $dll -or -not (Test-Path $dll)) {
  $dll = Join-Path $root 'vello_bridge.dll'
}
if (Test-Path $dll) { Copy-Item -Force $dll $stage }
Copy-Item -Recurse -Force (Join-Path $root 'fallback-catalog') (Join-Path $stage 'fallback-catalog')

$iscc = Find-Iscc
if (-not $iscc) {
  throw 'Inno Setup 6 or 7 (ISCC.exe) not found. Install: winget install JRSoftware.InnoSetup'
}

$out = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $out | Out-Null
& $iscc "/DAppVersion=$Version" "/DArch=$Arch" "/DSourceDir=$stage" "/DOutputDir=$out" (Join-Path $PSScriptRoot 'uniconfig.iss')
if ($LASTEXITCODE -ne 0) { throw 'ISCC failed' }

Get-ChildItem $out -Filter "uniconfig-$Version-windows-$Arch-setup.exe" | ForEach-Object { $_.FullName }