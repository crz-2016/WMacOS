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

function Get-CapabilityStatus {
  param([string]$Root, [string]$Name)
  $result = Invoke-CapabilityCli -Parameters @{ Command = 'status'; TestRoot = $Root }
  Assert-True ($result.ExitCode -eq 0) "status must exit 0; got: $($result.Output)"
  $json = $result.Output | ConvertFrom-Json
  $items = @($json.capabilities | Where-Object { $_.name -eq $Name })
  Assert-True ($items.Count -eq 1) "status must include $Name"
  return $items[0]
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:Cli = Join-Path $repo 'scripts/highfid.ps1'
$root = Join-Path $env:TEMP ('mactheme-cap-deps-' + [guid]::NewGuid().ToString('N'))
$existingRoot = Join-Path $env:TEMP ('mactheme-cap-existing-' + [guid]::NewGuid().ToString('N'))

try {
  $initial = Get-CapabilityStatus -Root $root -Name 'Dock'
  Assert-True ($initial.dependencies -contains 'RainmeterRuntime') 'Dock must declare RainmeterRuntime dependency'
  Assert-True (-not [bool]$initial.relatedTools.RainmeterRuntime.available) 'Rainmeter runtime must not be available in a fresh root'

  $installed = Invoke-CapabilityCli -Parameters @{ Command = 'install'; Component = 'Dock'; TestRoot = $root }
  Assert-True ($installed.ExitCode -eq 0) "install Dock must exit 0; got: $($installed.Output)"
  $afterInstall = Get-CapabilityStatus -Root $root -Name 'Dock'
  Assert-True ([bool]$afterInstall.relatedTools.RainmeterRuntime.available) 'install Dock must resolve the Rainmeter dependency'
  Assert-True ($afterInstall.relatedTools.RainmeterRuntime.origin -eq 'mac-theme') 'new runtime must be tracked as MacTheme-installed'

  $enabled = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'Dock'; TestRoot = $root }
  Assert-True ($enabled.ExitCode -eq 0) 'enable Dock must exit 0'
  Assert-True ((Get-CapabilityStatus -Root $root -Name 'Dock').state -eq 'enabled') 'enable must set Dock enabled'
  $disabled = Invoke-CapabilityCli -Parameters @{ Command = 'disable'; Component = 'Dock'; TestRoot = $root }
  Assert-True ($disabled.ExitCode -eq 0) 'disable Dock must exit 0'
  $afterDisable = Get-CapabilityStatus -Root $root -Name 'Dock'
  Assert-True ($afterDisable.state -eq 'disabled') 'disable must set Dock disabled'
  Assert-True ([bool]$afterDisable.relatedTools.RainmeterRuntime.available) 'disable must keep the runtime available'

  $uninstalled = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'Dock'; TestRoot = $root }
  Assert-True ($uninstalled.ExitCode -eq 0) 'uninstall Dock must exit 0'
  $afterUninstall = Get-CapabilityStatus -Root $root -Name 'Dock'
  Assert-True ($afterUninstall.state -eq 'not-installed') 'uninstall must return Dock to not-installed'
  Assert-True (-not [bool]$afterUninstall.relatedTools.RainmeterRuntime.available) 'uninstall must remove the MacTheme-installed runtime'

  $existingInstall = Invoke-CapabilityCli -Parameters @{ Command = 'install'; Component = 'Dock'; TestRoot = $existingRoot; PreExistingTool = 'Rainmeter' }
  Assert-True ($existingInstall.ExitCode -eq 0) "install with pre-existing tool must exit 0; got: $($existingInstall.Output)"
  $preExisting = Get-CapabilityStatus -Root $existingRoot -Name 'Dock'
  Assert-True ($preExisting.relatedTools.RainmeterRuntime.origin -eq 'pre-existing') 'install must record pre-existing tool origin'
  $existingUninstall = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'Dock'; TestRoot = $existingRoot; PreExistingTool = 'Rainmeter' }
  Assert-True ($existingUninstall.ExitCode -eq 0) 'uninstall with pre-existing tool must exit 0'
  $preserved = Get-CapabilityStatus -Root $existingRoot -Name 'Dock'
  Assert-True ([bool]$preserved.relatedTools.RainmeterRuntime.available) 'uninstall must preserve a pre-existing Rainmeter'
  Assert-True ($preserved.relatedTools.RainmeterRuntime.origin -eq 'pre-existing') 'preserved tool must keep its origin'

  Write-Host 'PASS: Dock dependency lifecycle'
}
finally {
  foreach ($path in @($root, $existingRoot)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
  }
}
