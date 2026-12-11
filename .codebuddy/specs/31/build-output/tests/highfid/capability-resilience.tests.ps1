$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-CapabilityCli {
  param([hashtable]$Parameters)
  $argsList = @()
  foreach ($key in $Parameters.Keys) {
    $value = $Parameters[$key]
    if ($value -is [bool] -and $value) { $argsList += "-$key" }
    elseif ($null -ne $value) { $argsList += @("-$key", [string]$value) }
  }
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $script:Cli @argsList 2>&1 | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

function Get-Status {
  param([string]$Root)
  $result = Invoke-CapabilityCli -Parameters @{ Command = 'status'; TestRoot = $Root }
  Assert-True ($result.ExitCode -eq 0) "status must exit 0; got: $($result.Output)"
  return ($result.Output | ConvertFrom-Json)
}

function Get-Capability {
  param([object]$Status, [string]$Name)
  $items = @($Status.capabilities | Where-Object { $_.name -eq $Name })
  Assert-True ($items.Count -eq 1) "status must include $Name"
  return $items[0]
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:Cli = Join-Path $repo 'scripts/highfid.ps1'
$root = Join-Path $env:TEMP ('mactheme-cap-resilience-' + [guid]::NewGuid().ToString('N'))
$criticalRoot = Join-Path $env:TEMP ('mactheme-cap-critical-' + [guid]::NewGuid().ToString('N'))

try {
  $status = Get-Status -Root $root
  Assert-True ($status.executionOrder -contains 'WindowControls') 'catalog must include WindowControls'
  Assert-True ($status.executionOrder -contains 'Helper') 'status must expose the explicit execution order'
  Assert-True ((Get-Capability -Status $status -Name 'Helper').dependencies -contains 'AutoHotkeyRuntime') 'Helper must declare the AutoHotkey runtime dependency'

  $partial = Invoke-CapabilityCli -Parameters @{ Command = 'install'; TestRoot = $root; SimulateFailureComponent = 'Dock' }
  Assert-True ($partial.ExitCode -ne 0) 'aggregated low-risk failure must exit non-zero'
  Assert-True ($partial.Output -match 'Dock') 'failure summary must name the failed component'
  $afterPartial = Get-Status -Root $root
  $failedDock = Get-Capability -Status $afterPartial -Name 'Dock'
  Assert-True ($failedDock.state -eq 'unavailable') 'failed low-risk component must be unavailable'
  Assert-True ($failedDock.reason -match '^failed:') 'failed component must record a reason'
  Assert-True ((Get-Capability -Status $afterPartial -Name 'SystemAssets').state -eq 'installed') 'other low-risk components must still install'

  $systemFailure = Invoke-CapabilityCli -Parameters @{ Command = 'install'; Component = 'SystemAssets'; TestRoot = $criticalRoot; SimulateFailureComponent = 'SystemAssets' }
  Assert-True ($systemFailure.ExitCode -ne 0) 'SystemAssets failure must abort'
  $systemState = Get-Capability -Status (Get-Status -Root $criticalRoot) -Name 'SystemAssets'
  Assert-True ($systemState.state -eq 'not-installed') 'SystemAssets failure must roll back to not-installed'
  Assert-True (-not [bool]$systemState.relatedTools.SystemAssetsSnapshot) 'SystemAssets failure must roll back its snapshot'

  $riskEnabled = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'ShellMods'; TestRoot = $criticalRoot; ConfirmHighRisk = $true }
  Assert-True ($riskEnabled.ExitCode -eq 0) 'confirmed high-risk enable must exit 0'
  $unconfirmedUninstall = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; TestRoot = $criticalRoot }
  Assert-True ($unconfirmedUninstall.ExitCode -ne 0) 'global uninstall must not silently leave an installed high-risk capability'

  Write-Host 'PASS: failure aggregation and high-risk gating'
}
finally {
  foreach ($path in @($root, $criticalRoot)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
  }
}
