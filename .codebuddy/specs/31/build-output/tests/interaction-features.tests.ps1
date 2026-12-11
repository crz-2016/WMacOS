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
$root = Join-Path $env:TEMP ('mactheme-features-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $installResult = Invoke-Script -Path $install -TestRoot $root -Parameters @{}
  Assert-True ($installResult.ExitCode -eq 0) 'install must complete with interaction features initialized'

  $featuresPath = Join-Path $root 'features.json'
  Assert-True (Test-Path $featuresPath) 'install must create interaction feature state'
  $features = Get-Content -Path $featuresPath -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($name in @('Dock', 'Launchpad', 'Spotlight', 'WindowControls', 'MenuBar')) {
    Assert-True ($features.$name -eq $true) "$name must be enabled by default"
  }

  $status = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ FeatureStatus = $true }
  Assert-True ($status.ExitCode -eq 0) 'feature status must exit 0'
  Assert-True ($status.Output -match '"Dock"\s*:\s*true') 'feature status must expose Dock'

  foreach ($name in @('Dock', 'Launchpad', 'Spotlight', 'WindowControls', 'MenuBar')) {
    $disable = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ DisableFeature = $name }
    Assert-True ($disable.ExitCode -eq 0) "disabling $name must exit 0"
    $state = Get-Content -Path $featuresPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ($state.$name -eq $false) "$feature must persist as disabled"

    $enable = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ EnableFeature = $name }
    Assert-True ($enable.ExitCode -eq 0) "enabling $feature must exit 0"
    $state = Get-Content -Path $featuresPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ($state.$name -eq $true) "$feature must persist as enabled"
  }

  Write-Host 'PASS: interaction feature seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
