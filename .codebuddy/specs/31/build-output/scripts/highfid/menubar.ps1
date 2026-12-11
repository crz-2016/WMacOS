[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

$root = Get-HighFidRoot -TestRoot $TestRoot
$config = Join-Path $root 'menubar.json'
$skin = Join-Path $root 'skins/MacTheme/MenuBar.ini'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'menu bar configuration'
  $display = Get-HighFidDisplayMetrics
  $fontSize = [int][math]::Max(11, 12 * $display.ScaleX)
  New-Item -ItemType Directory -Path (Split-Path $skin) -Force | Out-Null
  @('[Rainmeter]','Update=1000','[Metadata]','Name=MacTheme MenuBar','[MenuBar]','Meter=String','Text=MacTheme','FontColor=30,30,30,220',"FontSize=$fontSize") | Set-Content $skin -Encoding UTF8
  [pscustomobject]@{ Enabled=$true; Skin='skins/MacTheme/MenuBar.ini'; Position='top'; Layout=$display; Mode='high-fidelity' } | ConvertTo-Json -Depth 5 | Set-Content $config -Encoding UTF8
}
if (-not $Install -or $Status) {
  if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Skin='skins/MacTheme/MenuBar.ini'; Position='top' } | ConvertTo-Json -Compress -Depth 4; exit 0 }
  Get-Content $config -Raw -Encoding UTF8
}
exit 0
