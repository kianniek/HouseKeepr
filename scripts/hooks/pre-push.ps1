Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Host '==> Running pre-push Project Health Check...' -ForegroundColor Cyan
$checkScript = Join-Path (Join-Path $PSScriptRoot '..') 'check_health.ps1'
& $checkScript
exit $LASTEXITCODE
