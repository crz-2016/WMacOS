$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script = Join-Path $repo 'scripts/highfid/assets.ps1'
$root = Join-Path $env:TEMP ('mactheme-assets-' + [guid]::NewGuid().ToString('N'))
try {
  & $script -Install -TestRoot $root | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'install failed' }
  $config = Join-Path $root 'system-assets.json'
  if (-not (Test-Path $config)) { throw 'system asset config missing' }
  $data = Get-Content $config -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not $data.Icons) { throw 'icons must be enabled' }
  if (-not $data.Cursors) { throw 'cursors must be enabled' }
  if (-not $data.Sounds) { throw 'sounds must be enabled' }
  if (-not $data.BackupPath) { throw 'asset backup path must be recorded' }
  $out = & $script -Status -TestRoot $root 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -notmatch '"Icons"\s*:\s*true') { throw "status failed: $out" }
  Write-Host 'PASS: system assets seam'
}
finally { if (Test-Path $root) { Remove-Item $root -Recurse -Force } }
