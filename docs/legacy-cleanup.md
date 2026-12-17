# 旧版 DefenseClaw 的下线

[← 返回 README](../README.md)

Splunk-Sec 之前用于 DefenseClaw 的开发和测试。为了让演示机实际运行官方最新版、又不丢掉开发成果，我们**只下线旧版的运行时**，开发目录和源码一律不动。

## 1. 安装前的现状

2026-12-17 检查到的情况：

| 组件 | 位置 | 状态 | 对新版的影响 |
| --- | --- | --- | --- |
| 旧版 DefenseClaw 0.5.0（源码构建，gateway 为 `dev` 版） | `/root/.defenseclaw`（含 `.venv`、`config.yaml`、`audit.db`、日志等） | gateway 已停止，但目录仍在 | **路径冲突**：新版安装器使用同一个 `~/.defenseclaw`，会把它当作 0.x 旧安装“导入”，旧的配置（OpenClaw 连接器、判定器、Splunk 桥接等）会被带进演示环境 |
| 旧版命令入口 | `/root/.local/bin/defenseclaw`、`defenseclaw-gateway`、`skill-scanner*`、`mcp-scanner*` | 指向旧 venv 的链接和旧 `dev` 二进制 | **路径冲突**：新版装在同一目录 |
| OpenClaw 中的旧版 DefenseClaw 插件 v0.2.0 | `~/.openclaw/extensions/defenseclaw`，并在 `openclaw.json` 的 `plugins.allow / entries / installs / load.paths` 中启用 | 正被运行中的 `openclaw-gateway`（OpenClaw 2026.4.24，systemd 用户服务）加载 | **会直接干扰新版**：日志显示它会拦截 OpenClaw 的模型请求（`LLM fetch interceptor active (proxy: http://127.0.0.1:4000)`），并且每分钟请求一次 DefenseClaw sidecar（端口 18970）。新版 gateway 正好也监听 18970，旧插件会连上新版 |
| 旧版本地 Splunk 容器 | Docker 容器 `defenseclaw-splunk-local-splunk-1`（`splunk/splunk-claw-bridge:10.2.0`，compose 目录在 `~/.defenseclaw/splunk-bridge`） | Paused，重启策略 `unless-stopped` | 旧版可观测性组件，与本次演示无关 |
| `~/.bashrc` 中的 PATH | 把 `~/.defenseclaw/.venv/bin` 加到 PATH 最前面 | — | 会用 venv 里的 `python3` 遮蔽系统 `python3`；新版只需要 `~/.local/bin` |
| 开发源码 | `/root/defenseclaw-prs`、`/root/defenseclaw-main`、`/root/defenseclaw-main-test-backup-*`、`/root/dc-demo` 等 | — | 无影响，**保持原样** |

## 2. 下线做了什么

全部由 [`scripts/01-retire-legacy-defenseclaw.sh`](../scripts/01-retire-legacy-defenseclaw.sh) 完成。原则：**只搬走、不删除**，可重复执行（已处理的步骤会跳过；新版装好之后再执行也不会动新版）。

| 步骤 | 操作 |
| --- | --- |
| 0 | 记录下线前的版本、`~/.local/bin`、进程、端口、容器状态到 `state-before.txt` |
| 1 | 备份 `openclaw.json` 和插件目录后，用 OpenClaw 官方命令 `openclaw plugins uninstall defenseclaw --force` 卸载旧插件，并清理 `load.paths` 中的残留引用；然后 `systemctl --user restart openclaw-gateway` 让 OpenClaw 卸载它 |
| 2 | `docker update --restart=no` + `docker stop` 停止旧版 Splunk 容器（容器和数据卷保留） |
| 3 | 结束残留的旧版进程（本次没有） |
| 4 | 把整个 `~/.defenseclaw` 移到备份目录 |
| 5 | 把旧版命令入口从 `~/.local/bin` 移到备份目录（`uv`、`uvx` 以及开发辅助脚本 `clearsession`、`showcodex` 保留） |
| 6 | 把 `~/.bashrc` 中加入 `~/.defenseclaw/.venv/bin` 的那段注释掉 |

执行方式（日志在虚机的 `/root/defenseclaw-demo/logs/01-retire-legacy.log`）：

```bash
cd /root/defenseclaw-demo
bash scripts/01-retire-legacy-defenseclaw.sh            # 默认备份目录 /root/defenseclaw-legacy-0.5.0-backup
```

> 注意：在 JumpServer Web 终端这类**已经打开的 shell** 里，旧的 PATH 仍然生效。下线后请新开一个 shell，或执行
> `export PATH="$(echo "$PATH" | tr ':' '\n' | grep -v '/.defenseclaw/.venv/bin' | paste -sd:)"; hash -r`。

## 3. 下线后的验证

| 检查 | 结果 |
| --- | --- |
| `openclaw.json` 中是否还有 `defenseclaw` | 0 处 |
| OpenClaw 重启后的日志 | `[gateway] ready (1 plugin: telegram; 3.6s)`，此后再无 `defenseclaw.plugin.*` 日志 |
| `openclaw-gateway` 服务 | `active`，仍监听 `127.0.0.1:18789` |
| 旧版 Splunk 容器 | `Exited`，重启策略 `no` |
| `which defenseclaw` | 无（安装新版之前） |
| `/root/defenseclaw-prs` | `git status` 无改动，最新提交不变 |

## 4. 备份目录

```text
/root/defenseclaw-legacy-0.5.0-backup/
├── RESTORE.txt            还原说明
├── state-before.txt       下线前的状态快照
├── dot-defenseclaw/       原 ~/.defenseclaw（config.yaml、audit.db、.venv、日志、splunk-bridge 等）
├── local-bin/             原 ~/.local/bin 中的 defenseclaw、defenseclaw-gateway、*-scanner 入口
├── openclaw/              原 openclaw.json（openclaw.json.before）与 extensions/defenseclaw 插件
└── shell/bashrc.before    原 ~/.bashrc
```

如何回到旧版，见 [troubleshooting.md 的“回到旧版”](troubleshooting.md#回到旧版-050)。

下一步：[安装最新版 →](install.md)
