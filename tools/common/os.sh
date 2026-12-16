#!/bin/bash
# ==============================================================================
# KOS工具箱通用Linux跨发行版公共适配层
# 支持: Debian / Ubuntu / CentOS / Rocky / Alma / Alpine
# ==============================================================================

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
    printf "${KOS_TAG} %b" "$*"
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
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -qi "Status: active"; then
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
fw_open_port() {
    local port="$1"
    local proto="${2:-tcp}"
    case "$FW_TYPE" in
        ufw)
            ufw allow "${port}/${proto}" >/dev/null 2>&1
            ;;
        firewalld)
            local fport="${port/:/-}"
            firewall-cmd --permanent --add-port="${fport}/${proto}" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            if ! iptables -C INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null; then
                iptables -I INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null
            fi
            ;;
        *)
            return 0
            ;;
    esac
}

fw_close_port() {
    local port="$1"
    local proto="${2:-tcp}"
    case "$FW_TYPE" in
        ufw)
            ufw delete allow "${port}/${proto}" >/dev/null 2>&1
            ;;
        firewalld)
            local fport="${port/:/-}"
            firewall-cmd --permanent --remove-port="${fport}/${proto}" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            iptables -D INPUT -p "$proto" --dport "$port" -j ACCEPT 2>/dev/null || true
            ;;
        *)
            return 0
            ;;
    esac
}

fw_ban_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw insert 1 deny from "$ip" to any >/dev/null 2>&1
            ;;
        firewalld)
            firewall-cmd --permanent --add-rich-rule="rule family='ipv4' source address='${ip}' drop" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            if ! iptables -C INPUT -s "$ip" -j DROP 2>/dev/null; then
                iptables -I INPUT -s "$ip" -j DROP 2>/dev/null
            fi
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法执行封禁操作！"
            return 1
            ;;
    esac
}

fw_unban_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw delete deny from "$ip" to any >/dev/null 2>&1 || true
            ;;
        firewalld)
            firewall-cmd --permanent --remove-rich-rule="rule family='ipv4' source address='${ip}' drop" >/dev/null 2>&1 || true
            firewall-cmd --reload >/dev/null 2>&1 || true
            ;;
        iptables)
            while iptables -C INPUT -s "$ip" -j DROP 2>/dev/null; do
                iptables -D INPUT -s "$ip" -j DROP 2>/dev/null || break
            done
            ;;
        *)
            return 1
            ;;
    esac
}

fw_allow_ip() {
    local ip="$1"
    case "$FW_TYPE" in
        ufw)
            ufw insert 1 allow from "$ip" to any >/dev/null 2>&1
            ;;
        firewalld)
            firewall-cmd --permanent --add-rich-rule="rule family='ipv4' source address='${ip}' accept" >/dev/null 2>&1
            firewall-cmd --reload >/dev/null 2>&1
            ;;
        iptables)
            if ! iptables -C INPUT -s "$ip" -j ACCEPT 2>/dev/null; then
                iptables -I INPUT -s "$ip" -j ACCEPT 2>/dev/null
            fi
            ;;
        *)
            err "当前系统未检测到可用的本机防火墙，无法添加白名单！"
            return 1
            ;;
    esac
}

# -------------------- SSH与网络辅助 --------------------
get_ssh_port() {
    local port=""
    if [ -f /etc/ssh/sshd_config ]; then
        port=$(grep -E '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config 2>/dev/null | tail -n 1 | awk '{print $2}')
    fi
    if [ -z "$port" ] && [ -d /etc/ssh/sshd_config.d ]; then
        port=$(grep -hE '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config.d/*.conf 2>/dev/null | tail -n 1 | awk '{print $2}')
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
