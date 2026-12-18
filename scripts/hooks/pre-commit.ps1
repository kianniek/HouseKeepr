Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Host '==> Running pre-commit checks...' -ForegroundColor Cyan

$branch = (git branch --show-current).Trim()
if ($branch -in @('main', 'testing')) {
  Write-Host "[ERROR] Direct commits to '$branch' are prohibited. Use a topic branch and open a pull request." -ForegroundColor Red
  exit 1
}

$stagedAll = @(git diff --cached --name-only --diff-filter=ACMR)
if ($stagedAll.Count -eq 0) {
  Write-Host 'No staged files found. Skipping pre-commit checks.' -ForegroundColor Yellow
  exit 0
}

$forbiddenPattern = '(^\.env($|\.)|google-services\.json$|GoogleService-Info\.plist$|\.(jks|keystore|p12|pfx|pem|key)$|^housekeepr-.*\.json$|firebase-adminsdk.*\.json$|^(ios|macos|windows|linux)/)'
$forbidden = @($stagedAll | Where-Object { $_ -match $forbiddenPattern })
if ($forbidden.Count -gt 0) {
  Write-Host '[ERROR] Forbidden staged files detected:' -ForegroundColor Red
  $forbidden | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
  exit 1
}

$l10nChanged = @($stagedAll | Where-Object { $_ -match '^lib/l10n/.*\.arb$|^l10n\.yaml$' })
if ($l10nChanged.Count -gt 0) {
  Write-Host '-> Checking localization generation (flutter gen-l10n)...' -ForegroundColor Cyan
  & flutter gen-l10n
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  & git diff --ignore-cr-at-eol --exit-code lib/generated/
  if ($LASTEXITCODE -ne 0) {
    Write-Host '[ERROR] lib/generated/ updated by flutter gen-l10n. Stage lib/generated/ before committing.' -ForegroundColor Red
    exit $LASTEXITCODE
  }
}

$stagedDart = @($stagedAll | Where-Object { $_ -like '*.dart' })
if ($stagedDart.Count -eq 0) {
  Write-Host 'No staged Dart files found. Pre-commit checks passed.' -ForegroundColor Green
  exit 0
}

Write-Host '-> Formatting staged Dart files...' -ForegroundColor Cyan
& dart format @stagedDart
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

foreach ($file in $stagedDart) {
  git add -- $file
  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }
}

$touchRoot = @($stagedDart | Where-Object { $_ -match '^(lib|test)/' }).Count -gt 0
$touchHealthKeepr = @($stagedDart | Where-Object { $_ -match '^packages/health_keepr/' }).Count -gt 0
$touchOpenGym = @($stagedDart | Where-Object { $_ -match '^packages/open_gym/' }).Count -gt 0

if ($touchRoot) {
  Write-Host '-> Running Flutter analyze (root app)...' -ForegroundColor Cyan
  & flutter analyze --no-fatal-warnings
  if ($LASTEXITCODE -ne 0) {
    Write-Host '[ERROR] Flutter analyze found issues at root.' -ForegroundColor Red
    exit $LASTEXITCODE
  }
}

if ($touchHealthKeepr) {
  Write-Host '-> Running Flutter analyze (packages/health_keepr)...' -ForegroundColor Cyan
  Push-Location 'packages/health_keepr'
  try {
    & flutter analyze --no-fatal-warnings
    if ($LASTEXITCODE -ne 0) {
      Write-Host '[ERROR] Flutter analyze found issues in packages/health_keepr.' -ForegroundColor Red
      exit $LASTEXITCODE
    }
  }
  finally {
    Pop-Location
  }
}

if ($touchOpenGym) {
  Write-Host '-> Running Flutter analyze (packages/open_gym)...' -ForegroundColor Cyan
  Push-Location 'packages/open_gym'
  try {
    & flutter analyze --no-fatal-warnings
    if ($LASTEXITCODE -ne 0) {
      Write-Host '[ERROR] Flutter analyze found issues in packages/open_gym.' -ForegroundColor Red
      exit $LASTEXITCODE
    }
  }
  finally {
    Pop-Location
  }
}

Write-Host 'All pre-commit checks passed.' -ForegroundColor Green
exit 0
