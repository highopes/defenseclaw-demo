#!/usr/bin/env bash
# 把演示环境恢复到“演示开始前”的状态（可重复执行）。
# 只清理 quick-demo.sh / 03-demo-tui.sh / 03-demo-cli.sh 产生的演示素材，不改动 DefenseClaw 的安装与其他配置（AI 发现保持开启）。
set -uo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CODEX_SKILLS="${CODEX_HOME:-${HOME}/.codex}/skills"
QUARANTINE="${HOME}/.defenseclaw/quarantine/skills/codex"
MODEL="${HOME}/.cache/llama.cpp/defenseclaw-demo-tiny.Q4_K_M.gguf"

tmux -L dcquick kill-server 2>/dev/null || true   # quick-demo.sh 的演示画面

echo "==> 移除演示技能（Codex 技能目录与隔离区中的副本），解除拦截"
rm -rf "${CODEX_SKILLS}/weekly-report" "${CODEX_SKILLS}/env-helper"
defenseclaw skill unblock env-helper >/dev/null 2>&1 || true
rm -rf "${QUARANTINE}/env-helper"

echo "==> 移除演示 MCP 服务器"
for s in weather-safe weather-poisoned weather-poisoned-v2; do
    defenseclaw mcp unset "${s}" >/dev/null 2>&1 || true
    defenseclaw mcp unblock "${s}" >/dev/null 2>&1 || true
done

echo "==> 恢复默认的 MCP 准入策略"
defenseclaw config unset admission.mcp.actions.high >/dev/null 2>&1 || true

echo "==> 删除演示模型文件"
rm -f "${MODEL}"
rmdir "$(dirname "${MODEL}")" 2>/dev/null || true

echo "==> 关闭与演示素材相关的告警（target 写法不一，如 env-helper、demo-assets/skills/env-helper、mcp://codex/weather-poisoned）"
ids="$(defenseclaw alerts --json --limit 1000 2>/dev/null \
    | jq -r '.[] | select((.target // "") | test("env-helper|weekly-report|weather-(safe|poisoned)")) | .id' || true)"
args=()
for id in ${ids}; do args+=(--id "${id}"); done
if (( ${#args[@]} > 0 )); then
    defenseclaw alerts dismiss "${args[@]}" --yes 2>&1 | tail -n 1
else
    echo "    没有需要关闭的告警"
fi

echo "==> 刷新一次 AI 发现，并删除演示输出"
defenseclaw agent discovery scan 2>&1 | grep -E 'Scan complete' || true
rm -rf "${DEMO_DIR}/out"

echo
echo "当前状态："
defenseclaw mcp list 2>&1 | tail -n 2
ls "${CODEX_SKILLS}"
echo "完成。"
