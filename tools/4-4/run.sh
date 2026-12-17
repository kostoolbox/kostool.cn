#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 补全require_root校验、无curl环境自动降级使用wget执行官方安装脚本
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

title "Docker容器环境一键安装"
tip "一键安装官方最新版Docker环境，装完后可以像装手机App一样一条命令部署各种开源软件和网站程序。"
info "脚本来源：Docker官方脚本 (get.docker.com)"
line
ask go "确认立即安装吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
if command -v curl >/dev/null 2>&1; then
    curl -fsSL https://get.docker.com | bash
elif command -v wget >/dev/null 2>&1; then
    wget -qO- https://get.docker.com | bash
else
    err "未检测到 curl 或 wget，无法下载安装脚本！"
    exit 1
fi
