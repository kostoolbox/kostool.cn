#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 无curl环境自动降级使用wget运行测速脚本，均缺失时明确报错提示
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
if command -v curl >/dev/null 2>&1; then
    bash <(curl -fsSL https://IP.Check.Place) -4 -y
elif command -v wget >/dev/null 2>&1; then
    bash <(wget -qO- https://IP.Check.Place) -4 -y
else
    err "未检测到 curl 或 wget，无法运行该脚本！"
    exit 1
fi
