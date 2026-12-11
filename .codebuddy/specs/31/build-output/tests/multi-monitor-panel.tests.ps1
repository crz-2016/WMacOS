$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-Script {
  param([string]$Path, [string]$TestRoot, [hashtable]$Parameters)
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & $Path -TestRoot $TestRoot @Parameters 2>$null | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent $PSScriptRoot
$install = Join-Path $repo 'scripts/install.ps1'
$settings = Join-Path $repo 'scripts/settings.ps1'
$root = Join-Path $env:TEMP ('mactheme-monitor-panel-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $code = Invoke-Script -Path $install -TestRoot $root -Parameters @{}
  Assert-True ($code.ExitCode -eq 0) 'install must complete with multi-monitor layout and panel'

  $layout = Get-Content -Path (Join-Path $root 'layout.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($layout.monitors.Count -ge 1) 'layout must record at least one monitor'
  foreach ($monitor in $layout.monitors) {
    Assert-True ($monitor.width -gt 0) 'each monitor must have positive width'
    Assert-True ($monitor.height -gt 0) 'each monitor must have positive height'
  }

  $panel = Invoke-Script -Path $settings -TestRoot $root -Parameters @{ PanelStatus = $true }
  Assert-True ($panel.ExitCode -eq 0) 'panel status must exit 0'
  Assert-True ($panel.Output -match '"PanelLanguage"\s*:\s*"zh-CN"') 'settings panel must be Chinese'

  $panelPath = Join-Path $root 'settings-panel.txt'
  Assert-True (Test-Path $panelPath) 'settings panel content must be deployed'

  Write-Host 'PASS: multi-monitor and panel seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
