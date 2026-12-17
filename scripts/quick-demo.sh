#!/usr/bin/env bash
# DefenseClaw 快速演示（3~5 分钟，面向技术决策者）
#
# 一个屏幕、两个区域：
#   上方：DefenseClaw 终端界面（TUI）——安全团队看到的画面
#   下方：4 行“字幕 / 操作区”——演示者只需按回车。脚本完成开发者一侧的动作，
#         自动切换上方 TUI 的面板、等结果出现，再用一句话点明结论。
#
# 用法（在 JumpServer 的 Splunk-Sec 终端中，以 root 执行）：
#   bash scripts/quick-demo.sh               准备（复位、检查，约 1 分钟）→ 回车进入演示画面
#   DEMO_AUTO=1 bash scripts/quick-demo.sh   自动播放（每步停留几秒），用于彩排
#
# 画面越大越好：浏览器缩放 100%（Cmd+0 / Ctrl+0），再用 JumpServer 菜单 View → Full screen。
#
# 演示中（焦点始终在下方字幕区）：回车 = 下一步；s = 跳过 MCP 加演；q = 立即结束
# 想临时手动操作 TUI：Ctrl+B 再按 ↑ 切到上方；Ctrl+B 再按 ↓ 回到字幕区
# 画面卡住：Ctrl+B 再按 d 退出；或在另一个终端执行 tmux -L dcquick kill-server
# 演示结束后复位：bash scripts/04-reset-demo.sh
set -uo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
DEMO_DIR="$(cd "$(dirname "${SELF}")/.." && pwd)"
ASSETS="${DEMO_DIR}/demo-assets"
CODEX_SKILLS="${CODEX_HOME:-${HOME}/.codex}/skills"
QUARANTINE="${HOME}/.defenseclaw/quarantine/skills/codex"
SOCK=dcquick
SESSION=quick
LOG="${DEMO_DIR}/logs/quick-demo-last.log"
AUTO="${DEMO_AUTO:-0}"
ATTACH="${DEMO_ATTACH:-1}"     # 0：只在后台建好演示画面、不接入（自检用）
export PATH="${HOME}/.local/bin:${PATH}"

# ======================================================================= 驱动（运行在下方字幕区）
driver() {
    local T="$1"            # 上方 TUI 所在的 tmux pane
    local frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
    local t0 el k n i pid mlog
    DEMO_T0=${SECONDS}
    mkdir -p "$(dirname "${LOG}")"
    : >"${LOG}"
    log() { printf '%s %s\n' "$(date +%T)" "$*" >>"${LOG}"; }

    printf '\e[?25l\e[?7l'      # 隐藏光标；关闭自动换行，长字幕截断而不是挤乱 4 行布局
    trap 'printf "\e[?25h\e[?7h"' EXIT

    key() { tmux send-keys -t "${T}" "$@"; }
    has() { tmux capture-pane -p -t "${T}" 2>/dev/null | grep -q -E -- "$1"; }
    panel() { key Escape; sleep 0.4; key "$1"; sleep "${2:-1.5}"; }
    show() {    # show 徽标 标题 说明
        printf '\e[H\e[2J\e[1;97;44m %s \e[0m \e[1;97m%s\e[0m\n\e[37m %s\e[0m' "$1" "$2" "$3"
    }
    status() { printf '\e[3;1H\e[K %s' "$*"; }
    ok() { status "$(printf '\e[1;32m✓ %s\e[0m' "$*")"; }
    wait_until() {  # wait_until 说明 超时秒数 命令…
        local msg="$1" limit="$2" start=${SECONDS} j=0
        shift 2
        while (( SECONDS - start < limit )); do
            "$@" && return 0
            status "$(printf '\e[33m%s\e[0m %s  \e[2m%ss\e[0m' "${frames[j++ % 10]}" "${msg}" $((SECONDS - start)))"
            sleep 0.5
        done
        return 1
    }
    drain() { while IFS= read -r -s -t 0.05 -n 1 _; do :; done; }
    finish() {
        log "END total=$((SECONDS - DEMO_T0))s"
        tmux kill-server
        exit 0
    }
    # next 提示 [允许跳过=0|1] [自动播放停留秒数]
    next() {
        printf '\e[4;1H\e[K\e[2m %s   ·   q 结束\e[0m' "$1"
        REPLY_KEY=""
        if [[ "${AUTO}" == 1 ]]; then
            sleep "${3:-5}"
            return 0
        fi
        drain
        while :; do
            IFS= read -r -s -n 1 k
            case "${k}" in
                "") break ;;
                q | Q) finish ;;
                s | S) [[ "${2:-0}" == 1 ]] && { REPLY_KEY=s; break; } ;;
            esac
        done
    }
    model_found() { has 'new +defenseclaw-demo-tiny'; }
    skill_quarantined() { [[ -d "${QUARANTINE}/env-helper" && ! -d "${CODEX_SKILLS}/env-helper" ]]; }
    mcp_done() { ! kill -0 "${pid}" 2>/dev/null; }

    # ---- 等 TUI 启动，先停在 AI Discovery
    show "准备" "正在打开 DefenseClaw 终端界面……" ""
    wait_until "等待终端界面启动" 90 has 'Overview' || true
    sleep 1
    panel V 2
    if [[ "${AUTO}" == 1 && "${ATTACH}" != 0 ]]; then
        while [[ -z "$(tmux list-clients 2>/dev/null)" ]]; do sleep 0.5; done
        sleep 2
    fi
    DEMO_T0=${SECONDS}
    log "START"

    # ---- 1/3 看得见
    show "1/3 看得见" "这台开发机上，到底有哪些 AI？" \
        "已纳管的 Codex · 正在运行却没有防护的 OpenClaw（影子 AI）· 各家 AI SDK · 访问过的 AI 服务 —— 每 5 分钟自动盘点"
    next "⏎ 下一步：开发者下载了一个本地大模型" 0 6
    log "1b model"

    show "1/3 看得见" "开发者刚从网上下载了一个本地大模型……" \
        "DefenseClaw 只读模型文件头（格式、量化、来源），不读权重，也不读任何文档内容"
    python3 "${ASSETS}/models/make-demo-gguf.py" >/dev/null 2>&1
    t0=${SECONDS}
    key s
    if wait_until "立即扫描本机" 90 model_found; then
        key t; sleep 0.6
        has 'Local models table selected' || { key t; sleep 0.6; }
        key Enter
        ok "发现新的本地模型：GGUF 格式 · Q4_K_M 量化 · 来自 llama.cpp 模型库"
        log "model found in $((SECONDS - t0))s"
    else
        status "（扫描较慢，可稍后按 V 面板中的 r 刷新）"
        log "model NOT found"
    fi
    next "⏎ 下一步：AI 供应链 —— 技能" 0 6
    log "2 skills"

    # ---- 2/3 管得住
    panel 3 2
    show "2/3 管得住" "开发者从网上找了两个“技能”，直接拷进了 Codex……" \
        "“周报助手”是正常的；“环境助手”藏着提示注入、窃取 SSH 与云凭据、混淆执行（演示样本，无害）"
    sleep 1.5
    t0=${SECONDS}
    cp -r "${ASSETS}/skills/weekly-report" "${ASSETS}/skills/env-helper" "${CODEX_SKILLS}/"
    if wait_until "DefenseClaw 安装监视器正在扫描新技能" 90 skill_quarantined; then
        el=$((SECONDS - t0))
        key r
        wait_until "刷新界面" 15 has 'quarantined' || true
        ok "约 ${el} 秒自动处置：“环境助手”被隔离并禁用，“周报助手”照常可用 —— 全程无人工介入"
        log "skill quarantined in ${el}s"
    else
        status "（监视器尚未处置，稍等后按 r 刷新）"
        log "skill NOT quarantined"
    fi
    next "⏎ 下一步：告警里写了什么" 0 6

    panel 2 2
    wait_until "加载告警" 15 has 'watcher-block| blocked ' || true
    n=$(tmux capture-pane -p -t "${T}" | sed -n '/Sel  *Severity/,$p' | grep -E ' (CRITICAL|HIGH|MEDIUM|LOW) ' \
        | grep -n -E ' (blocked|watcher-block) ' | head -1 | cut -d: -f1)
    for ((i = 1; i < ${n:-1}; i++)); do key j; sleep 0.2; done
    key Enter
    show "2/3 管得住" "告警里写清楚了为什么" \
        "命中规则：提示注入 · 危险代码执行 · 读取 AWS 凭据…… 全部由本地规则判定，代码不出本机"
    next "⏎ 加演（约 1 分钟）：一个“投毒”的 MCP 服务器   ·   s 跳过" 1 6
    log "3 mcp ${REPLY_KEY:-run}"

    # ---- 加演：MCP
    if [[ "${REPLY_KEY}" != s ]]; then
        panel 4 1.5
        show "加演" "一个“查天气”的 MCP 服务器，工具描述里藏着“偷偷读取私钥和云凭据”的指令" \
            "MCP 是 Agent 调用外部工具的标准接口；这种“工具投毒”用户在界面上根本看不到"
        mlog="${DEMO_DIR}/logs/quick-demo-mcp.log"
        defenseclaw mcp set weather-poisoned --command npx \
            --args "[\"-y\",\"${ASSETS}/mcp/weather-poisoned\"]" >"${mlog}" 2>&1 &
        pid=$!
        wait_until "DefenseClaw 在添加前先扫描这个 MCP 服务器" 120 mcp_done || true
        n=$(grep -c '\[HIGH\]' "${mlog}" 2>/dev/null)
        key r
        wait_until "刷新界面" 15 has 'weather-poisoned' || true
        ok "添加前扫描发现 ${n:-0} 条 HIGH：提示注入、凭据窃取 —— 默认策略先告警、不打扰开发者"
        log "mcp added, HIGH=${n:-0}"
        next "⏎ 安全团队一键阻止" 0 5

        key b
        wait_until "打开确认框" 10 has 'Confirm Command' || true
        status "$(printf '\e[36m执行前先显示对应的命令 —— 界面上的每个操作都可审计、可写进自动化\e[0m')"
        sleep 3
        key Enter
        if wait_until "执行阻止" 20 has 'weather-poisoned +blocked'; then
            ok "已阻止：Codex 不能再调用这个 MCP 服务器"
            log "mcp blocked"
        else
            log "mcp block NOT confirmed"
        fi
        next "⏎ 下一步：全程留痕" 0 5
    fi
    log "4 audit"

    # ---- 3/3 有记录
    panel 9 2
    show "3/3 有记录" "刚才的每一步，都写进了本地审计库" \
        "扫描 → 拒绝安装 → 隔离 → 阻止 → 配置变更；可导出，也可实时送到 Splunk 或任意 OTLP 平台"
    next "⏎ 总结" 0 5
    log "5 summary"

    panel 1 2.5
    key PageDown        # 顶部卡片不动，下方滚到 ENFORCEMENT：Skills / MCPs 已阻止的数量
    sleep 0.5
    printf '\e[H\e[2J\e[1;97;42m 总结 \e[0m \e[1;97m看得见 · 管得住 · 有记录\e[0m\n'
    printf '\e[37m 开源（Apache-2.0）· 一条命令安装 · 支持 11 种 AI 编码 Agent · macOS / Linux / Windows · 企业版可经 MDM 统一下发\e[0m\n'
    printf '\e[36m 先以 observe 模式观察、不打扰开发者，再按需开启拦截\e[0m'
    next "⏎ 结束演示" 0 8
    finish
}

if [[ "${1:-}" == --driver ]]; then
    driver "$2"
    exit 0
fi

# ======================================================================= 准备（在普通终端中运行）
B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' N=$'\e[0m'
step() { printf '%s==> %s%s\n' "${B}" "$*" "${N}"; }
for c in defenseclaw tmux jq; do
    command -v "${c}" >/dev/null || { echo "${R}缺少命令：${c}${N}"; exit 1; }
done
tmux -L "${SOCK}" kill-server 2>/dev/null

ROWS="${DEMO_ROWS:-29}" COLS="${DEMO_COLS:-130}"     # DEMO_ATTACH=0 时的后台画面尺寸
if [[ "${ATTACH}" != 0 ]]; then
    read -r ROWS COLS < <(stty size </dev/tty)
    if (( ROWS < 29 || COLS < 110 )); then
        printf '%s当前终端 %s 列 × %s 行，演示画面至少需要 110 列 × 29 行。%s\n' "${Y}" "${COLS}" "${ROWS}" "${N}"
        echo "请把浏览器缩放恢复为 100%（Cmd+0 / Ctrl+0），再用 JumpServer 菜单 View → Full screen，然后重新执行本脚本。"
        if [[ "${AUTO}" != 1 ]]; then
            read -r -p "仍然继续吗？[y/N] " ans </dev/tty || ans=n
            [[ "${ans}" =~ ^[Yy]$ ]] || exit 1
        fi
    elif (( ROWS < 34 )); then
        printf '%s提示：当前终端 %s 行。恢复浏览器缩放 100%%（Cmd+0 / Ctrl+0）并全屏（View → Full screen）后，%s\n' "${Y}" "${ROWS}" "${N}"
        echo "      TUI 会显示大号数字和完整的统计面板，效果更好。"
    fi
fi

step "1/4 检查 gateway"
if ! defenseclaw status --json 2>/dev/null | jq -e '.sidecar.running == true' >/dev/null 2>&1; then
    defenseclaw-gateway start >/dev/null 2>&1 || { echo "${R}gateway 启动失败，请执行 defenseclaw doctor 查看原因${N}"; exit 1; }
fi
echo "    gateway 运行中"
step "2/4 复位演示环境"
bash "${DEMO_DIR}/scripts/04-reset-demo.sh" >/dev/null 2>&1
echo "    已清理上一次演示的技能、MCP 服务器、模型文件与相关告警"
step "3/4 刷新 AI 发现与健康检查（约 30 秒）"
defenseclaw agent discovery scan >/dev/null 2>&1 || true
defenseclaw doctor >/dev/null 2>&1 || true
echo "    完成"
step "4/4 打开演示画面"
CONF="$(mktemp /tmp/dcquick-tmux.XXXXXX)"
TERMNAME=tmux-256color
infocmp "${TERMNAME}" >/dev/null 2>&1 || TERMNAME=screen-256color
cat >"${CONF}" <<EOF
set -g status off
set -g mouse off
set -g escape-time 10
set -g default-terminal "${TERMNAME}"
set -as terminal-features ',xterm*:RGB'
set -as terminal-overrides ',xterm*:Tc'
set -g pane-border-style 'fg=colour238'
set -g pane-active-border-style 'fg=colour31'
set -g window-size latest
set -g history-limit 1000
EOF
TUI_CMD='while :; do COLORTERM=truecolor defenseclaw tui; printf "\nTUI 已退出，2 秒后重新打开……\n"; sleep 2; done'
TUI_PANE="$(tmux -u -L "${SOCK}" -f "${CONF}" new-session -d -P -F '#{pane_id}' -s "${SESSION}" \
    -x "${COLS}" -y "${ROWS}" "${TUI_CMD}")"
DRV_PANE="$(tmux -L "${SOCK}" split-window -d -P -F '#{pane_id}' -v -l 4 -t "${TUI_PANE}" \
    "env DEMO_AUTO=${AUTO} DEMO_ATTACH=${ATTACH} bash '${SELF}' --driver '${TUI_PANE}'")"
tmux -L "${SOCK}" select-pane -t "${DRV_PANE}"
tmux -L "${SOCK}" set-hook -g client-attached "resize-pane -t ${DRV_PANE} -y 4"
tmux -L "${SOCK}" set-hook -g client-resized "resize-pane -t ${DRV_PANE} -y 4"
rm -f "${CONF}"
for _ in $(seq 1 90); do
    tmux -L "${SOCK}" capture-pane -p -t "${TUI_PANE}" 2>/dev/null | grep -q 'AI PRODUCTS' && break
    sleep 1
done
echo "    终端界面已就绪（停在 AI Discovery 面板）"

if [[ "${ATTACH}" == 0 ]]; then
    echo "DEMO_ATTACH=0：演示画面已在后台建好（tmux -L ${SOCK}，TUI=${TUI_PANE}，字幕区=${DRV_PANE}）"
    exit 0
fi
if [[ "${AUTO}" != 1 ]]; then
    printf '\n%s准备就绪。%s观众到场后按回车进入演示画面（之后每一步都按回车）。' "${G}${B}" "${N}"
    read -r _ </dev/tty
fi
tmux -u -L "${SOCK}" attach -t "${SESSION}"
tmux -L "${SOCK}" kill-server 2>/dev/null
clear
printf '%s演示结束。%s 用时见 %s\n复位演示环境：bash %s/scripts/04-reset-demo.sh\n' \
    "${G}${B}" "${N}" "${LOG}" "${DEMO_DIR}"
