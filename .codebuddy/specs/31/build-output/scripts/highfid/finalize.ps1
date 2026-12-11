[CmdletBinding()]
param([switch]$Uninstall, [switch]$Evidence, [string]$TestRoot)

$module = Join-Path $PSScriptRoot '..\..\src\HighFid\Installer.psm1'
Import-Module $module -Force
$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'high-fidelity finalize'
$root = Get-HighFidRoot -TestRoot $TestRoot
New-Item -ItemType Directory -Path $root -Force | Out-Null

if ($Uninstall) {
  $manifest = Join-Path $root 'rollback-manifest.json'
  if (Test-Path $manifest) {
    Invoke-HighFidRollback -TestRoot $TestRoot
  }
  else {
    Remove-HighFidManagedComponents -Root $root
  }
  Add-Content -Path (Join-Path $root 'uninstall.log') -Value "[$(Get-Date -Format o)] Removed MacTheme high-fidelity configuration." -Encoding UTF8
}

if ($Evidence) {
  $evidenceDir = Join-Path $root 'evidence'
  New-Item -ItemType Directory -Path $evidenceDir -Force | Out-Null
  'Manual screenshot review is required; the CLI seam does not capture screenshots.' |
    Set-Content (Join-Path $evidenceDir 'screenshots.txt') -Encoding UTF8
  Get-ChildItem $root -Filter '*.log' -File | ForEach-Object { Get-Content $_.FullName -Raw } |
    Set-Content (Join-Path $evidenceDir 'logs.txt') -Encoding UTF8
  'Rollback consistency evidence: inspect rollback.log, uninstall.log and tool-state.original.json. The CLI seam does not claim unrun test results.' |
    Set-Content (Join-Path $evidenceDir 'rollback-check.txt') -Encoding UTF8
  'Windows 10 26H2 checklist: component CLI seams are machine-verified; visual fidelity and third-party tool effects require manual review.' |
    Set-Content (Join-Path $evidenceDir 'win10-26h2-checklist.txt') -Encoding UTF8
}

[pscustomobject]@{ Finalized = $true; Root = $root } | ConvertTo-Json -Compress -Depth 4
exit 0
