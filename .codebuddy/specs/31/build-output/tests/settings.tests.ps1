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
$root = Join-Path $env:TEMP ('mactheme-settings-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $installResult = Invoke-Script -Path $install -TestRoot $root -Parameters @{}
  Assert-True ($installResult.ExitCode -eq 0) 'install must complete with settings initialized'

  $settingsPath = Join-Path $root 'settings.json'
  Assert-True (Test-Path $settingsPath) 'install must create settings state'
  $settingsData = Get-Content -Path $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($settingsData.AutoStartEnabled -eq $false) 'auto-start must be disabled by default'

  $shortcuts = Join-Path $root 'start-menu'
  Assert-True (Test-Path (Join-Path $shortcuts 'settings.txt')) 'settings shortcut must be created'
  Assert-True (Test-Path (Join-Path $shortcuts 'rollback.txt')) 'rollback shortcut must be created'

  $status = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ Status = $true }
  Assert-True ($status.ExitCode -eq 0) 'settings status must exit 0'
  Assert-True ($status.Output -match '"AutoStartEnabled"\s*:\s*false') 'settings status must show auto-start disabled'

  $enable = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ EnableAutoStart = $true }
  Assert-True ($enable.ExitCode -eq 0) 'enable auto-start must exit 0'
  $enabled = Get-Content -Path $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($enabled.AutoStartEnabled -eq $true) 'enable auto-start must persist'

  $disable = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ DisableAutoStart = $true }
  Assert-True ($disable.ExitCode -eq 0) 'disable auto-start must exit 0'
  $disabled = Get-Content -Path $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($disabled.AutoStartEnabled -eq $false) 'disable auto-start must persist'

  Write-Host 'PASS: settings seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
