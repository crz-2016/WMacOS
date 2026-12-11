[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('install', 'status', 'enable', 'disable', 'uninstall')]
  [string]$Command,
  [string]$Component,
  [string]$TestRoot,
  [switch]$ConfirmHighRisk,
  [switch]$SimulateNoAdmin
)

$ErrorActionPreference = 'Stop'

$module = Join-Path $PSScriptRoot '..\src\HighFid\Capability.psm1'
Import-Module $module -Force

try {
  switch ($Command) {
    'status' {
      Get-HighFidCapabilityStatus -TestRoot $TestRoot | ConvertTo-Json -Compress -Depth 8
      exit 0
    }
    default {
      throw "Command is not implemented yet: $Command"
    }
  }
}
catch {
  Write-Error ("High-fidelity CLI failed: " + $_.Exception.Message)
  exit 1
}
