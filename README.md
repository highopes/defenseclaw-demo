# DefenseClaw 最新版安装与基础演示（Splunk-Sec）

本仓库记录了在跳板机 `jump.aibus88.com` 后面的 Ubuntu 虚机 **Splunk-Sec** 上完成的三件事：

1. 把这台机器上用于开发的旧版 DefenseClaw（0.5.0 源码构建）的运行时**下线**，开发目录和源码原样保留；
2. 按官方文档安装 **DefenseClaw 最新版 1.0.13**（2026-12-12 发布）；
3. 准备并彩排了两套演示，内容都是 **本地 AI 资产发现** 和 **AI 供应链扫描（技能 / 插件 / MCP 服务器）**，都以 DefenseClaw 自带的终端界面（TUI）为主画面：
   - **快速演示（3~5 分钟）**：给时间有限的技术决策者，一个屏幕、全程只按回车；
   - **完整演示（约 20 分钟）**：给安全和平台团队，逐个面板讲解（另备纯命令行版本）。

> DefenseClaw 是 Cisco AI Defense 开源的 AI 编码 Agent 防护工具：发现机器上的 AI 资产、扫描技能和 MCP 服务器、在工具调用前做策略判断，并留下审计记录。官网：<https://cisco-ai-defense.github.io/defenseclaw/>

## 当前状态（2026-12-17）

| 项目 | 状态 |
| --- | --- |
| DefenseClaw 版本 | **1.0.13**（CLI 与 gateway 一致，`defenseclaw version` → `All components in sync`） |
| 安装方式 | 官方一行安装器，按用户安装（root），数据在 `/root/.defenseclaw`，程序在 `/root/.local/bin` |
| 受保护的 Agent | Codex CLI 0.153.4，**observe 模式**（只记录，不拦截） |
| gateway（sidecar） | 运行中，仅监听 `127.0.0.1:18970`，带 watchdog |
| AI 发现 | 已开启，`enhanced` 模式，每 5 分钟全量扫描 |
| 健康检查 | `defenseclaw doctor`：**0 失败**，1 警告（未配置 LLM 判定器，本次不需要），其余全部通过或跳过 |
| 旧版 0.5.0 | 运行时已停用并整体搬到 `/root/defenseclaw-legacy-0.5.0-backup/`，可随时还原 |
| 开发源码 | `/root/defenseclaw-prs`、`/root/defenseclaw-main` 等**未做任何改动** |
| 本次未启用 | 拦截（action 模式）、LLM 判定器、Model Routing、可观测性导出（OTLP / Splunk） |

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [docs/legacy-cleanup.md](docs/legacy-cleanup.md) | 旧版 DefenseClaw 的现状、为什么会干扰新版、怎么下线、怎么还原 |
| [docs/install.md](docs/install.md) | 最新版的安装步骤、每一步的真实输出、安装后机器上多了什么 |
| [docs/quick-demo.md](docs/quick-demo.md) | **快速演示（3~5 分钟）**：面向技术决策者的设计思路、准备步骤、时间轴、逐字稿、意外预案、常见问题 |
| [docs/demo-guide.md](docs/demo-guide.md) | **完整演示指南（TUI 版，约 20 分钟）**：双标签页布局、每一步的按键、真实 TUI 画面、中文话术、问答预案 |
| [docs/demo-guide-cli.md](docs/demo-guide-cli.md) | 演示指南（纯命令行备用版）：屏幕太小或需要纯文本输出时使用 |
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

## 仓库结构

```text
.
├── README.md
├── docs/
│   ├── legacy-cleanup.md            旧版下线
│   ├── install.md                   安装最新版
│   ├── quick-demo.md                快速演示（3~5 分钟，面向技术决策者）
│   ├── demo-guide.md                完整演示指南（TUI 版，约 20 分钟）
│   ├── demo-guide-cli.md            演示指南（纯命令行备用版）
│   ├── troubleshooting.md           运维与排错
│   └── images/                      在 Splunk-Sec 上实际抓取的画面（tui/ 完整演示，quick/ 快速演示）
├── scripts/                         在 Splunk-Sec 上以 root 执行
│   ├── 01-retire-legacy-defenseclaw.sh   下线旧版运行时（只搬走、不删除，可重复执行）
│   ├── 02-install-defenseclaw.sh         安装 / 升级 / 修复最新版并开启 AI 发现（可重复执行）
│   ├── quick-demo.sh                     快速演示：上方 TUI + 下方字幕，只按回车（DEMO_AUTO=1 为自动播放）
│   ├── tui.sh                            以真彩色打开 TUI（演示标签页 ①）
│   ├── 03-demo-tui.sh                    TUI 版演示的操作台（标签页 ②；DEMO_AUTO=1 为不停顿彩排）
│   ├── 03-demo-cli.sh                    纯命令行版演示（备用；DEMO_AUTO=1 为不停顿彩排）
│   └── 04-reset-demo.sh                  把演示环境复位到演示前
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
| `/root/defenseclaw-demo/` | 本仓库的 `scripts/` 与 `demo-assets/`，以及安装和彩排日志 `logs/` |
| `/root/.defenseclaw/` | 新版的配置、审计库、隔离区、Python 环境 |
| `/root/.local/bin/defenseclaw*` | 新版命令（`defenseclaw`、`defenseclaw-gateway`、扫描器） |
| `/root/defenseclaw-legacy-0.5.0-backup/` | 旧版运行时的完整备份，内含 `RESTORE.txt` |
| `/root/defenseclaw-prs/` 等 | 旧版开发源码，保持原样 |

> 本仓库的脚本和素材是通过 JumpServer Web 终端分块上传到虚机的（带 SHA-256 校验）。以后修改了脚本，也可以用 JumpServer 顶部的“文件管理”上传到 `/root/defenseclaw-demo/` 对应位置。

## 参考资料

- 官方文档首页：<https://cisco-ai-defense.github.io/defenseclaw/>
- Quickstart（安装）：<https://cisco-ai-defense.github.io/defenseclaw/docs/get-started/quickstart/>
- AI Discovery：<https://cisco-ai-defense.github.io/defenseclaw/docs/ai-discovery/>
- 扫描与准入（Scanning and admission）：<https://cisco-ai-defense.github.io/defenseclaw/docs/scanning/>
- 卸载：<https://cisco-ai-defense.github.io/defenseclaw/docs/get-started/uninstall/>
- 终端界面（TUI）：<https://cisco-ai-defense.github.io/defenseclaw/docs/tui/>
- 发布页（1.0.13）：<https://github.com/cisco-ai-defense/defenseclaw/releases/tag/1.0.13>
