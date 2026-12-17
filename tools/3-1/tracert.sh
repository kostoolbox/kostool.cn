#!/bin/bash
# 更新日志 [2026-12-17 13:00:26 北京时间]: 增加ip-api.com限频重试与明确提示、检测traceroute是否支持-T兼容Alpine、输出总耗时移除死代码
ip_info="$(curl -s --connect-timeout 3 -m 6 "http://ip-api.com/json/?fields=countryCode,regionName" 2>/dev/null)"
if echo "$ip_info" | grep -q '"countryCode":"CN"'; then
	if ! echo "$ip_info" | grep -qiE 'Hong Kong|Macao|Taiwan|HK'; then
		echo
		echo -e "\033[1;32m[Kostool.cn Info]\033[0m 当前是中国大陆服务器，国内直连无需检测回国线路！"
		echo
		exit 0
	fi
fi

# 仅在未安装 traceroute 时静默安装
if ! command -v traceroute >/dev/null 2>&1; then
	echo -e "\n\033[1;32m[Kostool.cn Info]\033[0m 首次运行，正在自动安装路由检测组件，请稍候..."
	SUDO=""
	[ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1 && SUDO="sudo"
	if command -v apt-get >/dev/null 2>&1; then
		$SUDO apt-get update -qq >/dev/null 2>&1
		$SUDO DEBIAN_FRONTEND=noninteractive apt-get install -y -qq traceroute >/dev/null 2>&1
	elif command -v dnf >/dev/null 2>&1; then
		$SUDO dnf install -y -q traceroute >/dev/null 2>&1
	elif command -v yum >/dev/null 2>&1; then
		$SUDO yum install -y -q traceroute >/dev/null 2>&1
	elif command -v apk >/dev/null 2>&1; then
		$SUDO apk add --no-cache -q traceroute >/dev/null 2>&1
	fi
fi

# 核心：定位“境外末跳 -> 进入中国大陆前3跳”跨境交接段，直接输出简洁回程线路
detect_border_route() {
	local body_file="$1"
	local target_ip="$2"
	local hop_ips json_arr batch_resp

	hop_ips=$(grep -oE '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' "$body_file" \
		| grep -vE '^(10\.|127\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.)' \
		| awk -v tgt="$target_ip" '$0 != tgt && !seen[$0]++')

	if [ -z "$hop_ips" ]; then
		echo -e "\033[1;30m检测超时\033[0m"
		return
	fi

	json_arr="[$(echo "$hop_ips" | awk '{printf "%s\"%s\"", (NR>1?",":""), $0}')]"
	batch_resp=$(curl -s --connect-timeout 3 -m 6 -X POST \
		"http://ip-api.com/batch?fields=query,countryCode,as" \
		-H "Content-Type: application/json" \
		-d "$json_arr" 2>/dev/null)
	if [ -z "$batch_resp" ] || ! echo "$batch_resp" | grep -q '"query"'; then
		sleep 2
		batch_resp=$(curl -s --connect-timeout 3 -m 6 -X POST \
			"http://ip-api.com/batch?fields=query,countryCode,as" \
			-H "Content-Type: application/json" \
			-d "$json_arr" 2>/dev/null)
	fi
	if [ -z "$batch_resp" ] || ! echo "$batch_resp" | grep -q '"query"'; then
		echo -e "\033[1;30m接口限频或超时\033[0m"
		return
	fi

	local parsed
	parsed=$(echo "$batch_resp" | sed 's/},{/}\n{/g' | awk '
	{
		ip=""; cc=""; asn="";
		if (match($0, /"query":"[^"]+"/))       { ip=substr($0, RSTART+9, RLENGTH-10); }
		if (match($0, /"countryCode":"[^"]+"/)) { cc=substr($0, RSTART+15, RLENGTH-16); }
		if (match($0, /"as":"AS[0-9]+/))        { asn=substr($0, RSTART+6, RLENGTH-6); }
		if (ip != "") print ip "|" cc "|" asn;
	}')

	local last_overseas_ip="" last_overseas_asn=""
	local border_ips="" border_asns=""
	local entered_cn=0 cn_count=0
	local ip cc asn

	while IFS='|' read -r ip cc asn; do
		[ -z "$ip" ] && continue
		if [ "$cc" != "CN" ]; then
			if [ "$entered_cn" -eq 0 ]; then
				last_overseas_ip="$ip"
				last_overseas_asn="$asn"
			fi
		else
			entered_cn=1
			cn_count=$((cn_count + 1))
			if [ "$cn_count" -le 3 ]; then
				border_ips="${border_ips} ${ip}"
				border_asns="${border_asns} ${asn}"
			fi
		fi
	done <<< "$parsed"

	local cross_ips="${last_overseas_ip} ${border_ips}"
	local cross_asns="${last_overseas_asn} ${border_asns}"

	# 1. 电信 CN2 GIA [顶级线路] / CN2 GT
	if echo "$cross_asns" | grep -qw "AS4809" || echo "$cross_ips" | grep -qE "(^| )59\.43\."; then
		if echo "$cross_asns" | grep -qw "AS4134" || echo "$cross_ips" | grep -qE "(^| )202\.97\."; then
			echo -e "\033[1;32m电信CN2 GT (AS4809)\033[0m"
		else
			echo -e "\033[1;31m电信CN2 GIA (AS4809) [顶级线路]\033[0m"
		fi
		return
	fi

	# 2. 联通 9929 [顶级线路]
	if echo "$cross_asns" | grep -qw "AS9929" || echo "$cross_ips" | grep -qE "(^| )(218\.105|210\.51)\."; then
		echo -e "\033[1;33m联通9929 (AS9929) [顶级线路]\033[0m"
		return
	fi

	# 3. 移动 CMIN2 [顶级线路]
	if echo "$cross_asns" | grep -qw "AS58807" || echo "$cross_ips" | grep -qE "(^| )58\.255\."; then
		echo -e "\033[1;35m移动CMIN2 (AS58807) [顶级线路]\033[0m"
		return
	fi

	# 4. 移动 CMI
	if echo "$cross_asns" | grep -qw "AS58453" || echo "$cross_ips" | grep -qE "(^| )223\.120\."; then
		echo -e "\033[1;35m移动CMI (AS58453)\033[0m"
		return
	fi

	# 5. 联通 169 (含骨干跳禁ICMP时落到省城域网 AS17621/17622/17623/17816/4808)
	if echo "$cross_asns" | grep -qEw "AS4837|AS17621|AS17622|AS17623|AS17816|AS4808" || echo "$cross_ips" | grep -qE "(^| )(219\.158|219\.159)\."; then
		echo -e "\033[1;33m联通169 (AS4837)\033[0m"
		return
	fi

	# 6. 联通 CUG 国际
	if echo "$cross_asns" | grep -qw "AS10099" || echo "$cross_ips" | grep -qE "(^| )203\.160\."; then
		echo -e "\033[1;33m联通CUG (AS10099)\033[0m"
		return
	fi

	# 7. 电信 163 (含骨干跳禁ICMP时落到省城域网 AS4847/4812/4811/4816/17638)
	if echo "$cross_asns" | grep -qEw "AS4134|AS4847|AS4812|AS4811|AS4816|AS17638" || echo "$cross_ips" | grep -qE "(^| )202\.97\."; then
		echo -e "\033[1;34m电信163 (AS4134)\033[0m"
		return
	fi

	# 8. 移动普通骨干 (含省网 AS56040-56048)
	if echo "$cross_asns" | grep -qEw "AS9808|AS56040|AS56041|AS56042|AS56044|AS56046|AS56047|AS56048"; then
		echo -e "\033[1;35m移动普通 (AS9808)\033[0m"
		return
	fi

	# 9. 教育网 / 科技网 / 国际中转
	if echo "$cross_asns" | grep -qw "AS4538"; then
		echo -e "\033[1;36m教育网CERNET (AS4538)\033[0m"
		return
	fi
	if echo "$cross_asns" | grep -qw "AS7497"; then
		echo -e "\033[1;36m科技网CSTNET (AS7497)\033[0m"
		return
	fi

	case "$last_overseas_asn" in
		AS174)  echo -e "\033[1;36mCogent (AS174)\033[0m" ;;
		AS2914) echo -e "\033[1;36mNTT (AS2914)\033[0m" ;;
		AS6939) echo -e "\033[1;36mHE (AS6939)\033[0m" ;;
		AS3356) echo -e "\033[1;36mLumen (AS3356)\033[0m" ;;
		AS1299) echo -e "\033[1;36mTelia (AS1299)\033[0m" ;;
		AS3491) echo -e "\033[1;36mPCCW (AS3491)\033[0m" ;;
		AS3257) echo -e "\033[1;36mGTT (AS3257)\033[0m" ;;
		*)      echo -e "\033[1;30m${last_overseas_asn:-未知}\033[0m" ;;
	esac
}

echo -e "\n\033[1;32m[Kostool.cn Info]\033[0m 本工具会自动检测这台服务器回到北京、上海、广州（电信/联通/移动）走的是什么线路，优质线路会自动标出[顶级线路]。\n"
printf "\033[1;32m[Kostool.cn Info]\033[0m 按回车键开始测试..."
read -r sdad
clear
iplise=(219.141.136.10 202.106.196.115 211.136.28.231 202.96.199.132 211.95.72.1 211.136.112.50 61.144.56.100 211.95.193.97 120.196.122.69)
iplocal=(北京电信 北京联通 北京移动 上海电信 上海联通 上海移动 广州电信 广州联通 广州移动)

echo -e "\033[1;32m[Info] KOS工具箱 · 三网回程跨境路由检测\033[0m"
echo -e "\033[1;32m[Info] https://kostool.cn\033[0m"
echo -e "\033[1;32m[Info] 开始测试，请稍后...\033[0m"
echo -e "──────────────────────────────────────────────────────────\n"

start_seconds=$(date +%s)
TMP_LOG="$(mktemp /tmp/traceroute_testlog.XXXXXX)"
trap 'rm -f "$TMP_LOG" "${TMP_LOG}.body" 2>/dev/null' EXIT

TR_OPT="-n -m 22 -w 1 -q 1"
[ "$(id -u)" -eq 0 ] && TR_OPT="-I -n -m 22 -w 1 -q 1"

for i in {0..8}; do
	traceroute $TR_OPT "${iplise[i]}" > "$TMP_LOG" 2>/dev/null
	tail -n +2 "$TMP_LOG" > "${TMP_LOG}.body" 2>/dev/null
	result="$(detect_border_route "${TMP_LOG}.body" "${iplise[i]}")"
	if [ "$(id -u)" -eq 0 ] && ! echo "$result" | grep -qE "电信|联通|移动|教育网|科技网|接口限频"; then
		if traceroute --help 2>&1 | grep -q -- "-T"; then
			traceroute -T -p 80 -n -m 22 -w 1 -q 1 "${iplise[i]}" > "$TMP_LOG" 2>/dev/null
			tail -n +2 "$TMP_LOG" > "${TMP_LOG}.body" 2>/dev/null
			result="$(detect_border_route "${TMP_LOG}.body" "${iplise[i]}")"
		fi
	fi
	printf "%s  %-17s 回程线路：%b\n\n" "${iplocal[i]}" "[${iplise[i]}]" "$result"
done

end_seconds=$(date +%s)
times=$((end_seconds-start_seconds))
echo -e "──────────────────────────────────────────────────────────"
echo -e "\033[1;32m[Info] 本次三网回程检测完成，总耗时：${times}秒\033[0m"
echo -e "\033[1;32m[Info] 测试完成，用时 ${times} 秒。结果仅供参考\033[0m\n"