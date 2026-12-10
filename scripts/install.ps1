[CmdletBinding()]
param(
  [string]$TestRoot
)

$module = Join-Path $PSScriptRoot '..\src\MacTheme\Installer.psm1'
if (-not (Test-Path $module)) {
  $module = Join-Path $PSScriptRoot 'src\MacTheme\Installer.psm1'
}
Import-Module $module -Force

try {
  Install-MacTheme -TestRoot $TestRoot
  exit 0
}
catch {
  Write-Error ("Install failed: " + $_.Exception.Message)
  exit 1
}
