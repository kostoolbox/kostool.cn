#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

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
curl -fsSL https://get.docker.com | bash
