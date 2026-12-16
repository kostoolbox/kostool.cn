#!/bin/bash
MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$MOD_DIR/.." && pwd)"
export TOOLS_DIR
source "$TOOLS_DIR/common/os.sh"

require_root

title "一键挂载额外数据盘"
tip "新购买或扩容的数据盘在Linux里不会自动显示，挂载到指定文件夹(如/data)后才能存放文件，且重启后自动生效。"
line

info "当前已在使用中的硬盘："
has_mounted=0
while read -r m_name m_type m_size m_fs m_mp; do
    [ "$m_type" != "disk" ] && [ "$m_type" != "part" ] && continue
    [ -z "$m_mp" ] && continue
    [ "$m_mp" = "[SWAP]" ] && continue
    has_mounted=1
    info "  磁盘 /dev/${m_name} | 容量：${m_size} | 格式：${m_fs:-未知} | 使用目录：${m_mp}"
done < <(lsblk -nr -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINT 2>/dev/null)
[ "$has_mounted" -eq 0 ] && info "  暂无已挂载分区信息。"
line

root_src=$(findmnt -n -o SOURCE / 2>/dev/null || echo "")
root_disk=""
if [ -n "$root_src" ]; then
    root_disk=$(lsblk -no PKNAME "$root_src" 2>/dev/null | head -n 1)
fi

candidates=()
while read -r name type size fstype mp; do
    [ "$type" != "disk" ] && [ "$type" != "part" ] && continue
    [ -n "$mp" ] && continue
    [ "$fstype" = "swap" ] && continue
    if [ "$type" = "disk" ] && [ "$name" = "$root_disk" ]; then
        continue
    fi
    if [ "$type" = "disk" ]; then
        child_cnt=$(lsblk -nr "/dev/$name" | wc -l)
        [ "$child_cnt" -gt 1 ] && continue
    fi
    candidates+=("/dev/$name|$size|${fstype:-未格式化}")
done < <(lsblk -nr -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINT 2>/dev/null)

if [ ${#candidates[@]} -eq 0 ]; then
    warn "当前没有检测到未挂载的空闲数据盘。如果你刚在云厂商后台买了新盘，请先确认已挂载到这台机器。"
    exit 0
fi

info "检测到以下尚未使用的空闲数据盘："
i=1
for item in "${candidates[@]}"; do
    IFS='|' read -r dev sz fs <<< "$item"
    if [ "$fs" = "未格式化" ]; then
        info "  ${i}. 磁盘 ${dev} | 容量：${sz} | 状态：全新未格式化"
    else
        info "  ${i}. 磁盘 ${dev} | 容量：${sz} | 状态：已有格式(${fs})"
    fi
    i=$((i + 1))
done
info "  0. 退出不操作"
line

ask pick "请选择要挂载的磁盘序号[0-$((i-1))]: "
if [ -z "$pick" ] || [ "$pick" = "0" ]; then
    exit 0
fi
if ! [[ "$pick" =~ ^[0-9]+$ ]] || [ "$pick" -lt 1 ] || [ "$pick" -ge "$i" ]; then
    err "输入的序号无效，请重新运行并选择列表中的数字。"
    exit 1
fi

IFS='|' read -r target_dev target_sz target_fs <<< "${candidates[$((pick-1))]}"
info "你已选择磁盘：${target_dev}（总容量${target_sz}，当前状态：${target_fs}）"

need_format="n"
if [ "$target_fs" = "未格式化" ]; then
    warn "这块盘是全新硬盘，必须先初始化格式化才能存放文件（会清空这块新盘里的所有内容）。"
    ask fmt_ack "确认格式化为通用Linux格式(ext4)吗？请输入大写YES确认，其他任意键取消: "
    if [ "$fmt_ack" != "YES" ]; then
        info "已取消操作，未对硬盘做任何改动。"
        exit 0
    fi
    need_format="y"
else
    ask keep_data "这块盘里已经有数据格式(${target_fs})，是否保留里面的旧数据直接挂载？(直接回车保留/输入n重新格式化): "
    if [[ "$keep_data" =~ ^[Nn]$ ]]; then
        warn "注意：重新格式化会彻底清空这块盘里原来的所有文件，无法恢复！"
        ask fmt_ack "确认清空并重新格式化吗？请输入大写YES确认，其他任意键取消: "
        if [ "$fmt_ack" != "YES" ]; then
            info "已取消操作。"
            exit 0
        fi
        need_format="y"
    fi
fi

tip "挂载目录就是以后你在服务器里访问这块硬盘的文件夹路径，新手直接回车用默认/data即可。"
ask mount_dir "请输入挂载文件夹路径(直接回车默认/data): "
mount_dir="${mount_dir:-/data}"
if [[ "$mount_dir" != /* ]]; then
    err "文件夹路径必须以斜杠/开头，例如/data或/www！"
    exit 1
fi

if mountpoint -q "$mount_dir" 2>/dev/null; then
    err "文件夹${mount_dir}已经挂载了其他硬盘，请换一个新的文件夹名称！"
    exit 1
fi

if [ -d "$mount_dir" ] && [ -n "$(ls -A "$mount_dir" 2>/dev/null)" ]; then
    warn "提醒：文件夹${mount_dir}里面已经有文件！强行挂载会让里面的旧文件暂时被隐藏（卸载后才恢复），强烈建议换一个空文件夹。"
    ask dir_ack "确定还要挂载到${mount_dir}吗？请输入大写YES确认，其他任意键取消: "
    if [ "$dir_ack" != "YES" ]; then
        info "已取消操作。"
        exit 0
    fi
fi

if [ "$need_format" = "y" ]; then
    info "正在格式化磁盘${target_dev}，请稍候..."
    mkfs.ext4 -F "$target_dev" >/dev/null 2>&1 || { err "磁盘格式化失败！"; exit 1; }
    target_fs="ext4"
    ok "磁盘格式化完成。"
fi

mkdir -p "$mount_dir"
mount "$target_dev" "$mount_dir" 2>/dev/null || { err "挂载失败，请检查磁盘状态。"; exit 1; }

dev_uuid=$(blkid -s UUID -o value "$target_dev" 2>/dev/null)
if [ -z "$dev_uuid" ]; then
    err "未能读取到磁盘唯一编号，已临时挂载，但重启后不会自动生效。"
    exit 1
fi

cp /etc/fstab "/etc/fstab.bak.$(date +%Y%m%d%H%M%S)"
sed -i "\|UUID=${dev_uuid}[[:space:]]|d" /etc/fstab
sed -i "\|[[:space:]]${mount_dir}[[:space:]]|d" /etc/fstab
echo "UUID=${dev_uuid} ${mount_dir} ${target_fs} defaults,nofail 0 2" >> /etc/fstab

if mount -a 2>/dev/null; then
    read -r d_tot d_used d_avail d_pct <<< "$(df -h "$mount_dir" 2>/dev/null | awk 'NR==2{print $2, $3, $4, $5}')"
    line
    ok "数据盘挂载成功，并已设置开机自动挂载（带防卡死保护）！"
    info "挂载文件夹：${mount_dir}"
    info "硬盘空间　：总容量${d_tot:-未知} | 已使用${d_used:-0} | 剩余可用${d_avail:-未知}（已占${d_pct:-0%}）"
    line
else
    err "开机自动挂载配置校验异常，请检查/etc/fstab备份文件！"
    exit 1
fi
