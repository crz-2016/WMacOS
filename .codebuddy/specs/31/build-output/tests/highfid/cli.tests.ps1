$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-Script {
  param([string]$Path, [hashtable]$Parameters)
  $argsList = @()
  foreach ($key in $Parameters.Keys) {
    $value = $Parameters[$key]
    if ($value -is [bool] -and $value) { $argsList += "-$key" }
    elseif ($null -ne $value) { $argsList += @("-$key", [string]$value) }
  }
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $Path @argsList 2>&1 | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$install = Join-Path $repo 'scripts/highfid/install.ps1'
$uninstall = Join-Path $repo 'scripts/highfid/uninstall.ps1'
$status = Join-Path $repo 'scripts/highfid/status.ps1'
$root = Join-Path $env:TEMP ('mactheme-highfid-' + [guid]::NewGuid().ToString('N'))
$noAdminRoot = Join-Path $env:TEMP ('mactheme-highfid-no-admin-' + [guid]::NewGuid().ToString('N'))

try {
  $noAdmin = Invoke-Script -Path $install -Parameters @{ TestRoot = $noAdminRoot; SimulateNoAdmin = $true }
  Assert-True ($noAdmin.ExitCode -eq 1) 'simulated no-admin install must exit 1'
  Assert-True ($noAdmin.Output -match 'Administrator') 'simulated no-admin install must explain why'
  Assert-True (-not (Test-Path (Join-Path $noAdminRoot 'rollback-manifest.json'))) 'simulated no-admin install must not write state'

  $installed = Invoke-Script -Path $install -Parameters @{ TestRoot = $root }
  Assert-True ($installed.ExitCode -eq 0) "TestRoot install must exit 0; got: $installed"

  $manifestPath = Join-Path $root 'rollback-manifest.json'
  $snapshotPath = Join-Path $root 'personalization.original.json'
  $currentPath = Join-Path $root 'personalization.current.json'
  Assert-True (Test-Path $manifestPath) 'install must create rollback manifest'
  Assert-True (Test-Path $snapshotPath) 'install must create personalization snapshot'
  Assert-True (Test-Path $currentPath) 'install must record applied personalization'

  $manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($manifest.files.Count -ge 1) 'manifest must record created files'

  $wallpaper = Join-Path $root 'wallpaper-highfid.bmp'
  Assert-True (Test-Path $wallpaper) 'install must create a high-fidelity wallpaper'

  $statusResult = Invoke-Script -Path $status -Parameters @{ TestRoot = $root }
  Assert-True ($statusResult.ExitCode -eq 0) 'status must exit 0'
  Assert-True ($statusResult.Output -match '"Installed"\s*:\s*true') 'status must report installed'

  $restored = Invoke-Script -Path $uninstall -Parameters @{ TestRoot = $root }
  Assert-True ($restored.ExitCode -eq 0) 'uninstall must exit 0'
  $current = Get-Content $currentPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($current.ThemeApplied -eq $false) 'uninstall must restore ThemeApplied=false'

  Write-Host 'PASS: high-fidelity CLI seam'
}
finally {
  foreach ($path in @($root, $noAdminRoot)) {
    if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force }
  }
}
