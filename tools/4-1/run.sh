#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 补全require_root校验、下载安装脚本至/tmp并自动清理、改用command -v检测curl/wget且校验下载非空后再执行
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

title "aaPanel国际版建站面板"
tip "宝塔面板的海外国际版，不用绑定国内手机号，网页点点鼠标就能建站、装数据库和申请免费SSL证书，非常适合海外VPS新手。"
info "脚本来源：aaPanel官方脚本 (aapanel.com)"
line
ask go "确认立即安装吗？(直接回车开始，输入n取消): "
if [[ "$go" =~ ^[Nn]$ ]]; then
    info "已取消操作。"
    exit 0
fi
info "正在启动，请稍候..."
URL="https://www.aapanel.com/script/install_panel_en.sh"
TMP_SH="/tmp/install_panel_en_$$.sh"
trap 'rm -f "$TMP_SH"' EXIT
if command -v curl >/dev/null 2>&1; then
    curl -fksSL "$URL" -o "$TMP_SH"
elif command -v wget >/dev/null 2>&1; then
    wget --no-check-certificate -qO "$TMP_SH" "$URL"
else
    err "未检测到 curl 或 wget，无法下载安装脚本！"
    exit 1
fi
[ -s "$TMP_SH" ] || { err "下载aaPanel安装脚本失败，请检查网络！"; exit 1; }
bash "$TMP_SH"
