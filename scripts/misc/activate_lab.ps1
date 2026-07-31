param(
    [string]$Root = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
)

$rootPath = (Resolve-Path -LiteralPath $Root).Path
$pathEntries = [System.Collections.Generic.List[string]]::new()

function Add-LabPath {
    param([string]$Path)
    if ($Path -and (Test-Path -LiteralPath $Path) -and -not $pathEntries.Contains($Path)) {
        $pathEntries.Add($Path)
    }
}

Add-LabPath (Join-Path $rootPath "tools\bin")
Add-LabPath (Join-Path $rootPath "tools\common\cargo\bin")
Add-LabPath (Join-Path $rootPath "tools\common\msys64\ucrt64\bin")
Add-LabPath (Join-Path $rootPath "tools\common\msys64\usr\bin")

$reversePython = Join-Path $rootPath "tools\common\venvs\reverse_py312\Scripts\python.exe"
if (Test-Path -LiteralPath $reversePython) {
    Add-LabPath (Split-Path -Parent $reversePython)
    $env:REVERSELAB_HOST_PYTHON = $reversePython
}

$cutter = Get-ChildItem -LiteralPath (Join-Path $rootPath "tools\windows\Cutter") -Directory -Filter "Cutter-*" -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending |
    Select-Object -First 1
if ($cutter) {
    Add-LabPath $cutter.FullName
}

$localPlatformTools = Join-Path $rootPath "tools\android\sdk\platform-tools"
$platformTools = if (Test-Path -LiteralPath $localPlatformTools) {
    $localPlatformTools
} elseif ($env:ANDROID_SDK_PLATFORM_TOOLS) {
    $env:ANDROID_SDK_PLATFORM_TOOLS
} elseif ($env:ANDROID_HOME) {
    Join-Path $env:ANDROID_HOME "platform-tools"
} elseif ($env:ANDROID_SDK_ROOT) {
    Join-Path $env:ANDROID_SDK_ROOT "platform-tools"
} elseif ($env:LOCALAPPDATA) {
    Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools"
}
Add-LabPath $platformTools

$existing = $env:Path -split ';'
$env:Path = (@($pathEntries) + @($existing | Where-Object { $_ -and -not $pathEntries.Contains($_) })) -join ';'
$env:REVERSELAB_ROOT = $rootPath
if ($platformTools -and (Test-Path -LiteralPath $platformTools)) {
    $env:ANDROID_SDK_PLATFORM_TOOLS = $platformTools
}

Write-Host "ReverseLab environment active: $rootPath" -ForegroundColor Green
Write-Host "Prepended PATH entries:" -ForegroundColor Cyan
$pathEntries | ForEach-Object { Write-Host "  $_" }
