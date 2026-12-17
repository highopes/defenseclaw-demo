# 运维与常见问题

[← 返回 README](../README.md)

## 日常检查

```bash
defenseclaw version                 # 各组件版本是否一致
defenseclaw status                  # gateway、受保护的 Agent、告警数量
defenseclaw doctor                  # 体检；[FAIL] 行下面会给出下一步命令
bash /root/defenseclaw-demo/scripts/tui.sh   # 终端界面：一屏看全部状态（q 退出）
defenseclaw-gateway status          # gateway 各子系统健康状况
```

日志位置：gateway `/root/.defenseclaw/gateway.log`，watchdog `/root/.defenseclaw/watchdog.log`；安装和彩排日志在 `/root/defenseclaw-demo/logs/`。

## 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| `defenseclaw status` 显示 Sidecar 没有运行 | 虚机重启后 gateway 不会自动启动（按用户安装没有系统服务，Agent 钩子会在下一次调用时拉起）。执行 `defenseclaw-gateway start`。`scripts/tui.sh`、`scripts/03-demo-tui.sh`、`scripts/03-demo-cli.sh` 开头都会自动检查并启动 |
| `defenseclaw: command not found` | 当前 shell 的 PATH 里没有 `~/.local/bin`。新开一个终端，或执行 `export PATH="$HOME/.local/bin:$PATH"` |
| `python3` 指向了 `~/.defenseclaw/.venv/bin/python3` 或报“没有那个文件” | 这是旧版开发环境留在当前 shell 中的 PATH（`~/.bashrc` 已修正）。新开终端即可 |
| 表格被截断、显示成 `…` | 终端太窄。最大化浏览器窗口、缩小页面，或在命令前加 `COLUMNS=200`；TUI 会按窗口大小自动调整列 |
| 快速演示画面错乱、卡住或按键无反应 | 字幕第 4 行出现“⏎”后才接受回车；仍无反应时 `Ctrl+B` 再按 `d` 退出，或执行 `tmux -L dcquick kill-server`，然后重新运行 `bash scripts/quick-demo.sh`（约 20 秒）。详见 [快速演示的意外预案](quick-demo.md#意外预案) |
| TUI 颜色发灰、只有 16 色 | 直接运行了 `defenseclaw tui`。JumpServer 的 `TERM=xterm` 没有声明真彩色，请用 `bash scripts/tui.sh`（设置 `COLORTERM=truecolor`）启动 |
| TUI 画面太小 / 被截断 | 浏览器缩放 100%、窗口最大化，JumpServer 菜单 **View → Full screen**；TUI 最低需要 80×24，建议 130×30 以上 |
| TUI 中 AI Discovery 没有显示刚放入的模型 | 面板显示的是上次加载的数据。在该面板按 `s` 立即扫描（或按 `r` 刷新）；Skills、Alerts 等面板会自动刷新 |
| TUI 里按键没有反应 | 可能打开了详情或弹窗：先按 `Esc` 或 `q` 关闭；按 `?` 查看当前面板的按键 |
| AI 发现里出现了这台机器没装的工具（如 Cursor、Claude Code），来源是 `shell_history` | AI 发现会读取 `~/.bash_history`。有人在终端里输入过这些工具的名字（例如 `which claude cursor`）就会被列出。2026-12-17 已清理过一次自动化探测命令造成的此类条目（原文件备份为 `/root/.bash_history.bak-20261217`）；演示终端里避免输入其他 AI 工具名 |
| 重复演示时，Alerts 中没有 `env-helper` 的 CRITICAL 扫描告警 | 相同的发现被复位脚本关闭过之后不会重复告警；每次演示仍会产生 quarantine、blocked 两条 HIGH 告警。完整发现可在告警详情、Audit 面板或扫描输出中查看 |
| 演示中 `env-helper` 没有被自动隔离 | 安装监视器通常 10~30 秒内处理。稍等后再执行 `defenseclaw skill list`；也可以手动执行 `defenseclaw skill scan env-helper --action` 立即按策略处置 |
| `mcp set` 很慢或提示扫描未完成 | 第一次 `npx` 需要把本地包装进 npm 缓存。默认策略下扫描未完成的服务器会带警告加入，之后可用 `defenseclaw mcp scan <名字>` 补扫 |
| 演示模型没有出现在 `local_model` 中 | 确认文件在 `~/.cache/llama.cpp/` 下（已知模型库会被优先扫描），然后执行 `defenseclaw agent discovery scan`。放在家目录其他位置时，因为每轮扫描有文件数上限，可能要等几轮才会轮到 |
| `doctor` 提示 LLM judge is off | 预期内。本次只用本地规则。需要时 `defenseclaw setup llm` 并 `defenseclaw keys set DEFENSECLAW_LLM_KEY` |
| 想立刻看到某个技能 / MCP 的完整扫描详情 | `defenseclaw alerts --show <序号>`，或在 TUI（`scripts/tui.sh`）中按 `2` 选中告警回车 |

## 复位演示环境

```bash
bash /root/defenseclaw-demo/scripts/04-reset-demo.sh
```

它会先关闭快速演示的画面（`tmux -L dcquick`），再清理演示素材：Codex 技能目录与隔离区中的 `weekly-report` / `env-helper`、演示 MCP 服务器（含 TUI 中阻止的和进阶步骤添加的 `weather-poisoned-v2`）、演示模型文件、演示相关的告警，并把 MCP 准入策略恢复为默认值。DefenseClaw 的安装、Codex 的接入、AI 发现的开启状态都保持不变。技能会以 `removed` 状态留在扫描历史中，这是正常的。

## 升级到以后的新版本

```bash
bash /root/defenseclaw-demo/scripts/02-install-defenseclaw.sh   # 或：defenseclaw upgrade
```

安装器会保留配置和数据，并把被替换的版本放在 `~/.defenseclaw/previous`，出问题可以 `defenseclaw rollback`（或安装器的 `--rollback`）。

## 卸载新版

参考官方文档 [Uninstall](https://cisco-ai-defense.github.io/defenseclaw/docs/get-started/uninstall/)：

```bash
defenseclaw uninstall --dry-run                     # 先看会做什么，不做任何修改
defenseclaw uninstall                               # 移除 Codex 钩子、停止 gateway；保留 ~/.defenseclaw 和程序
defenseclaw uninstall --all --binaries --yes        # 彻底删除（含审计库、配置、程序）
```

`--all` 会删除审计库，需要的话先用 `defenseclaw-gateway audit export` 导出。

## 回到旧版 0.5.0

旧版运行时的完整备份在 `/root/defenseclaw-legacy-0.5.0-backup/`（说明见其中的 `RESTORE.txt`）。步骤：

```bash
B=/root/defenseclaw-legacy-0.5.0-backup
defenseclaw uninstall --all --binaries --yes            # 1. 先彻底卸载新版
mv "$B/dot-defenseclaw" ~/.defenseclaw                   # 2. 放回旧版数据目录
mv "$B"/local-bin/* ~/.local/bin/                        # 3. 放回旧版命令入口
cp "$B/shell/bashrc.before" ~/.bashrc                    # 4. 恢复原 .bashrc（会重新把旧 venv 放进 PATH）
cp "$B/openclaw/openclaw.json.before" ~/.openclaw/openclaw.json          # 5. 恢复 OpenClaw 配置
cp -a "$B/openclaw/extension-defenseclaw" ~/.openclaw/extensions/defenseclaw
systemctl --user restart openclaw-gateway
docker update --restart=unless-stopped defenseclaw-splunk-local-splunk-1   # 6. 需要时恢复旧版 Splunk 容器
docker start defenseclaw-splunk-local-splunk-1
```

> 恢复 `openclaw.json` 会覆盖 2026-12-17 之后对 OpenClaw 配置做的其他修改，执行前先对比一下：
> `diff "$B/openclaw/openclaw.json.before" ~/.openclaw/openclaw.json`。

## 本次在虚机上留下的东西

| 路径 | 用途 | 可否删除 |
| --- | --- | --- |
| `/root/defenseclaw-demo/` | 演示脚本、素材、日志 | 演示不再需要时可删除 |
| `/root/defenseclaw-legacy-0.5.0-backup/` | 旧版运行时备份 | 确定不再回到旧版后可删除 |
| `/root/.bash_history.bak-20261217` | 清理自动化探测命令前的 shell 历史备份 | 确认无需后可删除 |
| `/root/.defenseclaw/`、`/root/.local/bin/defenseclaw*` | 新版 DefenseClaw | 用 `defenseclaw uninstall` 移除 |
| `~/.codex/config.toml` 的 `[hooks]` 段 | Codex 接入 DefenseClaw | 用 `defenseclaw uninstall` 移除 |
