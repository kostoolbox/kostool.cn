#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

title "一键同步服务器为北京时间"
tip "海外服务器默认多为国外时间，改成北京时间并开启自动联网对时后，网站日志和定时任务才会准时。"
info "修改前系统时间：$(date '+%Y-%m-%d %H:%M:%S')"
line

if [ ! -f /usr/share/zoneinfo/Asia/Shanghai ]; then
    info "正在安装系统时区数据包，请稍候..."
    pkg_install tzdata || { err "时区数据包安装失败，请检查服务器网络。"; exit 1; }
fi

if command -v timedatectl >/dev/null 2>&1 && [ "$INIT_SYS" = "systemd" ]; then
    timedatectl set-timezone Asia/Shanghai >/dev/null 2>&1
else
    ln -snf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
    echo "Asia/Shanghai" > /etc/timezone 2>/dev/null || true
fi
ok "服务器时区已切换为北京时间。"

info "正在联网校准精确时间，请稍候..."
if command -v timedatectl >/dev/null 2>&1 && [ "$INIT_SYS" = "systemd" ]; then
    timedatectl set-ntp true >/dev/null 2>&1 || true
fi

if command -v chronyc >/dev/null 2>&1; then
    chronyc -a makestep >/dev/null 2>&1 || true
    ok "已通过网络自动校准时间。"
elif command -v ntpdate >/dev/null 2>&1; then
    ntpdate -u ntp.aliyun.com >/dev/null 2>&1 || ntpdate -u pool.ntp.org >/dev/null 2>&1 || true
    ok "已通过网络自动校准时间。"
else
    if [ "$INIT_SYS" = "systemd" ] && systemctl list-unit-files 2>/dev/null | grep -q "systemd-timesyncd"; then
        systemctl enable --now systemd-timesyncd >/dev/null 2>&1 || true
        ok "已开启系统自带自动对时服务。"
    else
        info "正在安装自动对时服务以保持长期精准..."
        if pkg_install chrony; then
            svc_enable chronyd 2>/dev/null || svc_enable chrony 2>/dev/null || true
            svc_restart chronyd 2>/dev/null || svc_restart chrony 2>/dev/null || true
            chronyc -a makestep >/dev/null 2>&1 || true
            ok "自动对时服务已安装并完成校准。"
        else
            warn "未能自动安装对时服务，但时区已经成功切换为北京时间。"
        fi
    fi
fi

if command -v hwclock >/dev/null 2>&1; then
    hwclock -w >/dev/null 2>&1 || true
fi

line
ok "全部完成！当前服务器时间：$(date '+%Y-%m-%d %H:%M:%S')（北京时间）"
