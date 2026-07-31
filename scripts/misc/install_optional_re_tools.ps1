param(
    [switch]$All,
    [switch]$Python,
    [switch]$DotNet,
    [switch]$Go,
    [switch]$JavaScript,
    [switch]$Plan
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path -LiteralPath (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))).Path
$reversePython = Join-Path $root "tools\common\venvs\reverse_py312\Scripts\python.exe"
$downloads = Join-Path $root "tools\common\downloads"
$ilspyDir = Join-Path $root "tools\windows\ILSpyCmd"
$goDir = Join-Path $root "tools\common\go"
$goresymDir = Join-Path $root "tools\common\goresym"
$jshookDir = Join-Path $root ".reverselab-local\jshook"
$npmCache = Join-Path $root ".reverselab-local\npm-cache"

if (-not ($All -or $Python -or $DotNet -or $Go -or $JavaScript)) {
    throw "Select -All, -Python, -DotNet, -Go, or -JavaScript. Add -Plan for a no-change preview."
}

$installPython = $All -or $Python
$installDotNet = $All -or $DotNet
$installGo = $All -or $Go
$installJavaScript = $All -or $JavaScript

function Write-PlanItem {
    param([string]$Name, [string]$Action)
    [pscustomobject]@{ name = $Name; action = $Action }
}

function Assert-ExitCode {
    param([string]$Action)
    if ($LASTEXITCODE -ne 0) {
        throw "$Action failed with exit code $LASTEXITCODE"
    }
}

function Get-Sha256 {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Install-PythonTools {
    if (-not (Test-Path -LiteralPath $reversePython)) {
        throw "Reverse Python environment not found: $reversePython"
    }
    $uv = Get-Command uv -ErrorAction SilentlyContinue
    if (-not $uv) {
        throw "uv is required to install Python reverse tools"
    }
    $env:UV_CACHE_DIR = Join-Path $root ".reverselab-local\uv-cache"
    & $uv.Source pip install --python $reversePython "yara-python>=4.5,<5" "mitmproxy>=12,<13" "uncompyle6>=3.9,<4" "objection>=1.12,<2"
    Assert-ExitCode "Python reverse tool installation"
    & $reversePython -c "import mitmproxy, objection, uncompyle6, yara; print('python optional RE imports: OK')"
    Assert-ExitCode "Python reverse tool import verification"
}

function Install-JSHookMcp {
    $npm = Get-Command npm -ErrorAction SilentlyContinue
    if (-not $npm) {
        throw "npm is required for JSHookMCP"
    }
    New-Item -ItemType Directory -Force -Path $jshookDir, $npmCache | Out-Null
    & $npm.Source install --prefix $jshookDir --cache $npmCache --save-exact "@jshookmcp/jshook@0.3.4"
    Assert-ExitCode "JSHookMCP installation"
    $packageJson = Join-Path $jshookDir "node_modules\@jshookmcp\jshook\package.json"
    if (-not (Test-Path -LiteralPath $packageJson)) {
        throw "JSHookMCP package.json was not installed"
    }
    $package = Get-Content -Raw -LiteralPath $packageJson | ConvertFrom-Json
    if ([string]$package.version -ne "0.3.4") {
        throw "Unexpected JSHookMCP version: $($package.version)"
    }
    $entry = Join-Path $jshookDir "node_modules\@jshookmcp\jshook\dist\index.mjs"
    if (-not (Test-Path -LiteralPath $entry)) {
        throw "JSHookMCP runtime entry was not installed: $entry"
    }
}

function Install-ILSpyCmd {
    $dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
    if (-not $dotnet) {
        throw ".NET SDK is required for ilspycmd"
    }
    New-Item -ItemType Directory -Force -Path $ilspyDir | Out-Null
    $exe = Join-Path $ilspyDir "ilspycmd.exe"
    if (-not (Test-Path -LiteralPath $exe)) {
        & $dotnet.Source tool install ilspycmd --tool-path $ilspyDir --version 9.1.0.7988
        Assert-ExitCode "ilspycmd installation"
    }
    & $exe --version
    Assert-ExitCode "ilspycmd verification"
}

function Install-GoToolchain {
    New-Item -ItemType Directory -Force -Path $downloads | Out-Null
    if ((Test-Path -LiteralPath $goDir) -and -not (Test-Path -LiteralPath (Join-Path $goDir "bin\go.exe"))) {
        throw "Partial Go installation exists and was preserved: $goDir"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $goDir "bin\go.exe"))) {
        $releases = Invoke-RestMethod -Uri "https://go.dev/dl/?mode=json" -Headers @{ "User-Agent" = "ReverseLab installer" }
        $release = @($releases) | Where-Object { $_.stable } | Select-Object -First 1
        $file = @($release.files) | Where-Object { $_.os -eq "windows" -and $_.arch -eq "amd64" -and $_.kind -eq "archive" } | Select-Object -First 1
        if (-not $file) {
            throw "Official Go release metadata has no stable windows-amd64 archive"
        }
        $archive = Join-Path $downloads $file.filename
        Invoke-WebRequest -Uri ("https://go.dev/dl/" + $file.filename) -OutFile $archive -UseBasicParsing
        $actual = Get-Sha256 $archive
        if ($actual -ne ([string]$file.sha256).ToLowerInvariant()) {
            throw "Go archive SHA256 mismatch: expected $($file.sha256), got $actual"
        }
        $staging = Join-Path $root ".reverselab-local\go-install"
        if (Test-Path -LiteralPath $staging) {
            Remove-Item -LiteralPath $staging -Recurse -Force
        }
        New-Item -ItemType Directory -Force -Path $staging | Out-Null
        Expand-Archive -LiteralPath $archive -DestinationPath $staging -Force
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $goDir) | Out-Null
        Move-Item -LiteralPath (Join-Path $staging "go") -Destination $goDir
        Remove-Item -LiteralPath $staging -Recurse -Force
    }
    & (Join-Path $goDir "bin\go.exe") version
    Assert-ExitCode "Go verification"
}

function Install-GoReSym {
    $exe = Join-Path $goresymDir "GoReSym.exe"
    if (-not (Test-Path -LiteralPath $exe)) {
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/mandiant/GoReSym/releases/latest" -Headers @{ "User-Agent" = "ReverseLab installer" }
        $asset = @($release.assets) |
            Where-Object { $_.name -match "(?i)^GoReSym.*windows.*\.(exe|zip)$" } |
            Select-Object -First 1
        if (-not $asset) {
            $asset = @($release.assets) |
                Where-Object { $_.name -match "(?i)^GoReSym.*\.exe$" } |
                Select-Object -First 1
        }
        if (-not $asset) {
            throw "Latest mandiant/GoReSym release has no supported Windows asset"
        }

        New-Item -ItemType Directory -Force -Path $downloads | Out-Null
        $download = Join-Path $downloads ([string]$asset.name)
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $download -UseBasicParsing
        $actual = Get-Sha256 $download
        $digest = [string]$asset.digest
        if ($digest) {
            $expected = ($digest -replace "^(?i)sha256:", "").ToLowerInvariant()
            if ($actual -ne $expected) {
                throw "GoReSym SHA256 mismatch: expected $expected, got $actual"
            }
        } else {
            Write-Warning "GoReSym release has no API digest; recorded SHA256=$actual"
        }

        New-Item -ItemType Directory -Force -Path $goresymDir | Out-Null
        if ([IO.Path]::GetExtension($download) -eq ".zip") {
            $staging = Join-Path $root ".reverselab-local\goresym-install"
            if (Test-Path -LiteralPath $staging) {
                Remove-Item -LiteralPath $staging -Recurse -Force
            }
            New-Item -ItemType Directory -Force -Path $staging | Out-Null
            Expand-Archive -LiteralPath $download -DestinationPath $staging -Force
            $stagedExe = Get-ChildItem -LiteralPath $staging -Recurse -Filter "GoReSym.exe" -File |
                Select-Object -First 1
            if (-not $stagedExe) {
                throw "GoReSym Windows archive does not contain GoReSym.exe"
            }
            Copy-Item -LiteralPath $stagedExe.FullName -Destination $exe
            Remove-Item -LiteralPath $staging -Recurse -Force
        } else {
            Copy-Item -LiteralPath $download -Destination $exe
        }
    }
    & $exe -h | Select-Object -First 1
    if ($LASTEXITCODE -notin @(0, 1, 2)) {
        throw "GoReSym verification failed with exit code $LASTEXITCODE"
    }
}

function Invoke-InstallStep {
    param(
        [string]$Name,
        [scriptblock]$Action
    )
    try {
        & $Action
        return [pscustomobject]@{ name = $Name; status = "installed"; error = $null }
    } catch {
        Write-Warning "$Name installation failed: $($_.Exception.Message)"
        return [pscustomobject]@{ name = $Name; status = "failed"; error = $_.Exception.Message }
    }
}

if ($Plan) {
    $items = @()
    if ($installPython) {
        $items += Write-PlanItem "python" "Install yara-python, mitmproxy, uncompyle6, and objection into reverse_py312"
    }
    if ($installDotNet) {
        $items += Write-PlanItem "ilspycmd" "Install pinned ilspycmd 9.1.0.7988 under tools/windows/ILSpyCmd"
    }
    if ($installGo) {
        $items += Write-PlanItem "go" "Download the current stable official windows-amd64 archive and verify its published SHA256"
        $items += Write-PlanItem "goresym" "Download the latest mandiant/GoReSym Windows asset and verify the GitHub digest when present"
    }
    if ($installJavaScript) {
        $items += Write-PlanItem "jshook" "Install pinned @jshookmcp/jshook 0.3.4 into the repository-local ignored runtime directory"
    }
    $items | ConvertTo-Json -Depth 3
    exit 0
}

$results = @()
if ($installPython) {
    $results += Invoke-InstallStep "python" { Install-PythonTools }
}
if ($installDotNet) {
    $results += Invoke-InstallStep "ilspycmd" { Install-ILSpyCmd }
}
if ($installGo) {
    $results += Invoke-InstallStep "go" { Install-GoToolchain }
    $results += Invoke-InstallStep "goresym" { Install-GoReSym }
}
if ($installJavaScript) {
    $results += Invoke-InstallStep "jshook" { Install-JSHookMcp }
}

$results | ConvertTo-Json -Depth 4
if (@($results | Where-Object { $_.status -eq "failed" }).Count -gt 0) {
    exit 1
}
Write-Host "Optional reverse tools installed. Run scripts/misc/ai_toolcheck.py next." -ForegroundColor Green
