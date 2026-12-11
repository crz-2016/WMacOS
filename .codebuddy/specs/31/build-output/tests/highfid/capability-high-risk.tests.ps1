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
$root = Join-Path $env:TEMP ('mactheme-cap-risk-' + [guid]::NewGuid().ToString('N'))
$failureRoot = Join-Path $env:TEMP ('mactheme-cap-risk-fail-' + [guid]::NewGuid().ToString('N'))

try {
  $globalInstall = Invoke-CapabilityCli -Parameters @{ Command = 'install'; TestRoot = $root }
  Assert-True ($globalInstall.ExitCode -eq 0) "global install must exit 0; got: $($globalInstall.Output)"
  $shellMods = Get-Capability -Status (Get-Status -Root $root) -Name 'ShellMods'
  Assert-True ($shellMods.state -in @('not-installed', 'disabled')) 'ShellMods must not be enabled by default'
  Assert-True ($shellMods.risk -eq 'high') 'status must mark ShellMods as high risk'

  $unconfirmed = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'ShellMods'; TestRoot = $root }
  Assert-True ($unconfirmed.ExitCode -ne 0) 'enable ShellMods without confirmation must fail'
  Assert-True ($unconfirmed.Output -match 'confirm-high-risk') 'failure must explain the explicit confirmation requirement'

  $confirmed = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'ShellMods'; TestRoot = $root; ConfirmHighRisk = $true }
  Assert-True ($confirmed.ExitCode -eq 0) "confirmed enable must exit 0; got: $($confirmed.Output)"
  $enabled = Get-Capability -Status (Get-Status -Root $root) -Name 'ShellMods'
  Assert-True ($enabled.state -eq 'enabled') 'confirmed enable must set ShellMods enabled'
  Assert-True ([bool]$enabled.relatedTools.WindhawkRuntime.available) 'confirmed enable must prepare the Windhawk runtime first'
  Assert-True ($enabled.dependencies -contains 'WindhawkRuntime') 'status must show the Windhawk dependency'

  $failed = Invoke-CapabilityCli -Parameters @{ Command = 'enable'; Component = 'ShellMods'; TestRoot = $failureRoot; ConfirmHighRisk = $true; SimulateFailure = $true }
  Assert-True ($failed.ExitCode -ne 0) 'simulated high-risk failure must exit non-zero'
  $afterFailure = Get-Capability -Status (Get-Status -Root $failureRoot) -Name 'ShellMods'
  Assert-True ($afterFailure.state -eq 'not-installed') 'failed high-risk operation must roll back to not-installed'
  Assert-True (-not [bool]$afterFailure.relatedTools.WindhawkRuntime.available) 'failed high-risk operation must roll back the runtime it prepared'

  $uninstallUnconfirmed = Invoke-CapabilityCli -Parameters @{ Command = 'uninstall'; Component = 'ShellMods'; TestRoot = $root }
  Assert-True ($uninstallUnconfirmed.ExitCode -ne 0) 'uninstall ShellMods without confirmation must fail'

  Write-Host 'PASS: high-risk confirmation lifecycle'
}
finally {
  foreach ($path in @($root, $failureRoot)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
  }
}
