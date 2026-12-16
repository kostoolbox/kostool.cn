#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "IPQuality双栈IP纯净度检测"
tip "同时检测服务器的IPv4和IPv6地址：查看IP是不是原生IP、有没有被拉黑风控、能不能解锁奈飞/TikTok/ChatGPT等服务。"
info "脚本来源：IPQuality官方脚本 (IP.Check.Place)"
line
ask go "确认立即开始检测吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
bash <(curl -Ls https://IP.Check.Place) -y
