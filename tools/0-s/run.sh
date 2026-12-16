#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

cpu_model=$(awk -F: '/model name/{print $2; exit}' /proc/cpuinfo 2>/dev/null | sed 's/^[ \t]*//')
cpu_cores=$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 1)

# 解析物理内存与突发内存(MB)
read -r mem_tot mem_used mem_avail <<< "$(free -m 2>/dev/null | awk '/Mem:/{print $2, $3, $7}')"
read -r swp_tot swp_used <<< "$(free -m 2>/dev/null | awk '/Swap:/{print $2, $3}')"
mem_text="已用$(fmt_mb "${mem_used:-0}") / 共$(fmt_mb "${mem_tot:-0}")（剩余可用$(fmt_mb "${mem_avail:-0}")）"
if [ "${swp_tot:-0}" -gt 0 ] 2>/dev/null; then
    swp_text="已用$(fmt_mb "${swp_used:-0}") / 共$(fmt_mb "${swp_tot:-0}")"
else
    swp_text="未开启"
fi

# 解析系统盘容量
read -r disk_used disk_tot disk_pct <<< "$(df -h / 2>/dev/null | awk 'NR==2{print $3, $2, $5}')"
disk_text="已用${disk_used:-0} / 共${disk_tot:-0}（已使用${disk_pct:-0%}）"

# 解析系统平均负载
read -r l1 l5 l15 _ <<< "$(cat /proc/loadavg 2>/dev/null)"
load_text="近1分钟:${l1:-0} | 近5分钟:${l5:-0} | 近15分钟:${l15:-0}"

# 解析运行时长(中文)
up_sec=$(awk '{printf "%d", $1}' /proc/uptime 2>/dev/null || echo 0)
up_d=$((up_sec / 86400))
up_h=$(((up_sec % 86400) / 3600))
up_m=$(((up_sec % 3600) / 60))
if [ "$up_d" -gt 0 ]; then
    uptime_cn="${up_d}天${up_h}小时${up_m}分钟"
elif [ "$up_h" -gt 0 ]; then
    uptime_cn="${up_h}小时${up_m}分钟"
else
    uptime_cn="${up_m}分钟"
fi

virt_raw=$(systemd-detect-virt 2>/dev/null || echo "none")
virt_cn=$(virt_name_cn "$virt_raw")
bbr_raw=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo "")
if [ "$bbr_raw" = "bbr" ]; then
    bbr_cn="${C_GREEN}已开启${C_RESET}"
else
    bbr_cn="${C_YELLOW}未开启${C_RESET}"
fi

tz_now=$(date '+%Y-%m-%d %H:%M:%S')
ssh_port=$(get_ssh_port)
pub_ip=$(curl -s --max-time 3 https://api.ipify.org 2>/dev/null || curl -s --max-time 3 kos.f2k.pub/kos_ipv4.php 2>/dev/null || echo "获取超时")

title "服务器配置与当前状态总览"
line
info "操作系统：${OS_NAME}"
info "系统内核：$(uname -r)（架构：$(uname -m)）"
info "虚拟类型：${virt_cn}"
info "处理器　：${cpu_model:-未识别}（${cpu_cores}核心）"
info "物理内存：${mem_text}"
info "突发内存：${swp_text}"
info "系统硬盘：${disk_text}"
info "系统负载：${load_text}"
info "持续运行：${uptime_cn}"
info "当前时间：${tz_now}"
info "远程端口：SSH端口${ssh_port} | 防火墙：$(fw_name_cn) | BBR加速：${bbr_cn}"
info "公网地址：${pub_ip}"
line
