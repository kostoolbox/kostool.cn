#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

title "一键开启BBR网络加速"
tip "BBR是谷歌推出的网络传输加速技术，开启后可明显改善海外服务器回国的网页打开速度与连接稳定性。"
line
cur_cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo "未知")
info "当前系统内核版本：$(uname -r)"
if [ "$cur_cc" = "bbr" ]; then
    info "当前BBR加速状态：${C_GREEN}已开启${C_RESET}"
    ok "你的服务器已经开启了BBR加速，无需重复操作！"
    exit 0
else
    info "当前BBR加速状态：${C_YELLOW}未开启${C_RESET}（目前为系统默认传输模式：${cur_cc}）"
fi

info "正在为你开启BBR网络加速并设置开机自动生效..."
mkdir -p /etc/sysctl.d
printf "net.core.default_qdisc=fq\nnet.ipv4.tcp_congestion_control=bbr\n" > /etc/sysctl.d/99-bbr.conf
sysctl --system >/dev/null 2>&1 || sysctl -p /etc/sysctl.d/99-bbr.conf >/dev/null 2>&1

new_cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo "未知")
if [ "$new_cc" = "bbr" ]; then
    ok "BBR网络加速已成功开启，并且重启服务器后依然有效！"
else
    err "开启失败：你当前的系统内核($(uname -r))版本过老，不支持原生BBR（需要4.9及以上内核）。"
    exit 1
fi
