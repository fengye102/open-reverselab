<#
.SYNOPSIS
    ReverseLab 工具一键安装脚本
.DESCRIPTION
    自动下载和安装所有逆向工程工具到 tools/ 目录。
    支持分类安装：-All | -Android | -Windows | -CTF | -Common | -Skills
.EXAMPLE
    .\install_tools.ps1 -All          # 安装全部工具
    .\install_tools.ps1 -CTF          # 只装 Web CTF 工具
    .\install_tools.ps1 -Android -Windows  # 装 Android + Windows
#>

param(
    [switch]$All,
    [switch]$Android,
    [switch]$Windows,
    [switch]$CTF,
    [switch]$Common,
    [switch]$Skills,
    [switch]$GoTools,
    [switch]$Extra,
    [switch]$SkipExploitDB
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$toolsDir = Join-Path $root "tools"
$downloadsDir = Join-Path $toolsDir "common\downloads"

# Ensure downloads directory exists
New-Item -ItemType Directory -Force -Path $downloadsDir | Out-Null

# If no flag specified, show help
if (-not ($All -or $Android -or $Windows -or $CTF -or $Common -or $Skills -or $GoTools -or $Extra)) {
    Write-Host @"
ReverseLab 工具安装脚本
=======================
用法: .\install_tools.ps1 [选项]

选项:
  -All            安装全部工具
  -Android        安装 Android 工具 (apktool, jadx, uber-apk-signer)
  -Windows        安装 Windows 工具 (Cutter, PE-bear, DiE, HxD, Procmon, ProcDump, Frida; x64dbg/Scylla 需手动下载)
  -CTF            安装 Web CTF 工具 (sqlmap, dirsearch, nmap, jwt_tool 等)
  -Common         安装通用工具 (Ghidra, Maven)
  -GoTools        安装 Go 生态工具 (ffuf, gobuster, httpx, nuclei, katana)
  -Skills         安装 MCP 技能 (GhidraMCP, JSHookMCP, ReverseLabToolsMCP)
  -Extra          安装扩展工具 (dnSpy, YARA, UPX, hashcat, CAPA, binwalk, pwntools, capstone/unicorn/angr)
  -SkipExploitDB  跳过 exploitdb 本地 clone(避免杀软误报,改用 online https://www.exploit-db.com/)

示例:
  .\install_tools.ps1 -All
  .\install_tools.ps1 -CTF -GoTools
  .\install_tools.ps1 -CTF -SkipExploitDB    # 装 CTF 工具但不装 exploitdb 本地仓库
"@
    exit
}

# ── Helper Functions ──

function Invoke-Download {
    param([string]$Url, [string]$Output)
    Write-Host "  Downloading: $Url" -ForegroundColor Gray
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $Url -OutFile $Output -UseBasicParsing
    } catch {
        Write-Warning "  Download failed: $Url"
        Write-Warning "  Error: $_"
    }
    $ProgressPreference = 'Continue'
}

function Invoke-GitClone {
    param([string]$Url, [string]$Path, [bool]$Shallow = $true)
    if (Test-Path $Path) {
        Write-Host "  Already exists: $Path, skipping." -ForegroundColor Yellow
        return
    }
    Write-Host "  Cloning: $Url -> $Path" -ForegroundColor Gray
    $depth = if ($Shallow) { @("--depth", "1") } else { @() }
    git clone @depth $Url $Path 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "  Clone failed: $Url"
    }
}

function New-ToolBat {
    param([string]$Name, [string]$Target)
    $batDir = Join-Path $toolsDir "bin"
    New-Item -ItemType Directory -Force -Path $batDir | Out-Null
    $batPath = Join-Path $batDir "$Name.bat"
    $absTarget = (Resolve-Path -Path $Target).Path
    $toolsPrefix = $toolsDir.TrimEnd('\') + '\'
    if (-not $absTarget.StartsWith($toolsPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Wrapper target must stay under tools/: $absTarget"
    }

    $baseUri = [Uri]($batDir.TrimEnd('\') + '\')
    $targetUri = [Uri]$absTarget
    $relativeTarget = [Uri]::UnescapeDataString($baseUri.MakeRelativeUri($targetUri).ToString()).Replace('/', '\')
    $portableTarget = "%~dp0$relativeTarget"
    $extension = [IO.Path]::GetExtension($absTarget).ToLowerInvariant()

    if ($extension -eq ".py") {
        @"
@echo off
python "$portableTarget" %*
"@ | Out-File -FilePath $batPath -Encoding ASCII
    } elseif ($extension -eq ".jar") {
        @"
@echo off
java -jar "$portableTarget" %*
"@ | Out-File -FilePath $batPath -Encoding ASCII
    } elseif ($extension -in @(".bat", ".cmd")) {
        @"
@echo off
call "$portableTarget" %*
"@ | Out-File -FilePath $batPath -Encoding ASCII
    } else {
        @"
@echo off
"$portableTarget" %*
"@ | Out-File -FilePath $batPath -Encoding ASCII
    }
    Write-Host "    Wrapper: $batPath" -ForegroundColor Gray
}

function Get-GitHubLatestRelease {
    param([string]$Repo)
    $url = "https://api.github.com/repos/$Repo/releases/latest"
    try {
        $response = Invoke-RestMethod -Uri $url -UseBasicParsing
        return $response
    } catch {
        Write-Warning "  Failed to fetch latest release for $Repo"
        return $null
    }
}

function Get-GitHubLatestAssetUrl {
    param([string]$Repo, [string]$Pattern)
    $release = Get-GitHubLatestRelease -Repo $Repo
    if (-not $release) { return $null }
    foreach ($asset in $release.assets) {
        if ($asset.name -match $Pattern) {
            return $asset.browser_download_url
        }
    }
    Write-Warning "  No asset matching '$Pattern' found in latest release of $Repo"
    return $null
}

# ═══════════════════════════════════════════
# ANDROID TOOLS
# ═══════════════════════════════════════════

function Install-Apktool {
    Write-Host "`n[Android] apktool" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "android\apktool"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    # Download latest apktool.jar
    $jarUrl = "https://bitbucket.org/iBotPeaches/apktool/downloads/apktool_2.11.0.jar"
    $jarPath = Join-Path $dir "apktool.jar"
    if (-not (Test-Path $jarPath)) {
        Invoke-Download -Url $jarUrl -Output $jarPath
    } else {
        Write-Host "  apktool.jar exists, skipping." -ForegroundColor Yellow
    }

    # Download apktool.bat wrapper
    $batUrl = "https://raw.githubusercontent.com/iBotPeaches/Apktool/master/scripts/windows/apktool.bat"
    $batPath = Join-Path $dir "apktool.bat"
    if (-not (Test-Path $batPath)) {
        Invoke-Download -Url $batUrl -Output $batPath
    }

    New-ToolBat -Name "apktool" -Target $batPath
    Write-Host "  apktool done." -ForegroundColor Green
}

function Install-Jadx {
    Write-Host "`n[Android] jadx" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "android\jadx"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $url = Get-GitHubLatestAssetUrl -Repo "skylot/jadx" -Pattern "jadx-gui-.*-with-jre-win\.zip"
    if (-not $url) { return }

    $zip = Join-Path $downloadsDir "jadx-latest.zip"
    Invoke-Download -Url $url -Output $zip
    Write-Host "  Extracting jadx..." -ForegroundColor Gray
    Expand-Archive -Path $zip -DestinationPath $dir -Force

    # jadx 1.5+ 改为单 exe launcher(jadx-gui-<ver>.exe),旧版有 bin/jadx-gui.bat
    $guiBat = Get-ChildItem -Path $dir -Recurse -Filter "jadx-gui.bat" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    $cliBat = Get-ChildItem -Path $dir -Recurse -Filter "jadx.bat" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    $guiExe = Get-ChildItem -Path $dir -Recurse -Filter "jadx-gui-*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($guiBat) {
        New-ToolBat -Name "jadx-gui" -Target $guiBat.FullName
    } elseif ($guiExe) {
        New-ToolBat -Name "jadx-gui" -Target $guiExe.FullName
    } else {
        Write-Warning "  jadx-gui launcher not found under $dir"
    }

    if ($cliBat) {
        New-ToolBat -Name "jadx" -Target $cliBat.FullName
    } elseif ($guiExe) {
        # 新版用同一个 exe 作为 CLI 入口(支持 --help 等参数)
        New-ToolBat -Name "jadx" -Target $guiExe.FullName
    } else {
        Write-Warning "  jadx CLI launcher not found under $dir"
    }
    Write-Host "  jadx done." -ForegroundColor Green
}

function Install-UberApkSigner {
    Write-Host "`n[Android] uber-apk-signer" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "android\uber-apk-signer"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $url = Get-GitHubLatestAssetUrl -Repo "patrickfav/uber-apk-signer" -Pattern "uber-apk-signer-.*\.jar"
    if (-not $url) { return }

    $jarPath = Join-Path $dir "uber-apk-signer.jar"
    Invoke-Download -Url $url -Output $jarPath
    New-ToolBat -Name "uber-apk-signer" -Target $jarPath
    Write-Host "  uber-apk-signer done." -ForegroundColor Green
}

# ═══════════════════════════════════════════
# WINDOWS TOOLS
# ═══════════════════════════════════════════

function Install-Cutter {
    Write-Host "`n[Windows] Cutter" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\Cutter"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $url = Get-GitHubLatestAssetUrl -Repo "rizinorg/cutter" -Pattern "Cutter-.*-Windows-x86_64\.zip"
    if (-not $url) { return }

    $zip = Join-Path $downloadsDir "cutter-latest.zip"
    Invoke-Download -Url $url -Output $zip
    Write-Host "  Extracting Cutter..." -ForegroundColor Gray
    Expand-Archive -Path $zip -DestinationPath $dir -Force

    # Find cutter.exe
    $exe = Get-ChildItem -Path $dir -Recurse -Name "Cutter.exe" | Select-Object -First 1
    if ($exe) {
        New-ToolBat -Name "cutter" -Target (Join-Path $dir $exe)
    }
    Write-Host "  Cutter done." -ForegroundColor Green
}

function Install-PEBear {
    Write-Host "`n[Windows] PE-bear" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\PE-bear"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $url = Get-GitHubLatestAssetUrl -Repo "hasherezade/pe-bear" -Pattern "PE-bear_.*_win_.*\.zip"
    if (-not $url) { return }

    $zip = Join-Path $downloadsDir "pebear-latest.zip"
    Invoke-Download -Url $url -Output $zip
    Write-Host "  Extracting PE-bear..." -ForegroundColor Gray
    Expand-Archive -Path $zip -DestinationPath $dir -Force

    New-ToolBat -Name "pe-bear" -Target (Join-Path $dir "PE-bear.exe")
    Write-Host "  PE-bear done." -ForegroundColor Green
}

function Install-DiE {
    Write-Host "`n[Windows] Detect It Easy" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\die"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $diecExe = Get-ChildItem $dir -Recurse -Filter "diec.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $diecExe) {
        $url = Get-GitHubLatestAssetUrl -Repo "horsicq/Detect-It-Easy" -Pattern "die_win64_portable_.*\.zip"
        if (-not $url) { return }

        $zip = Join-Path $downloadsDir "die-latest.zip"
        Invoke-Download -Url $url -Output $zip
        Write-Host "  Extracting DiE..." -ForegroundColor Gray
        Expand-Archive -Path $zip -DestinationPath $dir -Force
        $diecExe = Get-ChildItem $dir -Recurse -Filter "diec.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    }

    if (-not $diecExe) {
        Write-Warning "  diec.exe not found under $dir"
        return
    }
    New-ToolBat -Name "die" -Target $diecExe.FullName
    Write-Host "  DiE done." -ForegroundColor Green
}

function Install-HxD {
    Write-Host "`n[Windows] HxD" -ForegroundColor Cyan
    Write-Host "  HxD requires manual installation." -ForegroundColor Yellow
    Write-Host "  Download from: https://mh-nexus.de/en/downloads.php?product=HxD20" -ForegroundColor Yellow
    Write-Host "  After install, create shortcut or add to tools/windows/HxD/" -ForegroundColor Yellow
}

function Install-Procmon {
    Write-Host "`n[Windows] Process Monitor" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\ProcessMonitor"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $url = "https://download.sysinternals.com/files/ProcessMonitor.zip"
    $zip = Join-Path $downloadsDir "procmon.zip"
    Invoke-Download -Url $url -Output $zip
    Write-Host "  Extracting Procmon..." -ForegroundColor Gray
    Expand-Archive -Path $zip -DestinationPath $dir -Force

    New-ToolBat -Name "procmon" -Target (Join-Path $dir "Procmon.exe")
    Write-Host "  Procmon done." -ForegroundColor Green
}

function Install-ProcDump {
    Write-Host "`n[Windows] ProcDump" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\procdump"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $url = "https://download.sysinternals.com/files/Procdump.zip"
    $zip = Join-Path $downloadsDir "procdump.zip"
    Invoke-Download -Url $url -Output $zip
    Write-Host "  Extracting ProcDump..." -ForegroundColor Gray
    Expand-Archive -Path $zip -DestinationPath $dir -Force

    New-ToolBat -Name "procdump" -Target (Join-Path $dir "procdump.exe")
    Write-Host "  ProcDump done." -ForegroundColor Green
}

function Install-X64dbg {
    Write-Host "`n[Windows] x64dbg" -ForegroundColor Cyan
    Write-Host "  x64dbg requires manual installation." -ForegroundColor Yellow
    Write-Host "  Download from: https://github.com/x64dbg/x64dbg/releases" -ForegroundColor Yellow
    Write-Host "  Or via chocolatey: choco install x64dbg" -ForegroundColor Yellow
    Write-Host "  Extract to: tools/windows/x64dbg/" -ForegroundColor Yellow
}

function Install-Scylla {
    Write-Host "`n[Windows] Scylla (IAT repair / dump)" -ForegroundColor Cyan
    Write-Host "  Scylla requires manual installation." -ForegroundColor Yellow
    Write-Host "  Download from: https://github.com/NtQuery/Scylla/releases" -ForegroundColor Yellow
    Write-Host "  Extract to: tools/windows/scylla/" -ForegroundColor Yellow
    Write-Host "  Note: x64dbg plugin ScyllaHide may also be needed." -ForegroundColor Yellow
}

function Install-FridaDesktop {
    Write-Host "`n[Windows] Frida Desktop Tools" -ForegroundColor Cyan
    $frida = Get-Command frida -ErrorAction SilentlyContinue
    if ($frida) {
        Write-Host "  frida-tools already installed." -ForegroundColor Yellow
        frida --version
        return
    }
    Write-Host "  Installing frida-tools via pip..." -ForegroundColor Gray
    pip install frida-tools 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  frida-tools done." -ForegroundColor Green
    } else {
        Write-Warning "  frida-tools installation failed. Try: pip install frida-tools"
    }
}

# ═══════════════════════════════════════════
# EXTRA TOOLS (.NET / YARA / UPX / Hashcat / CAPA / binwalk / pwntools / capstone / unicorn / angr)
# ═══════════════════════════════════════════

function Install-DnSpy {
    Write-Host "`n[Extra] dnSpy (.NET debugger/decompiler)" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\dnSpy"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $exe = Join-Path $dir "dnSpy.exe"
    if (Test-Path $exe) { Write-Host "  dnSpy already installed." -ForegroundColor Yellow; return }

    $url = Get-GitHubLatestAssetUrl -Repo "dnSpy/dnSpy" -Pattern "dnSpy-net.*\.zip"
    if (-not $url) { Write-Warning "  dnSpy release asset not found"; return }
    $zip = Join-Path $downloadsDir "dnspy.zip"
    Invoke-Download -Url $url -Output $zip
    Expand-Archive -Path $zip -DestinationPath $dir -Force
    New-ToolBat -Name "dnspy" -Target $exe
    Write-Host "  dnSpy done." -ForegroundColor Green
}

function Install-Yara {
    Write-Host "`n[Extra] YARA" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\yara"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $exe = Join-Path $dir "yara.exe"
    if (Test-Path $exe) { Write-Host "  YARA already installed." -ForegroundColor Yellow; return }

    # 优先用预编译二进制(避免 yara-python 在 Windows 上需要 VS 编译)
    # 尝试多个 release pattern 和 yara-X (Rust 重写版)
    $urls = @(
        @{ Repo = "VirusTotal/YARA";     Pattern = "yara-.*-win64.*\.zip" },
        @{ Repo = "VirusTotal/YARA";     Pattern = "yara-.*-windows.*\.zip" },
        @{ Repo = "VirusTotal/yara-X";   Pattern = "yara-x-.*-x86_64-pc-windows.*\.zip" },
        @{ Repo = "VirusTotal/yara-X";   Pattern = ".*windows.*\.zip" }
    )
    $url = $null
    foreach ($entry in $urls) {
        $url = Get-GitHubLatestAssetUrl -Repo $entry.Repo -Pattern $entry.Pattern
        if ($url) {
            Write-Host "  Found asset: $url" -ForegroundColor Gray
            break
        }
    }
    if ($url) {
        $zip = Join-Path $downloadsDir "yara.zip"
        Invoke-Download -Url $url -Output $zip
        Expand-Archive -Path $zip -DestinationPath $dir -Force
        $yaraExe = Get-ChildItem $dir -Recurse -Filter "yara*.exe" | Select-Object -First 1
        if ($yaraExe) { New-ToolBat -Name "yara" -Target $yaraExe.FullName }
        Write-Host "  YARA done." -ForegroundColor Green
        return
    }

    # fallback: yara-python via pip(60秒超时,避免 Windows 上需要 VS 编译卡住)
    Write-Host "  No prebuilt binary, trying yara-python via pip (60s timeout)..." -ForegroundColor Gray
    try {
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $job = Start-Job -ScriptBlock { pip install yara-python 2>&1 }
        if (Wait-Job $job -Timeout 60) {
            $output = Receive-Job $job
            if ($LASTEXITCODE -eq 0 -or $output -match "Successfully installed") {
                Write-Host "  yara-python installed (Python lib only, no yara.exe)." -ForegroundColor Yellow
            } else {
                Write-Warning "  yara-python pip install failed. Manual: https://github.com/VirusTotal/YARA/releases"
                Write-Host "  pip output: $output" -ForegroundColor Gray
            }
        } else {
            Stop-Job $job -Force
            Write-Warning "  yara-python pip install timed out (60s). Skipped."
            Write-Warning "  Manual: https://github.com/VirusTotal/YARA/releases"
        }
        Remove-Job $job -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Warning "  yara-python install error: $_"
    } finally {
        $ErrorActionPreference = $prevPref
    }
}

function Install-UPX {
    Write-Host "`n[Extra] UPX (universal packer/unpacker)" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\upx"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $exe = Join-Path $dir "upx.exe"
    if (Test-Path $exe) { Write-Host "  UPX already installed." -ForegroundColor Yellow; return }

    $url = Get-GitHubLatestAssetUrl -Repo "upx/upx" -Pattern "upx-.*-win64\.zip"
    if (-not $url) { Write-Warning "  UPX release asset not found"; return }
    $zip = Join-Path $downloadsDir "upx.zip"
    Invoke-Download -Url $url -Output $zip
    Expand-Archive -Path $zip -DestinationPath $dir -Force
    $upxExe = Get-ChildItem $dir -Recurse -Filter "upx.exe" | Select-Object -First 1
    if ($upxExe) { New-ToolBat -Name "upx" -Target $upxExe.FullName }
    Write-Host "  UPX done." -ForegroundColor Green
}

function Install-Hashcat {
    Write-Host "`n[Extra] hashcat" -ForegroundColor Cyan
    Write-Host "  WARNING: hashcat binaries may trigger AV heuristics." -ForegroundColor Yellow
    $dir = Join-Path $toolsDir "windows\hashcat"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $hashcatExe = Get-ChildItem $dir -Recurse -Filter "hashcat.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hashcatExe) {
        New-ToolBat -Name "hashcat" -Target $hashcatExe.FullName
        Write-Host "  hashcat already installed." -ForegroundColor Yellow
        return
    }

    $url = Get-GitHubLatestAssetUrl -Repo "hashcat/hashcat" -Pattern "hashcat-.*\.7z"
    if (-not $url) { Write-Warning "  hashcat release asset not found"; return }
    $archive = Join-Path $downloadsDir "hashcat.7z"
    Invoke-Download -Url $url -Output $archive
    # 需要 7z 解压;如果没有 7z,提示用户
    $sevenZip = Get-Command 7z -ErrorAction SilentlyContinue
    if (-not $sevenZip) {
        Write-Warning "  7z not found. Please extract $archive manually to $dir"
        return
    }
    & 7z x $archive "-o$dir" -y | Out-Null
    $hashcatExe = Get-ChildItem $dir -Recurse -Filter "hashcat.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hashcatExe) { New-ToolBat -Name "hashcat" -Target $hashcatExe.FullName }
    Write-Host "  hashcat done." -ForegroundColor Green
}

function Install-Capa {
    Write-Host "`n[Extra] CAPA (Mandiant capability detector)" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "windows\capa"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $exe = Join-Path $dir "capa.exe"
    if (Test-Path $exe) { Write-Host "  CAPA already installed." -ForegroundColor Yellow; return }

    $url = Get-GitHubLatestAssetUrl -Repo "mandiant/capa" -Pattern "capa-.*-windows.*\.zip"
    if (-not $url) { Write-Warning "  CAPA release asset not found"; return }
    $zip = Join-Path $downloadsDir "capa.zip"
    Invoke-Download -Url $url -Output $zip
    Expand-Archive -Path $zip -DestinationPath $dir -Force
    $capaExe = Get-ChildItem $dir -Recurse -Filter "capa*.exe" | Select-Object -First 1
    if ($capaExe) { New-ToolBat -Name "capa" -Target $capaExe.FullName }
    Write-Host "  CAPA done." -ForegroundColor Green
}

function Install-Binwalk {
    Write-Host "`n[Extra] binwalk (firmware/嵌入式提取)" -ForegroundColor Cyan
    $binwalkPath = Get-Command binwalk -ErrorAction SilentlyContinue
    if ($binwalkPath) { Write-Host "  binwalk already installed." -ForegroundColor Yellow; return }
    try {
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        pip install binwalk 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  binwalk done (pip)." -ForegroundColor Green
        } else {
            Write-Warning "  binwalk pip install failed. Try: pip install binwalk"
        }
    } catch {
        Write-Warning "  binwalk install error: $_"
    } finally {
        $ErrorActionPreference = $prevPref
    }
}

function Install-Pwntools {
    Write-Host "`n[Extra] pwntools (CTF pwn)" -ForegroundColor Cyan
    $pwntoolsPath = Get-Command pwn -ErrorAction SilentlyContinue
    if ($pwntoolsPath) { Write-Host "  pwntools already installed." -ForegroundColor Yellow; return }
    try {
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        pip install pwntools 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  pwntools done (pip)." -ForegroundColor Green
        } else {
            Write-Warning "  pwntools pip install failed (Windows support is partial)."
        }
    } catch {
        Write-Warning "  pwntools install error: $_"
    } finally {
        $ErrorActionPreference = $prevPref
    }
}

function Install-PythonRevLibs {
    Write-Host "`n[Extra] Python 逆向库 (capstone/unicorn/angr)" -ForegroundColor Cyan
    try {
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        foreach ($pkg in @("capstone","unicorn","angr")) {
            Write-Host "  installing $pkg..." -ForegroundColor Gray
            pip install $pkg 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Host "    $pkg OK" -ForegroundColor Green
            } else {
                Write-Host "    $pkg FAILED" -ForegroundColor Red
            }
        }
    } catch {
        Write-Warning "  Python rev libs install error: $_"
    } finally {
        $ErrorActionPreference = $prevPref
    }
}

# ═══════════════════════════════════════════
# CTF WEBSITE TOOLS
# ═══════════════════════════════════════════

function Install-Sqlmap {
    Write-Host "`n[CTF] sqlmap" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "ctf-website\sqlmap"
    $script = Join-Path $dir "sqlmap.py"
    if (-not (Test-Path -LiteralPath $script)) {
        if (Test-Path -LiteralPath $dir) {
            $tmp = Join-Path (Split-Path -Parent $dir) ("sqlmap.__clone_" + [guid]::NewGuid().ToString("N"))
            Invoke-GitClone -Url "https://github.com/sqlmapproject/sqlmap.git" -Path $tmp
            if (Test-Path -LiteralPath (Join-Path $tmp "sqlmap.py")) {
                Copy-Item -Path (Join-Path $tmp "*") -Destination $dir -Recurse -Force
                Remove-Item -LiteralPath $tmp -Recurse -Force
            } else {
                Write-Warning "  sqlmap clone did not produce sqlmap.py; keeping existing directory."
            }
        } else {
            Invoke-GitClone -Url "https://github.com/sqlmapproject/sqlmap.git" -Path $dir
        }
    }
    New-ToolBat -Name "sqlmap" -Target (Join-Path $dir "sqlmap.py")
    Write-Host "  sqlmap done." -ForegroundColor Green
}

function Install-Dirsearch {
    Write-Host "`n[CTF] dirsearch" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "ctf-website\dirsearch"
    Invoke-GitClone -Url "https://github.com/maurosoria/dirsearch.git" -Path $dir
    pip install -r (Join-Path $dir "requirements.txt") 2>&1 | Out-Null
    New-ToolBat -Name "dirsearch" -Target (Join-Path $dir "dirsearch.py")
    Write-Host "  dirsearch done." -ForegroundColor Green
}

function Install-JwtTool {
    Write-Host "`n[CTF] jwt_tool" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "ctf-website\jwt_tool"
    Invoke-GitClone -Url "https://github.com/ticarpi/jwt_tool.git" -Path $dir
    New-ToolBat -Name "jwt_tool" -Target (Join-Path $dir "jwt_tool.py")
    Write-Host "  jwt_tool done." -ForegroundColor Green
}

function Install-Tplmap {
    Write-Host "`n[CTF] tplmap" -ForegroundColor Cyan
    $dir = Join-Path $toolsDir "ctf-website\tplmap"
    Invoke-GitClone -Url "https://github.com/epinna/tplmap.git" -Path $dir
    # tplmap 依赖较旧,Python 3.12+ 可能装不上;失败不阻塞 wrapper 生成
    try {
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        pip install -r (Join-Path $dir "requirements.txt") 2>&1 | Out-Null
    } catch {
        Write-Host "  WARNING: pip install tplmap deps failed (Python 3.12+ compat issue)." -ForegroundColor Yellow
        Write-Host "           tplmap.py still works for basic SSTI detection without deps." -ForegroundColor Yellow
    } finally {
        $ErrorActionPreference = $prevPref
    }
    New-ToolBat -Name "tplmap" -Target (Join-Path $dir "tplmap.py")
    Write-Host "  tplmap done." -ForegroundColor Green
}

function Install-ExploitDB {
    Write-Host "`n[CTF] exploitdb (searchsploit)" -ForegroundColor Cyan
    Write-Host "  WARNING: exploitdb contains PoC exploit code (webshell samples)." -ForegroundColor Red
    Write-Host "  WARNING: Antivirus (Huorong/Defender) will flag as Backdoor/PHP.WebShell." -ForegroundColor Red
    Write-Host "  WARNING: These are official exploit-db PoC samples, NOT real backdoors." -ForegroundColor Red
    Write-Host "  Action: whitelist the target dir in AV, or use -SkipExploitDB, or use online:" -ForegroundColor Yellow
    Write-Host "          https://www.exploit-db.com/" -ForegroundColor Yellow

    if ($SkipExploitDB) {
        Write-Host "  [-SkipExploitDB] Skipping local clone. Use online https://www.exploit-db.com/" -ForegroundColor Yellow
        return
    }

    $dir = Join-Path $toolsDir "ctf-website\exploitdb"
    Invoke-GitClone -Url "https://gitlab.com/exploit-database/exploitdb.git" -Path $dir -Shallow $false
    New-ToolBat -Name "searchsploit" -Target (Join-Path $dir "searchsploit")
    Write-Host "  exploitdb done. If AV deletes files, run 'git restore .' in $dir" -ForegroundColor Green
}

function Install-Nmap {
    Write-Host "`n[CTF] nmap" -ForegroundColor Cyan
    Write-Host "  nmap requires manual installation." -ForegroundColor Yellow
    Write-Host "  Download from: https://nmap.org/download.html" -ForegroundColor Yellow
    Write-Host "  After install, the 'nmap' command should be in PATH." -ForegroundColor Yellow
}

function Install-Burp {
    Write-Host "`n[CTF] Burp Suite" -ForegroundColor Cyan
    Write-Host "  Burp Suite requires manual download from PortSwigger." -ForegroundColor Yellow
    Write-Host "  Community Edition: https://portswigger.net/burp/releases" -ForegroundColor Yellow
    Write-Host "  Download burpsuite_community_*.jar -> tools/ctf-website/burp/" -ForegroundColor Yellow
}

# ═══════════════════════════════════════════
# GO TOOLS
# ═══════════════════════════════════════════

function Install-GoTool {
    param([string]$Name, [string]$InstallCmd, [string]$ReleaseRepo)
    Write-Host "  [$Name]" -ForegroundColor Cyan
    $binDir = Join-Path $toolsDir "ctf-website\bin"
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null

    $exePath = Join-Path $binDir "$Name.exe"

    # Try go install first
    $go = Get-Command go -ErrorAction SilentlyContinue
    if ($go) {
        Write-Host "    Installing via go..." -ForegroundColor Gray
        Invoke-Expression $InstallCmd 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $gopath = go env GOPATH
            $src = Join-Path $gopath "bin\$Name.exe"
            if (Test-Path $src) {
                Copy-Item $src $exePath -Force
                New-ToolBat -Name $Name -Target $exePath
                Write-Host "    $Name done." -ForegroundColor Green
                return
            }
        }
    }

    # Fallback: download release binary
    if ($ReleaseRepo) {
        Write-Host "    go not found, downloading pre-built binary..." -ForegroundColor Yellow
        # 尝试多种命名 pattern (不同项目命名格式不同)
        $patterns = @(
            "${Name}_.*_windows_amd64\.zip",
            "${Name}_.*_windows_386\.zip",
            "${Name}_.*_Windows_amd64\.zip",
            "${Name}_.*_Windows_x86_64\.zip",
            "${Name}_.*_Windows_i386\.zip",
            "${Name}-.*-windows-amd64\.zip",
            "${Name}-.*-windows\.zip",
            "${Name}_.*_windows_amd64\.exe",
            "${Name}-.*-windows-amd64\.exe"
        )
        $url = $null
        foreach ($p in $patterns) {
            $url = Get-GitHubLatestAssetUrl -Repo $ReleaseRepo -Pattern $p
            if ($url) { break }
        }
        if ($url) {
            # BUG 修复: 根据 URL 扩展名决定临时文件名, 否则 $tmp 无扩展名导致 ZIP 检测失败
            $ext = if ($url -match '\.zip$') { '.zip' }
                   elseif ($url -match '\.exe$') { '.exe' }
                   else { '' }
            $tmp = Join-Path $downloadsDir "$Name-latest$ext"
            Invoke-Download -Url $url -Output $tmp
            if ($tmp -match '\.zip$') {
                # ZIP: 解压到 bin 目录
                Expand-Archive -Path $tmp -DestinationPath $binDir -Force
                # 解压后 exe 可能不在 bin 根目录(有些 zip 有子目录), 需要查找
                $extractedExe = Get-ChildItem $binDir -Recurse -Filter "$Name.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($extractedExe) {
                    if ($extractedExe.FullName -ne $exePath) {
                        Copy-Item $extractedExe.FullName $exePath -Force
                    }
                } else {
                    Write-Warning "    $Name.exe not found after extracting ZIP"
                }
            } else {
                # .exe 或其他: 直接复制
                Copy-Item $tmp $exePath -Force
            }
            # 最终验证 exe 是否为有效 PE (防止 ZIP 被误命名为 .exe)
            if (Test-Path $exePath) {
                $firstBytes = [System.IO.File]::ReadAllBytes($exePath)[0..1]
                if ($firstBytes[0] -ne 0x4D -or $firstBytes[1] -ne 0x5A) {
                    Write-Warning "    $Name.exe is not a valid PE (M.Z magic). Got: $(($firstBytes | ForEach-Object { '{0:X2}' -f $_ }) -join ' ')"
                }
            }
            New-ToolBat -Name $Name -Target $exePath
            Write-Host "    $Name done." -ForegroundColor Green
        } else {
            Write-Warning "    Could not find release for $Name"
        }
    }
}

function Install-GoTools {
    Write-Host "`n[Go Tools]" -ForegroundColor Cyan
    Install-GoTool -Name "ffuf" `
        -InstallCmd "go install github.com/ffuf/ffuf/v2@latest" `
        -ReleaseRepo "ffuf/ffuf"

    Install-GoTool -Name "gobuster" `
        -InstallCmd "go install github.com/OJ/gobuster/v3@latest" `
        -ReleaseRepo "OJ/gobuster"

    Install-GoTool -Name "httpx" `
        -InstallCmd "go install github.com/projectdiscovery/httpx/cmd/httpx@latest" `
        -ReleaseRepo "projectdiscovery/httpx"

    Install-GoTool -Name "nuclei" `
        -InstallCmd "go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest" `
        -ReleaseRepo "projectdiscovery/nuclei"

    Install-GoTool -Name "katana" `
        -InstallCmd "go install github.com/projectdiscovery/katana/cmd/katana@latest" `
        -ReleaseRepo "projectdiscovery/katana"
}

# ═══════════════════════════════════════════
# COMMON TOOLS
# ═══════════════════════════════════════════

function Install-Ghidra {
    Write-Host "`n[Common] Ghidra" -ForegroundColor Cyan
    Write-Host "  Ghidra requires manual download." -ForegroundColor Yellow
    Write-Host "  Download from: https://github.com/NationalSecurityAgency/ghidra/releases" -ForegroundColor Yellow
    Write-Host "  Extract to: tools/common/ghidra_*/" -ForegroundColor Yellow
}

function Install-Maven {
    Write-Host "`n[Common] Apache Maven" -ForegroundColor Cyan
    $url = "https://dlcdn.apache.org/maven/maven-3/3.9.9/binaries/apache-maven-3.9.9-bin.zip"
    $dir = Join-Path $toolsDir "common\apache-maven-3.9.9"
    if (Test-Path $dir) {
        Write-Host "  Maven already installed, skipping." -ForegroundColor Yellow
        return
    }

    $zip = Join-Path $downloadsDir "maven.zip"
    Invoke-Download -Url $url -Output $zip
    Write-Host "  Extracting Maven..." -ForegroundColor Gray
    Expand-Archive -Path $zip -DestinationPath (Join-Path $toolsDir "common") -Force
    Write-Host "  Maven done." -ForegroundColor Green
}

# ═══════════════════════════════════════════
# MCP SKILLS
# ═══════════════════════════════════════════

function Install-McpSkills {
    Write-Host "`n[Skills] MCP Servers" -ForegroundColor Cyan
    $coreProject = Join-Path $toolsDir "skills\mcp\ReverseLabToolsMCP"
    if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
        throw "uv is required for ReverseLabToolsMCP. Install from https://docs.astral.sh/uv/"
    }
    & uv sync --project $coreProject
    if ($LASTEXITCODE -ne 0) { throw "ReverseLabToolsMCP dependency installation failed" }
    Write-Host "  ReverseLabToolsMCP ready." -ForegroundColor Green
    Write-Host "  Optional GhidraMCP/JSHookMCP are not enabled by default." -ForegroundColor Yellow
    Write-Host "  Follow tools/skills/mcp/<name>/README.md, then merge .mcp.optional.example.json." -ForegroundColor Yellow
}

# ═══════════════════════════════════════════
# MAIN DISPATCH
# ═══════════════════════════════════════════

Write-Host @"

╔═══════════════════════════════════════════╗
║     ReverseLab Tool Installer            ║
╚═══════════════════════════════════════════╝

"@ -ForegroundColor Magenta

# Check prerequisites
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Warning "git not found. Some tools require git." }
if (-not (Get-Command python -ErrorAction SilentlyContinue)) { Write-Warning "python not found. Some CTF tools require Python." }
if (-not (Get-Command java -ErrorAction SilentlyContinue)) { Write-Warning "java not found. Some Android tools require Java." }

$installAndroid = $All -or $Android
$installWindows = $All -or $Windows
$installCTF = $All -or $CTF
$installCommon = $All -or $Common
$installSkills = $All -or $Skills
$installGoTools = $All -or $GoTools
$installExtra = $All -or $Extra

if ($installAndroid) {
    Write-Host "`n═══ Android Tools ═══" -ForegroundColor Magenta
    Install-Apktool
    Install-Jadx
    Install-UberApkSigner
}

if ($installWindows) {
    Write-Host "`n═══ Windows Tools ═══" -ForegroundColor Magenta
    Install-Cutter
    Install-PEBear
    Install-DiE
    Install-HxD
    Install-X64dbg
    Install-Scylla
    Install-Procmon
    Install-ProcDump
    Install-FridaDesktop
}

if ($installCTF) {
    Write-Host "`n═══ Web CTF Tools ═══" -ForegroundColor Magenta
    Install-Sqlmap
    Install-Dirsearch
    Install-JwtTool
    Install-Tplmap
    Install-ExploitDB
    Install-Nmap
    Install-Burp
}

if ($installGoTools) {
    Write-Host "`n═══ Go Tools ═══" -ForegroundColor Magenta
    Install-GoTools
}

if ($installExtra) {
    Write-Host "`n═══ Extra Tools (.NET / YARA / UPX / Hashcat / CAPA / binwalk / pwntools / capstone / unicorn / angr) ═══" -ForegroundColor Magenta
    Install-DnSpy
    Install-Yara
    Install-UPX
    Install-Hashcat
    Install-Capa
    Install-Binwalk
    Install-Pwntools
    Install-PythonRevLibs
}

if ($installCommon) {
    Write-Host "`n═══ Common Tools ═══" -ForegroundColor Magenta
    Install-Ghidra
    Install-Maven
}

if ($installSkills) {
    Write-Host "`n═══ MCP Skills ═══" -ForegroundColor Magenta
    Install-McpSkills
}

Write-Host @"

═══════════════════════════════════════════
  Installation complete!
  Wrappers created in: tools/bin/
  Run 'python scripts/misc/ai_toolcheck.py' to verify.
═══════════════════════════════════════════

"@ -ForegroundColor Green

& (Join-Path $PSScriptRoot "bootstrap.ps1") -Force | Out-Null
