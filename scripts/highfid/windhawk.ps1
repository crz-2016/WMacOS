[CmdletBinding()]
param(
  [switch]$Install,
  [switch]$Status,
  [string]$TestRoot
)

$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$configPath = Join-Path $root 'windhawk.json'
$source = 'https://windhawk.net/'

if ($Install) {
  if (-not $TestRoot) {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
      Write-Error 'Administrator privileges required for Windhawk installation.'
      exit 1
    }
  }
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{
    Installed = $true
    Mods      = @()
    Source    = $source
    PreserveExisting = $true
  } | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
}

if (-not (Test-Path $configPath)) {
  [pscustomobject]@{ Installed = $false; Mods = @(); Source = $source; PreserveExisting = $true } |
    ConvertTo-Json -Compress -Depth 4
  exit 0
}

Get-Content $configPath -Raw -Encoding UTF8
exit 0
