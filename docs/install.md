# 安装 DefenseClaw 最新版（1.0.13）

[← 返回 README](../README.md) · 上一步：[旧版下线](legacy-cleanup.md)

本页记录 2026-12-17 在 Splunk-Sec 上的实际安装过程。所有命令都来自官方文档：
[Quickstart](https://cisco-ai-defense.github.io/defenseclaw/docs/get-started/quickstart/)、
[AI Discovery](https://cisco-ai-defense.github.io/defenseclaw/docs/ai-discovery/)。

## 1. 环境与选择

| 项目 | 值 |
| --- | --- |
| 系统 | Ubuntu 24.04.3 LTS，`Linux x86_64`（官方支持 Linux x86_64 / arm64） |
| 用户 | root（DefenseClaw 按用户安装，不需要也不使用 sudo） |
| 网络 | 可直接访问 GitHub Releases（安装器从这里下载并按 `checksums.txt` 校验） |
| 已有 AI Agent | Codex CLI 0.153.4、OpenClaw 2026.4.24 |

**为什么只守护 Codex？**

- 本次演示的是 AI 资产发现和供应链扫描，扫描技能 / MCP 时需要至少一个已配置的 connector；Codex 正好装在这台机器上。
- 使用 **observe 模式**：只记录、不拦截，不影响任何人正常使用 Codex。
- OpenClaw 2026.4.24 低于 DefenseClaw 原生插件钩子所需的 2026.8.35，只能走“guardrail 代理”（即模型请求改道），属于本次不演示的 Model Routing 范畴，所以不接入。它仍会作为“未受保护的 AI Agent”出现在资产发现结果中，这本身就是很好的演示点。

## 2. 安装步骤

### 第 1 步：官方安装器

```bash
curl -LsSf https://github.com/cisco-ai-defense/defenseclaw/releases/latest/download/install.sh \
  | bash -s -- --connector codex --quickstart --yes
```

| 参数 | 作用 |
| --- | --- |
| `--connector codex` | 首次安装时指定要守护的 Agent |
| `--quickstart` | 安装后自动执行 `defenseclaw quickstart`：生成配置、初始化审计库和设备密钥、写入 Codex 钩子、启动 gateway（observe 模式） |
| `--yes` | 不交互 |

实际输出（节选，约 1~2 分钟）：

```text
─── Preparing DefenseClaw 1.0.13 (linux/amd64)
  ▸ Downloading and verifying release assets
  ▸ cosign 2.0 or later is not installed; downloads are checked against checksums.txt only
  ✓ Assets match checksums.txt
  ▸ Building the Python environment (a first install can take several minutes)
  OK No configuration yet; nothing to migrate.
  ✓ Installed DefenseClaw 1.0.13

  DefenseClaw First-Run
  status=ready connector=codex profile=observe
  Setup
  OK Config  created defaults
  OK Bootstrap  /root/.defenseclaw
  OK Skill scanner  /root/.defenseclaw/.venv/bin/skill-scanner
  OK MCP scanner  /root/.defenseclaw/.venv/bin/mcp-scanner
  OK Guardrail  codex, mode=observe, fail mode=open
  OK Sidecar  started
  Readiness
  OK Connector  Codex config found
  OK Agent installation  codex is installed
  OK Sidecar  running
  - LLM API  not configured
  - Cisco AI Defense  scanner_mode is local
  DefenseClaw 1.0.13 is installed.
```

`OK No configuration yet; nothing to migrate.` 说明旧版已经完全移走，新版是一次干净的首次安装。

### 第 2 步：开启持续 AI 发现

全新安装时 AI 发现默认关闭。开启后 gateway 每 5 分钟扫描一次本机，并打开运行时平面 A（推理心跳）和 B（按进程统计的 AI 出站连接）：

```bash
defenseclaw agent discovery enable --restart --scan --yes
```

```text
  OK Config saved (ai_discovery.enabled = true, mode=enhanced, scan_interval_min=5,
     runtime planes on: A inference heartbeat, B per-process egress)
  defenseclaw-gateway: restarting... OK
  OK Sidecar restarted; AI discovery is live.
  OK Initial scan complete: active=24 new=0 files=1001
```

### 第 3 步：校验

```bash
defenseclaw version
```

```text
  COMPONENT  VERSION     STATUS   ORIGIN
  cli        1.0.13      ok       defenseclaw (python)
  gateway    1.0.13      ok       /root/.local/bin/defenseclaw-gateway
                                  -> (commit=e25ca82175a9…, built=2026-12-12T18:31:01Z)
  plugin     (not used)  skipped  OpenClaw is not a configured connector
  OK All components in sync.
```

```bash
defenseclaw doctor
```

```text
  [WARN] Scanner settings  -  the skill-scanner LLM judge is off; Add an LLM judge ('defenseclaw setup llm') or the local vLLM option
  -- Summary --
  Health: 48 passed, 1 warning, 15 skipped
```

唯一的警告是没有配置 LLM 判定器：扫描只用本地规则（YARA、规则包、代码分析），本次演示不需要。

```bash
defenseclaw status
```

```text
  Version:      1.0.13 (all components: defenseclaw version)
  Data dir:     /root/.defenseclaw
  Scanners:     skill-scanner installed / mcp-scanner installed / codeguard built-in
  Sidecar:      running (PID …, API http://127.0.0.1:18970)
  Agents:       1 active
                Codex (codex) - mode=observe - RUNNING fail-mode=open
  Model routing: disabled
```

### 打开终端界面（TUI）

```bash
bash /root/defenseclaw-demo/scripts/tui.sh     # 等价于 COLORTERM=truecolor defenseclaw tui；q 退出
```

TUI 把 gateway 状态、告警、技能 / MCP / 插件、AI 发现、审计等放在一个全屏仪表盘里，演示时以它为主画面，见 [演示指南](demo-guide.md)。

### 一键脚本

以上三步已写成 [`scripts/02-install-defenseclaw.sh`](../scripts/02-install-defenseclaw.sh)。它**可以重复执行**：已安装时安装器会就地升级 / 修复、保留配置、跳过 quickstart（已实测，日志 `logs/05-reinstall-idempotency.log`）。以后有新版本时，同样执行它即可升级。

```bash
cd /root/defenseclaw-demo && bash scripts/02-install-defenseclaw.sh
```

## 3. 安装后机器上多了什么

| 类别 | 内容 |
| --- | --- |
| 程序 | `/root/.local/bin/defenseclaw`、`defenseclaw-gateway`、`skill-scanner`、`mcp-scanner` 等 |
| 数据 | `/root/.defenseclaw/`：`config.yaml`、`audit.db`（本地审计库）、`device.key`、`quarantine/`（隔离区）、`.venv/`（Python 运行环境，由 uv 提供） |
| 进程 | `defenseclaw-gateway`（sidecar）与 `defenseclaw-gateway watchdog` |
| 端口 | 仅 `127.0.0.1:18970`（不对外） |
| Codex | `~/.codex/config.toml` 新增 `[hooks]` 段：`PreToolUse`、`PostToolUse`、`UserPromptSubmit`、`SessionStart` 等 11 类事件都调用 `/root/.defenseclaw/hooks/codex-hook.sh`；修改前的文件备份为 `~/.codex/.defenseclaw-config.toml.bak` |
| 安装后自动发生的事 | gateway 的安装监视器立刻扫描了 Codex 现有的 4 个插件，产生 17 条 LOW / MEDIUM 发现（演示第 3 节会用到） |

## 4. 注意事项

- **虚机重启后 gateway 不会自动启动**（官方的按用户安装没有系统服务；Agent 钩子会在下一次调用时拉起它）。演示前执行 `defenseclaw status`，如果 Sidecar 不是 running，执行 `defenseclaw-gateway start`。`scripts/tui.sh`、`scripts/03-demo-tui.sh`、`scripts/03-demo-cli.sh` 开头都会自动检查并启动。
- 新开的 shell 才会带上正确的 PATH（`~/.local/bin`）。如果提示 `defenseclaw: command not found`，新开一个终端或执行 `export PATH="$HOME/.local/bin:$PATH"`。
- 虚机上没有 cosign，所以安装器只按 `checksums.txt` 校验下载文件（输出中已注明），没有额外的签名校验。
- 本次没有改动：拦截模式、LLM 判定器、Model Routing、OTLP / Splunk 导出。需要时参考官方文档逐项开启。

下一步：[演示指南 →](demo-guide.md)
