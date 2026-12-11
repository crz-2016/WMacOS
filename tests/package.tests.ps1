$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent $PSScriptRoot
$build = Join-Path $repo 'scripts/build.ps1'
$output = Join-Path $env:TEMP ('mactheme-package-' + [guid]::NewGuid().ToString('N'))

try {
  if (Test-Path $output) { Remove-Item -Path $output -Recurse -Force }
  & $build -OutputRoot $output | Out-Null
  Assert-True ($LASTEXITCODE -eq 0) 'build must exit 0'

  foreach ($file in @('install.ps1', 'uninstall.ps1', 'settings.ps1', 'README.md')) {
    Assert-True (Test-Path (Join-Path $output $file)) "package must contain $file"
  }
  Assert-True (Test-Path (Join-Path $output 'assets/core/manifest.json')) 'package must contain visual asset manifest'
  Assert-True (Test-Path (Join-Path $output 'runtime/MacThemeHelper.ahk')) 'package must contain helper runtime'
  Assert-True (Test-Path (Join-Path $output 'scripts/highfid/install.ps1')) 'package must contain high-fidelity install command'
  Assert-True (Test-Path (Join-Path $output 'scripts/highfid/repair.ps1')) 'package must contain high-fidelity repair command'
  Assert-True (Test-Path (Join-Path $output 'src/HighFid/Installer.psm1')) 'package must contain high-fidelity module'
  Assert-True (Test-Path (Join-Path $output 'tests/highfid/review-fixes.tests.ps1')) 'package must contain high-fidelity tests'
  $readmeText = Get-Content (Join-Path $output 'README.md') -Raw -Encoding UTF8
  Assert-True ($readmeText -match 'Administrator privileges are required for high-fidelity commands') 'README must disclose admin requirement'
  Assert-True ($readmeText -notmatch 'No administrator privileges are required') 'README must not claim all commands are admin-free'

  $evidence = Join-Path $output 'evidence'
  foreach ($file in @('screenshots.txt', 'logs.txt', 'no-admin-proof.txt', 'rollback-check.txt', 'win10-26h2-checklist.txt')) {
    Assert-True (Test-Path (Join-Path $evidence $file)) "evidence bundle must contain $file"
  }

  $exes = @(Get-ChildItem -Path $output -Recurse -Filter '*.exe' -File)
  Assert-True ($exes.Count -eq 0) 'first package must not contain an exe installer'

  $repeat = Join-Path $env:TEMP ('mactheme-package-repeat-' + [guid]::NewGuid().ToString('N'))
  & $build -OutputRoot $repeat | Out-Null
  Assert-True ($LASTEXITCODE -eq 0) 'build must be repeatable'
  Assert-True (Test-Path (Join-Path $repeat 'install.ps1')) 'repeat build must produce install command'
  Remove-Item -Path $repeat -Recurse -Force

  Write-Host 'PASS: distributable package seam'
}
finally {
  if (Test-Path $output) { Remove-Item -Path $output -Recurse -Force }
}
