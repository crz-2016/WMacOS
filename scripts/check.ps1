[CmdletBinding()]
param(
  [string]$TestsPath,
  [string]$Filter = '*.tests.ps1'
)

$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent $PSScriptRoot
if (-not $TestsPath) { $TestsPath = Join-Path $repo 'tests' }

$trackedIgnored = @(
  git -C $repo ls-files -ci --exclude-standard 2>$null |
    Where-Object { $_ -notmatch '^(\.agents/|\.tmp-)' }
)
if ($trackedIgnored.Count -gt 0) {
  Write-Output 'FAIL ignored files are tracked:'
  $trackedIgnored | ForEach-Object { Write-Output "     $_" }
  Write-Output 'Checks: 0 passed, 1 failed'
  exit 1
}
Write-Output 'PASS ignored-file guard'

$tests = @(
  Get-ChildItem -LiteralPath $TestsPath -Filter $Filter -Recurse |
    Where-Object { $_.Name -ne 'package.tests.ps1' } |
    Sort-Object FullName
)

if ($tests.Count -eq 0) {
  Write-Error "No CLI tests found under $TestsPath"
  exit 1
}

$failures = @()

foreach ($test in $tests) {
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $test.FullName 2>&1 | Out-String
    $exitCode = $LASTEXITCODE
  }
  finally {
    $ErrorActionPreference = $previous
  }

  $relative = $test.FullName.Substring($repo.Length + 1)
  if ($exitCode -eq 0) {
    Write-Output "PASS $relative"
    continue
  }

  Write-Output "FAIL $relative (exit $exitCode)"
  $diagnostic = @(
    $output -split "`r?`n" |
      Where-Object { $_ -match 'ASSERT FAILED|Exception|Error' } |
      Select-Object -First 2
  ) -join ' | '
  if ($diagnostic) { Write-Output "     $diagnostic" }
  $failures += $relative
}

Write-Output ("Checks: {0} passed, {1} failed" -f ($tests.Count - $failures.Count), $failures.Count)

if ($failures.Count -gt 0) { exit 1 }
exit 0
