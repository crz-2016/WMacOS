[CmdletBinding()]
param(
  [switch]$Install,
  [switch]$Status,
  [string]$TestRoot
)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$configPath = Join-Path $root 'translucenttb.json'
$source = 'https://apps.microsoft.com/detail/9pf4kz2vn4w9'

if ($Install) {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{
    Enabled = $true
    Mode    = 'Acrylic'
    Source  = $source
    PreserveExisting = $true
  } | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not (Test-Path $configPath)) {
  [pscustomobject]@{ Enabled = $false; Mode = 'None'; Source = $source; PreserveExisting = $true } |
    ConvertTo-Json -Compress -Depth 4
  exit 0
}

Get-Content $configPath -Raw -Encoding UTF8
exit 0
