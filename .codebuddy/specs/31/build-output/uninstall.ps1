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
  Invoke-MacThemeRollback -TestRoot $TestRoot
  exit 0
}
catch {
  Write-Error ("Rollback failed: " + $_.Exception.Message)
  exit 1
}
