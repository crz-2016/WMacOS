[CmdletBinding()]
param(
  [string]$TestRoot,
  [switch]$SimulateNoAdmin
)

$module = Join-Path $PSScriptRoot '..\..\src\HighFid\Installer.psm1'
Import-Module $module -Force

function Invoke-ComponentInstall {
  param([string]$Name)
  $scriptPath = Join-Path $PSScriptRoot "$Name.ps1"
  if (-not (Test-Path $scriptPath)) { throw "Component script not found: $Name" }
  $params = @{ Install = $true }
  if ($TestRoot) { $params.TestRoot = $TestRoot }
  $global:LASTEXITCODE = 0
  & $scriptPath @params | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Component install failed: $Name" }
}

try {
  if ($SimulateNoAdmin -and -not $TestRoot) {
    Write-Error 'SimulateNoAdmin is only valid with TestRoot.'
    exit 2
  }
  if ($SimulateNoAdmin) {
    Write-Error 'Administrator privileges required for high-fidelity install.'
    exit 1
  }

  $plan = Get-HighFidPlan
  Write-Output ("Mode: " + $plan.mode)
  Write-Output ("Tools: " + ($plan.tools -join ', '))
  Write-Output ("Changes: " + ($plan.changes -join ', '))

  $manifest = Install-HighFidTheme -TestRoot $TestRoot

  foreach ($name in @('dock', 'menubar', 'launchpad', 'spotlight', 'rainmeter', 'windhawk', 'shell-mods', 'window-controls', 'translucenttb', 'assets')) {
    Invoke-ComponentInstall -Name $name
  }

  $manifest | ConvertTo-Json -Depth 8
  exit 0
}
catch {
  $message = $_.Exception.Message
  try {
    $root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
    if (Test-Path (Join-Path $root 'rollback-manifest.json')) {
      Invoke-HighFidRollback -TestRoot $TestRoot
    }
  }
  catch {
  }
  Write-Error ("High-fidelity install failed: " + $message)
  exit 1
}
