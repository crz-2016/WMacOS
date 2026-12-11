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

$root = Get-HighFidRoot -TestRoot $TestRoot
$configPath = Join-Path $root 'translucenttb.json'
$source = 'https://apps.microsoft.com/detail/9pf4kz2vn4w9'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'TranslucentTB configuration'
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $result = Install-HighFidTranslucentTB -Root $root -TestRoot $TestRoot
  [pscustomobject]@{
    Enabled          = [bool]$result.Enabled
    Mode             = $result.Mode
    Source           = $source
    PreserveExisting = $true
    Execution        = $result.Execution
  } | ConvertTo-Json -Depth 5 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not $Install -or $Status) {
  if (-not (Test-Path $configPath)) {
    [pscustomobject]@{ Enabled = $false; Mode = 'None'; Source = $source; PreserveExisting = $true } |
      ConvertTo-Json -Compress -Depth 4
    exit 0
  }
  Get-Content $configPath -Raw -Encoding UTF8
}
exit 0
