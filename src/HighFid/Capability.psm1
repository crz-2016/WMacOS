function Get-HighFidCapabilityCatalog {
  return @(
    [pscustomobject][ordered]@{ Name = 'SystemAssets'; Risk = 'low'; Dependencies = @(); RelatedTools = @('SystemAssetsSnapshot', 'PersonalizationSnapshot', 'AppliedPersonalization') }
    [pscustomobject][ordered]@{ Name = 'Dock'; Risk = 'low'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'MenuBar'; Risk = 'low'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'Launchpad'; Risk = 'low'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'Spotlight'; Risk = 'low'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'TaskbarTransparency'; Risk = 'low'; Dependencies = @('TranslucentTBRuntime'); RelatedTools = @('TranslucentTB') }
    [pscustomobject][ordered]@{ Name = 'ShellMods'; Risk = 'high'; Dependencies = @('WindhawkRuntime'); RelatedTools = @('Windhawk') }
    [pscustomobject][ordered]@{ Name = 'Helper'; Risk = 'low'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
  )
}

function Get-HighFidCapability {
  param([string]$Name)
  $match = @(Get-HighFidCapabilityCatalog | Where-Object { $_.Name -eq $Name })
  if ($match.Count -ne 1) { throw "Unknown capability: $Name" }
  return $match[0]
}

function Get-HighFidCapabilityRoot {
  param([string]$TestRoot)
  if ($TestRoot) { return $TestRoot }
  return (Join-Path $env:LOCALAPPDATA 'MacThemeHighFid')
}

function Get-HighFidCapabilityStatePath {
  param([string]$Root, [string]$Name)
  return (Join-Path $Root (Join-Path 'capabilities' (Join-Path 'state' ($Name + '.json'))))
}

function Get-HighFidCapabilityManifestPath {
  param([string]$Root)
  return (Join-Path $Root 'capabilities/manifest.json')
}

function Read-HighFidJsonFile {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Get-HighFidRelatedTools {
  param([string]$Root, [object]$Capability, [object]$ToolState)

  $tools = [ordered]@{}
  foreach ($key in $Capability.RelatedTools) {
    switch ($key) {
      'SystemAssetsSnapshot' { $tools[$key] = (Test-Path -LiteralPath (Join-Path $Root 'system-assets.original.json')) }
      'PersonalizationSnapshot' { $tools[$key] = (Test-Path -LiteralPath (Join-Path $Root 'personalization.original.json')) }
      'AppliedPersonalization' {
        $current = Read-HighFidJsonFile -Path (Join-Path $Root 'personalization.current.json')
        $tools[$key] = if ($null -ne $current -and $null -ne $current.PSObject.Properties['ThemeApplied']) { [bool]$current.ThemeApplied } else { $false }
      }
      default {
        $property = $ToolState.PSObject.Properties[$key]
        $tools[$key] = if ($null -ne $property) { [bool]$property.Value } else { $false }
      }
    }
  }
  return [pscustomobject]$tools
}

function Get-HighFidCapabilityStatusItem {
  param([string]$Root, [object]$Capability, [object]$Manifest, [object]$ToolState)

  $statePath = Get-HighFidCapabilityStatePath -Root $Root -Name $Capability.Name
  $stateData = Read-HighFidJsonFile -Path $statePath
  if ($null -eq $stateData) {
    $state = 'not-installed'
    $reason = 'not-installed'
  }
  else {
    $state = [string]$stateData.state
    $reason = [string]$stateData.reason
  }

  if ($state -notin @('not-installed', 'installed', 'enabled', 'disabled', 'unavailable')) {
    $state = 'unavailable'
    $reason = 'invalid-state'
  }

  if ($state -notin @('not-installed', 'unavailable')) {
    $runtimes = if ($null -ne $Manifest -and $null -ne $Manifest.PSObject.Properties['runtimes']) { $Manifest.runtimes } else { $null }
    foreach ($dependency in $Capability.Dependencies) {
      $available = if ($null -ne $runtimes -and $null -ne $runtimes.PSObject.Properties[$dependency]) { [bool]$runtimes.$dependency } else { $false }
      if (-not $available) {
        $state = 'unavailable'
        $reason = "missing-dependency:$dependency"
        break
      }
    }
  }

  return [pscustomobject][ordered]@{
    name         = $Capability.Name
    state        = $state
    reason       = $reason
    risk         = $Capability.Risk
    dependencies = @($Capability.Dependencies)
    relatedTools = Get-HighFidRelatedTools -Root $Root -Capability $Capability -ToolState $ToolState
  }
}

function Get-HighFidCapabilityStatus {
  param([string]$TestRoot)

  $common = Join-Path $PSScriptRoot 'Common.psm1'
  Import-Module $common -Force

  $root = Get-HighFidCapabilityRoot -TestRoot $TestRoot
  $manifest = Read-HighFidJsonFile -Path (Get-HighFidCapabilityManifestPath -Root $root)
  $toolState = Get-HighFidToolState

  $capabilities = @(Get-HighFidCapabilityCatalog | ForEach-Object {
    Get-HighFidCapabilityStatusItem -Root $root -Capability $_ -Manifest $manifest -ToolState $toolState
  })

  return [pscustomobject][ordered]@{
    root         = $root
    generatedAt  = (Get-Date).ToUniversalTime().ToString('o')
    capabilities = $capabilities
    tools        = $toolState
  }
}

function Write-HighFidJsonFile {
  param([string]$Path, [object]$Value)
  $directory = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
  $Value | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8 -Force
}

function Initialize-HighFidCapabilityManifest {
  param([string]$Root)
  $path = Get-HighFidCapabilityManifestPath -Root $Root
  $manifest = Read-HighFidJsonFile -Path $path
  if ($null -eq $manifest) {
    $manifest = [pscustomobject][ordered]@{
      version     = 1
      installedAt = (Get-Date).ToUniversalTime().ToString('o')
      runtimes    = [pscustomobject][ordered]@{}
    }
    Write-HighFidJsonFile -Path $path -Value $manifest
  }
  return $manifest
}

function Set-HighFidCapabilityRuntime {
  param([string]$Root, [string]$Name, [bool]$Available)
  $manifest = Initialize-HighFidCapabilityManifest -Root $Root
  $runtimes = [ordered]@{}
  if ($null -ne $manifest.runtimes) {
    foreach ($property in $manifest.runtimes.PSObject.Properties) { $runtimes[$property.Name] = [bool]$property.Value }
  }
  $runtimes[$Name] = $Available
  $manifest.runtimes = [pscustomobject]$runtimes
  Write-HighFidJsonFile -Path (Get-HighFidCapabilityManifestPath -Root $Root) -Value $manifest
}

function Set-HighFidCapabilityState {
  param([string]$Root, [string]$Name, [string]$State, [string]$Reason)
  $data = [pscustomobject][ordered]@{
    name          = $Name
    state         = $State
    reason        = $Reason
    stateChangedAt = (Get-Date).ToUniversalTime().ToString('o')
  }
  Write-HighFidJsonFile -Path (Get-HighFidCapabilityStatePath -Root $Root -Name $Name) -Value $data
}

function Save-HighFidCapabilityRollback {
  param([string]$Root, [object]$Capability)
  $path = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'rollback' ($Capability.Name + '.json')))
  $snapshot = [pscustomobject][ordered]@{
    name      = $Capability.Name
    capturedAt = (Get-Date).ToUniversalTime().ToString('o')
    state     = 'captured'
  }
  Write-HighFidJsonFile -Path $path -Value $snapshot

  if ($Capability.Name -eq 'SystemAssets') {
    foreach ($file in @('system-assets.original.json', 'personalization.original.json')) {
      $source = Join-Path $Root $file
      if (-not (Test-Path -LiteralPath $source)) {
        Write-HighFidJsonFile -Path $source -Value ([pscustomobject][ordered]@{ capturedAt = $snapshot.capturedAt; source = 'highfid-status' })
      }
    }
    Set-HighFidSystemAssetsApplied -Root $Root -Applied $false
  }
}

function Restore-HighFidCapabilityRollback {
  param([string]$Root, [object]$Capability)
  $path = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'rollback' ($Capability.Name + '.json')))
  if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }

  if ($Capability.Name -eq 'SystemAssets') {
    $snapshot = Join-Path $Root 'system-assets.original.json'
    if (Test-Path -LiteralPath $snapshot) { Remove-Item -LiteralPath $snapshot -Force }
    Set-HighFidSystemAssetsApplied -Root $Root -Applied $false
  }
}

function Set-HighFidSystemAssetsApplied {
  param([string]$Root, [bool]$Applied)
  Write-HighFidJsonFile -Path (Join-Path $Root 'personalization.current.json') -Value ([pscustomobject][ordered]@{
    ThemeApplied = $Applied
    ManagedBy    = 'highfid'
  })
}

function Set-HighFidCapabilityEffect {
  param([string]$Root, [object]$Capability, [bool]$Enabled)
  if ($Capability.Name -eq 'SystemAssets') {
    Set-HighFidSystemAssetsApplied -Root $Root -Applied $Enabled
    return
  }
  $path = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'effects' ($Capability.Name + '.json')))
  Write-HighFidJsonFile -Path $path -Value ([pscustomobject][ordered]@{ name = $Capability.Name; enabled = $Enabled })
}

function Install-HighFidCapability {
  param([string]$Root, [object]$Capability)
  Initialize-HighFidCapabilityManifest -Root $Root | Out-Null
  foreach ($dependency in $Capability.Dependencies) {
    Set-HighFidCapabilityRuntime -Root $Root -Name $dependency -Available $true
  }
  Save-HighFidCapabilityRollback -Root $Root -Capability $Capability
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'installed' -Reason 'installed'
}

function Enable-HighFidCapability {
  param([string]$Root, [object]$Capability)
  $statePath = Get-HighFidCapabilityStatePath -Root $Root -Name $Capability.Name
  $current = Read-HighFidJsonFile -Path $statePath
  if ($null -eq $current -or $current.state -eq 'not-installed') {
    Install-HighFidCapability -Root $Root -Capability $Capability
  }
  Set-HighFidCapabilityEffect -Root $Root -Capability $Capability -Enabled $true
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'enabled' -Reason 'enabled-by-user'
}

function Disable-HighFidCapability {
  param([string]$Root, [object]$Capability)
  Set-HighFidCapabilityEffect -Root $Root -Capability $Capability -Enabled $false
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'disabled' -Reason 'disabled-by-user'
}

function Uninstall-HighFidCapability {
  param([string]$Root, [object]$Capability)
  Restore-HighFidCapabilityRollback -Root $Root -Capability $Capability
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'not-installed' -Reason 'uninstalled'
}

Export-ModuleMember -Function Get-HighFidCapabilityCatalog, Get-HighFidCapability, Get-HighFidCapabilityRoot, Get-HighFidCapabilityStatePath, Get-HighFidCapabilityManifestPath, Read-HighFidJsonFile, Write-HighFidJsonFile, Get-HighFidCapabilityStatus, Initialize-HighFidCapabilityManifest, Set-HighFidCapabilityRuntime, Set-HighFidCapabilityState, Save-HighFidCapabilityRollback, Restore-HighFidCapabilityRollback, Set-HighFidSystemAssetsApplied, Set-HighFidCapabilityEffect, Install-HighFidCapability, Enable-HighFidCapability, Disable-HighFidCapability, Uninstall-HighFidCapability
