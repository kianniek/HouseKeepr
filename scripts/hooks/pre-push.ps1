Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$branch = (git branch --show-current).Trim()
$targetRef = $env:PRE_PUSH_TARGET_REF
if ($targetRef -ne 'refs/heads/main' -and $branch -ne 'main') {
  Write-Host "==> Skipping pre-push health check (branch '$branch' is not 'main')." -ForegroundColor Yellow
  exit 0
}

Write-Host '==> Running pre-push Project Health Check...' -ForegroundColor Cyan
$checkScript = Join-Path (Join-Path $PSScriptRoot '..') 'check_health.ps1'
& $checkScript
exit $LASTEXITCODE
