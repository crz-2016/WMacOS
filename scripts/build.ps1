[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$OutputRoot
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot

New-Item -ItemType Directory -Path $OutputRoot -Force | Out-Null

foreach ($script in @('install.ps1', 'uninstall.ps1', 'settings.ps1', 'start.ps1')) {
  Copy-Item -Path (Join-Path $repo "scripts/$script") -Destination (Join-Path $OutputRoot $script) -Force
}

New-Item -ItemType Directory -Path (Join-Path $OutputRoot 'scripts/highfid') -Force | Out-Null
Copy-Item -Path (Join-Path $repo 'scripts/highfid/*') -Destination (Join-Path $OutputRoot 'scripts/highfid') -Recurse -Force

Copy-Item -Path (Join-Path $repo 'src') -Destination (Join-Path $OutputRoot 'src') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'tests') -Destination (Join-Path $OutputRoot 'tests') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'assets/core') -Destination (Join-Path $OutputRoot 'assets/core') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'assets/runtime') -Destination (Join-Path $OutputRoot 'assets/runtime') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'src/runtime') -Destination (Join-Path $OutputRoot 'runtime') -Recurse -Force

$readme = @(
  '# MacTheme user package',
  '',
  'This package contains MacTheme commands for lightweight and high-fidelity modes.',
  'Run install.ps1, uninstall.ps1 and settings.ps1 with PowerShell.',
  'Lightweight commands run at current-user scope.',
  'High-fidelity commands under scripts/highfid require administrator privileges.'
)
$readme | Set-Content -Path (Join-Path $OutputRoot 'README.md') -Encoding UTF8

$evidence = Join-Path $OutputRoot 'evidence'
New-Item -ItemType Directory -Path $evidence -Force | Out-Null

$testOutputs = @()
$rollbackOutput = ''
$failedTests = @()
foreach ($test in Get-ChildItem -Path (Join-Path $repo 'tests') -Filter '*.tests.ps1' -Recurse | Where-Object { $_.Name -ne 'package.tests.ps1' }) {
  $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $test.FullName 2>&1 | Out-String
  $relative = $test.FullName.Substring($repo.Length + 1)
  $testOutputs += "## $relative`n$out"
  if ($LASTEXITCODE -ne 0) { $failedTests += $relative }
  if ($test.Name -eq 'install-uninstall.tests.ps1') { $rollbackOutput = $out }
}
$combined = $testOutputs -join "`n"
$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

'Manual screenshot review is required; build output does not capture screenshots.' | Set-Content -Path (Join-Path $evidence 'screenshots.txt') -Encoding UTF8
$combined | Set-Content -Path (Join-Path $evidence 'logs.txt') -Encoding UTF8
"Build host elevated: $elevated. High-fidelity commands require elevation at run time." | Set-Content -Path (Join-Path $evidence 'no-admin-proof.txt') -Encoding UTF8
if ($failedTests.Count -gt 0) {
  "CLI seam test failures: $($failedTests -join ', ')" | Set-Content -Path (Join-Path $evidence 'win10-26h2-checklist.txt') -Encoding UTF8
}
else {
  "CLI seam tests passed in source tree; manual visual review is still required." | Set-Content -Path (Join-Path $evidence 'win10-26h2-checklist.txt') -Encoding UTF8
}
$rollbackOutput | Set-Content -Path (Join-Path $evidence 'rollback-check.txt') -Encoding UTF8

Write-Output "Built user package at $OutputRoot"
if ($failedTests.Count -gt 0) {
  Write-Error ("CLI seam test failures: " + ($failedTests -join ', '))
  exit 1
}
exit 0
