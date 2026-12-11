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
$existingRoot = Join-Path $env:TEMP ('mactheme-cap-trans-existing-' + [guid]::NewGuid().ToString('N'))
$newRoot = Join-Path $env:TEMP ('mactheme-cap-trans-new-' + [guid]::NewGuid().ToString('N'))

try {
  $fresh = Get-Status -Root $existingRoot
  $initial = Get-Capability -Status $fresh -Name 'TaskbarTransparency'
  Assert-True ($initial.dependencies -contains 'TranslucentTBRuntime') 'transparency must declare TranslucentTBRuntime dependency'

  $installed = Invoke-CapabilityCli -Parameters @{ Command = 'install'; Component = 'TaskbarTransparency'; TestRoot = $existingRoot; PreExistingTool = 'TranslucentTB' }
  Assert-True ($installed.ExitCode -eq 0) "install with pre-existing tool must exit 0; got: $($installed.Output)"
  $afterInstall = Get-Status -Root $existingRoot
  $transparency = Get-Capability -Status $afterInstall -Name 'TaskbarTransparency'
  Assert-True ($transparency.relatedTools.TranslucentTBRuntime.origin -eq 'pre-existing') 'status must show the tool as pre-existing'
  Assert-True ($null -ne $afterInstall.rollbackManifest) 'status must expose the rollback manifest summary'
  Assert-True ($afterInstall.rollbackManifest.toolOrigins.TranslucentTBRuntime.origin -eq 'pre-existing') 'rollback manifest must record pre-existing tool state'

  $enabled = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'TaskbarTransparency'; TestRoot = $existingRoot }
  Assert-True ($enabled.ExitCode -eq 0) 'enable transparency must exit 0'
  Assert-True ((Get-Capability -Status (Get-Status -Root $existingRoot) -Name 'TaskbarTransparency').state -eq 'enabled') 'enable must set transparency enabled'
  $disabled = Invoke-CapabilityCli -Parameters @{ Command = 'disable'; Component = 'TaskbarTransparency'; TestRoot = $existingRoot }
  Assert-True ($disabled.ExitCode -eq 0) 'disable transparency must exit 0'
  $afterDisable = Get-Status -Root $existingRoot
  Assert-True ((Get-Capability -Status $afterDisable -Name 'TaskbarTransparency').state -eq 'disabled') 'disable must set transparency disabled'
  Assert-True ((Get-Capability -Status $afterDisable -Name 'Dock').state -eq 'not-installed') 'transparency disable must not affect other capabilities'

  $uninstalled = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'TaskbarTransparency'; TestRoot = $existingRoot }
  Assert-True ($uninstalled.ExitCode -eq 0) 'uninstall transparency must exit 0'
  $afterUninstall = Get-Capability -Status (Get-Status -Root $existingRoot) -Name 'TaskbarTransparency'
  Assert-True ($afterUninstall.state -eq 'not-installed') 'uninstall must return transparency to not-installed'
  Assert-True ([bool]$afterUninstall.relatedTools.TranslucentTBRuntime.available) 'uninstall must preserve a pre-existing transparency tool'
  Assert-True ($afterUninstall.relatedTools.TranslucentTBRuntime.origin -eq 'pre-existing') 'pre-existing origin must survive uninstall'

  $freshInstall = Invoke-CapabilityCli -Parameters @{ Command = 'install'; Component = 'TaskbarTransparency'; TestRoot = $newRoot }
  Assert-True ($freshInstall.ExitCode -eq 0) 'fresh transparency install must exit 0'
  $newStatus = Get-Status -Root $newRoot
  Assert-True ($newStatus.rollbackManifest.toolOrigins.TranslucentTBRuntime.origin -eq 'mac-theme') 'fresh install must record MacTheme tool ownership'
  $freshUninstall = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'TaskbarTransparency'; TestRoot = $newRoot }
  Assert-True ($freshUninstall.ExitCode -eq 0) 'fresh transparency uninstall must exit 0'
  $newAfter = Get-Capability -Status (Get-Status -Root $newRoot) -Name 'TaskbarTransparency'
  Assert-True (-not [bool]$newAfter.relatedTools.TranslucentTBRuntime.available) 'uninstall must remove a MacTheme-installed transparency tool'

  Write-Host 'PASS: taskbar transparency lifecycle'
}
finally {
  foreach ($path in @($existingRoot, $newRoot)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
  }
}
