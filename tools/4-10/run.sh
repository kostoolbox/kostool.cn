#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 无curl环境自动降级使用wget运行测速脚本，均缺失时明确报错提示
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "YABS国际硬件性能跑分"
tip "国际通用的VPS性能跑分工具，测试处理器算力、硬盘读写速度和海外节点下载网速（跑完大约需要几分钟）。"
info "脚本来源：YABS官方脚本 (yabs.sh)"
line
ask go "确认立即开始跑分吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
if command -v curl >/dev/null 2>&1; then
    bash <(curl -fsSL https://yabs.sh)
elif command -v wget >/dev/null 2>&1; then
    bash <(wget -qO- https://yabs.sh)
else
    err "未检测到 curl 或 wget，无法运行该脚本！"
    exit 1
fi
