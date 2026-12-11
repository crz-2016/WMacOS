[CmdletBinding()]
param([string]$TestRoot)

$module = Join-Path $PSScriptRoot '..\..\src\HighFid\Installer.psm1'
Import-Module $module -Force

try {
  Invoke-HighFidRollback -TestRoot $TestRoot
  Get-HighFidStatus -TestRoot $TestRoot | ConvertTo-Json -Compress -Depth 4
  exit 0
}
catch {
  Write-Error ("High-fidelity rollback failed: " + $_.Exception.Message)
  exit 1
}
