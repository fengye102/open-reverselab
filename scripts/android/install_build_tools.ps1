param(
    [string]$Root = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [string]$BuildToolsVersion = "35.0.1",
    [string]$CommandLineToolsRevision = "13114758"
)

$ErrorActionPreference = "Stop"
$rootPath = (Resolve-Path -LiteralPath $Root).Path
$sdkRoot = Join-Path $rootPath "tools\android\sdk"
$downloads = Join-Path $rootPath "tools\common\downloads"
$archive = Join-Path $downloads "commandlinetools-win-$CommandLineToolsRevision.zip"
$sdkManager = Join-Path $sdkRoot "cmdline-tools\latest\bin\sdkmanager.bat"

New-Item -ItemType Directory -Force -Path $downloads | Out-Null
New-Item -ItemType Directory -Force -Path $sdkRoot | Out-Null

if (-not (Test-Path -LiteralPath $sdkManager)) {
    $url = "https://dl.google.com/android/repository/commandlinetools-win-${CommandLineToolsRevision}_latest.zip"
    if (-not (Test-Path -LiteralPath $archive)) {
        Write-Host "Downloading Android command-line tools..." -ForegroundColor Cyan
        $ProgressPreference = "SilentlyContinue"
        Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing
    }

    $extractRoot = Join-Path $rootPath ".reverselab-local\android-commandline-tools"
    if (Test-Path -LiteralPath $extractRoot) {
        Remove-Item -LiteralPath $extractRoot -Recurse -Force
    }
    Expand-Archive -LiteralPath $archive -DestinationPath $extractRoot -Force
    $latest = Join-Path $sdkRoot "cmdline-tools\latest"
    New-Item -ItemType Directory -Force -Path $latest | Out-Null
    Copy-Item -Path (Join-Path $extractRoot "cmdline-tools\*") -Destination $latest -Recurse -Force
    Remove-Item -LiteralPath $extractRoot -Recurse -Force
}

$env:ANDROID_HOME = $sdkRoot
$env:ANDROID_SDK_ROOT = $sdkRoot
Write-Host "Accepting Android SDK licenses..." -ForegroundColor Cyan
1..20 | ForEach-Object { "y" } | & $sdkManager --sdk_root=$sdkRoot --licenses | Out-Null

Write-Host "Installing platform-tools and build-tools $BuildToolsVersion..." -ForegroundColor Cyan
& $sdkManager --sdk_root=$sdkRoot "platform-tools" "build-tools;$BuildToolsVersion"
if ($LASTEXITCODE -ne 0) {
    throw "sdkmanager failed with exit code $LASTEXITCODE"
}

$required = @(
    (Join-Path $sdkRoot "platform-tools\adb.exe"),
    (Join-Path $sdkRoot "build-tools\$BuildToolsVersion\apksigner.bat"),
    (Join-Path $sdkRoot "build-tools\$BuildToolsVersion\zipalign.exe")
)
foreach ($path in $required) {
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Expected Android tool was not installed: $path"
    }
}

Write-Host "Android SDK tools installed under: $sdkRoot" -ForegroundColor Green
