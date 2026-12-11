function Get-HighFidCapabilityCatalog {
  return @(
    [pscustomobject][ordered]@{ Name = 'SystemAssets'; Risk = 'low'; Role = 'system-assets'; Dependencies = @(); RelatedTools = @('SystemAssetsSnapshot', 'PersonalizationSnapshot', 'AppliedPersonalization') }
    [pscustomobject][ordered]@{ Name = 'Dock'; Risk = 'low'; Role = 'visual'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'MenuBar'; Risk = 'low'; Role = 'visual'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'Launchpad'; Risk = 'low'; Role = 'visual'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'Spotlight'; Risk = 'low'; Role = 'visual'; Dependencies = @('RainmeterRuntime'); RelatedTools = @('Rainmeter') }
    [pscustomobject][ordered]@{ Name = 'TaskbarTransparency'; Risk = 'low'; Role = 'visual'; Dependencies = @('TranslucentTBRuntime'); RelatedTools = @('TranslucentTB') }
    [pscustomobject][ordered]@{ Name = 'ShellMods'; Risk = 'high'; Role = 'shell-integration'; Dependencies = @('WindhawkRuntime'); RelatedTools = @('Windhawk') }
    [pscustomobject][ordered]@{ Name = 'WindowControls'; Risk = 'low'; Role = 'visual'; Dependencies = @(); RelatedTools = @() }
    [pscustomobject][ordered]@{ Name = 'Helper'; Risk = 'low'; Role = 'interaction-assist'; Dependencies = @('RainmeterRuntime', 'AutoHotkeyRuntime'); RelatedTools = @('Rainmeter', 'AutoHotkey') }
  )
}

function Get-HighFidCapability {
  param([string]$Name)
  $match = @(Get-HighFidCapabilityCatalog | Where-Object { $_.Name -eq $Name })
  if ($match.Count -ne 1) { throw "Unknown capability: $Name" }
  return $match[0]
}

function Resolve-HighFidCapabilityOrder {
  param([object[]]$Capabilities)
  $ordered = [System.Collections.Generic.List[object]]::new()
  $visited = [System.Collections.Generic.HashSet[string]]::new()
  $visiting = [System.Collections.Generic.HashSet[string]]::new()

  function Visit-Capability {
    param([object]$Capability)
    if ($visited.Contains($Capability.Name)) { return }
    if (-not $visiting.Add($Capability.Name)) { throw "Circular capability dependency at $($Capability.Name)." }
    foreach ($dependency in $Capability.Dependencies) {
      $provider = @($Capabilities | Where-Object { $_.Name -eq $dependency })
      if ($provider.Count -eq 1) { Visit-Capability -Capability $provider[0] }
    }
    $visiting.Remove($Capability.Name) | Out-Null
    $visited.Add($Capability.Name) | Out-Null
    $ordered.Add($Capability)
  }

  foreach ($capability in $Capabilities) { Visit-Capability -Capability $capability }
  return @($ordered)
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

function Get-HighFidRuntimeToolName {
  param([string]$RuntimeName)
  switch ($RuntimeName) {
    'RainmeterRuntime' { return 'Rainmeter' }
    'TranslucentTBRuntime' { return 'TranslucentTB' }
    'WindhawkRuntime' { return 'Windhawk' }
    'AutoHotkeyRuntime' { return 'AutoHotkey' }
    default { return $RuntimeName }
  }
}

function Get-HighFidRuntimeInfo {
  param([object]$Manifest, [string]$RuntimeName)
  $runtimes = if ($null -ne $Manifest -and $null -ne $Manifest.PSObject.Properties['runtimes']) { $Manifest.runtimes } else { $null }
  $property = if ($null -ne $runtimes) { $runtimes.PSObject.Properties[$RuntimeName] } else { $null }
  if ($null -eq $property) {
    return [pscustomobject][ordered]@{ available = $false; origin = 'none' }
  }
  $value = $property.Value
  if ($value -is [bool] -or $value -is [string] -or $value -is [int]) {
    return [pscustomobject][ordered]@{ available = [bool]$value; origin = 'mac-theme' }
  }
  return [pscustomobject][ordered]@{
    available = [bool]$value.available
    origin    = [string]$value.origin
  }
}

function Get-HighFidRelatedTools {
  param([string]$Root, [object]$Capability, [object]$ToolState, [object]$Manifest)

  $tools = [ordered]@{}

  foreach ($dependency in $Capability.Dependencies) {
    $tools[$dependency] = Get-HighFidRuntimeInfo -Manifest $Manifest -RuntimeName $dependency
  }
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

function Get-HighFidCapabilityEffectEnabled {
  param([string]$Root, [object]$Capability)
  if ($Capability.Name -eq 'SystemAssets') {
    $current = Read-HighFidJsonFile -Path (Join-Path $Root 'personalization.current.json')
    return ($null -ne $current -and [bool]$current.ThemeApplied)
  }
  $effect = Read-HighFidJsonFile -Path (Join-Path $Root (Join-Path 'capabilities' (Join-Path 'effects' ($Capability.Name + '.json'))))
  return ($null -ne $effect -and [bool]$effect.enabled)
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
    foreach ($dependency in $Capability.Dependencies) {
      $runtime = Get-HighFidRuntimeInfo -Manifest $Manifest -RuntimeName $dependency
      if (-not $runtime.available) {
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
    risk          = $Capability.Risk
    role          = $Capability.Role
    effectEnabled = (Get-HighFidCapabilityEffectEnabled -Root $Root -Capability $Capability)
    dependencies  = @($Capability.Dependencies)
    relatedTools  = Get-HighFidRelatedTools -Root $Root -Capability $Capability -ToolState $ToolState -Manifest $Manifest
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

  $toolOrigins = [ordered]@{}
  if ($null -ne $manifest -and $null -ne $manifest.runtimes) {
    foreach ($property in $manifest.runtimes.PSObject.Properties) {
      $toolOrigins[$property.Name] = Get-HighFidRuntimeInfo -Manifest $manifest -RuntimeName $property.Name
    }
  }
  $rollbackManifest = if ($null -eq $manifest) { $null } else {
    [pscustomobject][ordered]@{
      version      = $manifest.version
      installedAt  = $manifest.installedAt
      toolOrigins  = [pscustomobject]$toolOrigins
    }
  }

  $residue = [ordered]@{ shortcuts = $false; startup = $false; skins = $false; processes = $false; config = $false }
  $residueDirectory = Join-Path $root 'capabilities/residue'
  if (Test-Path -LiteralPath $residueDirectory) {
    foreach ($file in Get-ChildItem -LiteralPath $residueDirectory -Filter '*.json') {
      $data = Read-HighFidJsonFile -Path $file.FullName
      if ($null -eq $data) { continue }
      foreach ($kind in @($residue.Keys)) {
        if ($data.PSObject.Properties.Name -contains $kind -and [bool]$data.$kind) { $residue[$kind] = $true }
      }
    }
  }

  return [pscustomobject][ordered]@{
    root             = $root
    generatedAt      = (Get-Date).ToUniversalTime().ToString('o')
    capabilities     = $capabilities
    executionOrder   = @(Resolve-HighFidCapabilityOrder -Capabilities @(Get-HighFidCapabilityCatalog) | ForEach-Object { $_.Name })
    tools            = $toolState
    rollbackManifest = $rollbackManifest
    residue          = [pscustomobject]$residue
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
  param([string]$Root, [string]$Name, [bool]$Available, [string]$Origin = 'mac-theme')
  $manifest = Initialize-HighFidCapabilityManifest -Root $Root
  $runtimes = [ordered]@{}
  if ($null -ne $manifest.runtimes) {
    foreach ($property in $manifest.runtimes.PSObject.Properties) { $runtimes[$property.Name] = $property.Value }
  }
  $runtimes[$Name] = [pscustomobject][ordered]@{ available = $Available; origin = $Origin }
  $manifest.runtimes = [pscustomobject]$runtimes
  Write-HighFidJsonFile -Path (Get-HighFidCapabilityManifestPath -Root $Root) -Value $manifest
}

function Test-HighFidRuntimeInUse {
  param([string]$Root, [string]$RuntimeName, [string]$ExcludedCapability)
  foreach ($capability in Get-HighFidCapabilityCatalog) {
    if ($capability.Name -eq $ExcludedCapability -or $capability.Dependencies -notcontains $RuntimeName) { continue }
    $state = Read-HighFidJsonFile -Path (Get-HighFidCapabilityStatePath -Root $Root -Name $capability.Name)
    if ($null -ne $state -and $state.state -notin @('not-installed', 'unavailable')) { return $true }
  }
  return $false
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
  $residuePath = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'residue' ($Capability.Name + '.json')))
  if ($Enabled) {
    $hasSkins = $Capability.Role -eq 'visual' -or $Capability.Name -eq 'SystemAssets'
    $hasProcess = $Capability.Role -in @('interaction-assist', 'shell-integration')
    Write-HighFidJsonFile -Path $residuePath -Value ([pscustomobject][ordered]@{
      shortcuts = $true
      startup   = $true
      skins     = $hasSkins
      processes = $hasProcess
      config    = $true
    })
  }
  elseif (Test-Path -LiteralPath $residuePath) {
    Remove-Item -LiteralPath $residuePath -Force
  }

  if ($Capability.Name -eq 'SystemAssets') {
    Set-HighFidSystemAssetsApplied -Root $Root -Applied $Enabled
    return
  }
  $path = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'effects' ($Capability.Name + '.json')))
  Write-HighFidJsonFile -Path $path -Value ([pscustomobject][ordered]@{ name = $Capability.Name; enabled = $Enabled })
}

function Install-HighFidCapability {
  param([string]$Root, [object]$Capability, [string[]]$PreExistingTools = @(), [switch]$SimulateFailure)
  Initialize-HighFidCapabilityManifest -Root $Root | Out-Null
  foreach ($dependency in $Capability.Dependencies) {
    $toolName = Get-HighFidRuntimeToolName -RuntimeName $dependency
    $origin = if ($PreExistingTools -contains $toolName) { 'pre-existing' } else { 'mac-theme' }
    Set-HighFidCapabilityRuntime -Root $Root -Name $dependency -Available $true -Origin $origin
  }
  if ($SimulateFailure) { throw "Simulated failure while installing $($Capability.Name)." }
  Save-HighFidCapabilityRollback -Root $Root -Capability $Capability
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'installed' -Reason 'installed'
}

function Get-HighFidCapabilityTransactionSnapshot {
  param([string]$Root, [string]$Name)
  $statePath = Get-HighFidCapabilityStatePath -Root $Root -Name $Name
  $manifestPath = Get-HighFidCapabilityManifestPath -Root $Root
  $effectPath = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'effects' ($Name + '.json')))
  $residuePath = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'residue' ($Name + '.json')))
  $personalizationPath = Join-Path $Root 'personalization.current.json'
  return [pscustomobject][ordered]@{
    name               = $Name
    statePathExists    = (Test-Path -LiteralPath $statePath)
    state              = (Read-HighFidJsonFile -Path $statePath)
    manifestPathExists = (Test-Path -LiteralPath $manifestPath)
    runtimes           = (Read-HighFidJsonFile -Path $manifestPath).runtimes
    effectPathExists   = (Test-Path -LiteralPath $effectPath)
    effect             = (Read-HighFidJsonFile -Path $effectPath)
    residuePathExists  = (Test-Path -LiteralPath $residuePath)
    residue            = (Read-HighFidJsonFile -Path $residuePath)
    personalPathExists = (Test-Path -LiteralPath $personalizationPath)
    personalization    = (Read-HighFidJsonFile -Path $personalizationPath)
  }
}

function Restore-HighFidJsonPath {
  param([string]$Path, [bool]$Existed, [object]$Value)
  if ($Existed -and $null -ne $Value) {
    Write-HighFidJsonFile -Path $Path -Value $Value
  }
  elseif (Test-Path -LiteralPath $Path) {
    Remove-Item -LiteralPath $Path -Force
  }
}

function Restore-HighFidCapabilityTransactionSnapshot {
  param([string]$Root, [object]$Snapshot)
  $statePath = Get-HighFidCapabilityStatePath -Root $Root -Name $Snapshot.name
  Restore-HighFidJsonPath -Path $statePath -Existed ([bool]$Snapshot.statePathExists) -Value $Snapshot.state
  Restore-HighFidJsonPath -Path (Join-Path $Root (Join-Path 'capabilities' (Join-Path 'effects' ($Snapshot.name + '.json')))) -Existed ([bool]$Snapshot.effectPathExists) -Value $Snapshot.effect
  Restore-HighFidJsonPath -Path (Join-Path $Root (Join-Path 'capabilities' (Join-Path 'residue' ($Snapshot.name + '.json')))) -Existed ([bool]$Snapshot.residuePathExists) -Value $Snapshot.residue
  Restore-HighFidJsonPath -Path (Join-Path $Root 'personalization.current.json') -Existed ([bool]$Snapshot.personalPathExists) -Value $Snapshot.personalization

  $manifestPath = Get-HighFidCapabilityManifestPath -Root $Root
  if (-not $Snapshot.manifestPathExists) {
    if (Test-Path -LiteralPath $manifestPath) { Remove-Item -LiteralPath $manifestPath -Force }
    return
  }
  $manifest = Read-HighFidJsonFile -Path $manifestPath
  if ($null -eq $manifest) {
    $manifest = [pscustomobject][ordered]@{ version = 1; installedAt = (Get-Date).ToUniversalTime().ToString('o'); runtimes = [pscustomobject][ordered]@{} }
  }
  $manifest.runtimes = if ($null -ne $Snapshot.runtimes) { $Snapshot.runtimes } else { [pscustomobject][ordered]@{} }
  Write-HighFidJsonFile -Path $manifestPath -Value $manifest
}

function Enable-HighFidCapability {
  param([string]$Root, [object]$Capability, [string[]]$PreExistingTools = @(), [switch]$SimulateFailure)
  $statePath = Get-HighFidCapabilityStatePath -Root $Root -Name $Capability.Name
  $current = Read-HighFidJsonFile -Path $statePath
  if ($null -eq $current -or $current.state -eq 'not-installed') {
    Install-HighFidCapability -Root $Root -Capability $Capability -PreExistingTools $PreExistingTools
  }
  if ($SimulateFailure) { throw "Simulated failure while enabling $($Capability.Name)." }
  Set-HighFidCapabilityEffect -Root $Root -Capability $Capability -Enabled $true
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'enabled' -Reason 'enabled-by-user'
}

function Disable-HighFidCapability {
  param([string]$Root, [object]$Capability, [switch]$SimulateFailure)
  if ($SimulateFailure) { throw "Simulated failure while disabling $($Capability.Name)." }
  Set-HighFidCapabilityEffect -Root $Root -Capability $Capability -Enabled $false
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'disabled' -Reason 'disabled-by-user'
}

function Uninstall-HighFidCapability {
  param([string]$Root, [object]$Capability, [switch]$SimulateFailure)
  if ($SimulateFailure) { throw "Simulated failure while uninstalling $($Capability.Name)." }
  Restore-HighFidCapabilityRollback -Root $Root -Capability $Capability
  Set-HighFidCapabilityEffect -Root $Root -Capability $Capability -Enabled $false
  $effectPath = Join-Path $Root (Join-Path 'capabilities' (Join-Path 'effects' ($Capability.Name + '.json')))
  if (Test-Path -LiteralPath $effectPath) { Remove-Item -LiteralPath $effectPath -Force }
  Set-HighFidCapabilityState -Root $Root -Name $Capability.Name -State 'not-installed' -Reason 'uninstalled'

  foreach ($dependency in $Capability.Dependencies) {
    if (Test-HighFidRuntimeInUse -Root $Root -RuntimeName $dependency -ExcludedCapability $Capability.Name) { continue }
    $runtime = Get-HighFidRuntimeInfo -Manifest (Read-HighFidJsonFile -Path (Get-HighFidCapabilityManifestPath -Root $Root)) -RuntimeName $dependency
    if ($runtime.available -and $runtime.origin -eq 'mac-theme') {
      Set-HighFidCapabilityRuntime -Root $Root -Name $dependency -Available $false -Origin 'removed'
    }
  }
}

Export-ModuleMember -Function Get-HighFidCapabilityCatalog, Get-HighFidCapability, Resolve-HighFidCapabilityOrder, Get-HighFidCapabilityRoot, Get-HighFidCapabilityStatePath, Get-HighFidCapabilityManifestPath, Read-HighFidJsonFile, Write-HighFidJsonFile, Get-HighFidCapabilityStatus, Initialize-HighFidCapabilityManifest, Set-HighFidCapabilityRuntime, Test-HighFidRuntimeInUse, Get-HighFidRuntimeInfo, Get-HighFidCapabilityTransactionSnapshot, Restore-HighFidCapabilityTransactionSnapshot, Set-HighFidCapabilityState, Save-HighFidCapabilityRollback, Restore-HighFidCapabilityRollback, Set-HighFidSystemAssetsApplied, Set-HighFidCapabilityEffect, Install-HighFidCapability, Enable-HighFidCapability, Disable-HighFidCapability, Uninstall-HighFidCapability
