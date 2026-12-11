$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-Script {
  param([string]$Path, [string]$TestRoot, [hashtable]$Parameters)
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & $Path -TestRoot $TestRoot @Parameters 2>$null | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent $PSScriptRoot
$install = Join-Path $repo 'scripts/install.ps1'
$settings = Join-Path $repo 'scripts/settings.ps1'
$uninstall = Join-Path $repo 'scripts/uninstall.ps1'
$root = Join-Path $env:TEMP ('mactheme-helper-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $installResult = Invoke-Script -Path $install -TestRoot $root -Parameters @{}
  Assert-True ($installResult.ExitCode -eq 0) 'install must complete with helper runtime deployed'

  $helper = Join-Path $root 'runtime/MacThemeHelper.ahk'
  Assert-True (Test-Path $helper) 'helper runtime must be deployed to the user theme directory'

  $initial = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ HelperStatus = $true }
  Assert-True ($initial.ExitCode -eq 0) 'helper status must exit 0'
  Assert-True ($initial.Output -match '"Running"\s*:\s*false') 'helper must be stopped by default'

  $start = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ StartHelper = $true }
  Assert-True ($start.ExitCode -eq 0) 'start helper must exit 0'
  Assert-True (Test-Path (Join-Path $root 'runtime/running.json')) 'start helper must create a runtime state marker'

  $started = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ HelperStatus = $true }
  Assert-True ($started.Output -match '"Running"\s*:\s*true') 'helper status must show running state'

  $stop = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ StopHelper = $true }
  Assert-True ($stop.ExitCode -eq 0) 'stop helper must exit 0'
  Assert-True (-not (Test-Path (Join-Path $root 'runtime/running.json'))) 'stop helper must remove the runtime state marker'

  $startAgain = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ StartHelper = $true }
  Assert-True ($startAgain.ExitCode -eq 0) 'helper must be restartable'
  $rollback = Invoke-Script -Path $uninstall -TestRoot $root -Parameters @{}
  Assert-True ($rollback.ExitCode -eq 0) 'rollback must stop helper and exit 0'
  Assert-True (-not (Test-Path (Join-Path $root 'runtime/running.json'))) 'rollback must remove runtime state marker'
  Assert-True (-not (Test-Path $helper)) 'rollback must remove helper runtime file'

  Write-Host 'PASS: helper runtime seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
