#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 清理sshd_config.d其他文件冲突Port、修复sshd -t失败时未回滚ssh.socket.d/override.conf的问题并补充备份还原提示
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

SSHD_CFG="/etc/ssh/sshd_config"
cur_port=$(get_ssh_port)
client_ip=$(get_current_ssh_client_ip)

title "自定义修改SSH远程登录端口"
tip "默认SSH端口22最容易被全网黑客机器人扫描猜密码，改成自定义端口能大幅提升服务器安全性。"
line
info "当前操作系统：${OS_NAME}"
info "当前SSH端口：${C_YELLOW}${cur_port}${C_RESET} | 本机防火墙：$(fw_name_cn) | 你当前的登录IP：${client_ip:-未知}"
line

ask new_port "请输入新的SSH端口号(建议1024-65535之间，避开80/443/3306，直接回车取消): "
[ -z "$new_port" ] && exit 0

if ! [[ "$new_port" =~ ^[0-9]+$ ]] || [ "$new_port" -lt 1024 ] || [ "$new_port" -gt 65535 ]; then
    err "端口号必须是1024到65535之间的纯数字！"
    exit 1
fi

if [ "$new_port" = "$cur_port" ]; then
    warn "新端口和当前端口(${cur_port})一样，无需修改。"
    exit 0
fi

if command -v ss >/dev/null 2>&1 && ss -tln 2>/dev/null | grep -qE ":${new_port}[[:space:]]"; then
    err "端口${new_port}已经被服务器上的其他程序占用了，请换一个数字！"
    exit 1
fi

bak_file="${SSHD_CFG}.bak.$(date +%Y%m%d%H%M%S)"
cp "$SSHD_CFG" "$bak_file"
ok "已自动备份原来的SSH配置文件，防止出错。"

if [ -d /etc/ssh/sshd_config.d ]; then
    for cf in /etc/ssh/sshd_config.d/*.conf; do
        [ -f "$cf" ] || continue
        [ "$cf" = "/etc/ssh/sshd_config.d/99-kos-ssh-port.conf" ] && continue
        if grep -qE '^[[:space:]]*Port[[:space:]]+[0-9]+' "$cf" 2>/dev/null; then
            sed -i -E 's/^([[:space:]]*Port[[:space:]]+[0-9]+)/#KOS_BAK# \1/' "$cf"
        fi
    done
    echo "Port ${new_port}" > /etc/ssh/sshd_config.d/99-kos-ssh-port.conf
fi
sed -i -E '/^[[:space:]]*#?[[:space:]]*Port[[:space:]]+[0-9]+/d' "$SSHD_CFG"
echo "Port ${new_port}" >> "$SSHD_CFG"

socket_overridden=0
if [ "$INIT_SYS" = "systemd" ] && systemctl is-active --quiet ssh.socket 2>/dev/null; then
    info "检测到新版系统端口托管模式，正在同步更新监听端口..."
    mkdir -p /etc/systemd/system/ssh.socket.d
    cat > /etc/systemd/system/ssh.socket.d/override.conf <<EOF
[Socket]
ListenStream=
ListenStream=${new_port}
EOF
    socket_overridden=1
    systemctl daemon-reload
fi

if ! sshd -t 2>/dev/null; then
    err "新配置检测未通过，已自动还原为旧配置，不会影响你当前连接！"
    cp "$bak_file" "$SSHD_CFG"
    rm -f /etc/ssh/sshd_config.d/99-kos-ssh-port.conf
    if [ -d /etc/ssh/sshd_config.d ]; then
        for cf in /etc/ssh/sshd_config.d/*.conf; do
            [ -f "$cf" ] && sed -i 's/^#KOS_BAK# //' "$cf" 2>/dev/null || true
        done
    fi
    if [ "$socket_overridden" -eq 1 ]; then
        rm -f /etc/systemd/system/ssh.socket.d/override.conf
        systemctl daemon-reload >/dev/null 2>&1 || true
    fi
    exit 1
fi
ok "新端口配置安全检查通过。"

if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce 2>/dev/null)" != "Disabled" ]; then
    if command -v semanage >/dev/null 2>&1; then
        semanage port -a -t ssh_port_t -p tcp "$new_port" 2>/dev/null || semanage port -m -t ssh_port_t -p tcp "$new_port" 2>/dev/null || true
        ok "已同步放行系统安全策略(SELinux)中的新端口。"
    else
        warn "系统开启了SELinux安全限制且缺少管理工具，如重启SSH失败建议联系客服或先关闭SELinux。"
    fi
fi

fw_open_port "$new_port" tcp
ok "已在$(fw_name_cn)自动放行新端口${new_port}。"

info "正在重启SSH服务使新端口生效..."
if [ "$INIT_SYS" = "systemd" ]; then
    if systemctl is-active --quiet ssh.socket 2>/dev/null; then
        systemctl restart ssh.socket >/dev/null 2>&1
    fi
    systemctl restart ssh >/dev/null 2>&1 || systemctl restart sshd >/dev/null 2>&1
else
    svc_restart ssh >/dev/null 2>&1 || svc_restart sshd >/dev/null 2>&1
fi

sleep 1
if command -v ss >/dev/null 2>&1 && ss -tln 2>/dev/null | grep -qE ":${new_port}[[:space:]]"; then
    line
    ok "SSH端口已成功改为${C_GREEN}${new_port}${C_RESET}并正常启动！"
    warn "安全防失联三步走（请务必照做）："
    info "  1. 先【不要关闭】现在这个连接窗口！"
    info "  2. 如果用的是阿里云/腾讯云等大厂服务器，请先去网页后台【安全组】放行TCP端口${new_port}。"
    info "  3. 重新开一个新的SSH软件窗口，用新端口${new_port}测试登录成功后，再关掉当前窗口。"
    line
else
    err "未检测到新端口${new_port}正常启动，请千万不要关闭当前窗口！如需立刻还原旧配置可执行：cp ${bak_file} ${SSHD_CFG}"
    exit 1
fi
