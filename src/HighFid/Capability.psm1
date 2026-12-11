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
      'AppliedPersonalization' { $tools[$key] = (Test-Path -LiteralPath (Join-Path $Root 'personalization.current.json')) }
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

Export-ModuleMember -Function Get-HighFidCapabilityCatalog, Get-HighFidCapability, Get-HighFidCapabilityRoot, Get-HighFidCapabilityStatePath, Get-HighFidCapabilityManifestPath, Read-HighFidJsonFile, Get-HighFidCapabilityStatus
