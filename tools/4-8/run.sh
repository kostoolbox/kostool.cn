#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 无curl环境自动降级使用wget运行测速脚本，均缺失时明确报错提示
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
if command -v curl >/dev/null 2>&1; then
    bash <(curl -fsSL https://IP.Check.Place) -y
elif command -v wget >/dev/null 2>&1; then
    bash <(wget -qO- https://IP.Check.Place) -y
else
    err "未检测到 curl 或 wget，无法运行该脚本！"
    exit 1
fi
