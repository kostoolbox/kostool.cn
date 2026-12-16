#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "Bench.sh轻量硬件与网速测试"
tip "经典的轻量级测速脚本，快速查看服务器硬件配置、硬盘读写速度和全球多个节点的下载网速。"
info "脚本来源：Bench.sh官方脚本 (bench.sh)"
line
ask go "确认立即开始测试吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
curl -Lso- bench.sh | bash
