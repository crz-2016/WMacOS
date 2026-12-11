$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script = Join-Path $repo 'scripts/highfid/windhawk.ps1'
$root = Join-Path $env:TEMP ('mactheme-wh-' + [guid]::NewGuid().ToString('N'))
try {
  & $script -Install -TestRoot $root | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'install failed' }
  $config = Join-Path $root 'windhawk.json'
  if (-not (Test-Path $config)) { throw 'windhawk config missing' }
  $data = Get-Content $config -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not $data.Installed) { throw 'windhawk must be marked installed' }
  if ($null -eq $data.Mods) { throw 'mods list must exist' }
  if ($data.Source -notmatch 'windhawk.net') { throw 'official source must be recorded' }
  $out = & $script -Status -TestRoot $root 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -notmatch '"Installed"\s*:\s*true') { throw "status failed: $out" }
  Write-Host 'PASS: windhawk seam'
}
finally { if (Test-Path $root) { Remove-Item $root -Recurse -Force } }
