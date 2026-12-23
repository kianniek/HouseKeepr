param(
    [string]$Version = "",
    [switch]$IncludeBuildNumber
)

$ErrorActionPreference = "Stop"

# Resolve version from pubspec.yaml if not explicitly provided.
if ([string]::IsNullOrWhiteSpace($Version)) {
    $pubspecPath = Join-Path $PSScriptRoot "..\pubspec.yaml"
    $versionLine = Get-Content $pubspecPath | Where-Object { $_ -match '^\s*version:\s*(.+)$' } | Select-Object -First 1
    if (-not $versionLine) {
        throw "Could not find version in pubspec.yaml"
    }
    $rawVersion = ($versionLine -replace '^\s*version:\s*', '').Trim()
    $Version = if ($IncludeBuildNumber) { $rawVersion } else { ($rawVersion -split '\+')[0] }
}

$outputDir = Join-Path $PSScriptRoot "..\screenshots\v$Version"
New-Item -ItemType Directory -Force -Path (Join-Path $outputDir "light") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $outputDir "dark") | Out-Null

Write-Host "Generating Pixel 11 Pro mockups for v$Version into $outputDir ..." -ForegroundColor Cyan

$dartDefines = @("--dart-define=MOCKUP_VERSION=$Version")
if ($IncludeBuildNumber) {
    $dartDefines += "--dart-define=INCLUDE_BUILD_NUMBER=true"
}

& flutter test test/mockups/mockup_generator_test.dart @dartDefines
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$count = (Get-ChildItem -Path $outputDir -Filter "*.png" -Recurse).Count
Write-Host "Done! Generated $count screenshots in $outputDir" -ForegroundColor Green
