[CmdletBinding()]
param(
  [ValidateSet('install', 'status', 'enable', 'disable', 'uninstall')]
  [string]$Command,
  [string]$Component,
  [string]$TestRoot,
  [string[]]$PreExistingTool = @(),
  [switch]$ConfirmHighRisk,
  [switch]$SimulateNoAdmin,
  [switch]$Help
)

$ErrorActionPreference = 'Stop'

$module = Join-Path $PSScriptRoot '..\src\HighFid\Capability.psm1'
Import-Module $module -Force

function Show-HighFidCliHelp {
  @'
High-fidelity CLI

Usage: highfid.ps1 -Command <install|status|enable|disable|uninstall> [-Component <name>] [-TestRoot <path>] [-ConfirmHighRisk]

Commands:
  install    - install components and prepare their dependency runtimes
  status     - read-only JSON status; never requires administrator privileges
  enable     - enable an installed component and apply its effect
  disable    - keep installed components and turn off their effects only
  uninstall  - remove MacTheme-installed components and restore the rollback snapshot

Options:
  -Component         - one capability name; omit to apply the command to all capabilities
  -ConfirmHighRisk   - explicit confirmation required for high-risk components
  -TestRoot          - isolated root for automated CLI acceptance tests
'@
}

try {
  if ($Help -or -not $Command) {
    Show-HighFidCliHelp
    exit 0
  }

  if ($Command -eq 'status') {
    Get-HighFidCapabilityStatus -TestRoot $TestRoot | ConvertTo-Json -Compress -Depth 8
    exit 0
  }

  if ($SimulateNoAdmin) {
    Write-Error 'Administrator privileges are required for high-fidelity changes.'
    exit 1
  }
  if (-not $TestRoot) {
    $common = Join-Path $PSScriptRoot '..\src\HighFid\Common.psm1'
    Import-Module $common -Force
    if (-not (Test-HighFidAdmin)) {
      Write-Error 'Administrator privileges are required for high-fidelity changes.'
      exit 1
    }
  }

  $root = Get-HighFidCapabilityRoot -TestRoot $TestRoot
  $targets = if ($Component) { @(Get-HighFidCapability -Name $Component) } else { @(Get-HighFidCapabilityCatalog) }

  foreach ($capability in $targets) {
    switch ($Command) {
      'install' {
        Install-HighFidCapability -Root $root -Capability $capability -PreExistingTools $PreExistingTool
      }
      'enable' {
        Enable-HighFidCapability -Root $root -Capability $capability -PreExistingTools $PreExistingTool
      }
      'disable' {
        Disable-HighFidCapability -Root $root -Capability $capability
      }
      'uninstall' {
        Uninstall-HighFidCapability -Root $root -Capability $capability
      }
    }
  }
  exit 0
}
catch {
  Write-Error ("High-fidelity CLI failed: " + $_.Exception.Message)
  exit 1
}
