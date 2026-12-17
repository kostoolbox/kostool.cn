#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 无curl环境自动降级使用wget运行测速脚本，均缺失时明确报错提示
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "TQ(TcpQuality)国内三网线路测速"
tip "专门测试这台服务器连接国内电信、联通、移动的实际网络速度和稳定性，适合判断用来建站或代理快不快。"
info "脚本来源：TcpQuality开源脚本 (GitHub)"
line
ask go "确认立即开始测速吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
if command -v curl >/dev/null 2>&1; then
    bash <(curl -fsSL https://raw.githubusercontent.com/ibsgss/TcpQuality/main/runTcpQuality.sh)
elif command -v wget >/dev/null 2>&1; then
    bash <(wget -qO- https://raw.githubusercontent.com/ibsgss/TcpQuality/main/runTcpQuality.sh)
else
    err "未检测到 curl 或 wget，无法运行该脚本！"
    exit 1
fi
