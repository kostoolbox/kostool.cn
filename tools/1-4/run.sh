#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 配合ask改stderr修复crontab写入被提示语污染的致命Bug、转义URL中的%防crontab截断并校验单引号与写入结果
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

ensure_cron() {
    if ! command -v crontab >/dev/null 2>&1; then
        info "系统尚未安装定时任务组件，正在自动安装..."
        case "$PKG_MGR" in
            apt) pkg_install cron ;;
            dnf|yum) pkg_install cronie ;;
            apk) pkg_install dcron ;;
        esac
        svc_enable cron 2>/dev/null || svc_enable crond 2>/dev/null || true
        svc_restart cron 2>/dev/null || svc_restart crond 2>/dev/null || true
    fi
}

pick_schedule() {
    info "请选择这个任务多久自动执行一次：" >&2
    info "  1. 每隔1分钟执行一次" >&2
    info "  2. 每隔5分钟执行一次" >&2
    info "  3. 每隔30分钟执行一次" >&2
    info "  4. 每小时整点执行一次" >&2
    info "  5. 每天凌晨3点执行一次" >&2
    info "  6. 手动填写自定义时间规则(适合熟悉Cron的老手)" >&2
    ask sc "请输入序号[1-6]: "
    case "$sc" in
        1) echo "* * * * *" ;;
        2) echo "*/5 * * * *" ;;
        3) echo "*/30 * * * *" ;;
        4) echo "0 * * * *" ;;
        5) echo "0 3 * * *" ;;
        6)
            ask custom_sc "请输入5段定时规则(例如每天4点15分填 15 4 * * *): "
            echo "$custom_sc"
            ;;
        *) echo "" ;;
    esac
}

list_crons() {
    title "当前已设置的定时任务"
    line
    local content
    content=$(crontab -l 2>/dev/null || true)
    if [ -z "$content" ]; then
        info "目前还没有添加任何定时任务。"
    else
        local idx=1
        while IFS= read -r row; do
            info "  第${idx}条：${row}"
            idx=$((idx + 1))
        done <<< "$content"
    fi
    line
}

add_url_cron() {
    tip "适合网站定时采集、自动触发签到或保活接口，服务器会按时悄悄访问一次你填的网址。"
    ask url "请输入要定时访问的完整网址(例如 https://example.com/cron.php): "
    if [[ ! "$url" =~ ^https?:// ]] || [[ "$url" == *"'"* ]]; then
        err "网址格式不对（必须以 http:// 或 https:// 开头且不能包含单引号）！"
        return 1
    fi
    local expr
    expr=$(pick_schedule)
    [ -z "$expr" ] && { warn "已取消添加。"; return 0; }

    local cron_url="${url//%/\%}"
    local job="${expr} curl -fsS --max-time 15 '${cron_url}' >/dev/null 2>&1"
    if ! (crontab -l 2>/dev/null || true; echo "$job") | crontab -; then
        err "写入定时任务失败，请检查时间规则格式是否正确！"
        return 1
    fi
    ok "定时访问网址任务已添加成功！"
    info "生效规则：${job}"
}

add_cmd_cron() {
    tip "适合让服务器定时跑备份脚本或清理缓存命令。"
    ask cmd "请输入要定时执行的脚本路径或命令(例如 /bin/bash /root/backup.sh): "
    [ -z "$cmd" ] && { warn "命令不能为空。"; return 1; }
    local expr
    expr=$(pick_schedule)
    [ -z "$expr" ] && { warn "已取消添加。"; return 0; }

    local job="${expr} ${cmd}"
    if ! (crontab -l 2>/dev/null || true; echo "$job") | crontab -; then
        err "写入定时任务失败，请检查时间规则格式是否正确！"
        return 1
    fi
    ok "定时执行命令任务已添加成功！"
    info "生效规则：${job}"
}

del_cron() {
    list_crons
    local total
    total=$(crontab -l 2>/dev/null | wc -l)
    [ "$total" -eq 0 ] && return 0
    ask ln_num "请输入要删除的任务编号[1-${total}，直接回车取消]: "
    [ -z "$ln_num" ] && return 0
    if ! [[ "$ln_num" =~ ^[0-9]+$ ]] || [ "$ln_num" -lt 1 ] || [ "$ln_num" -gt "$total" ]; then
        err "输入的编号无效！"
        return 1
    fi
    crontab -l 2>/dev/null | sed "${ln_num}d" | crontab -
    ok "已删除第${ln_num}条定时任务！"
}

ensure_cron
title "定时任务快捷管理"
tip "可以让服务器按设定时间自动执行工作，比如定时访问网址或定时运行备份脚本。"
line
info "  1. 查看当前已有的定时任务"
info "  2. 新增【定时访问网址】任务"
info "  3. 新增【定时运行脚本/命令】任务"
info "  4. 删除某条定时任务"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-4]: "
case "$act" in
    1) list_crons ;;
    2) add_url_cron ;;
    3) add_cmd_cron ;;
    4) del_cron ;;
    *) exit 0 ;;
esac
