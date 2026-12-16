#!/bin/bash
# ==============================================================================
# KOS工具箱 · 通用Linux VPS一键运维工具箱 (已整合CC工具箱精选)
# 官方主页：https://kostool.cn  |  站长笔记岛：https://bijidao.org/
# 一键运行：bash <(curl -fsSL https://kostool.cn)
# 快捷命令：kostool.cn
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$SCRIPT_DIR/tools"
export TOOLS_DIR

if [ ! -f "$TOOLS_DIR/common/os.sh" ]; then
    echo -e "\033[1;31m[错误] 找不到 tools/common/os.sh，请保持 kos.sh 与 tools/ 在同一目录下！\033[0m"
    exit 1
fi

source "$TOOLS_DIR/common/os.sh"

# 顶部公告栏（直接修改下面这行即可）
KOS_AD_LINE=
TAG_OK="\033[42;37m[正常]\033[0m"
TAG_EX="\033[42;37m[附加]\033[0m"
TAG_OFF="\033[42;37m[官方]\033[0m"
TAG_3RD="\033[44;37m[三方]\033[0m"

get_sys_brief() {
    local cpu_cores mem_used mem_total disk_used disk_total bbr_cc bbr_status
    cpu_cores=$(nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo 2>/dev/null || echo "1")
    read -r mem_total mem_used <<< "$(free -m 2>/dev/null | awk '/Mem:/ {print $2, $3}')"
    [ -z "$mem_total" ] && mem_total="0"
    [ -z "$mem_used" ] && mem_used="0"
    read -r disk_total disk_used <<< "$(df -BG / 2>/dev/null | awk 'NR==2 {gsub(/G/,"",$2); gsub(/G/,"",$3); print $2, $3}')"
    [ -z "$disk_total" ] && read -r disk_total disk_used <<< "$(df -k / 2>/dev/null | awk 'NR==2 {printf "%.0f %.0f", $2/1048576, $3/1048576}')"
    bbr_cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)
    [ "$bbr_cc" = "bbr" ] && bbr_status="已开启BBR加速" || bbr_status="未开启BBR加速"
    echo "s.  ${cpu_cores}核CPU ${mem_used}M/${mem_total}M内存 ${disk_used}G/${disk_total}G硬盘 ${bbr_status}"
}

show_header() {
    clear 2>/dev/null || true
    echo -e "\033[1;37m────────────────────────────────────────────────────────────\033[0m"
    echo -e "                   \033[38;5;172m站长笔记岛 bijidao.org\033[0m"
    echo -e "\033[1;37m────────────────────────────────────────────────────────────\033[0m"
    echo -e "               \033[1;37mKOS工具箱 | Linux VPS运维工具\033[0m"
    echo -e "\033[1;37m────────────────────────────────────────────────────────────\033[0m"
    echo ""
}

uninstall_shortcut() {
    read -rp "确认卸载本地快捷命令 kostool.cn？[y/N]: " yn
    case "$yn" in
        y|Y)
            rm -f /usr/local/bin/kostool.cn /usr/bin/kostool.cn 2>/dev/null
            echo -e "\033[1;32m[完成] 已卸载快捷命令 kostool.cn\033[0m"
            exit 0
            ;;
        *)
            echo "已取消卸载。"
            ;;
    esac
}

menu_basic() {
    while true; do
        show_header
        echo -e "1.  ${TAG_OFF}修改系统时间为北京时间 (Asia/Shanghai)"
        echo -e "2.  ${TAG_OFF}一键增删虚拟内存 Swap (自定义大小+持久化)"
        echo -e "3.  ${TAG_OFF}一键挂载额外数据盘 (UUID防漂移)"
        echo -e "4.  ${TAG_OFF}Linux定时任务 Crontab 快捷管理"
        echo -e "5.  ${TAG_OFF}原版内核一键开启 BBR 加速"
        echo -e "---"
        echo -e "0.  ${TAG_EX}返回主菜单"
        echo ""
        read -rp "请输入序号并回车：" num
        case "$num" in
            1) run_tool "1-1"; pause_back ;;
            2) run_tool "1-2"; pause_back ;;
            3) run_tool "1-3"; pause_back ;;
            4) run_tool "1-4"; pause_back ;;
            5) run_tool "1-5"; pause_back ;;
            0) return 0 ;;
            *) ;;
        esac
    done
}

menu_safe() {
    while true; do
        show_header
        echo -e "1.  ${TAG_OFF}自定义修改 SSH 端口 (兼容Ubuntu22/24与SELinux)"
        echo -e "2.  ${TAG_OFF}开启/关闭服务器禁 Ping (IPv4+IPv6)"
        echo -e "3.  ${TAG_OFF}安装配置 Fail2ban 防 SSH 扫爆"
        echo -e "4.  ${TAG_OFF}一键放行/关闭防火墙端口 (ufw/firewalld/iptables)"
        echo -e "5.  ${TAG_OFF}一键封禁/解禁 IP 与防误封白名单"
        echo -e "---"
        echo -e "0.  ${TAG_EX}返回主菜单"
        echo ""
        read -rp "请输入序号并回车：" num
        case "$num" in
            1) run_tool "2-1"; pause_back ;;
            2) run_tool "2-2"; pause_back ;;
            3) run_tool "2-3"; pause_back ;;
            4) run_tool "2-4"; pause_back ;;
            5) run_tool "2-5"; pause_back ;;
            0) return 0 ;;
            *) ;;
        esac
    done
}

menu_net() {
    while true; do
        show_header
        echo -e "1.  ${TAG_OFF}三网回程路由测试 (优化版)"
        echo -e "2.  ${TAG_OFF}异常连接 Top20 与端口连接统计"
        echo -e "3.  ${TAG_OFF}实时网卡流量监控 (nload / iftop)"
        echo -e "4.  ${TAG_OFF}IP 归属地反查与资源高负载告警监控"
        echo -e "---"
        echo -e "0.  ${TAG_EX}返回主菜单"
        echo ""
        read -rp "请输入序号并回车：" num
        case "$num" in
            1) run_tool "3-1"; pause_back ;;
            2) run_tool "3-2"; pause_back ;;
            3) run_tool "3-3"; pause_back ;;
            4) run_tool "3-4"; pause_back ;;
            0) return 0 ;;
            *) ;;
        esac
    done
}

menu_cc_suite() {
    while true; do
        show_header
        echo -e "1.  ${TAG_3RD}aaPanel 国际版建站面板"
        echo -e "2.  ${TAG_3RD}宝塔面板 Linux 稳定版"
        echo -e "3.  ${TAG_3RD}1Panel 现代运维面板"
        echo -e "4.  ${TAG_3RD}Docker 官方一键安装"
        echo -e "---"
        echo -e "5.  ${TAG_3RD}NQ (NodeQuality) 综合体检"
        echo -e "6.  ${TAG_3RD}TQ (TcpQuality) 线路测速"
        echo -e "7.  ${TAG_3RD}NetQuality 网络质量体检"
        echo -e "8.  ${TAG_3RD}IPQuality 双栈完整检测"
        echo -e "9.  ${TAG_3RD}IPQuality IPv4 纯净度检测"
        echo -e "10. ${TAG_3RD}YABS 国际性能跑分"
        echo -e "11. ${TAG_3RD}Bench.sh 轻量硬件测速"
        echo -e "---"
        echo -e "0.  ${TAG_EX}返回主菜单"
        echo ""
        read -rp "请输入序号并回车：" num
        case "$num" in
            1)  run_tool "4-1";  pause_back ;;
            2)  run_tool "4-2";  pause_back ;;
            3)  run_tool "4-3";  pause_back ;;
            4)  run_tool "4-4";  pause_back ;;
            5)  run_tool "4-5";  pause_back ;;
            6)  run_tool "4-6";  pause_back ;;
            7)  run_tool "4-7";  pause_back ;;
            8)  run_tool "4-8";  pause_back ;;
            9)  run_tool "4-9";  pause_back ;;
            10) run_tool "4-10"; pause_back ;;
            11) run_tool "4-11"; pause_back ;;
            0)  return 0 ;;
            *)  ;;
        esac
    done
}

main() {
    while true; do
        show_header
        echo -e "0.  ${TAG_OK}   >全局快捷搜索功能<"
        echo -e "1.  ${TAG_OK}进入系统基础初始化菜单>>"
        echo -e "2.  ${TAG_OK}进入安全与防火墙菜单>>"
        echo -e "3.  ${TAG_OK}进入网络诊断与监控菜单>>"
        echo -e "4.  ${TAG_OK}进入建站面板与测速神器菜单>>"
        echo -e "---"
        echo -e "n.  ${TAG_EX}测本机网络回程"
        echo -e "q.  ${TAG_EX}退出程序"
        echo -e "u.  ${TAG_EX}卸载程序"
        echo -e "-------"
        get_sys_brief
        echo ""
        read -rp "请输入序号或字母(小写)并回车：" choice
        case "$choice" in
            1) menu_basic ;;
            2) menu_safe ;;
            3) menu_net ;;
            4) menu_cc_suite ;;
            0) run_tool "0-0"; pause_back ;;
            n|N) run_tool "3-1"; pause_back ;;
            s|S) run_tool "0-s"; pause_back ;;
            u|U) uninstall_shortcut; pause_back ;;
            q|Q) exit 0 ;;
            *) ;;
        esac
    done
}

main