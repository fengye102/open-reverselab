[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)] [string]$Root
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Root -PathType Container)) { throw "Root not found: $Root" }

Write-Output "== PE signatures and hashes =="
Get-ChildItem -LiteralPath $Root -Recurse -File -Force |
    Where-Object { $_.Extension -in '.exe','.dll','.sys' } |
    ForEach-Object {
        $sig = Get-AuthenticodeSignature -LiteralPath $_.FullName
        $hash = Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256
        [pscustomobject]@{ Path=$_.FullName; Length=$_.Length; LastWriteTime=$_.LastWriteTime; Signature=$sig.Status; SHA256=$hash.Hash }
    } | Sort-Object Signature,LastWriteTime | Format-Table -AutoSize

Write-Output "== Running MuMu processes =="
$procs = Get-Process | Where-Object { $_.Path -like ($Root.TrimEnd('\') + '*') }
$procs | Select-Object Id,ProcessName,Path,StartTime | Format-Table -AutoSize
foreach ($p in $procs) {
    Write-Output ("-- modules outside root for PID {0} --" -f $p.Id)
    try {
        $p.Modules | Where-Object {
            $_.FileName -notlike ($Root.TrimEnd('\') + '*') -and
            $_.FileName -notlike 'C:\Windows\*' -and
            $_.FileName -notlike 'C:\Program Files*'
        } | Select-Object ModuleName,FileName,FileVersion | Format-Table -AutoSize
    } catch { Write-Warning $_.Exception.Message }
}

$cfg = Join-Path (Split-Path $Root) 'configs\main\nx_main.json'
if (Test-Path -LiteralPath $cfg) {
    Write-Output "== Local membership cache (values only) =="
    $json = Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json
    [pscustomobject]@{
        is_member_theme = $json.nxmain.is_member_theme
        logged_in_user_member_type = $json.nxmain.last_use.logged_in_user_member_type
        device_member_status = $json.nxmain.member_status.last_info.device_member_status
    } | Format-List
}
