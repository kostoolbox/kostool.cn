#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

if [ -n "${KOS_CLOUD_BASE:-}" ] || [ ! -f "$MOD_DIR/tracert.sh" ]; then
    tmp_t="$MOD_DIR/tracert.sh.tmp"
    if fetch_cloud_file "tools/3-1/tracert.sh" "$tmp_t" && [ -s "$tmp_t" ]; then
        mv -f "$tmp_t" "$MOD_DIR/tracert.sh"
        chmod 755 "$MOD_DIR/tracert.sh" 2>/dev/null || true
    else
        rm -f "$tmp_t" 2>/dev/null || true
    fi
fi

if [ ! -f "$MOD_DIR/tracert.sh" ]; then
    err "未找到三网回程测试脚本，请检查文件是否完整。"
    exit 1
fi
bash "$MOD_DIR/tracert.sh" "$@"
