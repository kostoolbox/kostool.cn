#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "1Panel现代运维面板"
tip "新一代全中文开源建站面板，界面清爽现代，内置应用商店可一键安装WordPress、博客和各类Docker程序。"
info "脚本来源：1Panel官方脚本 (1panel.pro)"
line
ask go "确认立即安装吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
bash -c "$(curl -sSL https://resource.1panel.pro/v2/quick_start.sh)"
