param(
    [string]$AdbPath = "",
    [string]$Serial = "127.0.0.1:16384",
    [ValidatePattern("^\d+\.\d+\.\d+$")]
    [string]$Version = "17.16.4",
    [ValidateSet("android-x86_64", "android-arm64", "android-arm", "android-x86")]
    [string]$Arch = "android-x86_64",
    [string]$RemotePath = "/data/local/tmp/frida-server",
    [switch]$DownloadOnly
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$rootPath = Split-Path -Parent (Split-Path -Parent $scriptDir)
$cacheDir = Join-Path $scriptDir "..\..\tools\android\mobile\frida"
$cacheDir = [System.IO.Path]::GetFullPath($cacheDir)
New-Item -ItemType Directory -Force -Path $cacheDir | Out-Null

$archiveName = "frida-server-$Version-$Arch.xz"
$archivePath = Join-Path $cacheDir $archiveName
$binaryName = "frida-server-$Version-$Arch"
$binaryPath = Join-Path $cacheDir $binaryName
$url = "https://github.com/frida/frida/releases/download/$Version/$archiveName"

if (-not (Test-Path -LiteralPath $archivePath)) {
    Invoke-WebRequest -Uri $url -OutFile $archivePath
}

if (-not (Test-Path -LiteralPath $binaryPath)) {
    @"
import lzma
from pathlib import Path

archive = Path(r"$archivePath")
target = Path(r"$binaryPath")
target.write_bytes(lzma.decompress(archive.read_bytes()))
"@ | python -
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $binaryPath)) {
        throw "Failed to decompress Frida Server archive: $archivePath"
    }
}

if ($DownloadOnly) {
    [pscustomobject]@{
        version = $Version
        arch = $Arch
        archive = $archivePath
        binary = $binaryPath
    } | ConvertTo-Json -Compress
    return
}

if ([string]::IsNullOrWhiteSpace($AdbPath)) {
    $AdbPath = Join-Path $rootPath "tools\android\sdk\platform-tools\adb.exe"
}

if (-not (Test-Path -LiteralPath $AdbPath)) {
    throw "adb not found: $AdbPath"
}

function Invoke-AdbShellCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Command
    )

    $savedErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = & $AdbPath -s $Serial shell $Command 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $savedErrorActionPreference
    }

    [pscustomobject]@{
        Output = ($output | Out-String).Trim()
        ExitCode = $exitCode
    }
}

function Invoke-PrivilegedShellCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Command,
        [Parameter(Mandatory = $true)]
        [string]$FailureMessage
    )

    $effectiveCommand = if ($privilegeMode -eq "direct") {
        $Command
    }
    else {
        "su -c '$Command'"
    }
    $result = Invoke-AdbShellCommand -Command $effectiveCommand
    if ($result.ExitCode -ne 0) {
        throw "$FailureMessage (exit code $($result.ExitCode)): $($result.Output)"
    }
    $result.Output
}

& $AdbPath connect $Serial | Out-Null
$savedErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$deviceState = & $AdbPath -s $Serial get-state 2>$null
$getStateExitCode = $LASTEXITCODE
$ErrorActionPreference = $savedErrorActionPreference
if ($getStateExitCode -ne 0 -or ($deviceState | Out-String).Trim() -ne "device") {
    throw "ADB device is not online: $Serial"
}

$uidCheck = Invoke-AdbShellCommand -Command "id -u"
if ($uidCheck.ExitCode -eq 0 -and $uidCheck.Output -eq "0") {
    $privilegeMode = "direct"
}
else {
    $suCheck = Invoke-AdbShellCommand -Command "su -c 'id -u'"
    if ($suCheck.ExitCode -ne 0 -or $suCheck.Output -ne "0") {
        $uidDescription = if ([string]::IsNullOrWhiteSpace($uidCheck.Output)) {
            "unknown"
        }
        else {
            $uidCheck.Output
        }
        throw "Device shell on $Serial is not root and usable su is unavailable (adb uid: $uidDescription). Run adb root or enable root access."
    }
    $privilegeMode = "su"
}

Invoke-PrivilegedShellCommand -Command "pkill frida-server >/dev/null 2>&1 || true" -FailureMessage "Failed to stop the existing frida-server on $Serial" | Out-Null
& $AdbPath -s $Serial push $binaryPath $RemotePath | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Failed to push frida-server to $Serial"
}
Invoke-PrivilegedShellCommand -Command "chmod 755 $RemotePath" -FailureMessage "Failed to chmod frida-server on $Serial" | Out-Null
Invoke-PrivilegedShellCommand -Command "$RemotePath >/dev/null 2>&1 &" -FailureMessage "Failed to start frida-server on $Serial" | Out-Null

Start-Sleep -Seconds 2

$serverProcess = Invoke-PrivilegedShellCommand -Command "pidof frida-server" -FailureMessage "frida-server did not remain running on $Serial"
if ([string]::IsNullOrWhiteSpace($serverProcess)) {
    throw "frida-server did not remain running on $Serial"
}
$serverProcess
