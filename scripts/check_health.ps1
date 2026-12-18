param(
  [switch]$SkipTests
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Push-Location $repoRoot

try {
  Write-Host '==> [1/4] Repo & Secret Hygiene...' -ForegroundColor Cyan
  $forbiddenPattern = '(^\.env($|\.)|google-services\.json$|GoogleService-Info\.plist$|\.(jks|keystore|p12|pfx|pem|key)$|^housekeepr-.*\.json$|firebase-adminsdk.*\.json$|^(ios|macos|windows|linux)/)'
  $trackedFiles = @(git ls-files)
  $forbidden = @($trackedFiles | Where-Object { $_ -match $forbiddenPattern })
  if ($forbidden.Count -gt 0) {
    Write-Host '[ERROR] Forbidden tracked files detected:' -ForegroundColor Red
    $forbidden | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    exit 1
  }
  Write-Host 'Repo & secret hygiene passed.' -ForegroundColor Green

  Write-Host '==> [2/4] App (l10n, format, analyze, test)...' -ForegroundColor Cyan
  & flutter gen-l10n
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  & git diff --ignore-cr-at-eol --exit-code lib/generated/
  if ($LASTEXITCODE -ne 0) {
    Write-Host '[ERROR] lib/generated/ is out of sync with lib/l10n/. Stage the updated generated files.' -ForegroundColor Red
    exit $LASTEXITCODE
  }

  & dart format --output=none --set-exit-if-changed lib test
  if ($LASTEXITCODE -ne 0) {
    Write-Host '[ERROR] Formatting check failed for root lib/ and test/. Run: dart format lib test' -ForegroundColor Red
    exit $LASTEXITCODE
  }

  & flutter analyze --no-fatal-warnings
  if ($LASTEXITCODE -ne 0) {
    Write-Host '[ERROR] Static analysis failed at repo root.' -ForegroundColor Red
    exit $LASTEXITCODE
  }

  if (-not $SkipTests) {
    & flutter test --suppress-analytics
    if ($LASTEXITCODE -ne 0) {
      Write-Host '[ERROR] Root app unit tests failed.' -ForegroundColor Red
      exit $LASTEXITCODE
    }
  }

  $packages = @(
    @{ Index = '[3/4]'; Name = 'health_keepr'; Path = 'packages/health_keepr' },
    @{ Index = '[4/4]'; Name = 'open_gym'; Path = 'packages/open_gym' }
  )

  foreach ($pkg in $packages) {
    Write-Host "==> $($pkg.Index) Package $($pkg.Name)..." -ForegroundColor Cyan
    Push-Location $pkg.Path
    try {
      & dart format --output=none --set-exit-if-changed lib test
      if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Formatting check failed in $($pkg.Path). Run: dart format $($pkg.Path)/lib $($pkg.Path)/test" -ForegroundColor Red
        exit $LASTEXITCODE
      }

      & flutter analyze --no-fatal-warnings
      if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Static analysis failed in $($pkg.Path)." -ForegroundColor Red
        exit $LASTEXITCODE
      }

      if (-not $SkipTests) {
        & flutter test --suppress-analytics
        if ($LASTEXITCODE -ne 0) {
          Write-Host "[ERROR] Unit tests failed in $($pkg.Path)." -ForegroundColor Red
          exit $LASTEXITCODE
        }
      }
    }
    finally {
      Pop-Location
    }
  }

  Write-Host 'All local Project Health Checks passed!' -ForegroundColor Green
  exit 0
}
finally {
  Pop-Location
}
