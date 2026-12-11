[CmdletBinding()]
param(
  [ValidateSet('install', 'status', 'enable', 'disable', 'uninstall')]
  [string]$Command,
  [string]$Component,
  [string]$TestRoot,
  [string[]]$PreExistingTool = @(),
  [switch]$ConfirmHighRisk,
  [switch]$SimulateNoAdmin,
  [switch]$SimulateFailure,
  [string]$SimulateFailureComponent,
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
  $catalog = @(Get-HighFidCapabilityCatalog)
  $targets = if ($Component) { @(Get-HighFidCapability -Name $Component) } else { $catalog }
  $requiresGate = $Command -in @('install', 'enable', 'uninstall')
  $highRiskTargets = @($targets | Where-Object { $_.Risk -eq 'high' })

  if ($requiresGate -and $highRiskTargets.Count -gt 0 -and -not $ConfirmHighRisk) {
    if ($Command -in @('install', 'enable')) {
      $targets = @($targets | Where-Object { $_.Risk -ne 'high' })
    }
    else {
      throw "High-risk capability $($highRiskTargets[0].Name) requires --confirm-high-risk (-ConfirmHighRisk)."
    }
  }

  $orderedTargets = @(Resolve-HighFidCapabilityOrder -Capabilities $targets)
  $failures = @()

  foreach ($capability in $orderedTargets) {
    $snapshot = if ($requiresGate) { Get-HighFidCapabilityTransactionSnapshot -Root $root -Name $capability.Name } else { $null }
    $simulate = $SimulateFailure -or $SimulateFailureComponent -eq $capability.Name
    try {
      switch ($Command) {
        'install' {
          Install-HighFidCapability -Root $root -Capability $capability -PreExistingTools $PreExistingTool -SimulateFailure:$simulate
        }
        'enable' {
          Enable-HighFidCapability -Root $root -Capability $capability -PreExistingTools $PreExistingTool -SimulateFailure:$simulate
        }
        'disable' {
          Disable-HighFidCapability -Root $root -Capability $capability -SimulateFailure:$simulate
        }
        'uninstall' {
          Uninstall-HighFidCapability -Root $root -Capability $capability -SimulateFailure:$simulate
        }
      }
    }
    catch {
      $critical = $capability.Risk -eq 'high' -or $capability.Name -eq 'SystemAssets'
      if ($critical) {
        if ($null -ne $snapshot) { Restore-HighFidCapabilityTransactionSnapshot -Root $root -Snapshot $snapshot }
        throw
      }
      Set-HighFidCapabilityState -Root $root -Name $capability.Name -State 'unavailable' -Reason ("failed: " + $_.Exception.Message)
      $failures += "$($capability.Name): $($_.Exception.Message)"
    }
  }

  if ($failures.Count -gt 0) {
    throw ("Low-risk component failures: " + ($failures -join '; '))
  }
  exit 0
}
catch {
  Write-Error ("High-fidelity CLI failed: " + $_.Exception.Message)
  exit 1
}
