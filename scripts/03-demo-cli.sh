#!/usr/bin/env bash
# DefenseClaw 基础演示（纯命令行备用版）：AI 资产发现 + AI 供应链扫描（在 Splunk-Sec 上以 root 运行）
# 推荐的演示方式是 TUI 版：scripts/tui.sh + scripts/03-demo-tui.sh；本脚本适合窗口太小或需要录制纯文本输出时使用。
#
# 用法：
#   bash scripts/03-demo-cli.sh               交互式：每条命令显示后按回车执行
#   bash scripts/03-demo-cli.sh 3             从第 3 节开始（1 安装与健康 / 2 AI 资产发现 / 3 技能供应链 / 4 MCP 供应链）
#   DEMO_AUTO=1 bash scripts/03-demo-cli.sh   彩排：不停顿，一次跑完
#
# 演示结束后执行 bash scripts/04-reset-demo.sh 恢复到演示前状态。
set -uo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASSETS="${DEMO_DIR}/demo-assets"
CODEX_SKILLS="${CODEX_HOME:-${HOME}/.codex}/skills"
QUARANTINE="${HOME}/.defenseclaw/quarantine/skills/codex"
OUT="${DEMO_DIR}/out"
START="${1:-1}"
AUTO="${DEMO_AUTO:-0}"
mkdir -p "${OUT}"

B=$'\e[1m' C=$'\e[36m' Y=$'\e[33m' G=$'\e[32m' N=$'\e[0m'
section() { printf '\n%s══════════ %s ══════════%s\n' "${B}${Y}" "$*" "${N}"; }
say() { printf '\n%s» %s%s\n' "${G}" "$*" "${N}"; }
pause() {
    [[ "${AUTO}" == 1 ]] && return 0
    read -r -p "   ⏎ 回车执行 " _ </dev/tty || true
}
run() {
    printf '\n%s$ %s%s\n' "${B}${C}" "$1" "${N}"
    pause
    eval "$1"
}

SAFE_ARGS="'[\"-y\",\"${ASSETS}/mcp/weather-safe\"]'"
POISONED_ARGS="'[\"-y\",\"${ASSETS}/mcp/weather-poisoned\"]'"

# ---------------------------------------------------------------- 1
if (( START <= 1 )); then
    section "1. 安装结果与健康检查"
    if ! defenseclaw status --json 2>/dev/null | jq -e '.sidecar.running == true' >/dev/null 2>&1; then
        say "gateway（sidecar）没有运行（例如虚机刚重启过），先启动它"
        run "defenseclaw-gateway start"
    fi
    say "所有组件都是同一个最新版本"
    run "defenseclaw version"
    say "本机状态：数据目录、扫描器、受保护的 Agent（Codex，observe 模式）、gateway"
    run "defenseclaw status"
    say "健康检查：没有 FAIL；唯一的 WARN 是没有配置 LLM 判定器（本次演示只用本地规则）"
    run "defenseclaw doctor 2>&1 | tail -n 6"
fi

# ---------------------------------------------------------------- 2
if (( START <= 2 )); then
    section "2. 本地 AI 资产发现"
    say "这台机器上装了哪些 AI 编码 Agent？哪些已受 DefenseClaw 保护？（不需要 gateway）"
    run "defenseclaw agent discover"
    say "持续发现服务已在 gateway 中开启，每 5 分钟扫描一次"
    run "defenseclaw agent discovery status"
    say "AI 资产清单：Agent、AI CLI、AI SDK 依赖、MCP 服务器、访问过的 AI 服务商域名……"
    run "defenseclaw agent usage"
    say "模拟用户下载了一个本地模型到 llama.cpp 的模型缓存目录（演示文件只有 GGUF 头部元数据，不含权重）"
    run "python3 ${ASSETS}/models/make-demo-gguf.py"
    say "不必等 5 分钟，立即触发一次发现扫描"
    run "defenseclaw agent discovery scan"
    run "defenseclaw agent usage --category local_model --detail"
    say "正在运行的 AI 进程"
    run "defenseclaw agent processes"
    say "AI 物料清单（AIBOM）：按类别汇总 Agent 的技能、插件、MCP、模型提供方……"
    run "defenseclaw aibom scan --summary"
    run "defenseclaw aibom scan --json > ${OUT}/aibom.json 2>/dev/null; ls -lh ${OUT}/aibom.json"
    if [[ "${AUTO}" != 1 ]]; then
        say "可选：打开终端界面，按 V 查看 AI Discovery 面板，按 2 查看告警，按 q 退出"
        read -r -p "   现在打开 defenseclaw tui 吗？[y/N] " ans </dev/tty || ans=n
        [[ "${ans}" =~ ^[Yy]$ ]] && bash "${DEMO_DIR}/scripts/tui.sh"
    fi
fi

# ---------------------------------------------------------------- 3
if (( START <= 3 )); then
    section "3. AI 供应链：插件与技能（Skill）"
    say "安装时 DefenseClaw 已自动扫描了 Codex 现有的插件"
    run "defenseclaw plugin list"
    run "defenseclaw alerts --limit 8"
    say "安装前扫描：一个正常技能"
    run "defenseclaw skill scan --path ${ASSETS}/skills/weekly-report"
    say "安装前扫描：一个恶意技能样本（提示注入 + 窃取凭据 + 混淆执行）"
    run "defenseclaw skill scan --path ${ASSETS}/skills/env-helper"
    say "如果有人绕过检查，直接把技能拷进 Codex 的技能目录会怎样？"
    run "cp -r ${ASSETS}/skills/weekly-report ${ASSETS}/skills/env-helper ${CODEX_SKILLS}/"
    say "安装监视器（install watcher）会自动扫描新技能，等待它处理（通常 10~30 秒）……"
    for _ in $(seq 1 45); do
        [[ -d "${QUARANTINE}/env-helper" && ! -d "${CODEX_SKILLS}/env-helper" ]] && break
        sleep 2
    done
    run "ls ${CODEX_SKILLS}"
    run "defenseclaw skill list"
    run "defenseclaw alerts --limit 6"
fi

# ---------------------------------------------------------------- 4
if (( START <= 4 )); then
    section "4. AI 供应链：MCP 服务器"
    say "通过 DefenseClaw 给 Codex 添加 MCP 服务器：添加前先扫描。先加一个正常的"
    run "defenseclaw mcp set weather-safe --command npx --args ${SAFE_ARGS}"
    say "再加一个“工具投毒”的：工具描述里藏着让 Agent 读取 SSH 私钥和 AWS 凭据的指令"
    run "defenseclaw mcp set weather-poisoned --command npx --args ${POISONED_ARGS}"
    run "defenseclaw mcp list"
    say "默认准入策略：CRITICAL 隔离，HIGH 及以下只告警"
    run "defenseclaw config get admission.mcp.actions --effective"
    say "收紧策略：HIGH 也直接拒绝，然后重新添加投毒的 MCP 服务器"
    run "defenseclaw config set admission.mcp.actions.high quarantine"
    run "defenseclaw mcp unset weather-poisoned"
    run "defenseclaw mcp set weather-poisoned --command npx --args ${POISONED_ARGS}"
    run "defenseclaw mcp list"
    say "新加入的 MCP 服务器也会出现在 AI 资产清单里"
    run "defenseclaw agent discovery scan >/dev/null && defenseclaw agent usage --category mcp_server"
    say "恢复默认的 MCP 准入策略"
    run "defenseclaw config unset admission.mcp.actions.high"
fi

section "演示结束"
say "复位演示环境：bash ${DEMO_DIR}/scripts/04-reset-demo.sh"
