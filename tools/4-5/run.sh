#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "NQ(NodeQuality)服务器综合体检"
tip "一站式给新买的VPS做全套体检：包含CPU和硬盘速度、IP干不干净、能不能看奈飞/ChatGPT、以及国内三网回程线路。"
info "脚本来源：NodeQuality官方脚本 (run.NodeQuality.com)"
line
ask go "确认立即开始体检吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
bash <(curl -sL https://run.NodeQuality.com)
