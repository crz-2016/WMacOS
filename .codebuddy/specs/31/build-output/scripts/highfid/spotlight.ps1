[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

$root = Get-HighFidRoot -TestRoot $TestRoot
$config = Join-Path $root 'spotlight.json'
$skin = Join-Path $root 'skins/MacTheme/Spotlight.ini'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'Spotlight configuration'
  $display = Get-HighFidDisplayMetrics
  $fontSize = [int][math]::Max(14, 16 * $display.ScaleX)
  New-Item -ItemType Directory -Path (Split-Path $skin) -Force | Out-Null
  @('[Rainmeter]','Update=1000','[Metadata]','Name=MacTheme Spotlight','[Spotlight]','Meter=String','Text=Search',"FontSize=$fontSize") | Set-Content $skin -Encoding UTF8
  [pscustomobject]@{ Enabled=$true; Skin='skins/MacTheme/Spotlight.ini'; Hotkey='Ctrl+Alt+Space'; Layout=$display; Mode='high-fidelity' } | ConvertTo-Json -Depth 5 | Set-Content $config -Encoding UTF8
}
if (-not $Install -or $Status) {
  if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Skin='skins/MacTheme/Spotlight.ini'; Hotkey='Ctrl+Alt+Space' } | ConvertTo-Json -Compress -Depth 4; exit 0 }
  Get-Content $config -Raw -Encoding UTF8
}
exit 0
