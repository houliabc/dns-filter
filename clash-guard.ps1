# clash-guard.ps1 — 检查代理层规则是否被客户端订阅刷新冲掉，缺了就自动补回
param(
    [string]$ConfigPath = (Join-Path $env:APPDATA 'mojie\config.yaml'),
    [string]$ApiBase = 'http://127.0.0.1:8765',
    [string]$RuleTag = 'blocked-sites',
    [string]$RulesPath = './rules/blocked.yaml',
    [string]$ClashBlockScript = (Join-Path $PSScriptRoot 'clash-block.ps1')
)

if (-not (Test-Path -LiteralPath $ConfigPath)) { exit 0 }

$txt = [IO.File]::ReadAllText($ConfigPath)
$need = @("RULE-SET,$RuleTag,REJECT")
$missing = @($need | Where-Object { $txt -notmatch [regex]::Escape($_) })

if ($missing.Count -eq 0) { exit 0 }

& $ClashBlockScript -ConfigPath $ConfigPath -ApiBase $ApiBase -RuleTag $RuleTag -RulesPath $RulesPath | Out-Null