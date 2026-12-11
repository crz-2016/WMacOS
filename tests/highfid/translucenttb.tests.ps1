$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script = Join-Path $repo 'scripts/highfid/translucenttb.ps1'
$root = Join-Path $env:TEMP ('mactheme-ttb-' + [guid]::NewGuid().ToString('N'))
try {
  & $script -Install -TestRoot $root | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'install failed' }
  $config = Join-Path $root 'translucenttb.json'
  if (-not (Test-Path $config)) { throw 'translucenttb config missing' }
  $data = Get-Content $config -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not $data.Enabled) { throw 'translucenttb must be enabled' }
  if ($data.Mode -ne 'Acrylic') { throw 'acrylic mode must be selected' }
  if ($data.Source -notmatch 'microsoft.com') { throw 'official source must be recorded' }
  $out = & $script -Status -TestRoot $root 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -notmatch '"Enabled"\s*:\s*true') { throw "status failed: $out" }
  Write-Host 'PASS: translucenttb seam'
}
finally { if (Test-Path $root) { Remove-Item $root -Recurse -Force } }
