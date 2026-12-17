#!/usr/bin/env bash
# 安装（或升级 / 修复）最新版 DefenseClaw，守护 Codex（observe 模式），并开启持续 AI 发现。
#
# 全部使用官方命令：
#   - 安装器：https://github.com/cisco-ai-defense/defenseclaw/releases/latest/download/install.sh
#   - AI 发现：defenseclaw agent discovery enable
# 可重复执行：已安装时安装器会就地升级或修复并保留配置，quickstart 会自动跳过。
#
# 用法：bash scripts/02-install-defenseclaw.sh
set -uo pipefail

say() { printf '\n==> %s\n' "$*"; }

say "1. 官方安装器：安装最新版，守护 Codex，运行 quickstart（observe 模式，只记录不拦截）"
curl -LsSf https://github.com/cisco-ai-defense/defenseclaw/releases/latest/download/install.sh \
    | bash -s -- --connector codex --quickstart --yes
rc=${PIPESTATUS[1]}
if (( rc != 0 )); then
    echo "安装器退出码 ${rc}（1 未安装，2 参数错误，3 已安装但某个 connector 需要处理，4 已安装但 quickstart 失败），见上方输出"
    exit "${rc}"
fi
export PATH="${HOME}/.local/bin:${PATH}"
hash -r

say "2. 开启持续 AI 发现（默认关闭；开启时会重启一次 gateway，并立即扫描）"
defenseclaw agent discovery enable --restart --scan --yes

say "3. 校验"
defenseclaw version
defenseclaw doctor 2>&1 | tail -n 3
defenseclaw status 2>&1 | grep -E '^  (Version|Sidecar|Agents):|mode='
