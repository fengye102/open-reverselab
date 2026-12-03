[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [ValidateSet('Block','Remove','Status','Verify')]
    [string]$Action = 'Status',
    [Parameter(Mandatory=$true)] [string]$Root
)

$ErrorActionPreference = 'Stop'
$rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\')
if (-not (Test-Path -LiteralPath $rootFull -PathType Container)) { throw "MuMu root not found: $rootFull" }

$targets = @(
    'MuMuNxMain.exe', 'MuMuNxService.exe', 'MuMuNxUpdater.exe',
    'MuMuRemoteBackend.exe', 'MuMuRemoteService.exe', 'MumuRemoteHealthd.exe',
    'MuMuStatisticsReporter.exe', 'mumu-cli.exe', 'MuMuManager.exe', 'aria2.exe'
)
$rulePrefix = 'OpenReverseLab-MuMu-CloudBlock-'

foreach ($name in $targets) {
    $path = Join-Path $rootFull $name
    $ruleName = $rulePrefix + $name
    if ($Action -eq 'Block') {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
        if ($existing) { Set-NetFirewallRule -DisplayName $ruleName -Enabled True -Action Block }
        elseif ($PSCmdlet.ShouldProcess($path, "Block outbound network")) {
            New-NetFirewallRule -DisplayName $ruleName -Direction Outbound -Program $path -Action Block -Profile Any -Enabled True -Description 'Reversible MuMu cloud isolation; preserves local cached configuration.' | Out-Null
        }
    } elseif ($Action -eq 'Remove') {
        if ($PSCmdlet.ShouldProcess($ruleName, 'Remove firewall rule')) {
            Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
        }
    } elseif ($Action -eq 'Status') {
        Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue |
            Select-Object DisplayName,Enabled,Direction,Action,Profile | Format-Table -AutoSize
    }
}

if ($Action -eq 'Verify') {
    Write-Output '== Firewall rules =='
    netsh advfirewall firewall show rule name=all |
        Select-String -Pattern $rulePrefix

    Write-Output '== MuMu processes =='
    $procs = Get-Process | Where-Object { $_.Path -like ($rootFull + '*') }
    $procs | Select-Object Id,ProcessName,Path,StartTime | Format-Table -AutoSize

    Write-Output '== MuMu TCP sockets =='
    $ids = @($procs.Id)
    if ($ids.Count -gt 0) {
        netstat -ano | Select-String -Pattern (($ids -join '|') + '$')
    } else {
        Write-Output 'No running MuMu process; socket verification deferred.'
    }

    $cfg = Join-Path (Split-Path $rootFull) 'configs\main\nx_main.json'
    if (Test-Path -LiteralPath $cfg) {
        Write-Output '== Local membership cache =='
        $json = Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json
        [pscustomobject]@{
            is_member_theme = $json.nxmain.is_member_theme
            logged_in_user_member_type = $json.nxmain.last_use.logged_in_user_member_type
            device_member_status = $json.nxmain.member_status.last_info.device_member_status
        } | Format-List
    }
}
