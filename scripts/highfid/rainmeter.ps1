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
$configPath = Join-Path $root 'rainmeter.json'
$source = 'https://www.rainmeter.net/'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'Rainmeter installation'
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $result = Install-HighFidRainmeter -Root $root -TestRoot $TestRoot
  [pscustomobject]@{
    Installed  = [bool]$result.Installed
    SkinLoaded = [bool]$result.SkinLoaded
    Source     = $source
    SkinRoot   = $result.SkinRoot
    Execution  = $result.Execution
    Mode       = 'high-fidelity'
  } | ConvertTo-Json -Depth 5 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not $Install -or $Status) {
  if (-not (Test-Path $configPath)) {
    [pscustomobject]@{ Installed = $false; SkinLoaded = $false; Source = $source; SkinRoot = 'Skins\MacTheme' } |
      ConvertTo-Json -Compress -Depth 4
    exit 0
  }
  Get-Content $configPath -Raw -Encoding UTF8
}
exit 0
