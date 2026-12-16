#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

ALERT_BIN="/usr/local/bin/kos-resource-alert.sh"
ALERT_CFG="/etc/kos-next/alert.conf"

ip_lookup() {
    ask qip "请输入要查询的IP地址(直接回车默认查本机公网IP): "
    if [ -n "$qip" ] && ! is_valid_ipv4_or_cidr "$qip"; then
        err "IP地址格式不对，请输入类似 1.2.3.4 的IPv4地址！"
        return 1
    fi
    info "正在查询IP归属地信息，请稍候..."
    local api_url="http://ip-api.com/line/${qip}?fields=status,query,country,regionName,city,isp,as&lang=zh-CN"
    local resp
    resp=$(curl -s --max-time 5 "$api_url" 2>/dev/null || true)
    line
    if echo "$resp" | head -n 1 | grep -qx "success"; then
        local ip_val country region city isp asn
        country=$(echo "$resp" | sed -n '2p')
        region=$(echo "$resp" | sed -n '3p')
        city=$(echo "$resp" | sed -n '4p')
        isp=$(echo "$resp" | sed -n '5p')
        asn=$(echo "$resp" | sed -n '6p')
        ip_val=$(echo "$resp" | sed -n '7p')
        info "查询的IP　：${ip_val}"
        info "所在地区　：${country} ${region} ${city}"
        info "所属运营商：${isp}"
        info "网络编号　：${asn}"
        local fw_hit="正常（未被本机防火墙拉黑）"
        if [ -f /etc/kos-next/ip_blacklist.list ] && grep -qxF "$ip_val" /etc/kos-next/ip_blacklist.list 2>/dev/null; then
            fw_hit="${C_RED}已在本机黑名单中（已封禁）${C_RESET}"
        elif [ -f /etc/kos-next/ip_whitelist.list ] && grep -qxF "$ip_val" /etc/kos-next/ip_whitelist.list 2>/dev/null; then
            fw_hit="${C_GREEN}已在本机白名单中（优先放行）${C_RESET}"
        fi
        info "本机状态　：${fw_hit}"
    else
        warn "IP归属地查询超时或失败，请稍后重试。"
    fi
    line
}

setup_alert() {
    require_root
    tip "配置完成后，系统每5分钟会自动巡检一次；当CPU或内存快满时，会发消息提醒你（每30分钟最多提醒一次防止刷屏）。"
    info "请选择接收告警通知的方式："
    info "  1. Telegram机器人（推荐，海外服务器推送最稳定）"
    info "  2. 群机器人Webhook（支持企业微信 / 钉钉 / 飞书群机器人）"
    ask ch "请输入数字序号[1-2]: "
    local mode="" tg_token="" tg_chat="" webhook_url=""
    case "$ch" in
        1)
            mode="telegram"
            ask tg_token "请输入Telegram机器人的Token密钥: "
            ask tg_chat "请输入接收消息的Chat ID: "
            if [ -z "$tg_token" ] || [ -z "$tg_chat" ]; then
                err "Token和Chat ID都不能为空！"
                return 1
            fi
            ;;
        2)
            mode="webhook"
            ask webhook_url "请输入群机器人的Webhook推送网址: "
            if [[ ! "$webhook_url" =~ ^https?:// ]]; then
                err "推送网址必须以 http:// 或 https:// 开头！"
                return 1
            fi
            ;;
        *) return 0 ;;
    esac

    ask cpu_th "CPU占用超过百分之多少时发通知？(直接回车默认85): "
    cpu_th="${cpu_th:-85}"
    ask mem_th "内存占用超过百分之多少时发通知？(直接回车默认90): "
    mem_th="${mem_th:-90}"

    mkdir -p /etc/kos-next
    cat > "$ALERT_CFG" <<EOF
MODE="${mode}"
TG_TOKEN="${tg_token}"
TG_CHAT="${tg_chat}"
WEBHOOK_URL="${webhook_url}"
CPU_TH=${cpu_th}
MEM_TH=${mem_th}
COOLDOWN_SEC=1800
EOF
    chmod 600 "$ALERT_CFG"

    cat > "$ALERT_BIN" <<'ALERTEOF'
#!/bin/bash
[ -f /etc/kos-next/alert.conf ] || exit 0
# shellcheck disable=SC1091
source /etc/kos-next/alert.conf

STATE_FILE="/tmp/kos_alert_last_sent"
NOW=$(date +%s)
HOST=$(hostname)

send_msg() {
    local text="$1"
    if [ "$MODE" = "telegram" ]; then
        curl -s --max-time 8 -X POST "https://api.telegram.org/bot${TG_TOKEN}/sendMessage" \
            -d "chat_id=${TG_CHAT}" --data-urlencode "text=${text}" >/dev/null 2>&1
    elif [ "$MODE" = "webhook" ]; then
        local safe_text
        safe_text=$(echo "$text" | sed 's/"/\\"/g' | awk '{printf "%s\\n", $0}')
        curl -s --max-time 8 -X POST -H "Content-Type: application/json" \
            -d "{\"msgtype\":\"text\",\"text\":{\"content\":\"${safe_text}\"}}" \
            "$WEBHOOK_URL" >/dev/null 2>&1
    fi
}

if [ "${1:-}" = "--test" ]; then
    send_msg "【VPS监控测试】主机:${HOST} | 时间:$(date '+%Y-%m-%d %H:%M:%S') | 告警通知通道测试正常！"
    exit 0
fi

cpu_used=$(awk '{u=$2+$4; t=$2+$4+$5; if (NR==1){u1=u; t1=t;} else printf "%.0f", (u-u1)*100/(t-t1)}' <(grep 'cpu ' /proc/stat; sleep 1; grep 'cpu ' /proc/stat))
mem_used=$(free | awk '/Mem:/ {printf "%.0f", $3*100/$2}')

if [ "${cpu_used:-0}" -ge "$CPU_TH" ] || [ "${mem_used:-0}" -ge "$MEM_TH" ]; then
    last_sent=$(cat "$STATE_FILE" 2>/dev/null || echo 0)
    if [ $((NOW - last_sent)) -ge "${COOLDOWN_SEC:-1800}" ]; then
        echo "$NOW" > "$STATE_FILE"
        send_msg "【VPS高负载告警】主机:${HOST} | CPU占用:${cpu_used}%(阈值${CPU_TH}%) | 内存占用:${mem_used}%(阈值${MEM_TH}%) | 时间:$(date '+%Y-%m-%d %H:%M:%S')"
    fi
fi
ALERTEOF
    chmod 755 "$ALERT_BIN"

    (crontab -l 2>/dev/null | grep -v "$ALERT_BIN"; echo "*/5 * * * * $ALERT_BIN >/dev/null 2>&1") | crontab -

    ok "高负载自动告警已配置成功（每5分钟检测一次，30分钟防刷屏）！"
    ask do_test "是否现在发一条测试消息验证能不能收到？(直接回车发送，输入n跳过): "
    if [[ ! "$do_test" =~ ^[Nn]$ ]]; then
        "$ALERT_BIN" --test
        ok "测试消息已发出，请去你的手机或聊天群里查看是否收到。"
    fi
}

remove_alert() {
    require_root
    crontab -l 2>/dev/null | grep -v "$ALERT_BIN" | crontab - 2>/dev/null || true
    rm -f "$ALERT_BIN" "$ALERT_CFG" /tmp/kos_alert_last_sent
    ok "服务器高负载自动告警已卸载清理。"
}

title "IP归属地查询与高负载自动告警"
tip "可以查询任意IP来自哪里、属于哪家运营商，也能设置CPU或内存爆满时自动给你发消息提醒。"
line
info "  1. 查询IP归属地、运营商与本机封禁状态"
info "  2. 开启CPU/内存高负载自动通知告警"
info "  3. 关闭并卸载高负载自动告警"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-3]: "
case "$act" in
    1) ip_lookup ;;
    2) setup_alert ;;
    3) remove_alert ;;
    *) exit 0 ;;
esac
