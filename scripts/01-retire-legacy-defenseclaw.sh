#!/usr/bin/env bash
# 停用并移除旧版（0.x 源码构建）DefenseClaw 的运行时，为安装最新版腾出干净环境。
#
# - 不触碰任何源码 / 开发目录（如 /root/defenseclaw-prs、/root/defenseclaw-main）。
# - 旧运行时的文件整体“搬走”到备份目录，而不是删除，可随时还原（见备份目录中的 RESTORE.txt）。
# - 可重复执行：已经处理过的步骤会跳过；新版安装之后再执行也不会影响新版。
#
# 用法：bash 01-retire-legacy-defenseclaw.sh [备份目录]
set -uo pipefail

BACKUP="${1:-/root/defenseclaw-legacy-0.5.0-backup}"
OLD_HOME="${HOME}/.defenseclaw"
BIN="${HOME}/.local/bin"
OC_JSON="${HOME}/.openclaw/openclaw.json"
OC_EXT="${HOME}/.openclaw/extensions/defenseclaw"
SPLUNK_CTR="defenseclaw-splunk-local-splunk-1"
# 固定使用系统 Python：旧开发环境把 ~/.defenseclaw/.venv/bin 放在 PATH 最前面，搬走后 python3 会失效
PY=/usr/bin/python3
[[ -x "${PY}" ]] || PY="$(command -v python3)"

say() { printf '\n==> %s\n' "$*"; }
ok() { printf '    OK  %s\n' "$*"; }
skip() { printf '    --  %s\n' "$*"; }

# ~/.defenseclaw 里装的是不是 0.x 旧版？（新版装好后同一路径属于新版，不能再动）
LEGACY_VER="$("${OLD_HOME}/.venv/bin/defenseclaw" --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
LEGACY=false
[[ "${LEGACY_VER}" == 0.* ]] && LEGACY=true
echo "~/.defenseclaw 中的版本: ${LEGACY_VER:-无}（legacy=${LEGACY}）"

mkdir -p "${BACKUP}"/{local-bin,openclaw,shell}
chmod 700 "${BACKUP}"

say "0. 记录清理前状态 -> ${BACKUP}/state-before.txt"
if [[ ! -f "${BACKUP}/state-before.txt" ]]; then
    {
        date
        echo "--- legacy version: ${LEGACY_VER}"
        echo "--- ~/.local/bin"; ls -la "${BIN}"
        echo "--- processes"; ps -eo pid,etime,cmd | grep -i -E 'defenseclaw|openclaw|skill-scanner|mcp-scanner' | grep -v grep
        echo "--- listeners"; ss -ltnp
        echo "--- docker"; docker ps -a --format '{{.Names}}\t{{.Image}}\t{{.Status}}'
    } >"${BACKUP}/state-before.txt" 2>&1
    ok "已记录"
else
    skip "已存在，跳过"
fi

say "1. 从 OpenClaw 卸载旧版 DefenseClaw 插件（它会拦截 OpenClaw 的模型请求并持续连接旧 sidecar）"
if [[ -f "${OC_JSON}" ]] && grep -q '"defenseclaw"' "${OC_JSON}"; then
    [[ -f "${BACKUP}/openclaw/openclaw.json.before" ]] || cp -a "${OC_JSON}" "${BACKUP}/openclaw/openclaw.json.before"
    if [[ -d "${OC_EXT}" && ! -d "${BACKUP}/openclaw/extension-defenseclaw" ]]; then
        cp -a "${OC_EXT}" "${BACKUP}/openclaw/extension-defenseclaw"
    fi
    openclaw plugins uninstall defenseclaw --force 2>&1 | grep -v -E 'danger-pkg|^Config warnings|^\[defenseclaw\]' | tail -5
    # 清理卸载命令可能遗留的引用（allow 列表、load.paths 等）
    "${PY}" - "${OC_JSON}" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
pl = d.get("plugins", {})
if "allow" in pl:
    pl["allow"] = [x for x in pl["allow"] if x != "defenseclaw"]
for k in ("entries", "installs"):
    if isinstance(pl.get(k), dict):
        pl[k].pop("defenseclaw", None)
if isinstance(pl.get("load"), dict) and "paths" in pl["load"]:
    pl["load"]["paths"] = [x for x in pl["load"]["paths"] if "defenseclaw" not in x]
with open(p, "w") as fh:
    json.dump(d, fh, indent=2, ensure_ascii=False)
    fh.write("\n")
PY
    if grep -q -i 'defenseclaw' "${OC_JSON}"; then
        echo "    !!  openclaw.json 中仍有 defenseclaw 引用，请人工检查"
    else
        ok "openclaw.json 已无 defenseclaw 引用"
    fi
    [[ -d "${OC_EXT}" ]] && rm -rf "${OC_EXT}"
    ok "插件目录已移除（备份在 ${BACKUP}/openclaw/）"
else
    skip "OpenClaw 未引用 defenseclaw 插件"
fi
if systemctl --user is-active --quiet openclaw-gateway 2>/dev/null; then
    if journalctl --user -u openclaw-gateway --since "-3min" --no-pager 2>/dev/null | grep -q 'defenseclaw.plugin'; then
        systemctl --user restart openclaw-gateway
        sleep 10
        ok "openclaw-gateway 已重启以卸载旧插件: $(systemctl --user is-active openclaw-gateway)"
    else
        skip "openclaw-gateway 近 3 分钟没有旧插件日志，无需重启"
    fi
fi

say "2. 停止旧版 DefenseClaw 本地 Splunk 容器（splunk-bridge），并取消自动重启"
if docker inspect "${SPLUNK_CTR}" >/dev/null 2>&1; then
    docker update --restart=no "${SPLUNK_CTR}" >/dev/null && ok "restart=no"
    if [[ "$(docker inspect -f '{{.State.Paused}}' "${SPLUNK_CTR}")" == "true" ]]; then
        docker unpause "${SPLUNK_CTR}" >/dev/null
    fi
    if [[ "$(docker inspect -f '{{.State.Running}}' "${SPLUNK_CTR}")" == "true" ]]; then
        docker stop -t 60 "${SPLUNK_CTR}" >/dev/null && ok "已停止（容器与数据卷保留）"
    else
        skip "容器已是停止状态"
    fi
else
    skip "没有 ${SPLUNK_CTR} 容器"
fi

say "3. 结束残留的旧版进程（gateway / watchdog / scanner API）"
if [[ "${LEGACY}" == true ]]; then
    pids="$(pgrep -f "${OLD_HOME}/\.venv/|skill-scanner-api|mcp-scanner-api" || true)"
    gpid="$("${PY}" -c 'import json,sys; print(json.load(open(sys.argv[1])).get("pid",""))' "${OLD_HOME}/gateway.pid" 2>/dev/null || true)"
    [[ -n "${gpid}" && -e "/proc/${gpid}" ]] && pids="${pids} ${gpid}"
    if [[ -n "${pids// /}" ]]; then
        # shellcheck disable=SC2086
        kill ${pids} 2>/dev/null; sleep 3; ok "已结束: ${pids}"
    else
        skip "没有残留进程"
    fi
else
    skip "~/.defenseclaw 不是 0.x 旧版"
fi

say "4. 把旧运行时目录 ~/.defenseclaw 整体搬到备份目录（config、audit.db、venv、日志都在里面）"
if [[ "${LEGACY}" == true && ! -e "${BACKUP}/dot-defenseclaw" ]]; then
    mv "${OLD_HOME}" "${BACKUP}/dot-defenseclaw" && ok "-> ${BACKUP}/dot-defenseclaw"
else
    skip "~/.defenseclaw 不是 0.x 旧版，或备份中已有 dot-defenseclaw"
fi

say "5. 把旧版的命令入口从 ~/.local/bin 搬走"
if [[ ! -e "${OLD_HOME}" ]]; then
    for f in defenseclaw defenseclaw-gateway skill-scanner skill-scanner-api skill-scanner-pre-commit mcp-scanner mcp-scanner-api; do
        t="${BIN}/${f}"
        if [[ -L "${t}" ]] && readlink "${t}" | grep -q "${OLD_HOME}/.venv"; then
            mv "${t}" "${BACKUP}/local-bin/" && ok "${f}（指向旧 venv 的链接）"
        elif [[ "${f}" == defenseclaw-gateway && -f "${t}" ]] && "${t}" --version 2>&1 | grep -q 'version dev'; then
            mv "${t}" "${BACKUP}/local-bin/" && ok "${f}（旧 dev 构建）"
        else
            skip "${f}"
        fi
    done
else
    skip "~/.defenseclaw 仍存在（可能已是新版），不动 ~/.local/bin"
fi

say "6. 从 ~/.bashrc 去掉旧开发环境加入的 ~/.defenseclaw/.venv/bin（它会遮蔽系统 python3）"
if grep -q '^if \[ -d "\$HOME/.defenseclaw/.venv/bin" \]' "${HOME}/.bashrc"; then
    [[ -f "${BACKUP}/shell/bashrc.before" ]] || cp -a "${HOME}/.bashrc" "${BACKUP}/shell/bashrc.before"
    if "${PY}" - "${HOME}/.bashrc" <<'PY'
import sys
p = sys.argv[1]
lines = open(p).read().split("\n")
out, i = [], 0
while i < len(lines):
    l = lines[i]
    if l.startswith('if [ -d "$HOME/.defenseclaw/.venv/bin" ]'):
        out.append("# [retired] 旧版 DefenseClaw 0.x 开发环境的 venv PATH；新版只需要 ~/.local/bin")
        while i < len(lines):
            out.append("# " + lines[i])
            if lines[i].strip() == "fi":
                break
            i += 1
    else:
        out.append(l)
    i += 1
open(p, "w").write("\n".join(out))
PY
    then
        ok "已注释掉（原文件备份在 ${BACKUP}/shell/bashrc.before）"
    else
        echo "    !!  修改 ~/.bashrc 失败"
    fi
else
    skip "~/.bashrc 中没有该段"
fi

if [[ ! -f "${BACKUP}/RESTORE.txt" ]]; then
    cat >"${BACKUP}/RESTORE.txt" <<EOF
旧版 DefenseClaw ${LEGACY_VER:-0.x} 运行时备份（$(date '+%F %T')）
  dot-defenseclaw/     原 ~/.defenseclaw（config.yaml、audit.db、.venv、日志、splunk-bridge 等）
  local-bin/           原 ~/.local/bin 中的 defenseclaw、defenseclaw-gateway、*-scanner 入口
  openclaw/            原 ~/.openclaw/openclaw.json 与 extensions/defenseclaw 插件
  shell/bashrc.before  原 ~/.bashrc
如需回到旧版：先卸载新版（见新版文档 Uninstall），再把以上文件放回原位，
然后 systemctl --user restart openclaw-gateway；docker update --restart=unless-stopped ${SPLUNK_CTR}。
EOF
fi

say "完成。备份目录: ${BACKUP}"
ls -la "${BACKUP}"
