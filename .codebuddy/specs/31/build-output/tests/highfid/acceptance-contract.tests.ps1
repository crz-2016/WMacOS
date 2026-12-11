$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$acceptance = Join-Path $repo 'scripts/highfid/acceptance.ps1'
$evidenceRoot = Join-Path $env:TEMP ('mactheme-evidence-' + [guid]::NewGuid().ToString('N'))
$testRoot = Join-Path $env:TEMP ('mactheme-acceptance-root-' + [guid]::NewGuid().ToString('N'))

try {
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $acceptance -EvidenceRoot $evidenceRoot -TestRoot $testRoot 2>&1 | Out-String
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $previous
  Assert-True ($exitCode -eq 0) "acceptance script must exit 0; got: $($output)"

  $runs = @(Get-ChildItem -LiteralPath $evidenceRoot -Directory)
  Assert-True ($runs.Count -eq 1) 'acceptance must create exactly one timestamped run directory'
  $run = $runs[0]
  Assert-True ($run.Name -match '^\d{8}-\d{6}-') 'run directory must use a unique timestamp prefix'

  foreach ($file in @('install.txt', 'enable.txt', 'disable.txt', 'uninstall.txt', 'screenshots.md', 'result.json')) {
    Assert-True (Test-Path -LiteralPath (Join-Path $run.FullName $file)) "run must contain $file"
  }
  foreach ($file in @('status-installed.json', 'status-enabled.json', 'status-disabled.json', 'status-uninstalled.json')) {
    $path = Join-Path $run.FullName $file
    Assert-True (Test-Path -LiteralPath $path) "run must contain $file"
    $parsed = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ($null -ne $parsed.capabilities) "$file must be a status JSON snapshot"
  }

  $instructions = Get-Content -LiteralPath (Join-Path $run.FullName 'screenshots.md') -Raw -Encoding UTF8
  Assert-True ($instructions -match 'screenshot') 'screenshots.md must explain manual screenshot capture'

  $result = Get-Content -LiteralPath (Join-Path $run.FullName 'result.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ([bool]$result.pass) 'acceptance result must pass'
  Assert-True ($result.checks.Count -ge 5) 'acceptance must record its checks'

  Assert-True (-not (Test-Path -LiteralPath (Join-Path $repo 'evidence'))) 'repository must not contain evidence output'
  $strayLogs = @(Get-ChildItem -LiteralPath $repo -Filter '*.log' -File)
  Assert-True ($strayLogs.Count -eq 0) 'repository must not contain machine logs'

  Write-Host 'PASS: acceptance evidence contract'
}
finally {
  foreach ($path in @($evidenceRoot, $testRoot)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
  }
}
