#!/usr/bin/env bash
# 以最佳显示效果打开 DefenseClaw 终端界面（TUI）。演示时放在 JumpServer 的标签页 ①。
#
# 用法：bash scripts/tui.sh        退出 TUI：q（先关闭打开的详情）或 Ctrl+C
set -uo pipefail
export PATH="${HOME}/.local/bin:${PATH}"

if ! defenseclaw status --json 2>/dev/null | jq -e '.sidecar.running == true' >/dev/null 2>&1; then
    echo "gateway 没有运行（例如虚机刚重启过），正在启动……"
    defenseclaw-gateway start || exit 1
fi

# JumpServer Web 终端（xterm.js）支持 24 位真彩色，但它的 TERM=xterm 不会声明这一点；
# 显式声明后 TUI 使用完整的深色主题配色，否则会退化为 16 色。
export COLORTERM=truecolor
exec defenseclaw tui
