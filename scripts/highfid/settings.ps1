[CmdletBinding()]
param(
  [switch]$Status,
  [string]$Component,
  [switch]$Enable,
  [switch]$Disable,
  [string]$TestRoot
)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$components = [ordered]@{
  Rainmeter     = 'rainmeter.json'
  Dock          = 'dock.json'
  MenuBar       = 'menubar.json'
  Launchpad     = 'launchpad.json'
  Spotlight     = 'spotlight.json'
  TranslucentTB = 'translucenttb.json'
  ShellMods     = 'shell-mods.json'
  SystemAssets  = 'system-assets.json'
  WindowControls = 'window-controls.json'
}

function Get-ComponentState {
  param([string]$Name, [string]$File)
  $path = Join-Path $root $File
  if (-not (Test-Path $path)) { return $false }
  $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($data.PSObject.Properties.Name -contains 'Enabled') { return [bool]$data.Enabled }
  if ($data.PSObject.Properties.Name -contains 'Installed') { return [bool]$data.Installed }
  if ($data.PSObject.Properties.Name -contains 'SkinLoaded') { return [bool]$data.SkinLoaded }
  return $false
}

function Set-ComponentState {
  param([string]$Name, [string]$File, [bool]$Value)
  $path = Join-Path $root $File
  if (-not (Test-Path $path)) { throw "Component is not installed: $Name" }
  $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($property in @('Enabled', 'Installed', 'SkinLoaded')) {
    if ($data.PSObject.Properties.Name -contains $property) {
      $data | Add-Member -NotePropertyName $property -NotePropertyValue $Value -Force
    }
  }
  $data | ConvertTo-Json -Depth 5 | Set-Content $path -Encoding UTF8
}

if ($Component) {
  if (-not $components.Contains($Component)) { throw "Unknown component: $Component" }
  if ($Enable -and $Disable) { throw 'Enable and Disable cannot be used together.' }
  if ($Enable) { Set-ComponentState -Name $Component -File $components[$Component] -Value $true }
  elseif ($Disable) { Set-ComponentState -Name $Component -File $components[$Component] -Value $false }
  else { throw 'Specify Enable or Disable with Component.' }
}

$state = [ordered]@{}
foreach ($key in $components.Keys) {
  $state[$key] = Get-ComponentState -Name $key -File $components[$key]
}
[pscustomobject]$state | ConvertTo-Json -Compress -Depth 5
exit 0
