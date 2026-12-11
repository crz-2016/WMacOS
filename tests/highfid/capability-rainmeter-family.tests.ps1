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

function Get-Capability {
  param([string]$Root, [string]$Name)
  $result = Invoke-CapabilityCli -Parameters @{ Command = 'status'; TestRoot = $Root }
  Assert-True ($result.ExitCode -eq 0) "status must exit 0; got: $($result.Output)"
  $items = @(($result.Output | ConvertFrom-Json).capabilities | Where-Object { $_.name -eq $Name })
  Assert-True ($items.Count -eq 1) "status must include $Name"
  return $items[0]
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:Cli = Join-Path $repo 'scripts/highfid.ps1'
$root = Join-Path $env:TEMP ('mactheme-cap-family-' + [guid]::NewGuid().ToString('N'))
$names = @('MenuBar', 'Launchpad', 'Spotlight', 'Helper')

try {
  foreach ($name in $names) {
    $item = Get-Capability -Root $root -Name $name
    Assert-True ($item.dependencies -contains 'RainmeterRuntime') "$name must depend on RainmeterRuntime"
    Assert-True ($null -ne $item.relatedTools.RainmeterRuntime) "status must expose dependency resolution for $name"
  }
  $helper = Get-Capability -Root $root -Name 'Helper'
  Assert-True ($helper.role -eq 'interaction-assist') 'Helper must be modelled as interaction assistance only'
  Assert-True ($helper.role -notin @('visual', 'system-assets')) 'Helper must not render visuals or apply system skinning'

  foreach ($name in $names) {
    $enabled = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = $name; TestRoot = $root }
    Assert-True ($enabled.ExitCode -eq 0) "enable $name must exit 0; got: $($enabled.Output)"
    Assert-True ((Get-Capability -Root $root -Name $name).state -eq 'enabled') "enable must set $name enabled"
  }

  $disabled = Invoke-CapabilityCli -Parameters @{ Command = 'disable'; Component = 'MenuBar'; TestRoot = $root }
  Assert-True ($disabled.ExitCode -eq 0) 'disable MenuBar must exit 0'
  Assert-True ((Get-Capability -Root $root -Name 'MenuBar').state -eq 'disabled') 'disable must set MenuBar disabled'
  foreach ($name in @('Launchpad', 'Spotlight', 'Helper')) {
    Assert-True ((Get-Capability -Root $root -Name $name).state -eq 'enabled') "disabling MenuBar must not affect $name"
  }
  Assert-True ([bool](Get-Capability -Root $root -Name 'MenuBar').relatedTools.RainmeterRuntime.available) 'shared runtime must stay available after a single disable'

  $uninstalled = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'MenuBar'; TestRoot = $root }
  Assert-True ($uninstalled.ExitCode -eq 0) 'uninstall MenuBar must exit 0'
  foreach ($name in @('Launchpad', 'Spotlight', 'Helper')) {
    Assert-True ([bool](Get-Capability -Root $root -Name $name).relatedTools.RainmeterRuntime.available) "uninstall MenuBar must keep the shared runtime for $name"
  }

  Write-Host 'PASS: Rainmeter visual capabilities and Helper'
}
finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
