# Build, install, and launch the Wear OS watch app (:wear) on an Android emulator/device.
# Usage:
#   .\scripts\run_wear_emulator.ps1
#   .\scripts\run_wear_emulator.ps1 -Device emulator-5554
#   .\scripts\run_wear_emulator.ps1 -BuildType release
#   .\scripts\run_wear_emulator.ps1 -BuildOnly
#   .\scripts\run_wear_emulator.ps1 -NoLaunch

Param(
    [Alias("d")]
    [string]$Device = "",

    [Alias("b")]
    [ValidateSet("debug", "release")]
    [string]$BuildType = "debug",

    [Switch]$BuildOnly,

    [Switch]$NoLaunch
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$androidDir = Join-Path $repoRoot "android"
$gradlew = Join-Path $androidDir "gradlew.bat"

$applicationId = "com.kianhamidi.housekeepr"
$mainActivity = "com.kianhamidi.housekeepr.wear.presentation.MainActivity"

function Resolve-AdbPath {
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @()
    if ($env:ANDROID_HOME) {
        $candidates += (Join-Path $env:ANDROID_HOME "platform-tools\adb.exe")
    }
    if ($env:ANDROID_SDK_ROOT) {
        $candidates += (Join-Path $env:ANDROID_SDK_ROOT "platform-tools\adb.exe")
    }

    $localProps = Join-Path $androidDir "local.properties"
    if (Test-Path $localProps) {
        $sdkLine = Get-Content $localProps | Where-Object { $_ -match '^sdk\.dir=' } | Select-Object -First 1
        if ($sdkLine) {
            $sdkDir = ($sdkLine -replace '^sdk\.dir=', '').Trim() -replace '\\\\', '\' -replace '\\:', ':'
            $candidates += (Join-Path $sdkDir "platform-tools\adb.exe")
        }
    }

    if ($env:LOCALAPPDATA) {
        $candidates += (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe")
    }

    foreach ($candidate in $candidates) {
        if (Test-Path $candidate) { return $candidate }
    }

    return $null
}

function Get-OnlineAdbDevices([string]$AdbPath) {
    $lines = & $AdbPath devices -l
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to run 'adb devices -l'."
    }

    $devices = @()
    foreach ($line in $lines) {
        if ($line -match '^(\S+)\s+device(\s+.*)?$') {
            $devices += $matches[1]
        }
    }
    return $devices
}

function Resolve-TargetDevice([string]$AdbPath, [string]$Requested) {
    $online = Get-OnlineAdbDevices -AdbPath $AdbPath
    if (-not $online -or $online.Count -eq 0) {
        throw "No online Android devices/emulators found. Start your Wear OS emulator in Android Studio first."
    }

    if (-not [string]::IsNullOrWhiteSpace($Requested)) {
        $trimmed = $Requested.Trim()
        if ($online -contains $trimmed) {
            return $trimmed
        }
        $available = $online -join ", "
        throw "Device '$trimmed' is not online. Available devices: $available"
    }

    # Prefer a device reporting 'watch' in ro.build.characteristics.
    foreach ($serial in $online) {
        $characteristics = (& $AdbPath -s $serial shell getprop ro.build.characteristics 2>$null | Out-String).Trim()
        if ($characteristics -match 'watch') {
            return $serial
        }
    }

    # Fallback to emulator-5554 if online.
    if ($online -contains "emulator-5554") {
        return "emulator-5554"
    }

    $available = $online -join ", "
    throw "No Wear OS device detected. Available devices: $available. Pass -Device <serial> to specify one explicitly."
}

if (-not (Test-Path $gradlew)) {
    Write-Error "Could not find Gradle wrapper at $gradlew"
    exit 1
}

$targetSerial = $null
$adbPath = $null

if (-not $BuildOnly) {
    $adbPath = Resolve-AdbPath
    if (-not $adbPath) {
        Write-Error "Could not locate adb.exe. Ensure Android SDK platform-tools is installed or ANDROID_HOME is set."
        exit 1
    }

    $targetSerial = Resolve-TargetDevice -AdbPath $adbPath -Requested $Device
    Write-Host "Target Wear OS device: $targetSerial" -ForegroundColor Green
}

$variantCap = $BuildType.Substring(0, 1).ToUpperInvariant() + $BuildType.Substring(1)
$gradleTask = ":wear:assemble$variantCap"
$apkCandidates = @(
    # android/build.gradle.kts redirects subproject build dirs to <repoRoot>/build/<projectName>
    (Join-Path $repoRoot "build\wear\outputs\apk\$BuildType\wear-$BuildType.apk"),
    (Join-Path $androidDir "wear\build\outputs\apk\$BuildType\wear-$BuildType.apk")
)

Push-Location $androidDir
try {
    Write-Host "Building watch app ($gradleTask)..." -ForegroundColor Cyan
    & $gradlew $gradleTask
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Gradle build failed for $gradleTask."
        exit $LASTEXITCODE
    }
}
finally {
    Pop-Location
}

$apkPath = $apkCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $apkPath) {
    $checked = $apkCandidates -join ", "
    Write-Error "Build succeeded, but APK was not found. Checked: $checked"
    exit 1
}

Write-Host "Built APK: $apkPath" -ForegroundColor Green

if ($BuildOnly) {
    exit 0
}

Write-Host "Installing APK onto $targetSerial..." -ForegroundColor Cyan
& $adbPath -s $targetSerial install -r $apkPath
if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to install $apkPath on $targetSerial."
    exit $LASTEXITCODE
}

if ($NoLaunch) {
    Write-Host "Install complete (skipped launch due to -NoLaunch)." -ForegroundColor Green
    exit 0
}

$component = "$applicationId/$mainActivity"
Write-Host "Launching $component on $targetSerial..." -ForegroundColor Cyan
& $adbPath -s $targetSerial shell am start -n $component
if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to launch $component on $targetSerial."
    exit $LASTEXITCODE
}

Write-Host "Watch app is running on $targetSerial." -ForegroundColor Green
