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
$root = Join-Path $env:TEMP ('mactheme-cap-life-' + [guid]::NewGuid().ToString('N'))

try {
  $help = Invoke-CapabilityCli -Parameters @{ Help = $true }
  Assert-True ($help.ExitCode -eq 0) 'CLI help must exit 0'
  Assert-True ($help.Output -match 'disable[^\r\n]*keep') 'help must explain disable keeps components installed'
  Assert-True ($help.Output -match 'uninstall[^\r\n]*remov') 'help must explain uninstall removes components'

  Assert-True ((Get-CapabilityStatus -Root $root -Name 'SystemAssets').state -eq 'not-installed') 'fresh SystemAssets must be not-installed'

  $installed = Invoke-CapabilityCli -Parameters @{ Command = 'install'; Component = 'SystemAssets'; TestRoot = $root }
  Assert-True ($installed.ExitCode -eq 0) "install SystemAssets must exit 0; got: $($installed.Output)"
  Assert-True ((Get-CapabilityStatus -Root $root -Name 'SystemAssets').state -in @('installed', 'enabled')) 'install must move SystemAssets past not-installed'

  $enabled = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'SystemAssets'; TestRoot = $root }
  Assert-True ($enabled.ExitCode -eq 0) 'enable SystemAssets must exit 0'
  $active = Get-CapabilityStatus -Root $root -Name 'SystemAssets'
  Assert-True ($active.state -eq 'enabled') 'enable must set enabled state'
  Assert-True ([bool]$active.relatedTools.AppliedPersonalization) 'enable must apply personalization'

  $disabled = Invoke-CapabilityCli -Parameters @{ Command = 'disable'; Component = 'SystemAssets'; TestRoot = $root }
  Assert-True ($disabled.ExitCode -eq 0) 'disable SystemAssets must exit 0'
  $stopped = Get-CapabilityStatus -Root $root -Name 'SystemAssets'
  Assert-True ($stopped.state -eq 'disabled') 'disable must set disabled state'
  Assert-True (-not [bool]$stopped.relatedTools.AppliedPersonalization) 'disable must remove the effect'
  Assert-True ((Get-CapabilityStatus -Root $root -Name 'Dock').state -eq 'not-installed') 'per-component disable must not touch other capabilities'

  $uninstalled = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'SystemAssets'; TestRoot = $root }
  Assert-True ($uninstalled.ExitCode -eq 0) 'uninstall SystemAssets must exit 0'
  $removed = Get-CapabilityStatus -Root $root -Name 'SystemAssets'
  Assert-True ($removed.state -eq 'not-installed') 'uninstall must return SystemAssets to not-installed'
  Assert-True ($removed.reason -ne $stopped.reason) 'disable and uninstall reasons must be distinguishable'
  Assert-True (-not [bool]$removed.relatedTools.SystemAssetsSnapshot) 'uninstall must restore the visual layer snapshot'

  Write-Host 'PASS: SystemAssets capability lifecycle'
}
finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
