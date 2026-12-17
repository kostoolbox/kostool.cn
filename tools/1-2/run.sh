#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 校验dd兜底模式mkswap/swapon返回值防假成功、修复swapoff失败时误删正在使用的swapfile问题
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

SWAP_FILE="/swapfile"

show_swap_status() {
    local mem_tot mem_used mem_avail swp_tot swp_used swp_free
    read -r mem_tot mem_used mem_avail <<< "$(free -m 2>/dev/null | awk '/Mem:/{print $2, $3, $7}')"
    read -r swp_tot swp_used swp_free <<< "$(free -m 2>/dev/null | awk '/Swap:/{print $2, $3, $4}')"

    title "突发内存(缓存)一键管理"
    tip "突发内存是借用一小块硬盘空间当作备用内存，能在物理内存快满时兜底，防止网站或程序突然卡死崩溃。"
    line
    info "物理内存情况：已用${C_YELLOW}$(fmt_mb "${mem_used:-0}")${C_RESET} / 总计$(fmt_mb "${mem_tot:-0}")（当前剩余可用${C_GREEN}$(fmt_mb "${mem_avail:-0}")${C_RESET}）"
    if [ "${swp_tot:-0}" -gt 0 ] 2>/dev/null; then
        info "突发内存情况：已用${C_YELLOW}$(fmt_mb "${swp_used:-0}")${C_RESET} / 总计$(fmt_mb "${swp_tot:-0}")（剩余可用${C_GREEN}$(fmt_mb "${swp_free:-0}")${C_RESET}）"
    else
        info "突发内存情况：${C_YELLOW}当前未开启${C_RESET}"
    fi

    local swap_list
    swap_list=$(swapon --show=NAME,SIZE,USED --noheadings 2>/dev/null || true)
    if [ -n "$swap_list" ]; then
        info "当前正在生效的突发内存位置："
        while read -r s_name s_size s_used; do
            [ -z "$s_name" ] && continue
            info "  文件位置：${s_name}（总容量${s_size}，已使用${s_used}）"
        done <<< "$swap_list"
    fi
    line
}

add_swap() {
    local virt
    virt=$(systemd-detect-virt 2>/dev/null || echo "")
    if [ "$virt" = "openvz" ] || [ "$virt" = "lxc" ]; then
        warn "检测到当前服务器为$(virt_name_cn "$virt")，这类容器通常不支持自己创建突发内存。"
        ask force_go "仍要尝试继续吗？输入y继续，直接回车取消: "
        [[ ! "$force_go" =~ ^[Yy]$ ]] && return 0
    fi

    tip "建议容量参考：1G内存机器建议填2048，2G内存机器建议填2048或4096（单位为MB，1024MB=1GB）。"
    ask swap_mb "请输入要设置的突发内存大小(纯数字MB，例如1024或2048，直接回车取消): "
    [ -z "$swap_mb" ] && return 0
    if ! [[ "$swap_mb" =~ ^[0-9]+$ ]] || [ "$swap_mb" -lt 128 ]; then
        err "输入有误，请填写大于等于128的纯数字！"
        return 1
    fi

    local avail_mb
    avail_mb=$(df -m / | awk 'NR==2{print $4}')
    if [ "$avail_mb" -lt $((swap_mb + 512)) ]; then
        err "当前系统盘剩余空间仅$(fmt_mb "$avail_mb")，不够划分$(fmt_mb "$swap_mb")突发内存（至少需多留512MB给系统运行）。"
        return 1
    fi

    if [ -f "$SWAP_FILE" ]; then
        info "检测到已有旧的突发内存文件，正在先关闭并清理..."
        swapoff "$SWAP_FILE" 2>/dev/null || true
        rm -f "$SWAP_FILE"
    fi

    info "正在划分$(fmt_mb "$swap_mb")硬盘空间作为突发内存，请稍候..."
    local swap_ok=0
    if command -v fallocate >/dev/null 2>&1 && fallocate -l "${swap_mb}M" "$SWAP_FILE" 2>/dev/null; then
        chmod 600 "$SWAP_FILE"
        if mkswap "$SWAP_FILE" >/dev/null 2>&1 && swapon "$SWAP_FILE" 2>/dev/null; then
            swap_ok=1
        else
            info "快速创建模式不兼容，正在自动改用通用方式写入（请耐心等待几秒）..."
            rm -f "$SWAP_FILE"
        fi
    fi
    if [ "$swap_ok" -eq 0 ]; then
        if dd if=/dev/zero of="$SWAP_FILE" bs=1M count="$swap_mb" >/dev/null 2>&1 \
            && chmod 600 "$SWAP_FILE" \
            && mkswap "$SWAP_FILE" >/dev/null 2>&1 \
            && swapon "$SWAP_FILE" 2>/dev/null; then
            swap_ok=1
        fi
    fi
    if [ "$swap_ok" -eq 0 ]; then
        rm -f "$SWAP_FILE"
        err "突发内存开启失败！可能是当前虚拟化(如OpenVZ/LXC)或文件系统(如Btrfs)不支持Swapfile。"
        return 1
    fi

    sed -i "\|^${SWAP_FILE}[[:space:]]|d" /etc/fstab
    echo "${SWAP_FILE} none swap sw 0 0" >> /etc/fstab

    sysctl -w vm.swappiness=10 >/dev/null 2>&1 || true
    mkdir -p /etc/sysctl.d
    echo "vm.swappiness=10" > /etc/sysctl.d/99-kos-swap.conf

    ok "突发内存($(fmt_mb "$swap_mb"))已开启成功，并且设置好开机自动生效！"
    show_swap_status
}

del_swap() {
    local target="$SWAP_FILE"
    if [ ! -f "$SWAP_FILE" ] && ! swapon --show=NAME --noheadings 2>/dev/null | grep -qx "$SWAP_FILE"; then
        local other_swap
        other_swap=$(swapon --show=NAME,TYPE --noheadings 2>/dev/null | awk '$2=="file"{print $1; exit}')
        if [ -n "$other_swap" ]; then
            warn "未找到本工具创建的默认突发内存，但检测到系统里已有其他突发内存文件：${other_swap}"
            ask del_other "是否关闭并删除${other_swap}？输入y确认，直接回车取消: "
            [[ ! "$del_other" =~ ^[Yy]$ ]] && { info "已取消操作。"; return 0; }
            target="$other_swap"
        else
            warn "当前没有可删除的突发内存文件。"
            return 0
        fi
    else
        ask confirm "确认关闭并删除突发内存文件(${target})以释放硬盘空间吗？输入y确认，直接回车取消: "
        [[ ! "$confirm" =~ ^[Yy]$ ]] && { info "已取消操作。"; return 0; }
    fi

    info "正在安全释放并关闭突发内存，请稍候..."
    if swapon --show=NAME --noheadings 2>/dev/null | grep -qx "$target"; then
        if ! swapoff "$target" 2>/dev/null; then
            err "关闭突发内存失败！可能是当前剩余物理内存不足以承接突发内存中的数据，请先释放部分内存后再试。"
            return 1
        fi
    fi
    rm -f "$target"
    sed -i "\|^${target}[[:space:]]|d" /etc/fstab
    [ "$target" = "$SWAP_FILE" ] && rm -f /etc/sysctl.d/99-kos-swap.conf
    ok "突发内存已彻底关闭并清理，占用的硬盘空间已释放！"
    show_swap_status
}

show_swap_status
info "请选择要执行的操作："
info "  1. 新增或调整突发内存大小"
info "  2. 关闭并删除突发内存（释放硬盘空间）"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-2]: "
case "$act" in
    1) add_swap ;;
    2) del_swap ;;
    *) exit 0 ;;
esac
