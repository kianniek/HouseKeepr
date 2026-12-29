<#
.SYNOPSIS
    Builds the HouseKeepr Flutter web app and deploys it to a Raspberry Pi over SSH/SCP.

.DESCRIPTION
    Matches the workflow and output style of build_and_deploy_appbundle.ps1:
    1. Resolves Pi connection settings from CLI params, scripts\pi-deploy.json, or .env.
    2. Verifies SSH connectivity before running the web build (unless -SkipPublish).
    3. Builds build\web with --dart-define-from-file=.env (unless -PublishOnly).
    4. Uploads a compressed tarball via scp, extracts it atomically on the Pi, and
       optionally runs a reload command (e.g., nginx/caddy).

.EXAMPLE
    # Build and deploy using scripts\pi-deploy.json or .env values
    .\scripts\build_and_deploy_web_pi.ps1

.EXAMPLE
    # Specify Pi connection details directly
    .\scripts\build_and_deploy_web_pi.ps1 -PiHost "raspberrypi.local" -PiUser "pi" -RemotePath "/var/www/housekeepr"

.EXAMPLE
    # Deploy existing build\web without rebuilding
    .\scripts\build_and_deploy_web_pi.ps1 -PublishOnly

.EXAMPLE
    # Build web bundle only without deploying
    .\scripts\build_and_deploy_web_pi.ps1 -SkipPublish

.EXAMPLE
    # Preview all commands without building or deploying
    .\scripts\build_and_deploy_web_pi.ps1 -DryRun -PiHost "raspberrypi.local" -RemotePath "/var/www/housekeepr"
#>

[CmdletBinding()]
param(
    [string]
    $ProjectPath = (Get-Location).Path,

    [string]
    $BaseHref = '/housekeepr/',

    [ValidateSet('release', 'debug')]
    [string]
    $Mode = 'release',

    [string]
    $EnvFile = '.env',

    [string]
    $ConfigPath = 'scripts\pi-deploy.json',

    [string]
    $PiHost = '',

    [string]
    $PiUser = '',

    [int]
    $PiPort = 0,

    [string]
    $RemotePath = '',

    [string]
    $SshKeyPath = '',

    [string]
    $ReloadCommand = '',

    [switch]
    $UseSudo,

    [switch]
    $SkipPublish,

    [Alias('SkipBuild')]
    [switch]
    $PublishOnly,

    [switch]
    $DryRun
)

$ErrorActionPreference = 'Stop'

# Ensure UTF-8 console output and encoding-safe symbols across PS 5.1 and PS 7+
$ESC = [char]27
$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$SYM_OK   = [string][char]0x2714 # ✔
$SYM_FAIL = [string][char]0x2716 # ✖
$SYM_WARN = [string][char]0x26A0 # ⚠
$SYM_INFO = [string][char]0x2139 # ℹ

function Write-StepStatus {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('info', 'ok', 'warn', 'fail')]
        [string]$State,
        [Parameter(Mandatory = $true)]
        [string]$Message,
        [string]$Detail = ''
    )

    $icon = switch ($State) {
        'ok'   { "${ESC}[32m${SYM_OK}${ESC}[0m" }
        'fail' { "${ESC}[31m${SYM_FAIL}${ESC}[0m" }
        'warn' { "${ESC}[33m${SYM_WARN}${ESC}[0m" }
        default { "${ESC}[36m${SYM_INFO}${ESC}[0m" }
    }

    $suffix = if (-not [string]::IsNullOrWhiteSpace($Detail)) { " ${ESC}[90m($Detail)${ESC}[0m" } else { '' }
    Write-Host " $icon $Message$suffix"
}

function Format-DurationShort {
    param([double]$Seconds)
    if ($Seconds -lt 60) {
        return ('{0:N1}s' -f $Seconds)
    }
    $mins = [math]::Floor($Seconds / 60)
    $secs = [math]::Round($Seconds - ($mins * 60))
    return ('{0}m {1}s' -f $mins, $secs)
}

function Read-DotEnvMap {
    param([Parameter(Mandatory = $true)] [string]$Path)

    $map = @{}
    if (-not (Test-Path $Path)) { return $map }

    foreach ($line in (Get-Content -Path $Path)) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith('#')) { continue }
        $eqIdx = $trimmed.IndexOf('=')
        if ($eqIdx -lt 1) { continue }
        $key = $trimmed.Substring(0, $eqIdx).Trim()
        $val = $trimmed.Substring($eqIdx + 1).Trim()
        if (($val.StartsWith('"') -and $val.EndsWith('"')) -or ($val.StartsWith("'") -and $val.EndsWith("'"))) {
            $val = $val.Substring(1, $val.Length - 2)
        }
        $map[$key] = $val
    }
    return $map
}

function Resolve-DeployConfig {
    param(
        [Parameter(Mandatory = $true)] [string]$RepoRoot,
        [Parameter(Mandatory = $true)] [string]$JsonConfigPath,
        [Parameter(Mandatory = $true)] [hashtable]$DotEnv
    )

    $jsonCfg = @{}
    $resolvedJson = if ([System.IO.Path]::IsPathRooted($JsonConfigPath)) { $JsonConfigPath } else { Join-Path $RepoRoot $JsonConfigPath }
    if (Test-Path $resolvedJson) {
        try {
            $raw = Get-Content -Path $resolvedJson -Raw | ConvertFrom-Json
            foreach ($prop in $raw.PSObject.Properties) {
                $jsonCfg[$prop.Name] = $prop.Value
            }
        } catch {
            throw "Invalid JSON in deploy config: $resolvedJson"
        }
    }

    function Pick-Value {
        param([string]$CliVal, [string]$JsonKey, [string]$EnvKey, [string]$Default = '')
        if (-not [string]::IsNullOrWhiteSpace($CliVal)) { return $CliVal }
        if ($jsonCfg.ContainsKey($JsonKey) -and -not [string]::IsNullOrWhiteSpace([string]$jsonCfg[$JsonKey])) { return [string]$jsonCfg[$JsonKey] }
        if ($DotEnv.ContainsKey($EnvKey) -and -not [string]::IsNullOrWhiteSpace($DotEnv[$EnvKey])) { return $DotEnv[$EnvKey] }
        $procEnv = [Environment]::GetEnvironmentVariable($EnvKey)
        if (-not [string]::IsNullOrWhiteSpace($procEnv)) { return $procEnv }
        return $Default
    }

    $portVal = $PiPort
    if ($portVal -le 0 -and $jsonCfg.ContainsKey('piPort') -and $null -ne $jsonCfg['piPort']) {
        $portVal = [int]$jsonCfg['piPort']
    }
    if ($portVal -le 0 -and $DotEnv.ContainsKey('PI_PORT') -and $DotEnv['PI_PORT'] -match '^\d+$') {
        $portVal = [int]$DotEnv['PI_PORT']
    }

    $useSudoVal = $UseSudo.IsPresent
    if (-not $useSudoVal -and $jsonCfg.ContainsKey('useSudo') -and $jsonCfg['useSudo'] -eq $true) {
        $useSudoVal = $true
    }

    return @{
        PiHost        = Pick-Value -CliVal $PiHost        -JsonKey 'piHost'        -EnvKey 'PI_HOST'        -Default 'pi'
        PiUser        = Pick-Value -CliVal $PiUser        -JsonKey 'piUser'        -EnvKey 'PI_USER'
        PiPort        = $portVal
        RemotePath    = Pick-Value -CliVal $RemotePath    -JsonKey 'remotePath'    -EnvKey 'PI_WEB_PATH'    -Default '/var/www/kianhamidi.com/public_html/housekeepr'
        SshKeyPath    = Pick-Value -CliVal $SshKeyPath    -JsonKey 'sshKeyPath'    -EnvKey 'PI_SSH_KEY'
        ReloadCommand = Pick-Value -CliVal $ReloadCommand -JsonKey 'reloadCommand' -EnvKey 'PI_RELOAD_CMD'
        UseSudo       = $useSudoVal
    }
}

function Invoke-Step {
    param(
        [Parameter(Mandatory = $true)] [string]$Title,
        [Parameter(Mandatory = $true)] [string]$FilePath,
        [Parameter(Mandatory = $true)] [string[]]$ArgumentList
    )

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    Write-StepStatus -State 'info' -Message "$Title..."
    & $FilePath @ArgumentList
    $exitCode = $LASTEXITCODE
    $sw.Stop()
    $elapsed = Format-DurationShort -Seconds $sw.Elapsed.TotalSeconds

    if ($exitCode -ne 0) {
        Write-StepStatus -State 'fail' -Message "$Title failed" -Detail "exit $exitCode, $elapsed"
        throw "$FilePath failed with exit code $exitCode."
    }

    Write-StepStatus -State 'ok' -Message $Title -Detail $elapsed
}

# ==============================================================================
# MAIN EXECUTION
# ==============================================================================

$pipelineStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
Write-Host "`n${ESC}[1mHouseKeepr Web Build & Pi Deploy Pipeline${ESC}[0m`n"

if ($DryRun) {
    Write-StepStatus -State 'warn' -Message 'DRY RUN ENABLED'
}

Push-Location $ProjectPath
$localArchive = $null
try {
    if (-not (Test-Path 'pubspec.yaml')) {
        throw "pubspec.yaml not found in '$ProjectPath'. Run from repo root or pass -ProjectPath."
    }

    $resolvedEnvPath = if ([System.IO.Path]::IsPathRooted($EnvFile)) { $EnvFile } else { Join-Path $ProjectPath $EnvFile }
    $hasEnvFile = Test-Path $resolvedEnvPath
    if (-not $hasEnvFile) {
        Write-StepStatus -State 'warn' -Message "No env file found at '$resolvedEnvPath' — building without --dart-define-from-file."
    }

    $dotEnvMap = Read-DotEnvMap -Path $resolvedEnvPath
    $cfg = Resolve-DeployConfig -RepoRoot $ProjectPath -JsonConfigPath $ConfigPath -DotEnv $dotEnvMap

    $sshBaseArgs = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10')
    $scpBaseArgs = @()
    if ($cfg.PiPort -gt 0) {
        $sshBaseArgs += @('-p', [string]$cfg.PiPort)
        $scpBaseArgs += @('-P', [string]$cfg.PiPort)
    }
    if (-not [string]::IsNullOrWhiteSpace($cfg.SshKeyPath)) {
        $sshBaseArgs += @('-i', $cfg.SshKeyPath)
        $scpBaseArgs += @('-i', $cfg.SshKeyPath)
    }

    if (-not $SkipPublish) {
        if ([string]::IsNullOrWhiteSpace($cfg.PiHost) -or [string]::IsNullOrWhiteSpace($cfg.RemotePath)) {
            throw "Missing PiHost or RemotePath. Pass -PiHost / -RemotePath, set PI_HOST / PI_WEB_PATH in .env, or create '$ConfigPath'."
        }

        if ($cfg.RemotePath.Trim() -eq '/') {
            throw "Refusing to deploy to root directory '/'."
        }

        foreach ($tool in @('ssh', 'scp', 'tar')) {
            if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
                throw "Required command '$tool' not found in PATH."
            }
        }
    }

    $remoteTarget = if ([string]::IsNullOrWhiteSpace($cfg.PiUser)) { $cfg.PiHost } else { "$($cfg.PiUser)@$($cfg.PiHost)" }

    # --- PRE-BUILD SSH CHECK ---
    if (-not $SkipPublish) {
        $checkArgs = $sshBaseArgs + @($remoteTarget, 'echo ok')
        if ($DryRun) {
            Write-StepStatus -State 'info' -Message "[DRY RUN] ssh $($checkArgs -join ' ')"
        } else {
            Invoke-Step -Title "Verifying SSH connectivity to $remoteTarget" -FilePath 'ssh' -ArgumentList $checkArgs
        }
    }

    # --- BUILD PHASE ---
    $webOutDir = Join-Path $ProjectPath 'build\web'
    if ($PublishOnly) {
        if (-not $DryRun -and -not (Test-Path $webOutDir)) {
            throw "PublishOnly mode requested, but '$webOutDir' does not exist."
        }
        Write-StepStatus -State 'info' -Message 'PublishOnly mode: using existing web build' -Detail $webOutDir
    } else {
        $buildArgs = @('build', 'web', "--$Mode", "--base-href=$BaseHref")
        if ($hasEnvFile) {
            $buildArgs += "--dart-define-from-file=$EnvFile"
        }

        if ($DryRun) {
            Write-StepStatus -State 'info' -Message '[DRY RUN] flutter pub get'
            Write-StepStatus -State 'info' -Message "[DRY RUN] flutter $($buildArgs -join ' ')"
        } else {
            Invoke-Step -Title 'Running flutter pub get' -FilePath 'flutter' -ArgumentList @('pub', 'get')
            Invoke-Step -Title "Building Flutter web ($Mode, base-href: $BaseHref)" -FilePath 'flutter' -ArgumentList $buildArgs
        }
    }

    # --- PUBLISH PHASE ---
    if (-not $SkipPublish) {
        $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
        $localArchive = Join-Path ([System.IO.Path]::GetTempPath()) "housekeepr_web_$stamp.tar.gz"
        $remoteArchive = "/tmp/housekeepr_web_$stamp.tar.gz"
        $remoteStage = "/tmp/housekeepr_web_stage_$stamp"
        $sudoPrefix = if ($cfg.UseSudo) { 'sudo ' } else { '' }
        $remotePathEscaped = $cfg.RemotePath.Replace("'", "'`"'`"'")

        $remoteDeployScript = @(
            'set -euo pipefail'
            "rm -rf '$remoteStage'"
            "mkdir -p '$remoteStage'"
            "tar -xzf '$remoteArchive' -C '$remoteStage'"
            "${sudoPrefix}mkdir -p '$remotePathEscaped'"
            "${sudoPrefix}find '$remotePathEscaped' -mindepth 1 -maxdepth 1 -exec rm -rf {} +"
            "${sudoPrefix}cp -a '$remoteStage/.' '$remotePathEscaped/'"
            "rm -rf '$remoteStage' '$remoteArchive'"
        )
        if (-not [string]::IsNullOrWhiteSpace($cfg.ReloadCommand)) {
            $remoteDeployScript += $cfg.ReloadCommand
        }
        $remoteCmd = ($remoteDeployScript -join '; ')

        if ($DryRun) {
            Write-StepStatus -State 'info' -Message "[DRY RUN] tar -czf `"$localArchive`" -C `"$webOutDir`" ."
            Write-StepStatus -State 'info' -Message "[DRY RUN] scp $($scpBaseArgs -join ' ') `"$localArchive`" `"${remoteTarget}:${remoteArchive}`""
            Write-StepStatus -State 'info' -Message "[DRY RUN] ssh $($sshBaseArgs -join ' ') $remoteTarget `"$remoteCmd`""
        } else {
            Invoke-Step -Title 'Packaging build\web archive' -FilePath 'tar' -ArgumentList @('-czf', $localArchive, '-C', $webOutDir, '.')
            Invoke-Step -Title "Uploading archive to $remoteTarget" -FilePath 'scp' -ArgumentList ($scpBaseArgs + @($localArchive, "${remoteTarget}:${remoteArchive}"))
            Invoke-Step -Title "Deploying to $($cfg.RemotePath)" -FilePath 'ssh' -ArgumentList ($sshBaseArgs + @($remoteTarget, $remoteCmd))
        }
    } else {
        Write-StepStatus -State 'info' -Message 'Publish skipped (-SkipPublish)'
    }

    $pipelineStopwatch.Stop()
    $totalTime = Format-DurationShort -Seconds $pipelineStopwatch.Elapsed.TotalSeconds
    if ($DryRun) {
        Write-Host "`n${ESC}[33m${SYM_WARN} Dry run completed in $totalTime.${ESC}[0m`n"
    } elseif ($SkipPublish) {
        Write-Host "`n${ESC}[32m${SYM_OK} Web build completed in $totalTime (publish skipped).${ESC}[0m`n"
    } else {
        Write-Host "`n${ESC}[32m${SYM_OK} HouseKeepr Web deployed to $remoteTarget`:$($cfg.RemotePath) in $totalTime!${ESC}[0m`n"
    }
}
catch {
    $pipelineStopwatch.Stop()
    Write-Host "`n${ESC}[31m${SYM_FAIL} Pipeline failed: $($_.Exception.Message)${ESC}[0m`n"
    exit 1
}
finally {
    if ($null -ne $localArchive -and (Test-Path $localArchive)) {
        Remove-Item -Path $localArchive -Force -ErrorAction SilentlyContinue
    }
    Pop-Location
}
