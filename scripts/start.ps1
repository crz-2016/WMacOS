[CmdletBinding()]
param([string]$TestRoot)

$module = Join-Path $PSScriptRoot '..\src\MacTheme\Installer.psm1'
if (-not (Test-Path $module)) {
  $module = Join-Path $PSScriptRoot 'src\MacTheme\Installer.psm1'
}
Import-Module $module -Force

$root = Get-MacThemeRoot -TestRoot $TestRoot
Set-MacThemeHelperRunning -Root $root -TestMode ([bool]$TestRoot) -Running $true | Out-Null
exit 0
