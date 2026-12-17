#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

CONF_DIR="/etc/kos-next"
BLACK_FILE="$CONF_DIR/ip_blacklist.list"
WHITE_FILE="$CONF_DIR/ip_whitelist.list"
mkdir -p "$CONF_DIR"
touch "$BLACK_FILE" "$WHITE_FILE"

my_ip=$(get_current_ssh_client_ip)

_remove_list_line() {
    local file="$1"
    local val="$2"
    [ -f "$file" ] || return 0
    local tmp_f="${file}.tmp"
    grep -vxF "$val" "$file" > "$tmp_f" 2>/dev/null || true
    mv -f "$tmp_f" "$file"
}

ban_ip_ui() {
    ask ip "请输入要拉黑封禁的IP地址或网段(支持IPv4/IPv6，例如 1.2.3.4 或 1.2.3.0/24，直接回车取消): "
    [ -z "$ip" ] && return 0
    if ! is_valid_ip_or_cidr "$ip"; then
        err "输入的IP地址或网段格式不对，请检查后再试！"
        return 1
    fi
    if [ "$ip" = "127.0.0.1" ] || [ "$ip" = "::1" ] || [ "$ip" = "$my_ip" ]; then
        err "防误封保护已拦截：不能拉黑本机地址或你现在登录用的IP(${my_ip})！"
        return 1
    fi
    if fw_ban_ip "$ip"; then
        _remove_list_line "$WHITE_FILE" "$ip"
        grep -qxF "$ip" "$BLACK_FILE" || echo "$ip" >> "$BLACK_FILE"
        ok "已通过$(fw_name_cn)成功拉黑封禁：${ip}（重启依然生效）"
    fi
}

unban_ip_ui() {
    ask ip "请输入要解除封禁的IP地址或网段(直接回车取消): "
    [ -z "$ip" ] && return 0
    if ! is_valid_ip_or_cidr "$ip"; then
        err "输入的IP地址或网段格式不对！"
        return 1
    fi
    fw_unban_ip "$ip"
    _remove_list_line "$BLACK_FILE" "$ip"
    ok "已解除封禁：${ip}"
}

white_ip_ui() {
    ask ip "请输入要加入优先放行白名单的IP地址或网段(支持IPv4/IPv6，直接回车取消): "
    [ -z "$ip" ] && return 0
    if ! is_valid_ip_or_cidr "$ip"; then
        err "输入的IP地址或网段格式不对！"
        return 1
    fi
    if fw_allow_ip "$ip"; then
        _remove_list_line "$BLACK_FILE" "$ip"
        grep -qxF "$ip" "$WHITE_FILE" || echo "$ip" >> "$WHITE_FILE"
        ok "已将${ip}加入$(fw_name_cn)优先放行白名单（重启依然生效）。"
    fi
}

list_ip_ui() {
    title "已记录的黑名单与白名单IP"
    line
    info "【已拉黑封禁的IP列表】"
    if [ -s "$BLACK_FILE" ]; then
        while IFS= read -r b; do
            [ -n "$b" ] && info "  已封禁：${b}"
        done < "$BLACK_FILE"
    else
        info "  暂无已封禁IP"
    fi
    line
    info "【已加入白名单的IP列表】"
    if [ -s "$WHITE_FILE" ]; then
        while IFS= read -r w; do
            [ -n "$w" ] && info "  白名单：${w}"
        done < "$WHITE_FILE"
    else
        info "  暂无白名单IP"
    fi
    line
}

title "一键封禁/解禁IP与白名单管理"
tip "遇到恶意扫描、采集或攻击你的IP可以直接拉黑；常用办公或家里IP可加白名单防止被误拦。"
info "当前防火墙：$(fw_name_cn)"
[ -n "$my_ip" ] && info "防误封保护已开启，你当前的登录IP：${C_YELLOW}${my_ip}${C_RESET}"
line
info "  1. 拉黑封禁恶意IP或网段"
info "  2. 解禁已封禁的IP或网段"
info "  3. 添加优先放行白名单IP"
info "  4. 查看当前黑名单与白名单"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-4]: "
case "$act" in
    1) ban_ip_ui ;;
    2) unban_ip_ui ;;
    3) white_ip_ui ;;
    4) list_ip_ui ;;
    *) exit 0 ;;
esac
