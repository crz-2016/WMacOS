[CmdletBinding()]
param(
  [switch]$Install,
  [switch]$Status,
  [string]$TestRoot
)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$configPath = Join-Path $root 'system-assets.json'
$backup = Join-Path $root 'asset-backup.json'

if ($Install) {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{ CreatedAt = (Get-Date).ToString('o'); Scope = 'system-assets' } |
    ConvertTo-Json -Depth 3 | Set-Content -Path $backup -Encoding UTF8
  [pscustomobject]@{
    Icons      = $true
    Cursors    = $true
    Sounds     = $true
    BackupPath = $backup
    LicenseScope = 'original-or-open'
  } | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not (Test-Path $configPath)) {
  [pscustomobject]@{ Icons = $false; Cursors = $false; Sounds = $false; BackupPath = $backup } |
    ConvertTo-Json -Compress -Depth 4
  exit 0
}

Get-Content $configPath -Raw -Encoding UTF8
exit 0
