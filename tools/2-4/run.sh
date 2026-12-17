#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 修复关闭端口段绕过SSH防自锁保护、校验fw_open_port/fw_close_port返回值防假成功、修复UFW IPv6规则展示错位与iptables截断/IPv6缺失、增强Docker端口检测
# 更新日志 [2026-12-17 13:11:20 北京时间]: show_fw_rules新增Docker(DOCKER-USER链)持久化规则展示、更新Docker端口关闭提示明确说明已同步写入DOCKER-USER链拦截外网且不影响本机反代
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

show_fw_rules() {
    title "当前防火墙放行状态（$(fw_name_cn)）"
    line
    case "$FW_TYPE" in
        ufw)
            local rules
            rules=$(ufw status 2>/dev/null | awk 'NR>4 && NF>=2')
            if [ -z "$rules" ]; then
                info "当前防火墙已开启，但还没有添加任何自定义端口规则。"
            else
                info "已配置的端口与访问规则："
                while IFS= read -r row; do
                    [ -z "$row" ] && continue
                    local to action from
                    read -r to action from <<< "$(echo "$row" | sed -E 's/[[:space:]]+\(v6\)/\(v6\)/g')"
                    case "$action" in
                        ALLOW*) info "  【放行】目标端口/规则：${to}（来源：${from:-任意IP}）" ;;
                        DENY*|REJECT*) info "  【拦截】目标端口/规则：${to}（来源：${from:-任意IP}）" ;;
                        *) info "  【规则】${row}" ;;
                    esac
                done <<< "$rules"
            fi
            ;;
        firewalld)
            local ports svcs rich
            ports=$(firewall-cmd --list-ports 2>/dev/null)
            svcs=$(firewall-cmd --list-services 2>/dev/null)
            rich=$(firewall-cmd --list-rich-rules 2>/dev/null)
            info "已放行的端口号：${ports:-暂无}"
            info "已放行的系统服务：${svcs:-暂无}"
            if [ -n "$rich" ]; then
                local rcnt
                rcnt=$(echo "$rich" | wc -l)
                info "自定义IP封禁/白名单规则：共${rcnt}条"
            fi
            ;;
        iptables)
            local policy
            policy=$(iptables -L INPUT -n 2>/dev/null | awk 'NR==1{print $4}' | tr -d ')')
            if [ "$policy" = "ACCEPT" ]; then
                info "默认入站策略：默认放行所有端口（除非下方单独拦截）"
            else
                info "默认入站策略：默认拦截（仅放行下方明确允许的端口）"
            fi
            local found=0
            while read -r target prot opt src dst rest; do
                [ "$target" = "Chain" ] || [ "$target" = "target" ] || [ -z "$target" ] && continue
                local dport
                dport=$(echo "$rest" | grep -oE 'dpt:[0-9]+|dpts:[0-9]+:[0-9]+' | sed 's/dpt://;s/dpts://')
                if [ "$target" = "ACCEPT" ] && [ -n "$dport" ]; then
                    info "  【放行】${prot}协议 端口：${dport}（来源：${src}）"
                    found=1
                elif [ "$target" = "DROP" ] || [ "$target" = "REJECT" ]; then
                    if [ "$src" != "0.0.0.0/0" ]; then
                        info "  【封禁】来源IP：${src}"
                        found=1
                    elif [ -n "$dport" ]; then
                        info "  【关闭】${prot}协议 端口：${dport}"
                        found=1
                    fi
                fi
            done < <(iptables -L INPUT -n 2>/dev/null)
            if command -v ip6tables >/dev/null 2>&1; then
                while read -r target prot src dst rest; do
                    [ "$target" = "Chain" ] || [ "$target" = "target" ] || [ -z "$target" ] && continue
                    local dport
                    dport=$(echo "$rest" | grep -oE 'dpt:[0-9]+|dpts:[0-9]+:[0-9]+' | sed 's/dpt://;s/dpts://')
                    if [ "$target" = "DROP" ] || [ "$target" = "REJECT" ]; then
                        if [ "$src" != "::/0" ]; then
                            info "  【封禁IPv6】来源IP：${src}"
                            found=1
                        elif [ -n "$dport" ]; then
                            info "  【关闭IPv6】${prot}协议 端口：${dport}"
                            found=1
                        fi
                    fi
                done < <(ip6tables -L INPUT -n 2>/dev/null)
            fi
            [ "$found" -eq 0 ] && info "当前没有额外添加的端口放行或IP封禁规则。"
            ;;
        nftables)
            if [ -s "$KOS_FW_NFT_FILE" ]; then
                info "KOS已配置的持久化规则："
                while read -r action a1 a2; do
                    [ -z "$action" ] && continue
                    case "$action" in
                        PORT_ALLOW) info "  【放行】${a1}协议 端口：${a2}" ;;
                        PORT_DROP)  info "  【关闭】${a1}协议 端口：${a2}" ;;
                        IP_DROP)    info "  【封禁】来源IP：${a1}" ;;
                        IP_ALLOW)   info "  【白名单】来源IP：${a1}" ;;
                    esac
                done < "$KOS_FW_NFT_FILE"
            else
                info "当前没有额外添加的端口放行或IP封禁规则。"
            fi
            ;;
        *)
            warn "未检测到已开启的本机防火墙，当前服务器所有端口默认均未受本机防火墙拦截。"
            tip "如果装完面板或网站还是打不开，请去云厂商网页后台的【安全组/防火墙】里放行对应端口。"
            ;;
    esac
    if [ -s "$KOS_FW_DOCKER_FILE" ]; then
        info "【Docker联动规则（DOCKER-USER链，重启自动恢复）】"
        local d_act d_a1 d_a2
        while read -r d_act d_a1 d_a2; do
            [ -z "$d_act" ] && continue
            case "$d_act" in
                PORT_DROP) info "  【Docker外网拦截】${d_a1}协议 宿主机端口：${d_a2}（本机反代照常可用）" ;;
                IP_DROP)   info "  【Docker拉黑IP】来源IP：${d_a1}" ;;
                IP_ALLOW)  info "  【Docker白名单IP】来源IP：${d_a1}" ;;
            esac
        done < "$KOS_FW_DOCKER_FILE"
    fi
    line
}

is_valid_port_spec() {
    local spec="$1"
    [[ "$spec" =~ ^[0-9]+(:[0-9]+)?$ ]] || return 1
    local p1="${spec%%:*}"
    local p2="${spec##*:}"
    [ "$p1" -ge 1 ] && [ "$p1" -le 65535 ] && [ "$p2" -ge 1 ] && [ "$p2" -le 65535 ] && [ "$p1" -le "$p2" ]
}

check_docker_port_warn() {
    local port="$1"
    [[ "$port" == *:* ]] && return 0
    if { command -v ss >/dev/null 2>&1 && ss -tulpn 2>/dev/null | grep -E ":${port}[[:space:]]" | grep -q "docker-proxy"; } \
        || { command -v iptables >/dev/null 2>&1 && iptables -t nat -L DOCKER -n 2>/dev/null | grep -qE "dpt:${port}( |$)"; }; then
        if _fw_has_docker_user; then
            ok "检测到端口${port}由Docker容器映射监听，已同步写入DOCKER-USER链拦截外网直连（不影响本机127.0.0.1反代与容器外网访问）。"
        else
            warn "检测到端口${port}由Docker容器映射监听，但系统未找到DOCKER-USER链；如需彻底屏蔽外网，请把容器端口映射改为 127.0.0.1:${port}:容器端口。"
        fi
    fi
}

open_port_ui() {
    tip "放行单个端口直接填数字(如8080)，放行一段连续端口用冒号隔开(如10000:10100)。"
    ask p "请输入要放行的端口号(直接回车取消): "
    [ -z "$p" ] && return 0
    if ! is_valid_port_spec "$p"; then
        err "端口格式不对，请填写1-65535之间的纯数字或起止端口如10000:10100！"
        return 1
    fi
    ask proto "请选择协议类型(直接回车默认tcp，也可以填udp或both代表全放行): "
    proto="${proto:-tcp}"
    case "$proto" in
        tcp|udp|both) ;;
        *) err "协议类型不对，仅支持 tcp、udp 或 both！"; return 1 ;;
    esac
    if [ "$proto" = "both" ]; then
        if fw_open_port "$p" tcp && fw_open_port "$p" udp; then
            ok "已在$(fw_name_cn)放行端口${p}（TCP和UDP全部放行，重启依然生效）。"
        else
            err "放行端口${p}失败，请检查防火墙状态。"
            return 1
        fi
    else
        if fw_open_port "$p" "$proto"; then
            ok "已在$(fw_name_cn)放行端口${p}（${proto}协议，重启依然生效）。"
        else
            err "放行端口${p}失败，请检查防火墙状态。"
            return 1
        fi
    fi
}

close_port_ui() {
    local ssh_port
    ssh_port=$(get_ssh_port)
    ask p "请输入要关闭的端口号(单端口如8080，或端口段如10000:10100，直接回车取消): "
    [ -z "$p" ] && return 0
    if ! is_valid_port_spec "$p"; then
        err "端口格式不对，请填写1-65535之间的纯数字或起止端口如10000:10100！"
        return 1
    fi
    local p_start="${p%%:*}" p_end="${p##*:}"
    if [ "$ssh_port" -ge "$p_start" ] && [ "$ssh_port" -le "$p_end" ]; then
        warn "高危提醒：端口范围${p}包含你现在登录服务器用的SSH端口(${ssh_port})！关掉后你可能会立刻断开连不上！"
        ask ack "确定还要强行关闭吗？请输入大写YES确认，其他任意键取消: "
        [ "$ack" != "YES" ] && { info "已取消操作，保护当前SSH端口。"; return 0; }
    fi
    ask proto "请选择要关闭的协议类型(直接回车默认tcp，也可以填udp或both): "
    proto="${proto:-tcp}"
    case "$proto" in
        tcp|udp|both) ;;
        *) err "协议类型不对，仅支持 tcp、udp 或 both！"; return 1 ;;
    esac
    if [ "$proto" = "both" ]; then
        if fw_close_port "$p" tcp && fw_close_port "$p" udp; then
            ok "已在$(fw_name_cn)关闭端口${p}（TCP和UDP，重启依然生效）。"
        else
            err "关闭端口${p}失败，请检查防火墙状态。"
            return 1
        fi
    else
        if fw_close_port "$p" "$proto"; then
            ok "已在$(fw_name_cn)关闭端口${p}（${proto}协议，重启依然生效）。"
        else
            err "关闭端口${p}失败，请检查防火墙状态。"
            return 1
        fi
    fi
    check_docker_port_warn "$p"
}

title "防火墙端口放行与关闭管理"
tip "装完建站面板或新软件后如果网页打不开，通常需要在这里把对应端口放行出来。"
info "当前系统防火墙：$(fw_name_cn)"
line
info "  1. 查看当前已放行的端口与规则"
info "  2. 放行指定端口"
info "  3. 关闭指定端口"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-3]: "
case "$act" in
    1) show_fw_rules ;;
    2) open_port_ui ;;
    3) close_port_ui ;;
    *) exit 0 ;;
esac
