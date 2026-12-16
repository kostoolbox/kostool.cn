#!/bin/sh
# KOS工具箱 轻量云端引导脚本（兼容 sh / bash / curl / wget）
# 首次运行自动安装纯快捷命令 /usr/local/bin/kostool.cn，以后输入 kostool.cn 直接启动

KOS_CLOUD_BASE="${KOS_CLOUD_BASE:-https://kostool.cn}"
INSTALL_BIN="/usr/local/bin/kostool.cn"

# 选择可写缓存目录
if [ -w /opt ] || [ "$(id -u)" = "0" ]; then
    WORK_DIR="/opt/kos-v2"
else
    WORK_DIR="${HOME:-/tmp}/.kos-v2"
fi

dl_file() {
    _url="$1"
    _out="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 5 --max-time 15 -A "KOS-CLI/2.0" "$_url" -o "$_out"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -T 15 -t 1 --no-check-certificate -U "KOS-CLI/2.0" "$_url" -O "$_out"
    else
        echo "[错误] 请先安装 curl 或 wget！" >&2
        return 1
    fi
}

# 安装轻量快捷命令 kostool.cn（不走管道，避免占用键盘标准输入）
install_shortcut() {
    if [ -x "$INSTALL_BIN" ] && grep -q "KOS_V2_SHORTCUT_V2" "$INSTALL_BIN" 2>/dev/null; then
        return 0
    fi
    _tmp="/tmp/kos_shortcut.$$"
    cat > "$_tmp" << EOF
#!/bin/sh
# KOS_V2_SHORTCUT_V2
_boot="/tmp/kos_boot.\$\$.sh"
if command -v curl >/dev/null 2>&1; then
    curl -fsSL -A "KOS-CLI/2.0" "${KOS_CLOUD_BASE}" -o "\$_boot" || { rm -f "\$_boot"; exit 1; }
elif command -v wget >/dev/null 2>&1; then
    wget -q --no-check-certificate -U "KOS-CLI/2.0" "${KOS_CLOUD_BASE}" -O "\$_boot" || { rm -f "\$_boot"; exit 1; }
else
    echo "请先安装 curl 或 wget"
    exit 1
fi
sh "\$_boot" "\$@"
_rc=\$?
rm -f "\$_boot"
exit \$_rc
EOF
    chmod 755 "$_tmp" 2>/dev/null
    if [ -w /usr/local/bin ]; then
        mv -f "$_tmp" "$INSTALL_BIN" 2>/dev/null
    elif command -v sudo >/dev/null 2>&1; then
        sudo mv -f "$_tmp" "$INSTALL_BIN" 2>/dev/null && sudo chmod 755 "$INSTALL_BIN" 2>/dev/null
    else
        rm -f "$_tmp" 2>/dev/null
    fi
}

if ! command -v bash >/dev/null 2>&1; then
    echo "[错误] 未检测到 bash，请先安装 bash 后运行。" >&2
    exit 1
fi

install_shortcut

mkdir -p "$WORK_DIR/tools/common" || exit 1
dl_file "${KOS_CLOUD_BASE}/kos.sh" "$WORK_DIR/kos.sh" || { echo "[错误] 拉取主脚本失败: ${KOS_CLOUD_BASE}/kos.sh" >&2; exit 1; }
dl_file "${KOS_CLOUD_BASE}/tools/common/os.sh" "$WORK_DIR/tools/common/os.sh" || { echo "[错误] 拉取公共库失败" >&2; exit 1; }
dl_file "${KOS_CLOUD_BASE}/tools/common/modules.conf" "$WORK_DIR/tools/common/modules.conf" || true
chmod 755 "$WORK_DIR/kos.sh" "$WORK_DIR/tools/common/os.sh" 2>/dev/null || true

export KOS_CLOUD_BASE
if [ -r /dev/tty ]; then
    exec bash "$WORK_DIR/kos.sh" "$@" </dev/tty
else
    exec bash "$WORK_DIR/kos.sh" "$@"
fi