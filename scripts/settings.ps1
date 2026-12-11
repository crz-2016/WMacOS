[CmdletBinding()]
param(
  [string]$TestRoot,
  [switch]$Status,
  [switch]$EnableAutoStart,
  [switch]$DisableAutoStart,
  [switch]$StartHelper,
  [switch]$StopHelper,
  [switch]$HelperStatus,
  [switch]$FeatureStatus,
  [string]$EnableFeature,
  [string]$DisableFeature,
  [switch]$PanelStatus
)

$module = Join-Path $PSScriptRoot '..\src\MacTheme\Installer.psm1'
if (-not (Test-Path $module)) {
  $module = Join-Path $PSScriptRoot 'src\MacTheme\Installer.psm1'
}
Import-Module $module -Force

if ($EnableAutoStart -and $DisableAutoStart) {
  Write-Error 'EnableAutoStart and DisableAutoStart cannot be used together.'
  exit 1
}
if ($StartHelper -and $StopHelper) {
  Write-Error 'StartHelper and StopHelper cannot be used together.'
  exit 1
}
if ($EnableFeature -and $DisableFeature) {
  Write-Error 'EnableFeature and DisableFeature cannot be used together.'
  exit 1
}

try {
  $root = Get-MacThemeRoot -TestRoot $TestRoot
  $testMode = [bool]$TestRoot

  if ($PanelStatus) {
    $settings = Get-MacThemePanelStatus -Root $root
  }
  elseif ($FeatureStatus) {
    $settings = Get-MacThemeFeatures -Root $root
  }
  elseif ($EnableFeature) {
    $settings = Set-MacThemeFeature -Root $root -Name $EnableFeature -Enabled $true
    $helperBefore = Get-MacThemeHelperStatus -Root $root
    if ($helperBefore.Running) {
      Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $false | Out-Null
      Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $true | Out-Null
    }
  }
  elseif ($DisableFeature) {
    $settings = Set-MacThemeFeature -Root $root -Name $DisableFeature -Enabled $false
    $helperBefore = Get-MacThemeHelperStatus -Root $root
    if ($helperBefore.Running) {
      Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $false | Out-Null
      Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $true | Out-Null
    }
  }
  elseif ($StartHelper) {
    $settings = Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $true
  }
  elseif ($StopHelper) {
    $settings = Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $false
  }
  elseif ($HelperStatus) {
    $settings = Get-MacThemeHelperStatus -Root $root
  }
  elseif ($EnableAutoStart) {
    $settings = Set-MacThemeAutoStart -Root $root -TestMode $testMode -Enabled $true
  }
  elseif ($DisableAutoStart) {
    $settings = Set-MacThemeAutoStart -Root $root -TestMode $testMode -Enabled $false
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
