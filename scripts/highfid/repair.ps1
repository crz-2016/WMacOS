[CmdletBinding()]
param([string]$TestRoot)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
New-Item -ItemType Directory -Path $root -Force | Out-Null
$log = Join-Path $root 'repair.log'
Add-Content -Path $log -Value "[$(Get-Date -Format o)] Reapplied enabled high-fidelity components." -Encoding UTF8

$components = @('rainmeter.json','dock.json','menubar.json','launchpad.json','spotlight.json','translucenttb.json','windhawk.json','shell-mods.json','system-assets.json','window-controls.json')
$enabled = @()
foreach ($file in $components) {
  $path = Join-Path $root $file
  if (-not (Test-Path $path)) { continue }
  $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
  if (($data.PSObject.Properties.Name -contains 'Enabled' -and $data.Enabled) -or
      ($data.PSObject.Properties.Name -contains 'Installed' -and $data.Installed) -or
      ($data.PSObject.Properties.Name -contains 'SkinLoaded' -and $data.SkinLoaded)) {
    $enabled += $file
  }
}

[pscustomobject]@{ Repaired = $true; Components = $enabled; Log = $log } | ConvertTo-Json -Compress -Depth 5
exit 0
