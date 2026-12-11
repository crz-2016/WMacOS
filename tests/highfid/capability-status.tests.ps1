$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-CapabilityCli {
  param([hashtable]$Parameters)
  $argsList = @()
  foreach ($key in $Parameters.Keys) {
    $value = $Parameters[$key]
    if ($value -is [bool] -and $value) { $argsList += "-$key" }
    elseif ($null -ne $value) { $argsList += @("-$key", [string]$value) }
  }
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $script:Cli @argsList 2>&1 | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:Cli = Join-Path $repo 'scripts/highfid.ps1'
$root = Join-Path $env:TEMP ('mactheme-cap-status-' + [guid]::NewGuid().ToString('N'))

try {
  $result = Invoke-CapabilityCli -Parameters @{ Command = 'status'; TestRoot = $root; SimulateNoAdmin = $true }
  Assert-True ($result.ExitCode -eq 0) "status without admin must exit 0; got: $($result.Output)"
  Assert-True (-not (Test-Path -LiteralPath $root)) 'status must not create the theme root'

  $json = $null
  try {
    $json = $result.Output | ConvertFrom-Json
  }
  catch {
    throw "status must emit JSON; got: $($result.Output)"
  }

  Assert-True ($null -ne $json.capabilities) 'status must expose capabilities'
  $assets = @($json.capabilities | Where-Object { $_.name -eq 'SystemAssets' })
  Assert-True ($assets.Count -eq 1) 'status must include exactly one SystemAssets capability'
  $asset = $assets[0]
  foreach ($field in @('name', 'state', 'reason', 'risk', 'dependencies', 'relatedTools')) {
    Assert-True ($null -ne $asset.PSObject.Properties[$field]) "SystemAssets must expose $field"
  }
  Assert-True ($asset.state -in @('not-installed', 'installed', 'enabled', 'disabled', 'unavailable')) "state must use the contract enum; got: $($asset.state)"
  Assert-True ($asset.state -eq 'not-installed') 'fresh root must report SystemAssets as not-installed'
  Assert-True ([string]::IsNullOrEmpty([string]$asset.reason) -eq $false) 'state must include a reason'
  Assert-True ($null -ne $asset.relatedTools) 'SystemAssets must include related tool status'

  Write-Host 'PASS: capability status CLI seam'
}
finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
