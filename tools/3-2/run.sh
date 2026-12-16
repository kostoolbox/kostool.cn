#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "异常连接排查与端口统计"
tip "如果服务器突然卡顿或流量暴涨，这里能一眼看出有没有某个IP在疯狂连接你，以及哪个端口压力最大。"
line

translate_state() {
    case "$1" in
        ESTAB|ESTABLISHED) echo "正常连接中" ;;
        LISTEN)            echo "正在监听等待连接" ;;
        TIME-WAIT|TIME_WAIT) echo "已断开待回收" ;;
        SYN-RECV|SYN_RECV) echo "半连接(数量过高疑似遭受攻击)" ;;
        CLOSE-WAIT|CLOSE_WAIT) echo "等待程序关闭连接" ;;
        FIN-WAIT-1|FIN_WAIT1|FIN-WAIT-2|FIN_WAIT2) echo "正在断开连接" ;;
        SYN-SENT|SYN_SENT) echo "正在发起对外连接" ;;
        LAST-ACK|LAST_ACK) echo "等待最后断开确认" ;;
        *)                 echo "$1" ;;
    esac
}

if command -v ss >/dev/null 2>&1; then
    info "【1】当前网络连接状态统计："
    while read -r st cnt; do
        [ -z "$st" ] && continue
        info "  $(translate_state "$st")：${C_YELLOW}${cnt}${C_RESET}个连接"
    done < <(ss -ant 2>/dev/null | awk 'NR>1 {cnt[$1]++} END {for (s in cnt) printf "%s %d\n", s, cnt[s]}' | sort -k2 -nr)
    echo ""

    info "【2】连接数最多的外部IP排行（前20名）："
    ip_rows=$(ss -ntu 2>/dev/null | awk 'NR>1 {
        peer=$6
        gsub(/^\[|\]:[0-9]+$|:[0-9]+$/, "", peer)
        gsub(/^::ffff:/, "", peer)
        if (peer != "" && peer != "127.0.0.1" && peer != "::1" && peer != "*") cnt[peer]++
    } END {
        for (ip in cnt) printf "%d %s\n", cnt[ip], ip
    }' | sort -nr | head -n 20)
    if [ -z "$ip_rows" ]; then
        info "  当前没有活跃的外部IP连接。"
    else
        while read -r cnt ip; do
            [ -z "$ip" ] && continue
            info "  外部IP：${ip}（当前连接数：${C_YELLOW}${cnt}${C_RESET}）"
        done <<< "$ip_rows"
    fi
    echo ""

    info "【3】被连接最多的本机端口排行（前10名）："
    port_rows=$(ss -ntu 2>/dev/null | awk 'NR>1 {
        local_addr=$5
        n=split(local_addr, arr, ":")
        port=arr[n]
        if (port ~ /^[0-9]+$/) cnt[port]++
    } END {
        for (p in cnt) printf "%d %s\n", cnt[p], p
    }' | sort -nr | head -n 10)
    if [ -z "$port_rows" ]; then
        info "  当前暂无活跃端口连接。"
    else
        while read -r cnt port; do
            [ -z "$port" ] && continue
            info "  本机端口${port}：共${C_YELLOW}${cnt}${C_RESET}个连接"
        done <<< "$port_rows"
    fi
elif command -v netstat >/dev/null 2>&1; then
    info "【1】当前网络连接状态统计："
    while read -r st cnt; do
        [ -z "$st" ] && continue
        info "  $(translate_state "$st")：${C_YELLOW}${cnt}${C_RESET}个连接"
    done < <(netstat -ant 2>/dev/null | awk 'NR>2 {cnt[$6]++} END {for (s in cnt) printf "%s %d\n", s, cnt[s]}' | sort -k2 -nr)
    echo ""
    info "【2】连接数最多的外部IP排行（前20名）："
    ip_rows=$(netstat -ntu 2>/dev/null | awk 'NR>2 {split($5,a,":"); if (a[1]!="" && a[1]!="127.0.0.1") cnt[a[1]]++} END {for (ip in cnt) printf "%d %s\n", cnt[ip], ip}' | sort -nr | head -n 20)
    if [ -z "$ip_rows" ]; then
        info "  当前没有活跃的外部IP连接。"
    else
        while read -r cnt ip; do
            [ -z "$ip" ] && continue
            info "  外部IP：${ip}（当前连接数：${C_YELLOW}${cnt}${C_RESET}）"
        done <<< "$ip_rows"
    fi
else
    err "当前系统缺少网络统计工具，无法查看连接数。"
    exit 1
fi
line
