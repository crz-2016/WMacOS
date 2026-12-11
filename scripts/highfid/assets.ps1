[CmdletBinding()]
param(
  [switch]$Install,
  [switch]$Status,
  [string]$TestRoot
)

$integration = Join-Path $PSScriptRoot '..\..\src\HighFid\SystemIntegration.psm1'
Import-Module $integration -Force
$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$root = Get-HighFidRoot -TestRoot $TestRoot
$configPath = Join-Path $root 'system-assets.json'
$backup = Join-Path $root 'system-assets.original.json'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'system asset replacement'
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $result = Set-HighFidSystemAssets -Root $root -TestRoot $TestRoot -RepoRoot $repo
  [pscustomobject]@{
    Icons        = [bool]$result.Icons
    Cursors      = [bool]$result.Cursors
    Sounds       = [bool]$result.Sounds
    BackupPath   = $result.BackupPath
    LicenseScope = 'original-or-open'
  } | ConvertTo-Json -Depth 5 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not $Install -or $Status) {
  if (-not (Test-Path $configPath)) {
    [pscustomobject]@{ Icons = $false; Cursors = $false; Sounds = $false; BackupPath = $backup } |
      ConvertTo-Json -Compress -Depth 4
    exit 0
  }
  Get-Content $configPath -Raw -Encoding UTF8
}
exit 0
