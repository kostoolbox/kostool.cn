#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

SYSCTL_FILE="/etc/sysctl.d/99-kos-ping.conf"
cur_v4=$(sysctl -n net.ipv4.icmp_echo_ignore_all 2>/dev/null || cat /proc/sys/net/ipv4/icmp_echo_ignore_all 2>/dev/null || echo "0")

title "开启或关闭服务器禁Ping"
tip "开启禁Ping后，外网测速和扫描器将无法Ping通你的服务器，能减少被盯上的概率，不影响网站访问和SSH登录。"
line
if [ "$cur_v4" = "1" ]; then
    info "当前状态：${C_YELLOW}已开启禁Ping${C_RESET}（外部无法Ping通本机）"
else
    info "当前状态：${C_GREEN}允许Ping${C_RESET}（系统默认正常状态）"
fi
line
info "  1. 开启禁Ping（重启服务器后依然生效）"
info "  2. 关闭禁Ping（恢复正常允许Ping）"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-2]: "

case "$act" in
    1)
        mkdir -p /etc/sysctl.d
        cat > "$SYSCTL_FILE" <<EOF
net.ipv4.icmp_echo_ignore_all = 1
net.ipv6.icmp.echo_ignore_all = 1
EOF
        sysctl -w net.ipv4.icmp_echo_ignore_all=1 >/dev/null 2>&1 || true
        sysctl -w net.ipv6.icmp.echo_ignore_all=1 >/dev/null 2>&1 || true
        ok "已开启服务器禁Ping，且重启后依然有效。"
        ;;
    2)
        rm -f "$SYSCTL_FILE"
        sysctl -w net.ipv4.icmp_echo_ignore_all=0 >/dev/null 2>&1 || true
        sysctl -w net.ipv6.icmp.echo_ignore_all=0 >/dev/null 2>&1 || true
        ok "已关闭禁Ping，服务器恢复正常响应Ping检测。"
        ;;
    *)
        exit 0
        ;;
esac
