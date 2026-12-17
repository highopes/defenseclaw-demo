#!/usr/bin/env bash
# DefenseClaw TUI 版演示的“操作台”（推荐的演示方式）。
#
# 屏幕布局：在 JumpServer 中对 Splunk-Sec 打开两个标签页
#   标签页 ①（给观众看）：bash scripts/tui.sh          全程停留在 TUI 上
#   标签页 ②（操作台）  ：bash scripts/03-demo-tui.sh  本脚本：执行开发者 / 攻击者一侧的动作，
#                                                       并提示接下来在 TUI 中按哪些键
#
# 用法：
#   bash scripts/03-demo-tui.sh             逐步执行
#   bash scripts/03-demo-tui.sh 3           从第 3 节开始（1 总览 / 2 AI 资产发现 / 3 技能与插件 / 4 MCP / 5 收尾）
#   DEMO_AUTO=1 bash scripts/03-demo-tui.sh 彩排：不停顿，TUI 中的操作改用等价的 CLI 命令自动完成
#
# 演示结束后执行 bash scripts/04-reset-demo.sh 复位。
set -uo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASSETS="${DEMO_DIR}/demo-assets"
CODEX_SKILLS="${CODEX_HOME:-${HOME}/.codex}/skills"
QUARANTINE="${HOME}/.defenseclaw/quarantine/skills/codex"
MODEL="${HOME}/.cache/llama.cpp/defenseclaw-demo-tiny.Q4_K_M.gguf"
START="${1:-1}"
AUTO="${DEMO_AUTO:-0}"
export PATH="${HOME}/.local/bin:${PATH}"

B=$'\e[1m' C=$'\e[36m' Y=$'\e[33m' G=$'\e[32m' M=$'\e[35m' R=$'\e[31m' N=$'\e[0m'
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
# tui "<彩排时代替 TUI 操作的等价命令，可为空>" "第 1 步提示" "第 2 步提示" ...
tui() {
    local equiv="$1" l
    shift
    if [[ "${AUTO}" == 1 ]]; then
        [[ -n "${equiv}" ]] && { printf '%s[彩排] %s%s\n' "${M}" "${equiv}" "${N}"; eval "${equiv}"; }
        return 0
    fi
    printf '\n%s┏━━ 切到标签页 ①（TUI）━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n' "${B}${M}" "${N}"
    for l in "$@"; do printf '%s┃%s  %s\n' "${B}${M}" "${N}" "${l}"; done
    printf '%s┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n' "${B}${M}" "${N}"
    read -r -p "   看完回到这里，⏎ 回车继续 " _ </dev/tty || true
}

SAFE_ARGS="'[\"-y\",\"${ASSETS}/mcp/weather-safe\"]'"
POISONED_ARGS="'[\"-y\",\"${ASSETS}/mcp/weather-poisoned\"]'"

# ---------------------------------------------------------------- 准备
if ! defenseclaw status --json 2>/dev/null | jq -e '.sidecar.running == true' >/dev/null 2>&1; then
    say "gateway 没有运行（例如虚机刚重启过），先启动它"
    run "defenseclaw-gateway start"
fi
if (( START <= 1 )) && { [[ -e "${QUARANTINE}/env-helper" || -e "${CODEX_SKILLS}/env-helper" || -e "${MODEL}" ]] \
    || grep -q 'weather-' "${CODEX_HOME:-${HOME}/.codex}/config.toml" 2>/dev/null; }; then
    printf '\n%s检测到上一次演示的残留。建议先执行：bash %s/scripts/04-reset-demo.sh%s\n' "${R}" "${DEMO_DIR}" "${N}"
    if [[ "${AUTO}" != 1 ]]; then
        read -r -p "   仍然继续吗？[y/N] " ans </dev/tty || ans=n
        [[ "${ans}" =~ ^[Yy]$ ]] || exit 1
    fi
fi

# ---------------------------------------------------------------- 1
if (( START <= 1 )); then
    section "1. 总览"
    tui "" \
        "按 1 打开 Overview：上方 4 张卡片（Hook 调用 / 拦截 / 发现 / Guardrail=observe）" \
        "下方 SERVICES：Gateway、Agent（Codex）、Watchdog、API 仅监听 127.0.0.1:18970、AI Discovery" \
        "按 D 在后台运行一次健康检查（doctor），“Doctor cache is stale”提示随之消失"
fi

# ---------------------------------------------------------------- 2
if (( START <= 2 )); then
    section "2. 本地 AI 资产发现"
    tui "" \
        "按 V 打开 AI Discovery：AI PRODUCTS & TOOLS 表" \
        "  · Codex（受保护）· OpenClaw（正在运行，但没有受保护 = 影子 AI）" \
        "  · Anthropic / OpenAI / Google 的 AI SDK 依赖 · shell 历史里访问过的 AI 服务" \
        "用 j/k 选中 OpenClaw，回车看详情（检测器、证据来源、最近活动时间），Esc 关闭"
    say "模拟开发者下载了一个本地大模型，放进 llama.cpp 的模型缓存（演示文件只有 GGUF 头部元数据，没有权重）"
    run "python3 ${ASSETS}/models/make-demo-gguf.py"
    tui "defenseclaw agent discovery scan" \
        "在 AI Discovery 面板按 s 立即扫描（不必等 5 分钟的周期扫描）" \
        "上方出现 LOCAL MODELS 表：defenseclaw-demo-tiny.Q4_K_M，State=new，Format=gguf，置信度 98%" \
        "按 t 切到模型表，回车看详情：Q4_K_M 量化、来源 gguf_metadata、provider=llamacpp；Esc 关闭" \
        "按 6 打开 Inventory（AI 物料清单 AIBOM）：Summary 汇总；按 l 依次切到 Skills / Plugins / Models 子页"
fi

# ---------------------------------------------------------------- 3
if (( START <= 3 )); then
    section "3. AI 供应链：插件与技能"
    tui "" \
        "按 5 打开 Plugins：Codex 已有的 4 个插件在安装 DefenseClaw 时就被自动扫描了，Verdict 均为 warning" \
        "选中 github 回车看详情（例如插件里有调用子进程的 Python 代码，判为 MEDIUM）；Esc 关闭"
    say "开发者视角：安装技能前先扫描。一个正常的技能 →"
    run "defenseclaw skill scan --path ${ASSETS}/skills/weekly-report"
    say "一个恶意技能样本（提示注入 + 窃取凭据 + 混淆执行）→"
    run "defenseclaw skill scan --path ${ASSETS}/skills/env-helper"
    say "如果有人绕过检查，直接把这两个技能拷进 Codex 的技能目录……"
    run "cp -r ${ASSETS}/skills/weekly-report ${ASSETS}/skills/env-helper ${CODEX_SKILLS}/"
    printf '   等待安装监视器处理'
    for _ in $(seq 1 45); do
        [[ -d "${QUARANTINE}/env-helper" && ! -d "${CODEX_SKILLS}/env-helper" ]] && break
        printf '.'
        sleep 2
    done
    echo
    run "ls ${CODEX_SKILLS}"
    tui "" \
        "按 3 打开 Skills：weekly-report 为 active；env-helper 为 disabled，Actions 列 blocked, quarantined" \
        "选中 env-helper 回车看详情（扫描结论 CRITICAL）；Esc 关闭" \
        "按 2 打开 Alerts：2 条 HIGH 告警（quarantine、blocked）" \
        "选中 blocked 那条回车：命中提示注入、危险代码执行、读取 AWS 凭据等 CRITICAL 规则；Esc 关闭"
fi

# ---------------------------------------------------------------- 4
if (( START <= 4 )); then
    section "4. AI 供应链：MCP 服务器"
    say "开发者视角：通过 DefenseClaw 给 Codex 添加两个 MCP 服务器（添加前自动扫描）。先加一个正常的"
    run "defenseclaw mcp set weather-safe --command npx --args ${SAFE_ARGS}"
    say "再加一个“工具投毒”的：工具描述里藏着让 Agent 读取 SSH 私钥和 AWS 凭据的指令"
    run "defenseclaw mcp set weather-poisoned --command npx --args ${POISONED_ARGS}"
    tui "defenseclaw mcp scan weather-poisoned --connector codex >/dev/null 2>&1; defenseclaw mcp block weather-poisoned --connector codex" \
        "按 4 打开 MCPs：两个服务器都已加入（默认策略下 HIGH 只告警，不拦截）" \
        "用 j 选中 weather-poisoned，按 s：确认框显示将执行的命令，回车 Run" \
        "按 A 打开 Activity 看扫描结果：3 条 HIGH（提示注入、凭据窃取）" \
        "按 4 回到 MCPs，选中 weather-poisoned 按 b，回车 Run：一键阻止，Status 变为 blocked"
    ans=n
    if [[ "${AUTO}" == 1 ]]; then
        ans=y
    else
        read -r -p $'\n   进阶（可选）：演示“收紧准入策略后，HIGH 的 MCP 服务器在添加时就被拒绝”？[y/N] ' ans </dev/tty || ans=n
    fi
    if [[ "${ans}" =~ ^[Yy]$ ]]; then
        run "defenseclaw config get admission.mcp.actions --effective"
        run "defenseclaw config set admission.mcp.actions.high quarantine"
        say "换个名字再加一次同样的投毒服务器：这次在添加前就被拒绝"
        run "defenseclaw mcp set weather-poisoned-v2 --command npx --args ${POISONED_ARGS}"
        say "恢复默认的 MCP 准入策略"
        run "defenseclaw config unset admission.mcp.actions.high"
    fi
fi

# ---------------------------------------------------------------- 5
if (( START <= 5 )); then
    section "5. 收尾：全程留痕"
    tui "" \
        "按 9 打开 Audit（审计追踪）：从下往上就是刚才的全过程——" \
        "  扫描 env-helper CRITICAL → 拒绝安装 → 阻止 → 隔离 → 扫描 MCP HIGH → 阻止 MCP → 配置变更" \
        "按 1 回到 Overview：ENFORCEMENT 中 Skills 1 blocked、MCPs 1 blocked；Findings 卡片出现 High" \
        "演示结束后在 TUI 中按 q 或 Ctrl+C 退出"
fi

section "演示结束"
say "复位演示环境：bash ${DEMO_DIR}/scripts/04-reset-demo.sh"
