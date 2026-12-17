#!/bin/bash
# ==============================================================================
# KOS工具箱通用Linux跨发行版公共适配层
# 支持: Debian / Ubuntu / CentOS / Rocky / Alma / Alpine
# ==============================================================================
# 更新日志 [2026-12-17 13:00:26 北京时间]: ask提示改输出至stderr防污染命令替换、修复ufw非root探测、分层修复iptables/nftables恢复优先级与systemd启动时序、修正FW_TYPE=none返回码与get_ssh_port优先级、强化IPv6校验并新增fw_unallow_ip/is_ipv4_in_cidr
# 更新日志 [2026-12-17 13:11:20 北京时间]: 新增Docker(DOCKER-USER链)全兼容拦截与持久化(含conntrack --ctstate DNAT精准匹配原宿主机端口、不误伤本机反代与容器出站)、适配ufw/firewalld/iptables/nftables与Docker共存、修复运行时白名单被后续DROP规则压在底下的优先级一致问题

if [ -n "${KOS_OS_LIB_LOADED:-}" ]; then
    return 0 2>/dev/null || exit 0
fi
KOS_OS_LIB_LOADED=1

if [ -z "${TOOLS_DIR:-}" ]; then
    TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi
export TOOLS_DIR

# -------------------- 颜色与统一前缀规范 --------------------
C_RESET='\033[0m'
C_GREEN='\033[1;32m'
C_YELLOW='\033[1;33m'
C_RED='\033[1;31m'
C_CYAN='\033[1;36m'
C_GRAY='\033[0;37m'
C_WHITE='\033[1;37m'

KOS_TAG="${C_GREEN}[Kostool.cn Info]${C_RESET}"

ok()   { echo -e "${KOS_TAG} ${C_GREEN}[成功]${C_RESET} $*"; }
info() { echo -e "${KOS_TAG} $*"; }
tip()  { echo -e "${KOS_TAG} ${C_CYAN}[说明]${C_RESET} $*"; }
warn() { echo -e "${KOS_TAG} ${C_YELLOW}[提醒]${C_RESET} $*"; }
err()  { echo -e "${KOS_TAG} ${C_RED}[错误]${C_RESET} $*" >&2; }
title(){ echo -e "${KOS_TAG} ${C_GREEN}=== $* ===${C_RESET}"; }

ask() {
    local _var="$1"
    shift
    printf "${KOS_TAG} %b" "$*" >&2
    read -r "$_var"
}

line() { echo -e "${C_GRAY}------------------------------------------------------------${C_RESET}"; }

# -------------------- 中文友好名称转换 --------------------
fw_name_cn() {
    case "${1:-$FW_TYPE}" in
        ufw)       echo "UFW防火墙" ;;
        firewalld) echo "Firewalld防火墙" ;;
        iptables)  echo "Iptables防火墙" ;;
        nftables)  echo "Nftables防火墙" ;;
        *)         echo "未开启本机防火墙" ;;
    esac
}

pkg_name_cn() {
    case "${1:-$PKG_MGR}" in
        apt) echo "APT(Debian/Ubuntu)" ;;
        dnf) echo "DNF(Rocky/Alma/CentOS)" ;;
        yum) echo "YUM(CentOS)" ;;
        apk) echo "APK(Alpine)" ;;
        *)   echo "未知" ;;
    esac
}

virt_name_cn() {
    case "$1" in
        kvm)       echo "KVM独立虚拟化" ;;
        vmware)    echo "VMware虚拟化" ;;
        xen)       echo "Xen虚拟化" ;;
        openvz)    echo "OpenVZ容器虚拟化" ;;
        lxc)       echo "LXC容器虚拟化" ;;
        docker)    echo "Docker容器" ;;
        microsoft) echo "Hyper-V虚拟化" ;;
        none|"")   echo "物理机/未检测到虚拟化" ;;
        *)         echo "$1" ;;
    esac
}

fmt_mb() {
    local mb="${1:-0}"
    if ! [[ "$mb" =~ ^[0-9]+$ ]]; then
        echo "${mb}"
        return
    fi
    if [ "$mb" -ge 1024 ]; then
        awk -v m="$mb" 'BEGIN {printf "%.2fGB", m/1024}'
    else
        echo "${mb}MB"
    fi
}

# -------------------- 系统环境自动探测 --------------------
detect_os() {
    OS_ID="unknown"
    OS_NAME="Unknown Linux"
    OS_VERSION=""

    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        OS_ID="${ID:-unknown}"
        OS_NAME="${PRETTY_NAME:-$OS_ID}"
        OS_VERSION="${VERSION_ID:-}"
    elif [ -f /etc/redhat-release ]; then
        OS_ID="centos"
        OS_NAME="$(cat /etc/redhat-release)"
    fi

    if command -v apt-get >/dev/null 2>&1; then
        PKG_MGR="apt"
    elif command -v dnf >/dev/null 2>&1; then
        PKG_MGR="dnf"
    elif command -v yum >/dev/null 2>&1; then
        PKG_MGR="yum"
    elif command -v apk >/dev/null 2>&1; then
        PKG_MGR="apk"
    else
        PKG_MGR="unknown"
    fi

    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        INIT_SYS="systemd"
    elif command -v rc-service >/dev/null 2>&1; then
        INIT_SYS="openrc"
    else
        INIT_SYS="sysvinit"
    fi

    FW_TYPE="none"
    if command -v ufw >/dev/null 2>&1 && { ufw status 2>/dev/null | grep -qi "Status: active" || { [ "$(id -u)" -ne 0 ] && grep -qi "^ENABLED=yes" /etc/ufw/ufw.conf 2>/dev/null; }; }; then
        FW_TYPE="ufw"
    elif command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld 2>/dev/null; then
        FW_TYPE="firewalld"
    elif command -v iptables >/dev/null 2>&1; then
        FW_TYPE="iptables"
    elif command -v nft >/dev/null 2>&1; then
        FW_TYPE="nftables"
    fi

    export OS_ID OS_NAME OS_VERSION PKG_MGR INIT_SYS FW_TYPE
}

detect_os

# -------------------- 权限与基础工具 --------------------
require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        err "当前不是管理员权限，请先切换到root用户或使用sudo后再运行此功能！"
        exit 1
    fi
}

pkg_install() {
    local pkgs=("$@")
    [ ${#pkgs[@]} -eq 0 ] && return 0
    case "$PKG_MGR" in
        apt)
            DEBIAN_FRONTEND=noninteractive apt-get update -qq >/dev/null 2>&1
            DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${pkgs[@]}" >/dev/null 2>&1
            ;;
        dnf)
            dnf install -y -q "${pkgs[@]}" >/dev/null 2>&1
            ;;
        yum)
            yum install -y -q "${pkgs[@]}" >/dev/null 2>&1
            ;;
        apk)
            apk add --no-cache -q "${pkgs[@]}" >/dev/null 2>&1
            ;;
        *)
            err "未识别当前系统的软件安装方式，无法自动安装所需组件。"
            return 1
            ;;
    esac
}

svc_restart() {
    local svc="$1"
    case "$INIT_SYS" in
        systemd) systemctl restart "$svc" ;;
        openrc)  rc-service "$svc" restart ;;
        *)       service "$svc" restart ;;
    esac
}

svc_enable() {
    local svc="$1"
    case "$INIT_SYS" in
        systemd) systemctl enable "$svc" >/dev/null 2>&1 ;;
        openrc)  rc-update add "$svc" default >/dev/null 2>&1 ;;
        *)       command -v chkconfig >/dev/null 2>&1 && chkconfig "$svc" on >/dev/null 2>&1 || true ;;
    esac
}

# -------------------- 统一防火墙适配 --------------------
KOS_FW_DIR="/etc/kos-next"
KOS_FW_IPT_FILE="$KOS_FW_DIR/fw_iptables.list"
KOS_FW_NFT_FILE="$KOS_FW_DIR/fw_nftables.list"
KOS_FW_DOCKER_FILE="$KOS_FW_DIR/fw_docker.list"
KOS_FW_RESTORE="$KOS_FW_DIR/restore-fw.sh"

_is_ipv6_addr() {
    [[ "$1" == *:* ]]
}

_fw_record_add() {
    local file="$1"
    local entry="$2"
    mkdir -p "$KOS_FW_DIR"
    touch "$file"
    grep -qxF "$entry" "$file" 2>/dev/null || echo "$entry" >> "$file"
}

_fw_record_del() {
    local file="$1"
    local entry="$2"
    [ -f "$file" ] || return 0
    local tmp_f="${file}.tmp"
    grep -vxF "$entry" "$file" > "$tmp_f" 2>/dev/null || true
    mv -f "$tmp_f" "$file"
}

_fw_install_boot_hook() {
    mkdir -p "$KOS_FW_DIR"
    cat > "$KOS_FW_RESTORE" <<'EOF'
#!/bin/bash
KOS_FW_DIR="/etc/kos-next"
IPT_FILE="$KOS_FW_DIR/fw_iptables.list"
NFT_FILE="$KOS_FW_DIR/fw_nftables.list"
DOCKER_FILE="$KOS_FW_DIR/fw_docker.list"

if [ -s "$IPT_FILE" ] && command -v iptables >/dev/null 2>&1; then
    IPT=$(command -v iptables)
    IP6T=$(command -v ip6tables 2>/dev/null || true)
    # 按优先级分层头插：先端口，再黑名单，最后白名单（头插后白名单位于链最顶部，优先级最高）
    for pass in PORT IP_DROP IP_ALLOW; do
        while read -r action a1 a2; do
            [ -z "$action" ] && continue
            if [ "$pass" = "PORT" ]; then
                case "$action" in
                    PORT_ALLOW)
                        "$IPT" -C INPUT -p "$a1" --dport "$a2" -j ACCEPT 2>/dev/null || "$IPT" -I INPUT -p "$a1" --dport "$a2" -j ACCEPT 2>/dev/null
                        [ -n "$IP6T" ] && { "$IP6T" -C INPUT -p "$a1" --dport "$a2" -j ACCEPT 2>/dev/null || "$IP6T" -I INPUT -p "$a1" --dport "$a2" -j ACCEPT 2>/dev/null; }
                        ;;
                    PORT_DROP)
                        "$IPT" -C INPUT ! -i lo -p "$a1" --dport "$a2" -j DROP 2>/dev/null || "$IPT" -I INPUT ! -i lo -p "$a1" --dport "$a2" -j DROP 2>/dev/null
                        [ -n "$IP6T" ] && { "$IP6T" -C INPUT ! -i lo -p "$a1" --dport "$a2" -j DROP 2>/dev/null || "$IP6T" -I INPUT ! -i lo -p "$a1" --dport "$a2" -j DROP 2>/dev/null; }
                        ;;
                esac
            elif [ "$pass" = "IP_DROP" ] && [ "$action" = "IP_DROP" ]; then
                if [[ "$a1" == *:* ]]; then
                    [ -n "$IP6T" ] && { "$IP6T" -C INPUT -s "$a1" -j DROP 2>/dev/null || "$IP6T" -I INPUT -s "$a1" -j DROP 2>/dev/null; }
                else
                    "$IPT" -C INPUT -s "$a1" -j DROP 2>/dev/null || "$IPT" -I INPUT -s "$a1" -j DROP 2>/dev/null
                fi
            elif [ "$pass" = "IP_ALLOW" ] && [ "$action" = "IP_ALLOW" ]; then
                if [[ "$a1" == *:* ]]; then
                    [ -n "$IP6T" ] && { "$IP6T" -C INPUT -s "$a1" -j ACCEPT 2>/dev/null || "$IP6T" -I INPUT -s "$a1" -j ACCEPT 2>/dev/null; }
                else
                    "$IPT" -C INPUT -s "$a1" -j ACCEPT 2>/dev/null || "$IPT" -I INPUT -s "$a1" -j ACCEPT 2>/dev/null
                fi
            fi
        done < "$IPT_FILE"
    done
fi

if [ -s "$NFT_FILE" ] && command -v nft >/dev/null 2>&1; then
    NFT=$(command -v nft)
    "$NFT" add table inet kos_fw 2>/dev/null || true
    "$NFT" add chain inet kos_fw input '{ type filter hook input priority 0; policy accept; }' 2>/dev/null || true
    "$NFT" flush chain inet kos_fw input 2>/dev/null || true
    # nft为尾插法：先白名单，再黑名单，最后端口规则，与iptables优先级保持一致
    for pass in IP_ALLOW IP_DROP PORT; do
        while read -r action a1 a2; do
            [ -z "$action" ] && continue
            if [ "$pass" = "IP_ALLOW" ] && [ "$action" = "IP_ALLOW" ]; then
                if [[ "$a1" == *:* ]]; then
                    "$NFT" add rule inet kos_fw input ip6 saddr "$a1" accept 2>/dev/null || true
                else
                    "$NFT" add rule inet kos_fw input ip saddr "$a1" accept 2>/dev/null || true
                fi
            elif [ "$pass" = "IP_DROP" ] && [ "$action" = "IP_DROP" ]; then
                if [[ "$a1" == *:* ]]; then
                    "$NFT" add rule inet kos_fw input ip6 saddr "$a1" drop 2>/dev/null || true
                else
                    "$NFT" add rule inet kos_fw input ip saddr "$a1" drop 2>/dev/null || true
                fi
            elif [ "$pass" = "PORT" ]; then
                case "$action" in
                    PORT_ALLOW)
                        local_p="${a2/:/-}"
                        "$NFT" add rule inet kos_fw input "$a1" dport "$local_p" accept 2>/dev/null || true
                        ;;
                    PORT_DROP)
                        local_p="${a2/:/-}"
                        "$NFT" add rule inet kos_fw input iifname != "lo" "$a1" dport "$local_p" drop 2>/dev/null || true
                        ;;
                esac
            fi
        done < "$NFT_FILE"
    done
fi
if [ -s "$DOCKER_FILE" ] && command -v iptables >/dev/null 2>&1; then
    IPT=$(command -v iptables)
    IP6T=$(command -v ip6tables 2>/dev/null || true)
    HAS_DU4=0
    HAS_DU6=0
    "$IPT" -L DOCKER-USER -n >/dev/null 2>&1 && HAS_DU4=1
    [ -n "$IP6T" ] && "$IP6T" -L DOCKER-USER -n >/dev/null 2>&1 && HAS_DU6=1
    if [ "$HAS_DU4" -eq 1 ] || [ "$HAS_DU6" -eq 1 ]; then
        # 头插法分层恢复：先PORT_DROP，再IP_DROP，最后IP_ALLOW(-j RETURN)，保证白名单位于DOCKER-USER最顶部
        for pass in PORT_DROP IP_DROP IP_ALLOW; do
            while read -r action a1 a2; do
                [ -z "$action" ] && continue
                [ "$action" != "$pass" ] && continue
                case "$action" in
                    PORT_DROP)
                        if [ "$HAS_DU4" -eq 1 ]; then
                            "$IPT" -C DOCKER-USER -p "$a1" -m conntrack --ctstate DNAT --ctorigdstport "$a2" -j DROP 2>/dev/null                                 || "$IPT" -I DOCKER-USER -p "$a1" -m conntrack --ctstate DNAT --ctorigdstport "$a2" -j DROP 2>/dev/null
                        fi
                        if [ "$HAS_DU6" -eq 1 ]; then
                            "$IP6T" -C DOCKER-USER -p "$a1" -m conntrack --ctstate DNAT --ctorigdstport "$a2" -j DROP 2>/dev/null                                 || "$IP6T" -I DOCKER-USER -p "$a1" -m conntrack --ctstate DNAT --ctorigdstport "$a2" -j DROP 2>/dev/null
                        fi
                        ;;
                    IP_DROP)
                        if [[ "$a1" == *:* ]]; then
                            [ "$HAS_DU6" -eq 1 ] && { "$IP6T" -C DOCKER-USER -s "$a1" -j DROP 2>/dev/null || "$IP6T" -I DOCKER-USER -s "$a1" -j DROP 2>/dev/null; }
                        else
                            [ "$HAS_DU4" -eq 1 ] && { "$IPT" -C DOCKER-USER -s "$a1" -j DROP 2>/dev/null || "$IPT" -I DOCKER-USER -s "$a1" -j DROP 2>/dev/null; }
                        fi
                        ;;
                    IP_ALLOW)
                        if [[ "$a1" == *:* ]]; then
                            [ "$HAS_DU6" -eq 1 ] && { "$IP6T" -C DOCKER-USER -s "$a1" -j RETURN 2>/dev/null || "$IP6T" -I DOCKER-USER -s "$a1" -j RETURN 2>/dev/null; }
                        else
                            [ "$HAS_DU4" -eq 1 ] && { "$IPT" -C DOCKER-USER -s "$a1" -j RETURN 2>/dev/null || "$IPT" -I DOCKER-USER -s "$a1" -j RETURN 2>/dev/null; }
                        fi
                        ;;
                esac
            done < "$DOCKER_FILE"
        done
    fi
fi
EOF
    chmod 755 "$KOS_FW_RESTORE"

    case "$INIT_SYS" in
        systemd)
            cat > /etc/systemd/system/kos-fw-restore.service <<EOF
[Unit]
Description=KOS Firewall Rules Restore
After=network-online.target netfilter-persistent.service iptables.service ip6tables.service nftables.service docker.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=${KOS_FW_RESTORE}
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
            systemctl daemon-reload >/dev/null 2>&1 || true
            systemctl enable kos-fw-restore.service >/dev/null 2>&1 || true
            ;;
        openrc)
            mkdir -p /etc/local.d
            cat > /etc/local.d/kos-fw-restore.start <<EOF
#!/bin/sh
${KOS_FW_RESTORE}
EOF
            chmod 755 /etc/local.d/kos-fw-restore.start
            rc-update add local default >/dev/null 2>&1 || true
            ;;
        *)
            if command -v crontab >/dev/null 2>&1; then
                (crontab -l 2>/dev/null | grep -vF "$KOS_FW_RESTORE"; echo "@reboot ${KOS_FW_RESTORE} >/dev/null 2>&1") | crontab - 2>/dev/null || true
            fi
            ;;
    esac
}

_fw_apply_nft() {
    command -v nft >/dev/null 2>&1 || return 1
    nft add table inet kos_fw 2>/dev/null || true
    nft add chain inet kos_fw input '{ type filter hook input priority 0; policy accept; }' 2>/dev/null || true
    nft flush chain inet kos_fw input 2>/dev/null || true
    [ -s "$KOS_FW_NFT_FILE" ] || return 0
    local pass action a1 a2 np
    for pass in IP_ALLOW IP_DROP PORT; do
        while read -r action a1 a2; do
            [ -z "$action" ] && continue
            if [ "$pass" = "IP_ALLOW" ] && [ "$action" = "IP_ALLOW" ]; then
                if _is_ipv6_addr "$a1"; then
                    nft add rule inet kos_fw input ip6 saddr "$a1" accept 2>/dev/null || true
                else
                    nft add rule inet kos_fw input ip saddr "$a1" accept 2>/dev/null || true
                fi
            elif [ "$pass" = "IP_DROP" ] && [ "$action" = "IP_DROP" ]; then
                if _is_ipv6_addr "$a1"; then
                    nft add rule inet kos_fw input ip6 saddr "$a1" drop 2>/dev/null || true
                else
                    nft add rule inet kos_fw input ip saddr "$a1" drop 2>/dev/null || true
                fi
            elif [ "$pass" = "PORT" ]; then
                case "$action" in
                    PORT_ALLOW)
                        np="${a2/:/-}"
                        nft add rule inet kos_fw input "$a1" dport "$np" accept 2>/dev/null || true
                        ;;
                    PORT_DROP)
                        np="${a2/:/-}"
                        nft add rule inet kos_fw input iifname != "lo" "$a1" dport "$np" drop 2>/dev/null || true
                        ;;
                esac
            fi
        done < "$KOS_FW_NFT_FILE"
    done
}

_fw_has_docker_user() {
    command -v iptables >/dev/null 2>&1 && iptables -L DOCKER-USER -n >/dev/null 2>&1
}

_fw_has_docker_user6() {
    command -v ip6tables >/dev/null 2>&1 && ip6tables -L DOCKER-USER -n >/dev/null 2>&1
}

# 将已记录的白名单IP重新置顶，确保运行时优先级与重启恢复一致（IP_ALLOW > IP_DROP > PORT_DROP）
_fw_reprioritize_whitelist_ipt() {
    [ -s "$KOS_FW_IPT_FILE" ] || return 0
    local action a1 _rest cmd
    while read -r action a1 _rest; do
        [ "$action" != "IP_ALLOW" ] || [ -z "$a1" ] && continue
        cmd="iptables"
        if _is_ipv6_addr "$a1"; then
            command -v ip6tables >/dev/null 2>&1 || continue
            cmd="ip6tables"
        fi
        while "$cmd" -C INPUT -s "$a1" -j ACCEPT 2>/dev/null; do
            "$cmd" -D INPUT -s "$a1" -j ACCEPT 2>/dev/null || break
        done
        "$cmd" -I INPUT -s "$a1" -j ACCEPT 2>/dev/null || true
    done < "$KOS_FW_IPT_FILE"
}

_fw_reprioritize_whitelist_docker() {
    [ -s "$KOS_FW_DOCKER_FILE" ] || return 0
    local action a1 _rest cmd
    while read -r action a1 _rest; do
        [ "$action" != "IP_ALLOW" ] || [ -z "$a1" ] && continue
        if _is_ipv6_addr "$a1"; then
            _fw_has_docker_user6 || continue
            cmd="ip6tables"
        else
            _fw_has_docker_user || continue
            cmd="iptables"
        fi
        while "$cmd" -C DOCKER-USER -s "$a1" -j RETURN 2>/dev/null; do
            "$cmd" -D DOCKER-USER -s "$a1" -j RETURN 2>/dev/null || break
        done
        "$cmd" -I DOCKER-USER -s "$a1" -j RETURN 2>/dev/null || true
    done < "$KOS_FW_DOCKER_FILE"
}

_fw_docker_port_drop() {
    local port="$1" proto="$2"
    local applied=0
    if _fw_has_docker_user; then
        if ! iptables -C DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null; then
            iptables -I DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null && applied=1
        else
            applied=1
        fi
    fi
    if _fw_has_docker_user6; then
        if ! ip6tables -C DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null; then
            ip6tables -I DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null && applied=1
        else
            applied=1
        fi
    fi
    if [ "$applied" -eq 1 ]; then
        _fw_record_add "$KOS_FW_DOCKER_FILE" "PORT_DROP ${proto} ${port}"
        _fw_reprioritize_whitelist_docker
        _fw_install_boot_hook
    fi
}

_fw_docker_port_open() {
    local port="$1" proto="$2"
    local touched=0
    if _fw_has_docker_user; then
        while iptables -C DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null; do
            iptables -D DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null || break
            touched=1
        done
    fi
    if _fw_has_docker_user6; then
        while ip6tables -C DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null; do
            ip6tables -D DOCKER-USER -p "$proto" -m conntrack --ctstate DNAT --ctorigdstport "$port" -j DROP 2>/dev/null || break
            touched=1
        done
    fi
    if [ -f "$KOS_FW_DOCKER_FILE" ] && grep -qxF "PORT_DROP ${proto} ${port}" "$KOS_FW_DOCKER_FILE" 2>/dev/null; then
        _fw_record_del "$KOS_FW_DOCKER_FILE" "PORT_DROP ${proto} ${port}"
        touched=1
    fi
    [ "$touched" -eq 1 ] && _fw_install_boot_hook
    return 0
}

_fw_docker_ip_drop() {
    local ip="$1" cmd=""
    if _is_ipv6_addr "$ip"; then
        _fw_has_docker_user6 || return 0
        cmd="ip6tables"
    else
        _fw_has_docker_user || return 0
        cmd="iptables"
    fi
    while "$cmd" -C DOCKER-USER -s "$ip" -j RETURN 2>/dev/null; do
        "$cmd" -D DOCKER-USER -s "$ip" -j RETURN 2>/dev/null || break
    done
    if ! "$cmd" -C DOCKER-USER -s "$ip" -j DROP 2>/dev/null; then
        "$cmd" -I DOCKER-USER -s "$ip" -j DROP 2>/dev/null || true
    fi
    _fw_record_del "$KOS_FW_DOCKER_FILE" "IP_ALLOW ${ip}"
    _fw_record_add "$KOS_FW_DOCKER_FILE" "IP_DROP ${ip}"
    _fw_reprioritize_whitelist_docker
    _fw_install_boot_hook
}

_fw_docker_ip_unban() {
    local ip="$1" cmd=""
    if _is_ipv6_addr "$ip"; then
        _fw_has_docker_user6 && cmd="ip6tables"
    else
        _fw_has_docker_user && cmd="iptables"
    fi
    if [ -n "$cmd" ]; then
        while "$cmd" -C DOCKER-USER -s "$ip" -j DROP 2>/dev/null; do
            "$cmd" -D DOCKER-USER -s "$ip" -j DROP 2>/dev/null || break
        done
    fi
    if [ -f "$KOS_FW_DOCKER_FILE" ] && grep -qxF "IP_DROP ${ip}" "$KOS_FW_DOCKER_FILE" 2>/dev/null; then
        _fw_record_del "$KOS_FW_DOCKER_FILE" "IP_DROP ${ip}"
        _fw_install_boot_hook
    fi
}

_fw_docker_ip_allow() {
    local ip="$1" cmd=""
    if _is_ipv6_addr "$ip"; then
        _fw_has_docker_user6 || return 0
        cmd="ip6tables"
    else
        _fw_has_docker_user || return 0
        cmd="iptables"
    fi
    while "$cmd" -C DOCKER-USER -s "$ip" -j DROP 2>/dev/null; do
        "$cmd" -D DOCKER-USER -s "$ip" -j DROP 2>/dev/null || break
    done
    while "$cmd" -C DOCKER-USER -s "$ip" -j RETURN 2>/dev/null; do
        "$cmd" -D DOCKER-USER -s "$ip" -j RETURN 2>/dev/null || break
    done
    "$cmd" -I DOCKER-USER -s "$ip" -j RETURN 2>/dev/null || true
    _fw_record_del "$KOS_FW_DOCKER_FILE" "IP_DROP ${ip}"
    _fw_record_add "$KOS_FW_DOCKER_FILE" "IP_ALLOW ${ip}"
    _fw_install_boot_hook
}

_fw_docker_ip_unallow() {
    local ip="$1" cmd=""
    if _is_ipv6_addr "$ip"; then
        _fw_has_docker_user6 && cmd="ip6tables"
    else
        _fw_has_docker_user && cmd="iptables"
    fi
    if [ -n "$cmd" ]; then
        while "$cmd" -C DOCKER-USER -s "$ip" -j RETURN 2>/dev/null; do
            "$cmd" -D DOCKER-USER -s "$ip" -j RETURN 2>/dev/null || break
        done
    fi
    if [ -f "$KOS_FW_DOCKER_FILE" ] && grep -qxF "IP_ALLOW ${ip}" "$KOS_FW_DOCKER_FILE" 2>/dev/null; then
        _fw_record_del "$KOS_FW_DOCKER_FILE" "IP_ALLOW ${ip}"
        _fw_install_boot_hook
    fi
}

fw_open_port() {
    local port="$1"
    local proto="${2:-tcp}"
    case "$FW_TYPE" in
        ufw)
            ufw delete deny "${port}/${proto}" >/dev/null 2>&1 || true
            ufw delete reject "${port}/${proto}" >/dev/null 2>&1 || true
            ufw allow "${port}/${proto}" >/dev/null 2>&1
            ;;
        firewalld)
            local fport="${port/:/-}"
            firewall-cmd --permanent --remove-rich-rule="rule family='ipv4' port port='${fport}' protocol='${proto}' drop" >/dev/null 2>&1 || true
            firewall-cmd --permanent --remove-rich-rule="rule family='ipv6' port port='${fport}' protocol='${proto}' drop" >/dev/null 2>&1 || true
            firewall-cmd --permanent --add-port="${fport}/${proto}" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            while iptables -C INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null; do
                iptables -D INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null || break
            done
            while iptables -C INPUT -p "$proto" --dport "$port" -j DROP 2>/dev/null; do
                iptables -D INPUT -p "$proto" --dport "$port" -j DROP 2>/dev/null || break
            done
            if ! iptables -C INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null; then
                iptables -I INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null
            fi
            if command -v ip6tables >/dev/null 2>&1; then
                while ip6tables -C INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null; do
                    ip6tables -D INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null || break
                done
                while ip6tables -C INPUT -p "$proto" --dport "$port" -j DROP 2>/dev/null; do
                    ip6tables -D INPUT -p "$proto" --dport "$port" -j DROP 2>/dev/null || break
                done
                if ! ip6tables -C INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null; then
                    ip6tables -I INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null
                fi
            fi
            _fw_record_del "$KOS_FW_IPT_FILE" "PORT_DROP ${proto} ${port}"
            _fw_record_add "$KOS_FW_IPT_FILE" "PORT_ALLOW ${proto} ${port}"
            _fw_install_boot_hook
            ;;
        nftables)
            _fw_record_del "$KOS_FW_NFT_FILE" "PORT_DROP ${proto} ${port}"
            _fw_record_add "$KOS_FW_NFT_FILE" "PORT_ALLOW ${proto} ${port}"
            _fw_apply_nft
            _fw_install_boot_hook
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法放行端口！"
            return 1
            ;;
    esac
    _fw_docker_port_open "$port" "$proto"
}

fw_close_port() {
    local port="$1"
    local proto="${2:-tcp}"
    case "$FW_TYPE" in
        ufw)
            ufw delete allow "${port}/${proto}" >/dev/null 2>&1 || true
            if ufw status verbose 2>/dev/null | grep -i "Default:" | grep -qi "allow (incoming)"; then
                ufw insert 1 deny "${port}/${proto}" >/dev/null 2>&1
            fi
            ;;
        firewalld)
            local fport="${port/:/-}"
            firewall-cmd --permanent --remove-port="${fport}/${proto}" >/dev/null 2>&1 || true
            local dzone
            dzone=$(firewall-cmd --get-default-zone 2>/dev/null || echo "")
            if [ "$dzone" = "trusted" ]; then
                firewall-cmd --permanent --add-rich-rule="rule family='ipv4' port port='${fport}' protocol='${proto}' drop" >/dev/null 2>&1 || true
                firewall-cmd --permanent --add-rich-rule="rule family='ipv6' port port='${fport}' protocol='${proto}' drop" >/dev/null 2>&1 || true
            fi
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            while iptables -C INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null; do
                iptables -D INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null || break
            done
            if command -v ip6tables >/dev/null 2>&1; then
                while ip6tables -C INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null; do
                    ip6tables -D INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null || break
                done
            fi
            _fw_record_del "$KOS_FW_IPT_FILE" "PORT_ALLOW ${proto} ${port}"

            local policy has_accept=0
            policy=$(iptables -L INPUT -n 2>/dev/null | awk 'NR==1{print $4}' | tr -d ')')
            iptables -S INPUT 2>/dev/null | grep -qE -- "-p ${proto}.*--dport ${port}( |$).*ACCEPT" && has_accept=1
            if [ "$policy" = "ACCEPT" ] || [ "$has_accept" -eq 1 ]; then
                if ! iptables -C INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null; then
                    iptables -I INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null || return 1
                fi
                if command -v ip6tables >/dev/null 2>&1; then
                    if ! ip6tables -C INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null; then
                        ip6tables -I INPUT ! -i lo -p "$proto" --dport "$port" -j DROP 2>/dev/null || true
                    fi
                fi
                _fw_record_add "$KOS_FW_IPT_FILE" "PORT_DROP ${proto} ${port}"
                _fw_reprioritize_whitelist_ipt
            fi
            _fw_install_boot_hook
            ;;
        nftables)
            _fw_record_del "$KOS_FW_NFT_FILE" "PORT_ALLOW ${proto} ${port}"
            _fw_record_add "$KOS_FW_NFT_FILE" "PORT_DROP ${proto} ${port}"
            _fw_apply_nft || return 1
            _fw_install_boot_hook
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法关闭端口！"
            return 1
            ;;
    esac
    _fw_docker_port_drop "$port" "$proto"
}

fw_ban_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw delete allow from "$ip" to any >/dev/null 2>&1 || true
            ufw insert 1 deny from "$ip" to any >/dev/null 2>&1
            ;;
        firewalld)
            local fam="ipv4"
            _is_ipv6_addr "$ip" && fam="ipv6"
            firewall-cmd --permanent --remove-rich-rule="rule family='${fam}' source address='${ip}' accept" >/dev/null 2>&1 || true
            firewall-cmd --permanent --add-rich-rule="rule family='${fam}' source address='${ip}' drop" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            local cmd="iptables"
            if _is_ipv6_addr "$ip"; then
                command -v ip6tables >/dev/null 2>&1 || { err "系统未安装ip6tables，无法封禁IPv6地址！"; return 1; }
                cmd="ip6tables"
            fi
            while "$cmd" -C INPUT -s "$ip" -j ACCEPT 2>/dev/null; do
                "$cmd" -D INPUT -s "$ip" -j ACCEPT 2>/dev/null || break
            done
            if ! "$cmd" -C INPUT -s "$ip" -j DROP 2>/dev/null; then
                "$cmd" -I INPUT -s "$ip" -j DROP 2>/dev/null
            fi
            _fw_record_del "$KOS_FW_IPT_FILE" "IP_ALLOW ${ip}"
            _fw_record_add "$KOS_FW_IPT_FILE" "IP_DROP ${ip}"
            _fw_reprioritize_whitelist_ipt
            _fw_install_boot_hook
            ;;
        nftables)
            _fw_record_del "$KOS_FW_NFT_FILE" "IP_ALLOW ${ip}"
            _fw_record_add "$KOS_FW_NFT_FILE" "IP_DROP ${ip}"
            _fw_apply_nft || return 1
            _fw_install_boot_hook
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法执行封禁操作！"
            return 1
            ;;
    esac
    _fw_docker_ip_drop "$ip"
}

fw_unban_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw delete deny from "$ip" to any >/dev/null 2>&1 || true
            ;;
        firewalld)
            local fam="ipv4"
            _is_ipv6_addr "$ip" && fam="ipv6"
            firewall-cmd --permanent --remove-rich-rule="rule family='${fam}' source address='${ip}' drop" >/dev/null 2>&1 || true
            firewall-cmd --reload >/dev/null 2>&1 || true
            ;;
        iptables)
            local cmd="iptables"
            if _is_ipv6_addr "$ip"; then
                command -v ip6tables >/dev/null 2>&1 || return 1
                cmd="ip6tables"
            fi
            while "$cmd" -C INPUT -s "$ip" -j DROP 2>/dev/null; do
                "$cmd" -D INPUT -s "$ip" -j DROP 2>/dev/null || break
            done
            _fw_record_del "$KOS_FW_IPT_FILE" "IP_DROP ${ip}"
            _fw_install_boot_hook
            ;;
        nftables)
            _fw_record_del "$KOS_FW_NFT_FILE" "IP_DROP ${ip}"
            _fw_apply_nft || return 1
            _fw_install_boot_hook
            ;;
        *)
            return 1
            ;;
    esac
    _fw_docker_ip_unban "$ip"
}

fw_allow_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw delete deny from "$ip" to any >/dev/null 2>&1 || true
            ufw insert 1 allow from "$ip" to any >/dev/null 2>&1
            ;;
        firewalld)
            local fam="ipv4"
            _is_ipv6_addr "$ip" && fam="ipv6"
            firewall-cmd --permanent --remove-rich-rule="rule family='${fam}' source address='${ip}' drop" >/dev/null 2>&1 || true
            firewall-cmd --permanent --add-rich-rule="rule family='${fam}' source address='${ip}' accept" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            local cmd="iptables"
            if _is_ipv6_addr "$ip"; then
                command -v ip6tables >/dev/null 2>&1 || { err "系统未安装ip6tables，无法添加IPv6白名单！"; return 1; }
                cmd="ip6tables"
            fi
            while "$cmd" -C INPUT -s "$ip" -j DROP 2>/dev/null; do
                "$cmd" -D INPUT -s "$ip" -j DROP 2>/dev/null || break
            done
            if ! "$cmd" -C INPUT -s "$ip" -j ACCEPT 2>/dev/null; then
                "$cmd" -I INPUT -s "$ip" -j ACCEPT 2>/dev/null
            fi
            _fw_record_del "$KOS_FW_IPT_FILE" "IP_DROP ${ip}"
            _fw_record_add "$KOS_FW_IPT_FILE" "IP_ALLOW ${ip}"
            _fw_install_boot_hook
            ;;
        nftables)
            _fw_record_del "$KOS_FW_NFT_FILE" "IP_DROP ${ip}"
            _fw_record_add "$KOS_FW_NFT_FILE" "IP_ALLOW ${ip}"
            _fw_apply_nft || return 1
            _fw_install_boot_hook
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法添加白名单！"
            return 1
            ;;
    esac
    _fw_docker_ip_allow "$ip"
}

fw_unallow_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw delete allow from "$ip" to any >/dev/null 2>&1 || true
            ;;
        firewalld)
            local fam="ipv4"
            _is_ipv6_addr "$ip" && fam="ipv6"
            firewall-cmd --permanent --remove-rich-rule="rule family='${fam}' source address='${ip}' accept" >/dev/null 2>&1 || true
            firewall-cmd --reload >/dev/null 2>&1 || true
            ;;
        iptables)
            local cmd="iptables"
            if _is_ipv6_addr "$ip"; then
                command -v ip6tables >/dev/null 2>&1 || return 1
                cmd="ip6tables"
            fi
            while "$cmd" -C INPUT -s "$ip" -j ACCEPT 2>/dev/null; do
                "$cmd" -D INPUT -s "$ip" -j ACCEPT 2>/dev/null || break
            done
            _fw_record_del "$KOS_FW_IPT_FILE" "IP_ALLOW ${ip}"
            _fw_install_boot_hook
            ;;
        nftables)
            _fw_record_del "$KOS_FW_NFT_FILE" "IP_ALLOW ${ip}"
            _fw_apply_nft || return 1
            _fw_install_boot_hook
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法移除白名单！"
            return 1
            ;;
    esac
    _fw_docker_ip_unallow "$ip"
}

# -------------------- SSH与网络辅助 --------------------
get_ssh_port() {
    local port=""
    if [ -d /etc/ssh/sshd_config.d ]; then
        port=$(grep -hE '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config.d/*.conf 2>/dev/null | head -n 1 | awk '{print $2}')
    fi
    if [ -z "$port" ] && [ -f /etc/ssh/sshd_config ]; then
        port=$(grep -E '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config 2>/dev/null | head -n 1 | awk '{print $2}')
    fi
    echo "${port:-22}"
}

get_current_ssh_client_ip() {
    if [ -n "${SSH_CLIENT:-}" ]; then
        echo "$SSH_CLIENT" | awk '{print $1}'
    elif [ -n "${SSH_CONNECTION:-}" ]; then
        echo "$SSH_CONNECTION" | awk '{print $1}'
    else
        echo ""
    fi
}

is_valid_ipv4_or_cidr() {
    local input="$1"
    [[ "$input" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}(/([0-9]|[1-2][0-9]|3[0-2]))?$ ]] || return 1
    local ip="${input%%/*}"
    local IFS='.'
    read -r a b c d <<< "$ip"
    [ "$a" -le 255 ] && [ "$b" -le 255 ] && [ "$c" -le 255 ] && [ "$d" -le 255 ]
}

is_valid_ip_or_cidr() {
    local input="$1"
    if is_valid_ipv4_or_cidr "$input"; then
        return 0
    fi
    [[ "$input" =~ ^[0-9a-fA-F:]+(/[0-9]{1,3})?$ ]] && [[ "$input" == *:* ]] || return 1
    local addr="${input%%/*}"
    if [[ "$input" == */* ]]; then
        local mask="${input##*/}"
        [ "$mask" -ge 0 ] && [ "$mask" -le 128 ] 2>/dev/null || return 1
    fi
    [[ "$addr" == *:::* ]] && return 1
    local dbl="${addr//::/}"
    [ $(( (${#addr} - ${#dbl}) / 2 )) -gt 1 ] && return 1
    local segs
    segs=$(echo "$addr" | awk -F: '{
        if (NF > 8) { print "BAD"; exit }
        if ($0 !~ /::/ && NF != 8) { print "BAD"; exit }
        for (i=1; i<=NF; i++) if (length($i) > 4) { print "BAD"; exit }
        print "OK"
    }')
    [ "$segs" = "OK" ]
}

is_ipv4_in_cidr() {
    local ip="$1"
    local cidr="$2"
    is_valid_ipv4_or_cidr "$ip" || return 1
    is_valid_ipv4_or_cidr "$cidr" || return 1
    [[ "$ip" == */* ]] && ip="${ip%%/*}"
    local net="${cidr%%/*}"
    local prefix=32
    [[ "$cidr" == */* ]] && prefix="${cidr##*/}"
    awk -v ip="$ip" -v net="$net" -v p="$prefix" '
    function to_int(a,   x) { split(a, x, "."); return ((x[1]*256+x[2])*256+x[3])*256+x[4]; }
    BEGIN {
        if (p == 0) exit 0;
        div = 2^(32 - p);
        exit (int(to_int(ip)/div) == int(to_int(net)/div)) ? 0 : 1;
    }'
}

# -------------------- 模块调度器（支持本地直跑 + 云端按需热拉取） --------------------
fetch_cloud_file() {
    local rel="$1"
    local dst="$2"
    [ -z "${KOS_CLOUD_BASE:-}" ] && return 1
    mkdir -p "$(dirname "$dst")"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 5 --max-time 15 -A "KOS-CLI/2.0" "${KOS_CLOUD_BASE}/${rel}" -o "$dst" 2>/dev/null
    elif command -v wget >/dev/null 2>&1; then
        wget -q -T 15 -t 1 --no-check-certificate -U "KOS-CLI/2.0" "${KOS_CLOUD_BASE}/${rel}" -O "$dst" 2>/dev/null
    else
        return 1
    fi
}

run_tool() {
    local mod="$1"
    shift || true
    local target="$TOOLS_DIR/$mod/run.sh"
    if [ -n "${KOS_CLOUD_BASE:-}" ]; then
        local tmp_f="${target}.tmp"
        if fetch_cloud_file "tools/${mod}/run.sh" "$tmp_f" && [ -s "$tmp_f" ]; then
            mv -f "$tmp_f" "$target"
            chmod 755 "$target" 2>/dev/null || true
        else
            rm -f "$tmp_f" 2>/dev/null || true
        fi
    fi
    if [ ! -f "$target" ]; then
        err "未找到对应功能模块($mod)，请检查文件是否完整。"
        return 1
    fi
    bash "$target" "$@"
}

pause_back() {
    echo ""
    printf "${KOS_TAG} 按回车键返回上一级..."
    read -r _
}
