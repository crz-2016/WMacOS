$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-Script {
  param([string]$Path, [string]$TestRoot)
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $Path -TestRoot $TestRoot 2>$null | Out-Null
    return $LASTEXITCODE
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent $PSScriptRoot
$install = Join-Path $repo 'scripts/install.ps1'
$root = Join-Path $env:TEMP ('mactheme-visual-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $code = Invoke-Script -Path $install -TestRoot $root
  Assert-True ($code -eq 0) 'install must complete with a full visual layer'

  $assetRoot = Join-Path $root 'assets/core'
  $manifestPath = Join-Path $assetRoot 'manifest.json'
  Assert-True (Test-Path $manifestPath) 'install must deploy the visual asset manifest'

  $manifest = Get-Content -Path $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($manifest.license -match 'original|open-source') 'visual assets must be original or open-source'

  foreach ($category in @('wallpaper', 'icon', 'cursor', 'sound', 'color')) {
    $found = @($manifest.assets | Where-Object { $_.category -eq $category })
    Assert-True ($found.Count -gt 0) "visual layer must include $category assets"
  }

  foreach ($asset in $manifest.assets) {
    Assert-True (Test-Path (Join-Path $assetRoot $asset.path)) "asset must exist: $($asset.path)"
  }

  $iconNames = @($manifest.assets | Where-Object { $_.category -eq 'icon' } | ForEach-Object { $_.name })
  foreach ($required in @('recycle-bin', 'this-pc', 'explorer', 'edge', 'chrome', 'vscode', 'terminal', 'folder', 'file')) {
    Assert-True ($iconNames -contains $required) "core icon set must include $required"
  }

  Write-Host 'PASS: visual layer asset seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
