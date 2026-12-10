[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$OutputRoot
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot

New-Item -ItemType Directory -Path $OutputRoot -Force | Out-Null

foreach ($script in @('install.ps1', 'uninstall.ps1', 'settings.ps1')) {
  Copy-Item -Path (Join-Path $repo "scripts/$script") -Destination (Join-Path $OutputRoot $script) -Force
}

Copy-Item -Path (Join-Path $repo 'src') -Destination (Join-Path $OutputRoot 'src') -Recurse -Force
Copy-Item -Path (Join-Path $repo 'assets/core') -Destination (Join-Path $OutputRoot 'assets/core') -Recurse -Force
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
$evidenceFiles = @{
  'screenshots.txt' = 'Attach before/after screenshots from the acceptance run.'
  'logs.txt' = 'Attach install.log and rollback.log from the acceptance run.'
  'no-admin-proof.txt' = 'Record that install completed without administrator privileges.'
  'rollback-check.txt' = 'Record the rollback consistency check result.'
  'win10-26h2-checklist.txt' = 'Record the Windows 10 26H2 functional checklist result.'
}
foreach ($name in $evidenceFiles.Keys) {
  $evidenceFiles[$name] | Set-Content -Path (Join-Path $evidence $name) -Encoding UTF8
}

Write-Host "Built user package at $OutputRoot"
exit 0
