#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 无curl环境自动降级使用wget运行测速脚本，均缺失时明确报错提示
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
if command -v curl >/dev/null 2>&1; then
    bash <(curl -fsSL https://bench.sh)
elif command -v wget >/dev/null 2>&1; then
    bash <(wget -qO- https://bench.sh)
else
    err "未检测到 curl 或 wget，无法运行该脚本！"
    exit 1
fi
