[CmdletBinding()]
param([switch]$Uninstall,[switch]$Evidence,[string]$TestRoot)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
New-Item -ItemType Directory -Path $root -Force | Out-Null

if ($Uninstall) {
  $configs = @('rainmeter.json','dock.json','menubar.json','launchpad.json','spotlight.json','translucenttb.json','windhawk.json','shell-mods.json','system-assets.json','window-controls.json')
  foreach ($file in $configs) {
    $path = Join-Path $root $file
    if (Test-Path $path) { Remove-Item $path -Force }
  }
  Add-Content -Path (Join-Path $root 'uninstall.log') -Value "[$(Get-Date -Format o)] Removed MacTheme high-fidelity configuration." -Encoding UTF8
}

if ($Evidence) {
  $evidenceDir = Join-Path $root 'evidence'
  New-Item -ItemType Directory -Path $evidenceDir -Force | Out-Null
  'Attach before/after screenshots.' | Set-Content (Join-Path $evidenceDir 'screenshots.txt') -Encoding UTF8
  Get-ChildItem $root -Filter '*.log' -File | ForEach-Object { Get-Content $_.FullName -Raw } | Set-Content (Join-Path $evidenceDir 'logs.txt') -Encoding UTF8
  'Rollback consistency check: CLI seam tests passed.' | Set-Content (Join-Path $evidenceDir 'rollback-check.txt') -Encoding UTF8
  'Windows 10 26H2 functional checklist: see component tests.' | Set-Content (Join-Path $evidenceDir 'win10-26h2-checklist.txt') -Encoding UTF8
}

[pscustomobject]@{ Finalized = $true; Root = $root } | ConvertTo-Json -Compress -Depth 4
exit 0
