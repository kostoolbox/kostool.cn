#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 搜索改用grep -iqF防正则报错、修复云端模式因本地文件未下载导致无法直接运行模块的问题
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

title "全局功能搜索"
tip "输入想找的功能关键词就能快速定位，比如输入：内存、挂载、端口、测速、宝塔"
line
ask kw "请输入搜索关键词(直接回车返回): "
if [ -z "$kw" ]; then
    warn "未输入关键词，已返回。"
    exit 0
fi

line
matches=()
while IFS='|' read -r mod cat status name keys; do
    [[ -z "$mod" || "$mod" == \#* ]] && continue
    if echo "$mod $cat $name $keys" | grep -iqF "$kw"; then
        matches+=("$mod")
        info "编号 ${C_GREEN}${mod}${C_RESET}  [${cat}] ${name}"
    fi
done < "$TOOLS_DIR/common/modules.conf"
line

if [ ${#matches[@]} -eq 0 ]; then
    warn "没有找到包含「${kw}」的功能，换个更短的词试试看。"
    exit 0
fi

ask pick "输入上面的功能编号即可直接运行(例如1-2，直接回车返回): "
if [ -n "$pick" ] && { grep -q "^${pick}|" "$TOOLS_DIR/common/modules.conf" 2>/dev/null || [ -f "$TOOLS_DIR/$pick/run.sh" ]; }; then
    run_tool "$pick"
elif [ -n "$pick" ]; then
    err "没有编号为「${pick}」的功能，请核对后再试。"
fi
