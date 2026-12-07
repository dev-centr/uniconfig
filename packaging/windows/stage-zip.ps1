# Optional portable zip from dist/stage (same layout as the installer payload).
param([string]$Version = '')
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
if (-not $Version) {
  $match = Select-String -Path (Join-Path $root 'dub.sdl') -Pattern '^version\s+"([0-9.]+)"'
  $Version = $match.Matches[0].Groups[1].Value
}
$stage = Join-Path $root 'dist\stage'
if (-not (Test-Path (Join-Path $stage 'uniconfig.exe'))) {
  throw "Missing $stage\uniconfig.exe — run build-installer.ps1 -SkipBuild after staging, or full build first"
}
$out = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$zip = Join-Path $out "uniconfig-$Version-windows-amd64.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
Write-Output $zip