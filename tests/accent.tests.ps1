$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'src/MacTheme/Installer.psm1') -Force

$accent = Get-MacThemeAccentSettings
Assert-True ($accent.ColorPrevalence -eq 0) 'ColorPrevalence must be 0'
Assert-True ($accent.AccentColor -eq 0xFFFF7A00) 'AccentColor must be macOS blue in ABGR'
Assert-True ($accent.ColorizationColor -eq 0xC4E7E5E3) 'ColorizationColor must be neutral macOS gray'

Write-Host 'PASS: accent settings seam'
