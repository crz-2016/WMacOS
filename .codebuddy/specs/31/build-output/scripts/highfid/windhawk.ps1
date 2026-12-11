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
$configPath = Join-Path $root 'windhawk.json'
$source = 'https://windhawk.net/'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'Windhawk installation'
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $result = Install-HighFidWindhawk -Root $root -TestRoot $TestRoot -RepoRoot $repo
  [pscustomobject]@{
    Installed        = [bool]$result.Installed
    Enabled          = [bool]$result.Enabled
    Mods             = @($result.Mods)
    InstalledMods    = @($result.InstalledMods)
    Source           = $source
    SourceRoot       = $result.SourceRoot
    PreserveExisting = $true
    Execution        = $result.Execution
  } | ConvertTo-Json -Depth 6 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not $Install -or $Status) {
  if (-not (Test-Path $configPath)) {
    [pscustomobject]@{ Installed = $false; Mods = @(); Source = $source; PreserveExisting = $true } |
      ConvertTo-Json -Compress -Depth 4
    exit 0
  }
  Get-Content $configPath -Raw -Encoding UTF8
}
exit 0
