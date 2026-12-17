#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 补全require_root校验、无curl环境自动降级使用wget执行官方安装脚本
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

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
if command -v curl >/dev/null 2>&1; then
    bash -c "$(curl -fsSL https://resource.1panel.pro/v2/quick_start.sh)"
elif command -v wget >/dev/null 2>&1; then
    bash -c "$(wget -qO- https://resource.1panel.pro/v2/quick_start.sh)"
else
    err "未检测到 curl 或 wget，无法下载安装脚本！"
    exit 1
fi
