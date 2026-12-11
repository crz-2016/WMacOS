[CmdletBinding()]
param(
  [string]$TestRoot,
  [switch]$SimulateNoAdmin
)

$module = Join-Path $PSScriptRoot '..\..\src\HighFid\Installer.psm1'
Import-Module $module -Force

try {
  if ($SimulateNoAdmin) {
    Write-Error 'Administrator privileges required for high-fidelity install.'
    exit 1
  }

  $plan = Get-HighFidPlan
  Write-Host ("Mode: " + $plan.mode)
  Write-Host ("Changes: " + ($plan.changes -join ', '))

  Install-HighFidTheme -TestRoot $TestRoot | ConvertTo-Json -Depth 5
  exit 0
}
catch {
  Write-Error ("High-fidelity install failed: " + $_.Exception.Message)
  exit 1
}
