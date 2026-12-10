[CmdletBinding()]
param(
  [string]$TestRoot,
  [switch]$NonInteractive
)

$module = Join-Path $PSScriptRoot '..\src\MacTheme\Installer.psm1'
Import-Module $module -Force

try {
  Uninstall-MacTheme -TestRoot $TestRoot
  exit 0
}
catch {
  Write-Error ("Uninstall failed: " + $_.Exception.Message)
  exit 1
}
