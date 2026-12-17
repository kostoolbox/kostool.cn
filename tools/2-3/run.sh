#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 按当前防火墙类型自动匹配Fail2ban的banaction(兼容Debian12纯nftables)、卸载停止服务适配多init系统
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

JAIL_LOCAL="/etc/fail2ban/jail.d/kos-sshd.local"

print_f2b_status_cn() {
    local raw
    raw=$(fail2ban-client status sshd 2>/dev/null || true)
    if [ -z "$raw" ]; then
        warn "防护服务当前未启动，或尚未开启SSH保护规则。"
        return 0
    fi
    local cur_fail tot_fail cur_ban tot_ban ban_list
    cur_fail=$(echo "$raw" | awk -F: '/Currently failed/{gsub(/^[ \t]+/,"",$2); print $2}')
    tot_fail=$(echo "$raw" | awk -F: '/Total failed/{gsub(/^[ \t]+/,"",$2); print $2}')
    cur_ban=$(echo "$raw" | awk -F: '/Currently banned/{gsub(/^[ \t]+/,"",$2); print $2}')
    tot_ban=$(echo "$raw" | awk -F: '/Total banned/{gsub(/^[ \t]+/,"",$2); print $2}')
    ban_list=$(echo "$raw" | awk -F: '/Banned IP list/{gsub(/^[ \t]+/,"",$2); print $2}')

    line
    ok "SSH防暴力破解保护正在运行中！"
    info "正在观察的输错密码次数：${cur_fail:-0}次（累计拦截失败尝试：${tot_fail:-0}次）"
    info "当前正在封禁中的恶意IP：${cur_ban:-0}个（累计已封禁过：${tot_ban:-0}次）"
    if [ -n "$ban_list" ]; then
        info "当前被封禁的IP列表：${C_YELLOW}${ban_list}${C_RESET}"
    else
        info "当前被封禁的IP列表：暂无被封禁的IP"
    fi
    line
}

install_f2b() {
    local ssh_port client_ip maxretry bantime backend
    ssh_port=$(get_ssh_port)
    client_ip=$(get_current_ssh_client_ip)

    tip "工具会自动识别你的SSH端口(${ssh_port})，并把你当前IP(${client_ip:-本机})加入白名单，防止误封自己。"
    ask maxretry "连续输错密码几次后自动拉黑？(直接回车默认5次): "
    maxretry="${maxretry:-5}"
    ask bantime "拉黑封禁多长时间(单位秒，直接回车默认3600即1小时，86400为1天): "
    bantime="${bantime:-3600}"

    if ! [[ "$maxretry" =~ ^[0-9]+$ ]] || ! [[ "$bantime" =~ ^[0-9]+$ ]]; then
        err "次数和封禁时间必须填写纯数字！"
        return 1
    fi

    info "正在安装防暴力破解软件(Fail2ban)，请稍候..."
    if [ "$PKG_MGR" = "dnf" ] || [ "$PKG_MGR" = "yum" ]; then
        pkg_install epel-release || true
    fi
    pkg_install fail2ban || { err "安装Fail2ban失败，请检查服务器网络。"; return 1; }

    if [ "$INIT_SYS" = "systemd" ]; then
        backend="systemd"
        if [ "$PKG_MGR" = "apt" ]; then
            pkg_install python3-systemd || true
        fi
    else
        backend="auto"
    fi

    local ignore_list="127.0.0.1/8 ::1"
    [ -n "$client_ip" ] && ignore_list="${ignore_list} ${client_ip}"

    local banaction="iptables-multiport"
    case "$FW_TYPE" in
        nftables)  banaction="nftables-multiport" ;;
        ufw)       banaction="ufw" ;;
        firewalld) banaction="firewallcmd-rich-rules" ;;
    esac

    mkdir -p /etc/fail2ban/jail.d
    cat > "$JAIL_LOCAL" <<EOF
[DEFAULT]
ignoreip  = ${ignore_list}
bantime   = ${bantime}
findtime  = 600
maxretry  = ${maxretry}
banaction = ${banaction}

[sshd]
enabled   = true
port      = ${ssh_port}
backend   = ${backend}
EOF

    svc_enable fail2ban
    svc_restart fail2ban >/dev/null 2>&1 || { err "防暴力破解服务启动失败，请检查系统日志。"; return 1; }
    ok "SSH防暴力破解保护已安装并启动！保护端口：${ssh_port} | 防误封白名单：${ignore_list}"
    print_f2b_status_cn
}

status_f2b() {
    if ! command -v fail2ban-client >/dev/null 2>&1; then
        warn "你还没有安装SSH防暴力破解保护，请选择菜单1一键安装。"
        return 0
    fi
    print_f2b_status_cn
}

unban_f2b() {
    if ! command -v fail2ban-client >/dev/null 2>&1; then
        warn "尚未安装防暴力破解保护。"
        return 0
    fi
    ask uip "请输入要解除封禁的IP地址(直接回车取消): "
    [ -z "$uip" ] && return 0
    if fail2ban-client set sshd unbanip "$uip" >/dev/null 2>&1; then
        ok "已成功解除IP封禁：${uip}"
    else
        warn "解封失败，可能是这个IP目前不在封禁名单里。"
    fi
}

uninstall_f2b() {
    ask ack "确认彻底卸载防暴力破解保护(Fail2ban)吗？输入y确认，直接回车取消: "
    [[ ! "$ack" =~ ^[Yy]$ ]] && { info "已取消卸载。"; return 0; }
    case "$INIT_SYS" in
        systemd) systemctl stop fail2ban >/dev/null 2>&1 || true ;;
        openrc)  rc-service fail2ban stop >/dev/null 2>&1 || true ;;
        *)       service fail2ban stop >/dev/null 2>&1 || true ;;
    esac
    rm -f "$JAIL_LOCAL"
    case "$PKG_MGR" in
        apt) DEBIAN_FRONTEND=noninteractive apt-get remove -y -qq fail2ban >/dev/null 2>&1 || true ;;
        dnf) dnf remove -y -q fail2ban >/dev/null 2>&1 || true ;;
        yum) yum remove -y -q fail2ban >/dev/null 2>&1 || true ;;
        apk) apk del -q fail2ban >/dev/null 2>&1 || true ;;
    esac
    ok "防暴力破解保护已卸载并清理完成。"
}

title "SSH防暴力破解保护(Fail2ban)"
tip "自动盯防猜你SSH密码的恶意IP，连续输错几次就会自动拉黑，保护服务器不被撞库入侵。"
line
info "  1. 一键安装并开启保护（自动识别SSH端口并防误封自己）"
info "  2. 查看当前拦截数据与已封禁的恶意IP"
info "  3. 手动解封某个被误封的IP"
info "  4. 卸载防暴力破解保护"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-4]: "
case "$act" in
    1) install_f2b ;;
    2) status_f2b ;;
    3) unban_f2b ;;
    4) uninstall_f2b ;;
    *) exit 0 ;;
esac
