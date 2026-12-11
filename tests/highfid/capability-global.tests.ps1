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
    elseif ($value -is [array]) { foreach ($item in $value) { $argsList += @("-$key", [string]$item) } }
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

function Assert-NoResidue {
  param([object]$Status, [string]$When)
  foreach ($kind in @('shortcuts', 'startup', 'skins', 'processes', 'config')) {
    Assert-True (-not [bool]$Status.residue.$kind) "$When must have no $kind residue"
  }
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:Cli = Join-Path $repo 'scripts/highfid.ps1'
$root = Join-Path $env:TEMP ('mactheme-cap-global-' + [guid]::NewGuid().ToString('N'))

try {
  $installed = Invoke-CapabilityCli -Parameters @{ Command = 'install'; TestRoot = $root; PreExistingTool = @('Rainmeter') }
  Assert-True ($installed.ExitCode -eq 0) "global install must exit 0; got: $($installed.Output)"
  $enabledShell = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'ShellMods'; TestRoot = $root; ConfirmHighRisk = $true }
  Assert-True ($enabledShell.ExitCode -eq 0) 'confirmed high-risk enable must exit 0'
  $enabled = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; TestRoot = $root }
  Assert-True ($enabled.ExitCode -eq 0) "global enable must exit 0; got: $($enabled.Output)"
  $active = Get-Status -Root $root
  Assert-True ([bool]$active.residue.shortcuts) 'enabled theme must create shortcuts'
  Assert-True ([bool]$active.residue.startup) 'enabled theme must create startup entries'
  Assert-True ([bool]$active.residue.processes) 'enabled theme must create helper processes'

  $disabled = Invoke-CapabilityCli -Parameters @{ Command = 'disable'; TestRoot = $root }
  Assert-True ($disabled.ExitCode -eq 0) "global disable must exit 0; got: $($disabled.Output)"
  $stopped = Get-Status -Root $root
  foreach ($capability in $stopped.capabilities) {
    Assert-True ($capability.state -eq 'disabled') "global disable must disable $($capability.name); got: $($capability.state)"
    Assert-True (-not [bool]$capability.effectEnabled) "global disable must remove the effect of $($capability.name)"
  }
  Assert-NoResidue -Status $stopped -When 'global disable'

  $uninstalled = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; TestRoot = $root; ConfirmHighRisk = $true }
  Assert-True ($uninstalled.ExitCode -eq 0) "global uninstall must exit 0; got: $($uninstalled.Output)"
  $removed = Get-Status -Root $root
  foreach ($capability in $removed.capabilities) {
    Assert-True ($capability.state -eq 'not-installed') "global uninstall must remove $($capability.name)"
  }
  Assert-NoResidue -Status $removed -When 'global uninstall'
  Assert-True ($removed.rollbackManifest.toolOrigins.RainmeterRuntime.origin -eq 'pre-existing') 'rollback manifest must keep pre-existing tool ownership'
  Assert-True ([bool]$removed.rollbackManifest.toolOrigins.RainmeterRuntime.available) 'global uninstall must preserve pre-existing Rainmeter'
  Assert-True (-not [bool]$removed.rollbackManifest.toolOrigins.TranslucentTBRuntime.available) 'global uninstall must remove MacTheme-installed tools'
  $systemAssets = @($removed.capabilities | Where-Object { $_.name -eq 'SystemAssets' })[0]
  Assert-True (-not [bool]$systemAssets.relatedTools.SystemAssetsSnapshot) 'uninstall must restore the visual layer snapshot'
  Assert-True (-not [bool]$systemAssets.relatedTools.AppliedPersonalization) 'uninstall must restore personalization'

  Write-Host 'PASS: global disable and uninstall'
}
finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
