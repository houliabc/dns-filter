# DNS 过滤 · AdGuard Home + Clash 规则双保险

一套本机 Windows 上网过滤的**配置与开关脚本**：用 AdGuard Home 做本地 DNS 过滤，再给走代理的流量加一层 Clash 规则兜底，并提供 `dns-control.ps1` / `clash-block.ps1` / `clash-guard.ps1` 三个 PowerShell 脚本负责启停、挂载与自动补规则。

> 本项目由个人本地配置整理而来，**不是从零实现的 DNS 软件**：AdGuard Home、Clash 及其规则/清单均属于各自作者；本仓库只包含自制的开关与规则挂载脚本、脱敏后的配置模板和说明文档，不包含任何第三方二进制、账号密码、日志或查询记录。

## 🖼 架构与用法速览

![dns-filter 三层结构与脚本用法速览](https://houlir2.dpdns.org/2026/12/dbe1f10151e45696674f51bc49e2b5fc.png)

> 上图为仓库结构、过滤分层与三个脚本的用法速览图，不包含任何本机配置或运行日志。

## 🧩 为什么需要两层

| 层 | 组件 | 拦什么 | 为什么需要 |
| --- | --- | --- | --- |
| 1 | AdGuard Home 本地 DNS（`127.0.0.1:53`） | 所有走系统 DNS 的程序：浏览器、内置浏览器、客户端网页等 | 在域名解析阶段直接返回空结果，覆盖大部分场景 |
| 2 | Clash 规则集（`RULE-SET → REJECT`） | 走代理的流量（系统代理 / 代理客户端） | 代理客户端通常在远端解析 DNS，DNS 拦截对代理流量无效，必须在代理层再挂一次规则 |
| 3 | hosts（可选） | AdGuard 未启动时的兜底 | Windows 系统 hosts 优先级高，可作为最后一道保险 |

## 📦 仓库内容

```text
dns-filter/
├─ AdGuardHome.template.yaml   # 脱敏配置模板：上游 DNS、监听地址、示例过滤清单
├─ dns-control.ps1             # 一键开启 / 关闭 / 查看本机 AdGuard Home 与网卡 DNS
├─ clash-block.ps1             # 向 Clash 配置挂载本地规则集并重载（幂等，可 -Remove）
├─ clash-guard.ps1             # 检查 RULE-SET 是否被订阅刷新冲掉，缺了自动补回
├─ .gitignore                  # 忽略二进制、配置、日志、查询数据库
├─ LICENSE                     # MIT（仅覆盖本仓库自制脚本与文档）
└─ README.md
```

**仓库不包含**：`AdGuardHome.exe`、`AdGuardHome.yaml`（含密码 hash）、查询日志 `querylog.json`、统计数据库 `stats.db`、Clash 配置备份、任何第三方屏蔽清单原文。这些都需要你在本地自行准备或生成。

## 📋 运行前提

1. Windows 10 / 11，系统自带 Windows PowerShell 5.1 即可；修改网卡 DNS 需要**管理员权限**的 PowerShell。
2. 从 [AdGuardHome Releases](https://github.com/AdguardTeam/AdGuardHome/releases) 下载 Windows amd64 压缩包，把 `AdGuardHome.exe` 解压到 `AdGuardHome\` 目录。
3. 可选：已安装并运行 Clash 内核客户端，且开启了 REST API（下面默认 `http://127.0.0.1:8765`）；如你的客户端目录/端口不同，用脚本参数覆盖。
4. 可选：准备自己的过滤清单。过滤规则来源请遵守对应项目的许可证与使用条款。

目录结构：

```text
dns-filter/
├─ dns-control.ps1
├─ clash-block.ps1
├─ clash-guard.ps1
├─ AdGuardHome.template.yaml
└─ AdGuardHome/
   ├─ AdGuardHome.exe        # 自行下载，不入库
   ├─ AdGuardHome.yaml       # 由模板复制或首次运行生成，不入库
   └─ data/                  # AdGuard Home 运行时数据，不入库
```

## 🚀 快速开始

### 1. 准备 AdGuard Home 配置

把模板复制为 `AdGuardHome\AdGuardHome.yaml`，按自己的网络环境修改 `dns.upstream_dns` 和 `dns.bootstrap_dns`（模板默认使用 `223.5.5.5`，可换成你信任的上游）：

```powershell
New-Item -ItemType Directory -Force -Path .\AdGuardHome | Out-Null
Copy-Item .\AdGuardHome.template.yaml .\AdGuardHome\AdGuardHome.yaml
```

> 也可以不放模板，直接启动 `AdGuardHome.exe` 走首次初始化向导，由它在 `AdGuardHome\` 下自动生成配置与默认密码。管理界面默认只监听 `127.0.0.1:3000`，不会暴露到局域网。

模板默认关闭了查询日志和统计（`querylog.enabled: false`、`statistics.enabled: false`），需要排障时可在 Web 界面或 YAML 中再打开。

### 2. 开关 DNS 过滤

以管理员身份打开 PowerShell，进入本目录：

```powershell
# 开启：后台启动 AdGuardHome.exe，并把指定网卡的 DNS 指向 127.0.0.1
.\dns-control.ps1 on -InterfaceAlias 'WLAN'

# 查看状态（可选传入管理密码以查询规则总数）
$env:ADGUARD_PASSWORD = '你的管理密码'
.\dns-control.ps1 status -InterfaceAlias 'WLAN'

# 关闭：停止 AdGuardHome 进程，并把网卡 DNS 恢复为指定上游
.\dns-control.ps1 off -InterfaceAlias 'WLAN' -UpstreamDns '223.5.5.5'
```

常用参数：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `-InterfaceAlias` | `WLAN` | 要修改 DNS 的网卡名称，可用 `Get-NetAdapter` 查看 |
| `-ListenAddress` | `127.0.0.1` | AdGuard Home 监听地址；只建议保持本机回环 |
| `-WebPort` | `3000` | AdGuard Home 管理界面端口 |
| `-UpstreamDns` | 空 | `off` 时恢复网卡使用的上游 DNS；不填则不改网卡 DNS |
| `-FallbackDns` | 空 | `on` 时附加的备用 DNS；留空表示只用本机 AdGuard |
| `-Password` | `$env:ADGUARD_PASSWORD` | 仅用于 `status` 调 API；不要把密码写进脚本 |

管理界面：<http://127.0.0.1:3000>。首次启动后请在界面里设置管理员账号密码，再在「过滤器 → DNS 封锁清单」添加你需要的清单，在「自定义规则」里添加自己的放行/屏蔽规则：

```text
||example.com^        # 屏蔽 example.com 及其子域
@@||example.com^      # 放行
||*keyword*^          # 关键词规则
```

### 3. 给 Clash 加代理层兜底（可选）

先确认代理客户端的工作目录里有 `rules/blocked.yaml`（路径由 `-RulesPath` 指定，相对于客户端工作目录），内容为 classical 规则集：

```yaml
payload:
  - DOMAIN-SUFFIX,example.com
  - DOMAIN-KEYWORD,example-keyword
```

运行脚本把规则集与额外规则挂到 Clash 配置的 `rule-providers` 和 `rules` 顶部，并调用 REST API 重载：

```powershell
# 应用 / 补齐（幂等）
.\clash-block.ps1

# 追加额外的单条规则（可选）
.\clash-block.ps1 -ExtraRules 'DOMAIN-SUFFIX,douyin.com,REJECT','DOMAIN-SUFFIX,x.com,REJECT'

# 移除本脚本加入的规则
.\clash-block.ps1 -Remove
```

如果你的客户端配置不在 `%APPDATA%\mojie\config.yaml`，或者 REST API 不在 `127.0.0.1:8765`，用参数指定：

```powershell
.\clash-block.ps1 -ConfigPath 'D:\path\to\config.yaml' -ApiBase 'http://127.0.0.1:9090' -RuleTag 'blocked-sites' -RulesPath './rules/blocked.yaml'
```

> 注意：脚本会直接修改客户端配置文件并触发重载。首次使用建议先手动备份配置；`-Remove` 只移除脚本自己加入的规则与 provider，不会动其他规则。如果添加时用过 `-ExtraRules`，移除时请带上相同的 `-ExtraRules` 参数，才能一并清掉那些额外规则。

### 4. 自动补回被订阅刷新冲掉的规则（可选）

有些客户端更新订阅后会重写 `config.yaml`，把自定义规则冲掉。添加一个每 15 分钟运行的计划任务即可自动补回：

```powershell
$action  = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File "D:\path\to\dns-filter\clash-guard.ps1"'
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 15)
Register-ScheduledTask -TaskName 'Clash-Rule-Guard' -Action $action -Trigger $trigger -Description '检查并补回 Clash 代理层过滤规则'
```

## 🔄 回滚

- **DNS 层**：`.\dns-control.ps1 off -InterfaceAlias 'WLAN' -UpstreamDns '223.5.5.5'`，然后结束 `AdGuardHome` 进程（脚本已处理），并删除计划任务（如果创建过）。
- **代理层**：`.\clash-block.ps1 -Remove`（会重载客户端）；如客户端配置被改乱，用你自己的备份恢复。
- **hosts 层**：如你另外维护了 hosts 清单，按自己的 hosts 备份恢复即可；本项目脚本不改 hosts。
- **计划任务**：`Unregister-ScheduledTask -TaskName 'Clash-Rule-Guard' -Confirm:$false`。

## ⚠️ 边界与注意事项

- **只管本机**：AdGuard Home 默认只监听 `127.0.0.1`，手机、平板、其他电脑不会经过它；要在路由器/旁路由上部署才能覆盖全家设备。
- **代理流量 DNS 拦不到**：走代理的域名由代理客户端远端解析，必须依靠 Clash 规则层；不要把 DNS 层当成万能。
- **HTTPDNS / IP 直连**：部分 App 使用 HTTPDNS 或直接连接 IP，DNS 过滤对它无效，需要网络层防火墙或卸载对应 App。
- **端口 53 冲突**：启动前确认 53 端口空闲；若被其他 DNS 服务占用，AdGuard Home 会启动失败。
- **管理密码不要入库**：请通过 Web 界面设置密码；本仓库不保存任何账号密码或配置 hash。
- **合规使用**：请遵守所在学校/单位网络规定和当地法律法规，仅用于个人设备上的内容过滤与隐私保护。

## 🙏 致谢与来源说明

- [AdGuard Home](https://github.com/AdguardTeam/AdGuardHome)：开源 DNS 服务器，GPL-3.0；本项目不修改、不重新分发其代码或二进制，仅提供配置模板与启动脚本。
- [AdGuard DNS filter](https://github.com/AdguardTeam/HostlistsRegistry)：模板中默认引用的公开过滤清单，由 AdGuard 维护。
- [Clash](https://github.com/Dreamacro/clash) / 各 Clash 内核与客户端：本项目只生成兼容的 `rule-providers` / `rules` 配置片段。
- 个人配置最初来自本机 Windows + AdGuard Home + Clash 的日常使用整理；脚本与文档为本仓库原创部分，采用 MIT License。

> 如果你的需求只是简单去广告，AdGuard Home 自带的过滤器已经够用；只有当流量会走代理、或需要按自己的清单补规则时，才需要 Clash 这一层。

## 📄 License

本仓库中的自制 PowerShell 脚本、配置模板与文档采用 [MIT License](LICENSE)。AdGuard Home、Clash、过滤清单及任何第三方组件遵循各自许可证，不在本仓库许可范围内。