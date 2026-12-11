$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent $PSScriptRoot
$zip = Join-Path $repo 'assets/runtime/AutoHotkey_2.0.33.zip'
$script = Join-Path $repo 'src/runtime/MacThemeHelper.ahk'
$runtime = Join-Path $env:TEMP ('mactheme-ahk-syntax-' + [guid]::NewGuid().ToString('N'))
$exe = Join-Path $runtime 'AutoHotkey64.exe'

try {
  Expand-Archive -Path $zip -DestinationPath $runtime -Force
  Assert-True (Test-Path $exe) 'portable AutoHotkey64.exe must be present'

  $output = & $exe /ErrorStdOut $script 2>&1 | Out-String
  $exit = $LASTEXITCODE

  Assert-True ($exit -eq 0) "AutoHotkey v2 must parse helper script without errors; exit=$exit output=$output"
  Assert-True ($output -notmatch 'does not contain a recognized action') 'helper script must not contain unrecognized actions'

  Write-Host 'PASS: helper script syntax seam'
}
finally {
  if (Test-Path $runtime) { Remove-Item -Path $runtime -Recurse -Force }
}
