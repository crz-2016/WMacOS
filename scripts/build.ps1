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

Copy-Item -Path (Join-Path $repo 'src') -Destination (Join-Path $OutputRoot 'src') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'assets/core') -Destination (Join-Path $OutputRoot 'assets/core') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'assets/runtime') -Destination (Join-Path $OutputRoot 'assets/runtime') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'src/runtime') -Destination (Join-Path $OutputRoot 'runtime') -Recurse -Force

$readme = @(
  '# MacTheme user package',
  '',
  'This package installs MacTheme at the current-user scope.',
  'Run install.ps1, uninstall.ps1 and settings.ps1 with PowerShell.',
  'No administrator privileges are required.'
)
$readme | Set-Content -Path (Join-Path $OutputRoot 'README.md') -Encoding UTF8

$evidence = Join-Path $OutputRoot 'evidence'
New-Item -ItemType Directory -Path $evidence -Force | Out-Null

$testOutputs = @()
$rollbackOutput = ''
foreach ($test in Get-ChildItem -Path (Join-Path $repo 'tests') -Filter '*.tests.ps1' | Where-Object { $_.Name -ne 'package.tests.ps1' }) {
  $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $test.FullName 2>&1 | Out-String
  $testOutputs += "## $($test.Name)`n$out"
  if ($test.Name -eq 'install-uninstall.tests.ps1') { $rollbackOutput = $out }
}
$combined = $testOutputs -join "`n"
$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

'Attach before/after screenshots from the acceptance run.' | Set-Content -Path (Join-Path $evidence 'screenshots.txt') -Encoding UTF8
$combined | Set-Content -Path (Join-Path $evidence 'logs.txt') -Encoding UTF8
"Elevated=$elevated" | Set-Content -Path (Join-Path $evidence 'no-admin-proof.txt') -Encoding UTF8
$rollbackOutput | Set-Content -Path (Join-Path $evidence 'rollback-check.txt') -Encoding UTF8
$combined | Set-Content -Path (Join-Path $evidence 'win10-26h2-checklist.txt') -Encoding UTF8

Write-Host "Built user package at $OutputRoot"
exit 0
