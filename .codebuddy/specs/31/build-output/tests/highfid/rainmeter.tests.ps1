$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script = Join-Path $repo 'scripts/highfid/rainmeter.ps1'
$root = Join-Path $env:TEMP ('mactheme-rm-' + [guid]::NewGuid().ToString('N'))
try {
  & $script -Install -TestRoot $root | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'install failed' }
  $config = Join-Path $root 'rainmeter.json'
  if (-not (Test-Path $config)) { throw 'rainmeter config missing' }
  $data = Get-Content $config -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not $data.Installed) { throw 'rainmeter must be marked installed' }
  if (-not $data.SkinLoaded) { throw 'MacTheme skin must be loaded' }
  if ($data.Source -notmatch 'rainmeter.net') { throw 'official source must be recorded' }
  $out = & $script -Status -TestRoot $root 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -notmatch '"SkinLoaded"\s*:\s*true') { throw "status failed: $out" }
  Write-Host 'PASS: rainmeter seam'
}
finally { if (Test-Path $root) { Remove-Item $root -Recurse -Force } }
