[CmdletBinding()]
param(
  [string]$TestRoot,
  [switch]$Status,
  [switch]$EnableAutoStart,
  [switch]$DisableAutoStart
)

$module = Join-Path $PSScriptRoot '..\src\MacTheme\Installer.psm1'
Import-Module $module -Force

if ($EnableAutoStart -and $DisableAutoStart) {
  Write-Error 'EnableAutoStart and DisableAutoStart cannot be used together.'
  exit 1
}

try {
  $root = Get-MacThemeRoot -TestRoot $TestRoot
  if ($EnableAutoStart) {
    $settings = Set-MacThemeAutoStart -Root $root -Enabled $true
  }
  elseif ($DisableAutoStart) {
    $settings = Set-MacThemeAutoStart -Root $root -Enabled $false
  }
  else {
    $settings = Get-MacThemeSettings -Root $root
  }
  $settings | ConvertTo-Json -Compress -Depth 4
  exit 0
}
catch {
  Write-Error ("Settings command failed: " + $_.Exception.Message)
  exit 1
}
