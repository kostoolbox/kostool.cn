#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 补全require_root校验、下载安装脚本至/tmp并自动清理、改用command -v检测curl/wget且校验下载非空后再执行
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

title "宝塔面板Linux稳定版"
tip "国内最常用的全中文可视化建站面板，装完后直接在浏览器里管理网站、文件、数据库和防火墙，新手上手最快。"
info "脚本来源：宝塔官方脚本 (bt.cn)"
line
ask go "确认立即安装吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
URL="https://download.bt.cn/install/installStable_12.sh"
TMP_SH="/tmp/installStable_12_$$.sh"
trap 'rm -f "$TMP_SH"' EXIT
if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$URL" -o "$TMP_SH"
elif command -v wget >/dev/null 2>&1; then
    wget -qO "$TMP_SH" "$URL"
else
    err "未检测到 curl 或 wget，无法下载安装脚本！"
    exit 1
fi
[ -s "$TMP_SH" ] || { err "下载宝塔安装脚本失败，请检查网络！"; exit 1; }
bash "$TMP_SH" 3Tmtilpm
