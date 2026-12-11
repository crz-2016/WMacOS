$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$install = Join-Path $repo 'scripts/highfid/install.ps1'
$uninstall = Join-Path $repo 'scripts/highfid/uninstall.ps1'
$root = Join-Path $env:TEMP ('mactheme-system-integration-' + [guid]::NewGuid().ToString('N'))

try {
  $global:LASTEXITCODE = 0
  & $install -TestRoot $root | Out-Null
  Assert-True ($LASTEXITCODE -eq 0) 'install must exit 0 in TestRoot mode'

  $planPath = Join-Path $root 'execution-plan.json'
  Assert-True (Test-Path $planPath) 'install must record an execution plan in TestRoot mode'
  $planJson = Get-Content $planPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $plan = if ($planJson -is [array]) { @($planJson) } else { @($planJson) }
  $actions = @($plan | ForEach-Object { [string]$_.Action })
  $arguments = @($plan | ForEach-Object { @($_.Arguments) -join ' ' })

  foreach ($required in @(
      'Install Rainmeter from winget',
      'Install Windhawk from winget',
      'Install TranslucentTB from winget',
      'Activate Rainmeter skin Dock',
      'Set cursor Arrow',
      'Set sound SystemAsterisk',
      'Set shell icon 3',
      'Refresh system cursors and UI parameters')) {
    Assert-True ($actions -contains $required) "execution plan must contain: $required"
  }

  Assert-True (@($arguments | Where-Object { $_ -match 'Rainmeter\.Rainmeter' }).Count -gt 0) 'Rainmeter winget id must be planned'
  Assert-True (@($arguments | Where-Object { $_ -match 'RamenSoftware\.Windhawk' }).Count -gt 0) 'Windhawk winget id must be planned'
  Assert-True (@($arguments | Where-Object { $_ -match 'CharlesMilette\.TranslucentTB' }).Count -gt 0) 'TranslucentTB winget id must be planned'

  foreach ($skin in @('Dock', 'MenuBar', 'Launchpad', 'Spotlight')) {
    $activation = @($plan | Where-Object { $_.Action -eq "Activate Rainmeter skin $skin" } | Select-Object -First 1)[0]
    Assert-True ($null -ne $activation) "Rainmeter activation plan missing for $skin"
    $activationArgs = @($activation.Arguments)
    Assert-True ($activationArgs.Count -eq 3) "Rainmeter activation for $skin must use three separate arguments"
    Assert-True ($activationArgs[0] -eq '!ActivateConfig') "Rainmeter activation for $skin must start with !ActivateConfig"
    Assert-True ($activationArgs[1] -eq "MacTheme\$skin") "Rainmeter config for $skin must be a separate argument"
    Assert-True ($activationArgs[2] -eq "$($skin).ini") "Rainmeter skin file for $skin must be a separate argument"
    Assert-True (@($activationArgs | Where-Object { $_ -match '"' }).Count -eq 0) "Rainmeter activation for $skin must not pass embedded quotes"
  }

  Assert-True (@($plan | Where-Object { $_.Execution -eq 'executed' }).Count -eq 0) 'TestRoot must not execute real commands'

  Assert-True (Test-Path (Join-Path $root 'system-assets.original.json')) 'system asset snapshot must be written'
  Assert-True (Test-Path (Join-Path $root 'system-assets.json')) 'system asset state must be written'
  Assert-True (Test-Path (Join-Path $root 'skins/MacTheme/Dock.ini')) 'Rainmeter skin source must be staged'

  $global:LASTEXITCODE = 0
  & $uninstall -TestRoot $root | Out-Null
  Assert-True ($LASTEXITCODE -eq 0) 'uninstall must exit 0 in TestRoot mode'
  $rollbackLog = Get-Content (Join-Path $root 'rollback.log') -Raw -Encoding UTF8
  Assert-True ($rollbackLog -match 'SystemAssetsRestored\s*=\s*True') 'rollback must restore system assets'
  $planAfterJson = Get-Content $planPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $planAfter = if ($planAfterJson -is [array]) { @($planAfterJson) } else { @($planAfterJson) }
  Assert-True (@($planAfter | Where-Object { $_.Action -eq 'Refresh system cursors and UI parameters after rollback' }).Count -gt 0) 'rollback must plan a system refresh'
  Assert-True (@($planAfter | Where-Object { $_.Execution -eq 'executed' }).Count -eq 0) 'rollback TestRoot must not execute real commands'

  Write-Host 'PASS: system integration seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
