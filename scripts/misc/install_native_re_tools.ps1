param(
    [string]$Root = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
)

$ErrorActionPreference = "Stop"
$rootPath = (Resolve-Path -LiteralPath $Root).Path
$downloads = Join-Path $rootPath "tools\common\downloads"
$msysRoot = Join-Path $rootPath "tools\common\msys64"
$cargoRoot = Join-Path $rootPath "tools\common\cargo"
$pwnRoot = Join-Path $rootPath "tools\common\pwn"
$reversePython = Join-Path $rootPath "tools\common\venvs\reverse_py312\Scripts\python.exe"

New-Item -ItemType Directory -Force -Path $downloads, $cargoRoot, $pwnRoot | Out-Null

function Install-Msys2Portable {
    $bash = Join-Path $msysRoot "usr\bin\bash.exe"
    if (-not (Test-Path -LiteralPath $bash)) {
        Write-Host "Downloading portable MSYS2..." -ForegroundColor Cyan
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/msys2/msys2-installer/releases/latest"
        $asset = $release.assets |
            Where-Object { $_.name -match '^msys2-base-x86_64-.*\.sfx\.exe$' } |
            Select-Object -First 1
        if (-not $asset) {
            throw "Latest MSYS2 release has no x86_64 SFX asset"
        }

        $archive = Join-Path $downloads $asset.name
        if (-not (Test-Path -LiteralPath $archive)) {
            $ProgressPreference = "SilentlyContinue"
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $archive -UseBasicParsing
        }

        $extractRoot = Join-Path $rootPath ".reverselab-local\msys2-extract"
        if (Test-Path -LiteralPath $extractRoot) {
            Remove-Item -LiteralPath $extractRoot -Recurse -Force
        }
        New-Item -ItemType Directory -Force -Path $extractRoot | Out-Null
        & $archive -y "-o$extractRoot" | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "MSYS2 extraction failed with exit code $LASTEXITCODE"
        }

        $extractedBash = Get-ChildItem -LiteralPath $extractRoot -Recurse -Filter "bash.exe" -File |
            Where-Object { $_.FullName -match '\\usr\\bin\\bash\.exe$' } |
            Select-Object -First 1
        if (-not $extractedBash) {
            throw "Extracted MSYS2 bash.exe was not found"
        }
        $extractedRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $extractedBash.FullName))
        Move-Item -LiteralPath $extractedRoot -Destination $msysRoot
        Remove-Item -LiteralPath $extractRoot -Recurse -Force
        $bash = Join-Path $msysRoot "usr\bin\bash.exe"
    }

    $env:MSYSTEM = "UCRT64"
    $env:CHERE_INVOKING = "1"
    $env:Path = "$msysRoot\usr\bin;$msysRoot\ucrt64\bin;$env:Path"

    Write-Host "Refreshing MSYS2 package database..." -ForegroundColor Cyan
    & $bash -lc "pacman -Sy --noconfirm"
    if ($LASTEXITCODE -ne 0) {
        throw "pacman database refresh failed with exit code $LASTEXITCODE"
    }

    $required = @(
        "mingw-w64-ucrt-x86_64-binutils",
        "mingw-w64-ucrt-x86_64-gdb",
        "mingw-w64-ucrt-x86_64-qemu",
        "make"
    )
    & $bash -lc ("pacman -S --needed --noconfirm " + ($required -join " "))
    if ($LASTEXITCODE -ne 0) {
        throw "Required MSYS2 package installation failed with exit code $LASTEXITCODE"
    }

    foreach ($package in @("mingw-w64-ucrt-x86_64-radare2", "mingw-w64-ucrt-x86_64-wabt")) {
        & $bash -lc "pacman -S --needed --noconfirm $package"
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Optional MSYS2 package unavailable: $package"
        }
    }
}

function Install-PythonFirmwareTools {
    if (-not (Test-Path -LiteralPath $reversePython)) {
        throw "Reverse Python environment not found: $reversePython"
    }
    Write-Host "Installing Python firmware/Pwn helpers..." -ForegroundColor Cyan
    & uv pip install --python $reversePython ropper jefferson ubi-reader
    if ($LASTEXITCODE -ne 0) {
        throw "Python firmware/Pwn helper installation failed"
    }
    if ($env:OS -eq "Windows_NT") {
        Write-Warning "unblob requires a Linux-compatible pyperscan build and is skipped on Windows."
    } else {
        & uv pip install --python $reversePython unblob
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "unblob installation failed; use its Linux path when needed."
        }
    }
}

function Install-BinwalkV3 {
    $binwalk = Join-Path $cargoRoot "bin\binwalk.exe"
    if (Test-Path -LiteralPath $binwalk) {
        Write-Host "binwalk v3 already installed." -ForegroundColor Yellow
        return
    }
    if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
        Write-Warning "cargo not found; binwalk v3 skipped."
        return
    }
    Write-Host "Installing binwalk v3 with Cargo..." -ForegroundColor Cyan
    & cargo install binwalk --root $cargoRoot
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "binwalk v3 did not build on Windows; Linux/WSL remains the supported fallback."
    }
}

function Install-PwnRepositories {
    $repositories = @(
        @{ Name = "gef"; Url = "https://github.com/bata24/gef.git" },
        @{ Name = "libc-database"; Url = "https://github.com/niklasb/libc-database.git" }
    )
    foreach ($item in $repositories) {
        $destination = Join-Path $pwnRoot $item.Name
        if (-not (Test-Path -LiteralPath $destination)) {
            git clone --depth 1 $item.Url $destination
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Clone failed: $($item.Url)"
            }
        }
    }
}

Install-Msys2Portable
Install-PythonFirmwareTools
Install-BinwalkV3
Install-PwnRepositories

Write-Host "Native reverse tools installed under D: $rootPath\tools\common" -ForegroundColor Green
Write-Host "Run: . .\scripts\misc\activate_lab.ps1" -ForegroundColor Green
