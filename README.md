# DefenseClaw 最新版安装与基础演示（Splunk-Sec）

本仓库记录了在跳板机 `jump.aibus88.com` 后面的 Ubuntu 虚机 **Splunk-Sec** 上完成的四件事：

1. 把这台机器上用于开发的旧版 DefenseClaw（0.5.0 源码构建）的运行时**下线**，开发目录和源码原样保留；
2. 按官方文档安装 **DefenseClaw 最新版**（2026-12-17 安装 1.0.13，2026-12-23 升级到 **1.0.14**）；
3. 准备并彩排了两套演示，内容都是 **本地 AI 资产发现** 和 **AI 供应链扫描（技能 / 插件 / MCP 服务器）**，都以 DefenseClaw 自带的终端界面（TUI）为主画面：
   - **快速演示（3~5 分钟）**：给时间有限的技术决策者，一个屏幕、全程只按回车；
   - **完整演示（约 20 分钟）**：给安全和平台团队，逐个面板讲解（另备纯命令行版本）；
4. 把 DefenseClaw 守护的 AI Agent 的行为以 trace 送进同一机房内网的 **Splunk AO On-prem**，并实现 **Agent Control**：方案 A 由 DefenseClaw 拦截、AO 展示；方案 B 由本机桥接服务转调 AO Agent Control，让 AO 控制台中的 Controls 直接拦截 Agent 的动作。本次以 Codex CLI 为样本完成接入和测试，做法适用于 DefenseClaw 支持的其他 Agent。

> DefenseClaw 是 Cisco AI Defense 开源的 AI 编码 Agent 防护工具：发现机器上的 AI 资产、扫描技能和 MCP 服务器、在工具调用前做策略判断，并留下审计记录。官网：<https://cisco-ai-defense.github.io/defenseclaw/>

## 当前状态（2026-12-23）

| 项目 | 状态 |
| --- | --- |
| DefenseClaw 版本 | **1.0.14**（CLI 与 gateway 一致，`defenseclaw version` → `All components in sync`） |
| 安装方式 | 官方一行安装器，按用户安装（root），数据在 `/root/.defenseclaw`，程序在 `/root/.local/bin` |
| 受保护的 Agent | Codex CLI 0.153.4，**observe 模式**（只记录，不拦截；只在 AO 演示期间临时切到 action） |
| gateway（sidecar） | 运行中，仅监听 `127.0.0.1:18970`，带 watchdog |
| AI 发现 | 已开启，`enhanced` 模式，每 5 分钟全量扫描 |
| 可观测性导出 | **Galileo OTLP 目标 → Splunk AO On-prem**（项目 `defenseclaw-demo`，日志流 `splunk-sec-codex`），内网直连，校验集群 CA，全量明文 traces；本地 `local-sqlite` 保持不变 |
| Agent Control | 方案 A：按需切到 action（`scripts/05-ao-demo.sh`）；方案 B：桥接服务 `ao-ac-bridge`（systemd，`127.0.0.1:18990`）运行中，AO 日志流上绑定了 2 个控制（regex、Luna） |
| 健康检查 | `defenseclaw doctor`：**0 失败**，2 警告（未配置 LLM 判定器；有意允许导出到私网地址），其余全部通过或跳过 |
| 旧版 0.5.0 | 运行时已停用并整体搬到 `/root/defenseclaw-legacy-0.5.0-backup/`，可随时还原 |
| 开发源码 | `/root/defenseclaw-prs`、`/root/defenseclaw-main` 等**未做任何改动** |
| 未启用 | LLM 判定器、Model Routing（route-only 实测后已撤销）、Splunk HEC 导出 |

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [docs/legacy-cleanup.md](docs/legacy-cleanup.md) | 旧版 DefenseClaw 的现状、为什么会干扰新版、怎么下线、怎么还原 |
| [docs/install.md](docs/install.md) | 最新版的安装步骤、每一步的真实输出、安装后机器上多了什么、升级到 1.0.14 |
| [docs/quick-demo.md](docs/quick-demo.md) | **快速演示（3~5 分钟）**：面向技术决策者的设计思路、准备步骤、时间轴、逐字稿、意外预案、常见问题 |
| [docs/demo-guide.md](docs/demo-guide.md) | **完整演示指南（TUI 版，约 20 分钟）**：双标签页布局、每一步的按键、真实 TUI 画面、中文话术、问答预案 |
| [docs/demo-guide-cli.md](docs/demo-guide-cli.md) | 演示指南（纯命令行备用版）：屏幕太小或需要纯文本输出时使用 |
| [docs/splunk-ao-integration.md](docs/splunk-ao-integration.md) | **DefenseClaw → Splunk AO On-prem**：为什么要集成 AO、集成后的能力、能覆盖哪些终端 AI 应用（含思科的其他方案）、token 与成本统计、AO 侧与 Splunk-Sec 侧的手动步骤（以 Codex 为样本）、span 覆盖矩阵、方案 A / B 的演示与验证、排错、撤销 |
| [docs/troubleshooting.md](docs/troubleshooting.md) | 常见问题、虚机重启后怎么办、复位、卸载新版、回到旧版 |

## 演示当天

### 快速演示（3~5 分钟）：一个终端，只按回车

浏览器缩放 100%（`Cmd+0` / `Ctrl+0`），JumpServer 菜单 **View → Full screen**，然后在 `Splunk-Sec` 终端中：

```bash
cd /root/defenseclaw-demo && bash scripts/quick-demo.sh     # 约 20 秒准备，停在“准备就绪”，观众到场后按回车
```

![快速演示：上方 TUI，下方字幕](docs/images/quick/03-skill.svg)

时间轴和逐字稿见 [docs/quick-demo.md](docs/quick-demo.md)。

### 完整演示（约 20 分钟）：两个标签页

在 JumpServer 资产树中连续点击两次 `Default / 思科 / CSCO-K8S / Splunk-Sec`（root），打开两个标签页：

```bash
# 标签页 ①：给观众看的 TUI（真彩色启动，gateway 未运行时自动启动）
cd /root/defenseclaw-demo && bash scripts/tui.sh

# 标签页 ②：操作台——先复位，再逐步执行，并提示下一步在 TUI 中按什么键
cd /root/defenseclaw-demo && bash scripts/04-reset-demo.sh && bash scripts/03-demo-tui.sh
```

演示内容、每一步的按键和话术，见 [docs/demo-guide.md](docs/demo-guide.md)。

### Splunk AO 演示：Codex 的 trace 与 Agent Control

在 Splunk-Sec 终端中运行演示脚本；另开一个浏览器窗口打开 AO 控制台，进入项目 `defenseclaw-demo` 的日志流 `splunk-sec-codex`：

```bash
cd /root/defenseclaw-demo && bash scripts/05-ao-demo.sh     # 4 节：前置检查 / observe / action 拦截 / Emergency Stop；结束或 Ctrl-C 时自动复位
```

方案 B（AO 控制台中的 Controls 拦截 Codex）的演示步骤和话术见 [docs/splunk-ao-integration.md 第 9 节](docs/splunk-ao-integration.md#9-方案-bao-controls-经桥接拦截)。

![AO：按 defenseclaw.guardrail.action = block 筛出被拦截的调用](docs/images/ao/03-filter-blocked.png)

## 仓库结构

```text
.
├── README.md
├── docs/
│   ├── legacy-cleanup.md            旧版下线
│   ├── install.md                   安装最新版、升级到 1.0.14
│   ├── quick-demo.md                快速演示（3~5 分钟，面向技术决策者）
│   ├── demo-guide.md                完整演示指南（TUI 版，约 20 分钟）
│   ├── demo-guide-cli.md            演示指南（纯命令行备用版）
│   ├── splunk-ao-integration.md     DefenseClaw → Splunk AO On-prem（trace 采集 + Agent Control）
│   ├── troubleshooting.md           运维与排错
│   └── images/                      实际抓取的画面（tui/ 完整演示，quick/ 快速演示，ao/ AO 控制台）
├── scripts/                         在 Splunk-Sec 上以 root 执行
│   ├── 01-retire-legacy-defenseclaw.sh   下线旧版运行时（只搬走、不删除，可重复执行）
│   ├── 02-install-defenseclaw.sh         安装 / 升级 / 修复最新版并开启 AI 发现（可重复执行）
│   ├── quick-demo.sh                     快速演示：上方 TUI + 下方字幕，只按回车（DEMO_AUTO=1 为自动播放）
│   ├── tui.sh                            以真彩色打开 TUI（演示标签页 ①）
│   ├── 03-demo-tui.sh                    TUI 版演示的操作台（标签页 ②；DEMO_AUTO=1 为不停顿彩排）
│   ├── 03-demo-cli.sh                    纯命令行版演示（备用；DEMO_AUTO=1 为不停顿彩排）
│   ├── 04-reset-demo.sh                  把演示环境复位到演示前
│   └── 05-ao-demo.sh                     Splunk AO 演示（方案 A + Emergency Stop；结束或中断时自动复位）
├── bridge/ao-agent-control/         方案 B：Cisco AI Defense 检测接口 → AO Agent Control 的桥接服务
│   ├── ao_ac_bridge.py                   桥接本体（仅用 Python 3 标准库）
│   ├── test_ao_ac_bridge.py              单元测试（python3 -m unittest test_ao_ac_bridge.py）
│   ├── ao-ac-bridge.service              systemd 单元
│   └── ao-ac-bridge.env.example          环境文件模板（不含密钥）
└── demo-assets/                     演示素材（全部是专门构造的、无害的样本）
    ├── skills/weekly-report/        正常技能
    ├── skills/env-helper/           恶意技能样本（提示注入、窃取凭据、混淆执行）
    ├── mcp/weather-safe/            正常的 MCP 服务器（零依赖 Node 实现）
    ├── mcp/weather-poisoned/        “工具投毒”的 MCP 服务器样本
    └── models/make-demo-gguf.py     生成只含 GGUF 头部元数据的演示模型文件
```

虚机上的对应位置：

| 路径 | 说明 |
| --- | --- |
| `/root/defenseclaw-demo/` | 本仓库的 `scripts/`、`demo-assets/`、`bridge/`，以及安装和彩排日志 `logs/`、AO 测试样例 `workspace/` |
| `/root/.defenseclaw/` | 新版的配置、审计库、隔离区、Python 环境；`certs/` 下是 AO 集群 CA |
| `/root/.local/bin/defenseclaw*` | 新版命令（`defenseclaw`、`defenseclaw-gateway`、扫描器） |
| `/opt/ao-ac-bridge/`、`/etc/ao-ac-bridge*`、`/etc/systemd/system/ao-ac-bridge.service` | 方案 B 桥接服务（环境文件为 600 权限，含 AO 组织级 Key 与共享密钥） |
| `/etc/hosts` | 追加了 AO 域名到节点 IP 的解析覆盖（带注释，原文件备份为 `/etc/hosts.bak-20261223`） |
| `/root/defenseclaw-legacy-0.5.0-backup/` | 旧版运行时的完整备份，内含 `RESTORE.txt` |
| `/root/defenseclaw-prs/` 等 | 旧版开发源码，保持原样 |

> 本仓库的脚本和素材是通过 JumpServer Web 终端分块上传到虚机的（带 SHA-256 校验）。以后修改了脚本，也可以用 JumpServer 顶部的“文件管理”上传到 `/root/defenseclaw-demo/` 对应位置。

## 参考资料

- 官方文档首页：<https://cisco-ai-defense.github.io/defenseclaw/>
- Quickstart（安装）：<https://cisco-ai-defense.github.io/defenseclaw/docs/get-started/quickstart/>
- AI Discovery：<https://cisco-ai-defense.github.io/defenseclaw/docs/ai-discovery/>
- 扫描与准入（Scanning and admission）：<https://cisco-ai-defense.github.io/defenseclaw/docs/scanning/>
- Galileo（Splunk AO）可观测性目标：<https://cisco-ai-defense.github.io/defenseclaw/docs/observability/galileo/>
- Emergency stop：<https://cisco-ai-defense.github.io/defenseclaw/docs/guardrail/emergency-stop/>
- 卸载：<https://cisco-ai-defense.github.io/defenseclaw/docs/get-started/uninstall/>
- 终端界面（TUI）：<https://cisco-ai-defense.github.io/defenseclaw/docs/tui/>
- 发布页（1.0.14）：<https://github.com/cisco-ai-defense/defenseclaw/releases/tag/1.0.14>
