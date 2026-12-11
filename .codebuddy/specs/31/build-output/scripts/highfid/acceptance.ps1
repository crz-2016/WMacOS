[CmdletBinding()]
param(
  [string]$TestRoot,
  [string]$EvidenceRoot,
  [switch]$ConfirmHighRisk
)

$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$cli = Join-Path $repo 'scripts/highfid.ps1'
$evidenceBase = if ($EvidenceRoot) { $EvidenceRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid/evidence' }
$stamp = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$runDir = Join-Path $evidenceBase $stamp
New-Item -ItemType Directory -Path $runDir -Force | Out-Null

function Write-TextFile {
  param([string]$Path, [string]$Value)
  $Value | Set-Content -LiteralPath $Path -Encoding UTF8 -Force
}

function Invoke-CliStep {
  param([string]$Name, [hashtable]$Arguments, [string]$OutputFile)
  $argsList = @()
  foreach ($key in $Arguments.Keys) {
    $value = $Arguments[$key]
    if ($value -is [bool] -and $value) { $argsList += "-$key" }
    elseif ($null -ne $value) { $argsList += @("-$key", [string]$value) }
  }
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $cli @argsList 2>&1 | Out-String
    $code = $LASTEXITCODE
  }
  finally {
    $ErrorActionPreference = $previous
  }
  $destination = if ($OutputFile) { $OutputFile } else { Join-Path $runDir ($Name + '.txt') }
  Write-TextFile -Path $destination -Value $output
  return @{ Name = $Name; ExitCode = $code; Output = $output }
}

function Read-StatusSnapshot {
  param([string]$Name)
  $path = Join-Path $runDir ($Name + '.json')
  return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Test-NoResidue {
  param([object]$Status)
  foreach ($kind in @('shortcuts', 'startup', 'skins', 'processes', 'config')) {
    if ([bool]$Status.residue.$kind) { return $false }
  }
  return $true
}

function Add-Check {
  param([System.Collections.Generic.List[object]]$Checks, [string]$Name, [bool]$Pass, [string]$Detail)
  $Checks.Add([pscustomobject][ordered]@{ name = $Name; pass = $Pass; detail = $Detail })
}

$checks = [System.Collections.Generic.List[object]]::new()
$steps = @(
  @{ Name = 'install'; Arguments = @{ Command = 'install' } }
  @{ Name = 'status-installed'; Arguments = @{ Command = 'status' }; Json = $true }
  @{ Name = 'enable-shellmods'; Arguments = @{ Command = 'enable'; Component = 'ShellMods'; ConfirmHighRisk = $true } }
  @{ Name = 'enable'; Arguments = @{ Command = 'enable' } }
  @{ Name = 'status-enabled'; Arguments = @{ Command = 'status' }; Json = $true }
  @{ Name = 'disable'; Arguments = @{ Command = 'disable' } }
  @{ Name = 'status-disabled'; Arguments = @{ Command = 'status' }; Json = $true }
  @{ Name = 'uninstall'; Arguments = @{ Command = 'uninstall'; ConfirmHighRisk = $true } }
  @{ Name = 'status-uninstalled'; Arguments = @{ Command = 'status' }; Json = $true }
)

$failed = $false
foreach ($step in $steps) {
  $arguments = @{}
  foreach ($key in $step.Arguments.Keys) { $arguments[$key] = $step.Arguments[$key] }
  if ($TestRoot) { $arguments['TestRoot'] = $TestRoot }
  $outputFile = if ($step.Json) { Join-Path $runDir ($step.Name + '.json') } else { $null }
  $result = Invoke-CliStep -Name $step.Name -Arguments $arguments -OutputFile $outputFile
  Add-Check -Checks $checks -Name "cli-$($step.Name)" -Pass ($result.ExitCode -eq 0) -Detail ("exit " + $result.ExitCode)
  if ($result.ExitCode -ne 0) { $failed = $true }
}

if (-not $failed) {
  $snapshots = @{}
  foreach ($name in @('status-installed', 'status-enabled', 'status-disabled', 'status-uninstalled')) {
    $snapshots[$name] = Read-StatusSnapshot -Name $name
  }

  $schemaPass = $true
  foreach ($name in $snapshots.Keys) {
    foreach ($capability in $snapshots[$name].capabilities) {
      foreach ($field in @('name', 'state', 'reason', 'risk', 'dependencies', 'relatedTools', 'effectEnabled')) {
        if ($null -eq $capability.PSObject.Properties[$field]) { $schemaPass = $false }
      }
    }
  }
  Add-Check -Checks $checks -Name 'status-json-contract' -Pass $schemaPass -Detail 'all snapshots expose the capability fields'

  $enabled = $snapshots['status-enabled']
  $enabledPass = $enabled.residue.shortcuts -and $enabled.residue.startup -and $enabled.residue.config
  Add-Check -Checks $checks -Name 'enabled-has-effects' -Pass ([bool]$enabledPass) -Detail 'enabled run records shortcuts, startup and config'

  $disabled = $snapshots['status-disabled']
  $disabledPass = (Test-NoResidue -Status $disabled)
  foreach ($capability in $disabled.capabilities) {
    if ($capability.state -ne 'disabled' -or [bool]$capability.effectEnabled) { $disabledPass = $false }
  }
  Add-Check -Checks $checks -Name 'global-disable-no-residue' -Pass $disabledPass -Detail 'all capabilities disabled with no residue'

  $uninstalled = $snapshots['status-uninstalled']
  $uninstallPass = (Test-NoResidue -Status $uninstalled)
  foreach ($capability in $uninstalled.capabilities) {
    if ($capability.state -ne 'not-installed') { $uninstallPass = $false }
  }
  Add-Check -Checks $checks -Name 'global-uninstall-no-residue' -Pass $uninstallPass -Detail 'all capabilities removed with no residue'

  $toolsPass = $true
  foreach ($property in $uninstalled.rollbackManifest.toolOrigins.PSObject.Properties) {
    if ([bool]$property.Value.available) { $toolsPass = $false }
    if ($property.Value.origin -eq 'pre-existing' -and -not [bool]$property.Value.available) { $toolsPass = $false }
  }
  Add-Check -Checks $checks -Name 'tool-ownership' -Pass $toolsPass -Detail 'MacTheme tools removed and pre-existing tools preserved'

  if ($checks | Where-Object { -not $_.pass }) { $failed = $true }
}

$screenshotInstructions = @'
# Manual screenshot instructions

Capture screenshots outside the repository and name them with this run's timestamp:

1. `<timestamp>-installed.png` - desktop immediately after installation.
2. `<timestamp>-disabled.png` - desktop after global disable; it must look unchanged from the pre-install desktop.
3. `<timestamp>-uninstalled.png` - desktop after uninstall; no MacTheme shortcuts or startup entries should remain.

Do not copy screenshots, machine logs or user-specific paths into the repository. The `status-*.json` files in this directory are the machine-readable evidence.
'@
Write-TextFile -Path (Join-Path $runDir 'screenshots.md') -Value $screenshotInstructions

$resultDocument = [pscustomobject][ordered]@{
  runId      = $stamp
  generatedAt = (Get-Date).ToUniversalTime().ToString('o')
  pass       = (-not $failed)
  checks     = @($checks)
}
Write-TextFile -Path (Join-Path $runDir 'result.json') -Value ($resultDocument | ConvertTo-Json -Depth 8)

if ($failed) { exit 1 }
exit 0
