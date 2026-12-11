[CmdletBinding()]
param([string]$TestRoot)

$module = Join-Path $PSScriptRoot '..\..\src\HighFid\Installer.psm1'
Import-Module $module -Force

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

try {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'high-fidelity status'
  Get-HighFidStatus -TestRoot $TestRoot | ConvertTo-Json -Compress -Depth 6
  exit 0
}
catch {
  Write-Error ("High-fidelity status failed: " + $_.Exception.Message)
  exit 1
}
