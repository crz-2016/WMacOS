[CmdletBinding()]
param(
  [switch]$Status,
  [string]$Component,
  [switch]$Enable,
  [switch]$Disable,
  [string]$TestRoot
)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'high-fidelity settings'
$root = Get-HighFidRoot -TestRoot $TestRoot
$components = Get-HighFidComponentMap

function Get-ComponentState {
  param([string]$File)
  $path = Join-Path $root $File
  if (-not (Test-Path $path)) { return $false }
  $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
  return (Test-HighFidComponentEnabled -Data $data)
}

function Set-ComponentState {
  param([string]$Name, [string]$File, [bool]$Value)
  $path = Join-Path $root $File
  if (-not (Test-Path $path)) { throw "Component is not installed: $Name" }
  $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
  $data | Add-Member -NotePropertyName 'Enabled' -NotePropertyValue $Value -Force
  foreach ($property in @('Installed', 'SkinLoaded')) {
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

if (-not $Status -and -not $Component) { $Status = $true }

if ($Status) {
  $state = [ordered]@{}
  foreach ($key in $components.Keys) {
    $state[$key] = Get-ComponentState -File $components[$key]
  }
  [pscustomobject]$state | ConvertTo-Json -Compress -Depth 5
}
exit 0
