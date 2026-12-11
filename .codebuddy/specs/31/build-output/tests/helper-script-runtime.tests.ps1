$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent $PSScriptRoot
$zip = Join-Path $repo 'assets/runtime/AutoHotkey_2.0.33.zip'
$script = Join-Path $repo 'src/runtime/MacThemeHelper.ahk'
$runtime = Join-Path $env:TEMP ('mactheme-ahk-runtime-' + [guid]::NewGuid().ToString('N'))
$errorFile = Join-Path $runtime 'stderr.txt'
$exe = Join-Path $runtime 'AutoHotkey64.exe'

try {
  Expand-Archive -Path $zip -DestinationPath $runtime -Force
  Copy-Item -Path $script -Destination (Join-Path $runtime 'MacThemeHelper.ahk') -Force
  '[Features]' | Set-Content -Path (Join-Path $runtime 'features.ini') -Encoding ASCII
  'Dock=1' | Add-Content -Path (Join-Path $runtime 'features.ini') -Encoding ASCII

  $process = Start-Process -FilePath $exe -ArgumentList @('/ErrorStdOut', (Join-Path $runtime 'MacThemeHelper.ahk')) -RedirectStandardError $errorFile -PassThru -WindowStyle Hidden
  Start-Sleep -Milliseconds 1500

  if (-not $process.HasExited) {
    Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
  }

  $errors = ''
  if (Test-Path $errorFile) { $errors = [string](Get-Content -Path $errorFile -Raw) }
  Assert-True ([bool]($errors -notmatch 'Target window not found')) "helper runtime must not fail on WinGetID; errors=$errors"
  Assert-True ([bool]($errors -notmatch 'does not contain a recognized action')) "helper runtime must not contain unsupported actions; errors=$errors"

  Write-Host 'PASS: helper runtime startup seam'
}
finally {
  if (Test-Path $runtime) { Remove-Item -Path $runtime -Recurse -Force }
}
