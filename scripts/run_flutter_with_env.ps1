# Run Flutter with device/mode selection and env defines
# Usage: .\run_flutter_with_env.ps1 [-stepbystep] [-d <device>]

Param(
    [Alias("h", "help", "s")]
    [Switch]$stepbystep,

    [Alias("d")]
    [string]$Device = ""
)

$projectPath = (Get-Location).Path
Push-Location $projectPath

try {
    $devicesJson = flutter devices --machine | Out-String
    $parsedDevices = $devicesJson | ConvertFrom-Json
    if ($parsedDevices -is [System.Array]) {
        $devices = $parsedDevices
    } elseif ($null -ne $parsedDevices) {
        $devices = @($parsedDevices)
    } else {
        $devices = @()
    }

    if (-not $devices -or $devices.Count -eq 0) {
        Write-Error "No Flutter devices detected. Run 'flutter devices' to troubleshoot."
        exit 1
    }

    function Resolve-RequestedDevice([string]$Candidate) {
        if ([string]::IsNullOrWhiteSpace($Candidate)) { return "" }
        $trimmed = $Candidate.Trim()
        if ($trimmed -in @("null", "undefined") -or $trimmed -match '^\$\{.+\}$') {
            return ""
        }
        return $trimmed
    }

    $requestedDevice = Resolve-RequestedDevice $Device
    if (-not $requestedDevice) {
        $requestedDevice = Resolve-RequestedDevice $env:FLUTTER_DEVICE_ID
    }
    if (-not $requestedDevice) {
        $requestedDevice = Resolve-RequestedDevice $env:FLUTTER_DEVICE
    }

    $deviceId = ""
    $mode = "debug"

    if ($requestedDevice) {
        $needle = $requestedDevice
        $matched = $devices | Where-Object {
            $_.id -ieq $needle -or $_.name -ieq $needle
        } | Select-Object -First 1

        if (-not $matched) {
            $matched = $devices | Where-Object {
                $_.id -ilike "*$needle*" -or $_.name -ilike "*$needle*"
            } | Select-Object -First 1
        }

        if (-not $matched) {
            $available = ($devices | ForEach-Object { "$($_.name) ($($_.id))" }) -join ", "
            Write-Error "Device '$needle' not found. Available devices: $available"
            exit 1
        }

        $deviceId = $matched.id
        Write-Host "Using IDE/specified device: $($matched.name) ($deviceId)" -ForegroundColor Green
        Write-Host "Mode: $mode" -ForegroundColor Green
    }
    elseif ($stepbystep) {
        # --- INTERACTIVE MODE ---
        Write-Host "Available Flutter devices:" -ForegroundColor Cyan
        for ($i = 0; $i -lt $devices.Count; $i++) {
            $entry = $devices[$i]
            $index = $i + 1
            Write-Host ("[{0}] {1} ({2}) - {3}" -f $index, $entry.name, $entry.id, $entry.targetPlatform)
        }

        $selection = Read-Host "Select device number"
        if (-not [int]::TryParse($selection, [ref]$null)) {
            Write-Error "Invalid selection. Enter a device number."
            exit 1
        }

        $selectionIndex = [int]$selection - 1
        if ($selectionIndex -lt 0 -or $selectionIndex -ge $devices.Count) {
            Write-Error "Selection out of range."
            exit 1
        }

        $deviceId = $devices[$selectionIndex].id

        $modeInput = Read-Host "Select build mode (debug/release) [debug]"
        $mode = if ([string]::IsNullOrWhiteSpace($modeInput)) { "debug" } else { $modeInput.ToLowerInvariant() }

        if ($mode -ne "debug" -and $mode -ne "release") {
            Write-Error "Invalid mode. Use 'debug' or 'release'."
            exit 1
        }
    }
    else {
        # --- DEFAULT AUTO-RUN MODE ---
        # get available device based on preference (web, then android)
        $platformPreference = @("android", "web")
        $selectedDevice = $null
        foreach ($platform in $platformPreference) {
            $selectedDevice = $devices | Where-Object { $_.isSupported -ne $false -and $_.targetPlatform -like "$platform*" } | Select-Object -First 1
            if ($selectedDevice) {
                break
            }
        }

        Write-Host "No device specified. Auto-selecting based on platform preference: $($platformPreference -join ', ')." -ForegroundColor Yellow

        if (-not $selectedDevice) {
            $selectedDevice = $devices[0]
        }
        $deviceId = $selectedDevice.id
        Write-Host "Auto-selecting device: $($selectedDevice.name) ($($deviceId))" -ForegroundColor Green
        Write-Host "Mode: debug" -ForegroundColor Green
    }

    # Define the string
    $string = "Happy coding!"

    # Define an array of rainbow colors supported by Write-Host
    $rainbow = @("Red", "DarkMagenta", "Yellow", "Green", "Blue", "Cyan")

    # Initialize a counter to cycle through the colors
    $colorIndex = 0

    # Loop through each character in the string
    foreach ($char in $string.ToCharArray()) {
        # Print the character with the current color, keeping it on the same line
        Write-Host $char -ForegroundColor $rainbow[$colorIndex] -NoNewline
        
        # Move to the next color, looping back to 0 if we reach the end of the array
        $colorIndex = ($colorIndex + 1) % $rainbow.Count
    }

    # Print a final newline so the prompt resets correctly
    Write-Host ""

    Write-Host "Selected device: $deviceId" -ForegroundColor Green
    # Write-host "Cleaning Flutter build..." -ForegroundColor Yellow
    # flutter clean
    Write-Host "Ensuring .env file exists..." -ForegroundColor Yellow
    if (-not (Test-Path -Path ".env")) {
        Write-Error "No .env file found in project root. Create a .env file with your environment variables."
        exit 1
    } else {
        Write-Host ".env file found." -ForegroundColor Green
    }
    # Write-Host "Running flutter pub get..." -ForegroundColor Yellow
    # flutter pub get
    if ([string]::IsNullOrWhiteSpace($deviceId)) {
        Write-Error "Failed to resolve a Flutter device ID."
        exit 1
    }
    Write-Host "Running: flutter run -d $deviceId --$mode --dart-define-from-file=.env" -ForegroundColor Yellow
    flutter run -d $deviceId --$mode --dart-define-from-file=.env --android-skip-build-dependency-validation
}
finally {
    Pop-Location
}