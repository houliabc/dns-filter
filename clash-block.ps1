<#
  clash-block.ps1 — 在 Clash 配置中挂载本地屏蔽规则集并重载
  用法:
    .\clash-block.ps1
    .\clash-block.ps1 -Remove
    .\clash-block.ps1 -ExtraRules 'DOMAIN-SUFFIX,douyin.com,REJECT','DOMAIN-SUFFIX,x.com,REJECT'

  说明:
    - 默认读取 $env:APPDATA\mojie\config.yaml；如你的客户端不同，请用 -ConfigPath 指定。
    - 需要在客户端外部控制中开启 REST API（默认 http://127.0.0.1:8765）。
    - 本地规则文件（默认 ./rules/blocked.yaml，相对客户端工作目录）需自行准备，格式：
        payload:
          - DOMAIN-SUFFIX,example.com
          - DOMAIN-KEYWORD,example
#>
param(
    [switch]$Remove,
    [string]$ConfigPath = (Join-Path $env:APPDATA 'mojie\config.yaml'),
    [string]$ApiBase = 'http://127.0.0.1:8765',
    [string]$RuleTag = 'blocked-sites',
    [string]$RulesPath = './rules/blocked.yaml',
    [string[]]$ExtraRules = @()
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $ConfigPath)) { throw "找不到 Clash 配置: $ConfigPath" }
$lines = [System.Collections.Generic.List[string]]([IO.File]::ReadAllLines($ConfigPath))

$extra = @("RULE-SET,$RuleTag,REJECT") + $ExtraRules

function Get-LineIndex([string]$text) {
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -eq $text) { return $i }
    }
    return -1
}

if ($Remove) {
    $keep = New-Object System.Collections.Generic.List[string]
    $skip = 0
    foreach ($l in $lines) {
        if ($skip -gt 0) { $skip--; continue }
        if ($l -eq "  ${RuleTag}:") { $skip = 3; continue }
        if ($l.Trim().StartsWith('- ') -and ($extra -contains $l.Trim().Substring(2))) { continue }
        $keep.Add($l)
    }
    [IO.File]::WriteAllLines($ConfigPath, $keep, (New-Object System.Text.UTF8Encoding($false)))
} else {
    if ($lines -notcontains 'rule-providers:') {
        $ri = Get-LineIndex 'rules:'
        if ($ri -lt 0) { throw '配置里没有 rules: 段' }
        $lines.InsertRange($ri, [System.Collections.Generic.List[string]]@(
            'rule-providers:',
            "  ${RuleTag}:",
            '    type: file',
            '    behavior: classical',
            "    path: $RulesPath"
        ))
    } elseif ($lines -notcontains "  ${RuleTag}:") {
        $pi = Get-LineIndex 'rule-providers:'
        $lines.InsertRange($pi + 1, [System.Collections.Generic.List[string]]@(
            "  ${RuleTag}:",
            '    type: file',
            '    behavior: classical',
            "    path: $RulesPath"
        ))
    }

    $ri = Get-LineIndex 'rules:'
    $pos = $ri + 1
    foreach ($r in $extra) {
        $hit = @($lines | Where-Object { $_.Trim() -eq "- $r" }).Count
        if ($hit -eq 0) {
            $lines.Insert($pos, "  - $r")
            $pos++
        }
    }
    [IO.File]::WriteAllLines($ConfigPath, $lines, (New-Object System.Text.UTF8Encoding($false)))
}

try {
    Invoke-RestMethod -Uri "$ApiBase/configs?force=true" -Method Put -Body (@{ path = $ConfigPath } | ConvertTo-Json) -ContentType 'application/json' -TimeoutSec 30 | Out-Null
} catch {
    "重载失败（客户端可能没开或未开启外部控制）: " + $_.Exception.Message
    exit 1
}
Start-Sleep -Seconds 6

try {
    $r = Invoke-RestMethod -Uri "$ApiBase/providers/rules" -TimeoutSec 10
    $count = $r.providers.$RuleTag.ruleCount
    if ($null -ne $count) { "规则集 ${RuleTag} 条数: $count" } else { "规则集 ${RuleTag} 状态: 未返回 ruleCount" }
} catch {
    "状态查询失败: " + $_.Exception.Message
}