$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent $PSScriptRoot
$build = Join-Path $repo 'scripts/build.ps1'
$package = Join-Path $env:TEMP ('mactheme-package-runtime-' + [guid]::NewGuid().ToString('N'))
$testRoot = Join-Path $env:TEMP ('mactheme-package-install-' + [guid]::NewGuid().ToString('N'))

try {
  & $build -OutputRoot $package | Out-Null
  Assert-True ($LASTEXITCODE -eq 0) 'build must exit 0'

  $output = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $package 'install.ps1') -TestRoot $testRoot 2>&1 | Out-String
  Assert-True ($LASTEXITCODE -eq 0) "packaged install.ps1 must load module and exit 0; got: $output"
  Assert-True (Test-Path (Join-Path $testRoot 'rollback-manifest.json')) 'packaged install must create rollback manifest'

  Write-Host 'PASS: packaged install runtime seam'
}
finally {
  if (Test-Path $package) { Remove-Item -Path $package -Recurse -Force }
  if (Test-Path $testRoot) { Remove-Item -Path $testRoot -Recurse -Force }
}
