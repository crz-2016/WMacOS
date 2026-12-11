$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-Script {
  param([string]$Path, [hashtable]$Parameters = @{})
  $argsList = @()
  foreach ($key in $Parameters.Keys) {
    $value = $Parameters[$key]
    if ($value -is [bool] -and $value) { $argsList += "-$key" }
    elseif ($null -ne $value) { $argsList += @("-$key", [string]$value) }
  }
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $Path @argsList 2>&1 | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
  }
  finally { $ErrorActionPreference = $previous }
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$install = Join-Path $repo 'scripts/highfid/install.ps1'
$uninstall = Join-Path $repo 'scripts/highfid/uninstall.ps1'
$status = Join-Path $repo 'scripts/highfid/status.ps1'
$settings = Join-Path $repo 'scripts/highfid/settings.ps1'
$repair = Join-Path $repo 'scripts/highfid/repair.ps1'
$windhawk = Join-Path $repo 'scripts/highfid/windhawk.ps1'
$root = Join-Path $env:TEMP ('mactheme-review-fixes-' + [guid]::NewGuid().ToString('N'))
$noAdminRoot = Join-Path $env:TEMP ('mactheme-review-no-admin-' + [guid]::NewGuid().ToString('N'))

try {
  $noAdmin = Invoke-Script -Path $install -Parameters @{ TestRoot = $noAdminRoot; SimulateNoAdmin = $true }
  Assert-True ($noAdmin.ExitCode -eq 1) 'simulated no-admin install must exit 1'
  Assert-True ($noAdmin.Output -match 'Administrator') 'simulated no-admin install must explain why'
  Assert-True (-not (Test-Path (Join-Path $noAdminRoot 'rollback-manifest.json'))) 'simulated no-admin install must not write state'

  & $windhawk -Install -TestRoot $root | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'windhawk install failed' }

  $installed = Invoke-Script -Path $install -Parameters @{ TestRoot = $root }
  Assert-True ($installed.ExitCode -eq 0) "install failed: $($installed.Output)"

  $manifest = Get-Content (Join-Path $root 'rollback-manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ([int]$manifest.version -ge 2) 'manifest schema must include expanded rollback data'
  Assert-True (Test-Path (Join-Path $root $manifest.toolSnapshot)) 'manifest must reference tool snapshot'
  Assert-True (Test-Path (Join-Path $root $manifest.componentSnapshot)) 'manifest must reference component snapshot'
  Assert-True (@($manifest.componentFiles) -contains 'windhawk.json') 'manifest must snapshot existing component config'

  $statusOut = Invoke-Script -Path $status -Parameters @{ TestRoot = $root }
  Assert-True ($statusOut.ExitCode -eq 0) "status failed: $($statusOut.Output)"
  Assert-True ($statusOut.Output -match '"ThemeApplied"\s*:\s*true') 'status must report theme applied'
  Assert-True ($statusOut.Output -match '"Windhawk"\s*:\s*(true|false)') 'status must aggregate Windhawk state'

  $settingsOut = Invoke-Script -Path $settings -Parameters @{ Status = $true; TestRoot = $root }
  Assert-True ($settingsOut.ExitCode -eq 0) "settings failed: $($settingsOut.Output)"
  Assert-True ($settingsOut.Output -match '"Windhawk"\s*:\s*(true|false)') 'settings must include Windhawk'

  $repairOut = Invoke-Script -Path $repair -Parameters @{ TestRoot = $root }
  Assert-True ($repairOut.ExitCode -eq 0) "repair failed: $($repairOut.Output)"
  $repairLog = Get-Content (Join-Path $root 'repair.log') -Raw -Encoding UTF8
  Assert-True ($repairLog -match 'Reapplied rainmeter.json') 'repair must reapply enabled components'

  $removed = Invoke-Script -Path $uninstall -Parameters @{ TestRoot = $root }
  Assert-True ($removed.ExitCode -eq 0) "uninstall failed: $($removed.Output)"
  Assert-True (-not (Test-Path (Join-Path $root 'windhawk.json'))) 'uninstall must remove theme-owned component config'
  $current = Get-Content (Join-Path $root 'personalization.current.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($current.ThemeApplied -eq $false) 'uninstall must restore ThemeApplied=false'
  Assert-True (Test-Path (Join-Path $root 'tool-state.original.json')) 'uninstall must preserve tool-state evidence'
  $afterUninstall = Invoke-Script -Path $status -Parameters @{ TestRoot = $root }
  Assert-True ($afterUninstall.Output -match '"Installed"\s*:\s*false') 'status must report not installed after rollback'

  Write-Host 'PASS: review findings fixes'
}
finally {
  foreach ($path in @($root, $noAdminRoot)) {
    if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force }
  }
}
