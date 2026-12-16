#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "IPQuality IPv4纯净度快速检测"
tip "只检测当前服务器的IPv4地址是否干净、欺诈风险高不高以及流媒体解锁情况，比双栈检测更快。"
info "脚本来源：IPQuality官方脚本 (IP.Check.Place)"
line
ask go "确认立即开始检测吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
bash <(curl -Ls https://IP.Check.Place) -4 -y
