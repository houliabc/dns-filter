<#
  dns-control.ps1 — 一键开关本机 AdGuard Home DNS 过滤

  用法:
    .\dns-control.ps1 on     [-InterfaceAlias WLAN] [-UpstreamDns 223.5.5.5]
    .\dns-control.ps1 off    [-InterfaceAlias WLAN]
    .\dns-control.ps1 status [-InterfaceAlias WLAN] [-Password <admin密码>]

  说明:
    - AdGuardHome.exe 需自行从官方 Release 下载，放到 -WorkDir 指定的目录。
    - 首次运行前，把 AdGuardHome.template.yaml 复制为 AdGuardHome.yaml 并按需修改，
      或在 Web 界面完成初始化后由 AdGuard Home 自动生成配置。
    - 网页管理密码请通过 Web 界面设置；查询状态时可用环境变量 ADGUARD_PASSWORD 传入，
      不要把密码写进脚本或提交到 Git。
#>
param(
    [Parameter(Position = 0)]
    [ValidateSet('on', 'off', 'status')]
    [string]$Action = 'status',

    [string]$WorkDir = (Join-Path $PSScriptRoot 'AdGuardHome'),
    [string]$InterfaceAlias = 'WLAN',
    [string]$ListenAddress = '127.0.0.1',
    [int]$WebPort = 3000,
    [string]$UpstreamDns = '',
    [string]$FallbackDns = '',
    [string]$Username = 'admin',
    [string]$Password = $env:ADGUARD_PASSWORD
)

$ErrorActionPreference = 'Stop'

$exe = Join-Path $WorkDir 'AdGuardHome.exe'
$cfg = Join-Path $WorkDir 'AdGuardHome.yaml'
$webAddr = "${ListenAddress}:${WebPort}"

function Get-DnsServers {
    try {
        return (Get-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -AddressFamily IPv4).ServerAddresses -join ','
    } catch {
        return "读取失败: $($_.Exception.Message)"
    }
}

switch ($Action) {
    'on' {
        if (-not (Test-Path -LiteralPath $exe)) {
            throw "找不到 AdGuardHome.exe：$exe（请先从官方 Release 下载并放到该目录）"
        }
        if (-not (Test-Path -LiteralPath $cfg)) {
            throw "找不到配置文件：$cfg（请先把 AdGuardHome.template.yaml 复制为 AdGuardHome.yaml）"
        }

        if (-not (Get-Process -Name AdGuardHome -ErrorAction SilentlyContinue)) {
            Start-Process -FilePath $exe -ArgumentList @(
                '-c', $cfg,
                '-w', $WorkDir,
                '--web-addr', $webAddr,
                '--no-check-update'
            ) -WindowStyle Hidden
            Start-Sleep -Seconds 5
        }

        $servers = @($ListenAddress)
        if ($FallbackDns) { $servers += $FallbackDns }
        Set-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -ServerAddresses $servers
        Clear-DnsClientCache
        $extra = if ($FallbackDns) { "，备用 DNS $FallbackDns" } else { '' }
        "已开启：本机 DNS 已指向 $ListenAddress$extra"
    }

    'off' {
        Get-Process -Name AdGuardHome -ErrorAction SilentlyContinue | Stop-Process -Force
        if ($UpstreamDns) {
            Set-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -ServerAddresses @($UpstreamDns)
            Clear-DnsClientCache
            "已关闭：AdGuard Home 进程已停止，本机 DNS 恢复为 $UpstreamDns"
        } else {
            "已关闭：AdGuard Home 进程已停止；未提供 -UpstreamDns，未修改网卡 DNS，请按需手动设置"
        }
    }

    'status' {
        $proc = Get-Process -Name AdGuardHome -ErrorAction SilentlyContinue
        "AdGuard 进程: " + $(if ($proc) { "运行中 (" + [math]::Round(($proc | Measure-Object WorkingSet64 -Sum).Sum / 1MB) + " MB)" } else { '未运行' })
        "网卡 ${InterfaceAlias} DNS: $(Get-DnsServers)"

        if ($Password) {
            try {
                $token = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${Username}:${Password}"))
                $headers = @{ Authorization = "Basic $token" }
                $s = Invoke-RestMethod -Uri "http://${webAddr}/control/filtering/status" -Headers $headers -TimeoutSec 5
                $total = ($s.filters | Measure-Object -Property rules_count -Sum).Sum
                "AdGuard 规则总数: $total"
            } catch {
                "AdGuard 规则状态: 查询失败（请检查 Web 端口与密码）"
            }
        } else {
            'AdGuard 规则状态: 未提供 ADGUARD_PASSWORD，跳过 API 查询'
        }
    }
}