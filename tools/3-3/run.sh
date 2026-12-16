#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

def_iface=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
[ -z "$def_iface" ] && def_iface=$(ip -o link show up 2>/dev/null | awk -F': ' '$2!="lo"{print $2; exit}')

title "实时网卡流量与网速监控"
tip "可以实时看到服务器当前的上传和下载网速，适合排查带宽跑满或流量异常偷跑。进入监控画面后按键盘q键即可退出。"
info "当前监测网卡：${def_iface:-自动识别}"
line
info "  1. 查看整体实时上传/下载网速曲线（推荐，简单直观）"
info "  2. 按单个外部IP查看是谁在占用流量（适合排查异常大流量）"
info "  0. 返回上一级"
line
ask act "请输入数字序号[0-2]: "

case "$act" in
    1)
        if ! command -v nload >/dev/null 2>&1; then
            info "首次使用，正在自动安装网速监控组件(nload)，请稍候..."
            if [ "$PKG_MGR" = "dnf" ] || [ "$PKG_MGR" = "yum" ]; then
                pkg_install epel-release || true
            fi
            pkg_install nload || { err "安装网速监控组件失败！"; exit 1; }
        fi
        info "即将进入实时网速画面（按键盘q键可随时退出）..."
        sleep 1
        nload -u M ${def_iface:+"$def_iface"}
        ;;
    2)
        if ! command -v iftop >/dev/null 2>&1; then
            info "首次使用，正在自动安装连接流量监控组件(iftop)，请稍候..."
            if [ "$PKG_MGR" = "dnf" ] || [ "$PKG_MGR" = "yum" ]; then
                pkg_install epel-release || true
            fi
            pkg_install iftop || { err "安装连接流量监控组件失败！"; exit 1; }
        fi
        info "即将进入单IP流量监控画面（按键盘q键可随时退出）..."
        sleep 1
        iftop -nP ${def_iface:+-i "$def_iface"}
        ;;
    *)
        exit 0
        ;;
esac
