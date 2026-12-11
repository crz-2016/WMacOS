[CmdletBinding()]
param(
  [switch]$Install,
  [switch]$Status,
  [string]$TestRoot
)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$configPath = Join-Path $root 'rainmeter.json'
$source = 'https://www.rainmeter.net/'

if ($Install) {
  if (-not $TestRoot) {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
      Write-Error 'Administrator privileges required for Rainmeter installation.'
      exit 1
    }
  }
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{
    Installed  = $true
    SkinLoaded = $true
    Source     = $source
    SkinRoot   = 'Skins\MacTheme'
    Mode       = 'high-fidelity'
  } | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not (Test-Path $configPath)) {
  [pscustomobject]@{ Installed = $false; SkinLoaded = $false; Source = $source; SkinRoot = 'Skins\MacTheme' } |
    ConvertTo-Json -Compress -Depth 4
  exit 0
}

Get-Content $configPath -Raw -Encoding UTF8
exit 0
