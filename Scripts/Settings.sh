#!/bin/bash
. $(dirname "$(realpath "$0")")/function.sh
#移除luci-app-attendedsysupgrade
sed -i "/attendedsysupgrade/d" $(find ./feeds/luci/collections/ -type f -name "Makefile")
#强制使用 OpenWrt 默认 Bootstrap 主题（不依赖工作流传入值）
WRT_THEME="bootstrap"
#修改默认主题
sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" $(find ./feeds/luci/collections/ -type f -name "Makefile")
#修改immortalwrt.lan关联IP
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $(find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js")
#添加编译日期标识
sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ DaeWRT-$WRT_DATE')/g" $(find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js")

WIFI_SH=$(find ./target/linux/{mediatek/filogic,qualcommax}/base-files/etc/uci-defaults/ -type f -name "*set-wireless.sh" 2>/dev/null)
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
if [ -f "$WIFI_SH" ]; then
	#修改WIFI名称
	sed -i "s/BASE_SSID='.*'/BASE_SSID='$WRT_SSID'/g" $WIFI_SH
	#修改WIFI密码
	sed -i "s/BASE_WORD='.*'/BASE_WORD='$WRT_WORD'/g" $WIFI_SH
elif [ -f "$WIFI_UC" ]; then
	#修改WIFI名称
	sed -i "s/ssid='.*'/ssid='$WRT_SSID'/g" $WIFI_UC
	#修改WIFI密码
	sed -i "s/key='.*'/key='$WRT_WORD'/g" $WIFI_UC
fi
if [ -f "$ROUTER_TOOL" ]; then
	sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$ROUTER_TOOL"
fi

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

#vlmcsd_patches="./feeds/packages/net/vlmcsd/patches/"
#mkdir -p $vlmcsd_patches && cp -f ../patches/001-fix_compile_with_ccache.patch $vlmcsd_patches
#兼容官方 openwrt/openwrt 源码（无 package/emortal 目录，文件存在才执行 sed，避免 bash -e 中断）
if [ -f ./package/emortal/default-settings/files/99-default-settings-chinese ]; then
	sed -i 's/mirrors.vsean.net\/openwrt/mirror.nju.edu.cn\/immortalwrt/g' ./package/emortal/default-settings/files/99-default-settings-chinese
fi
if [ -f ./package/network/services/dropbear/files/dropbear.config ]; then
	sed -i "s/DirectInterface/Interface/g" ./package/network/services/dropbear/files/dropbear.config
fi

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config
if [ "$WRT_THEME" != "bootstrap" ]; then
	echo "CONFIG_PACKAGE_luci-app-$WRT_THEME-config=y" >> ./.config
fi

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

#无WIFI配置标志
if [[ "${WRT_CONFIG,,}" == *"wifi"* && "${WRT_CONFIG,,}" == *"no"* ]]; then
	echo "WRT_WIFI=wifi-no" >> $GITHUB_ENV
fi

#高通平台调整
DTS_PATH="./target/linux/qualcommax/dts/"
if [[ "${WRT_TARGET^^}" == *"QUALCOMMAX"* ]]; then
	#无WIFI配置调整Q6大小（仅当源码树确实存在 *-nowifi.dtsi 时执行；官方 openwrt main 无此文件，强制替换会导致 DTS 编译失败）
	if [[ "${WRT_CONFIG,,}" == *"wifi"* && "${WRT_CONFIG,,}" == *"no"* ]]; then
		if ls $DTS_PATH/*-nowifi.dtsi >/dev/null 2>&1; then
			find $DTS_PATH -type f ! -iname '*nowifi*' -exec sed -i 's/ipq\(6018\|8074\).dtsi/ipq\1-nowifi.dtsi/g' {} +
			echo "qualcommax set up nowifi successfully!"
		else
			echo "no *-nowifi.dtsi found in $DTS_PATH, skip nowifi dtsi replacement."
		fi
	fi
fi

#Qualcomm 开源 PPE + 硬卸载 + SONiC Fullcone + 默认 Bootstrap 主题 + AES 硬解 + honk 首启安装 + iStore 编译进固件
if [[ "${WRT_CONFIG}" == *"PPE"* ]]; then
	#0. 主题恢复为 OpenWrt 默认 luci-theme-bootstrap，清理旧第三方主题配置与克隆目录
	sed -i '/CONFIG_PACKAGE_luci-theme-proton2025/d; /CONFIG_PACKAGE_luci-theme-argon=/d; /CONFIG_PACKAGE_luci-app-argon-config/d' ./.config
	rm -rf ./package/luci-theme-proton2025

	#1. 开启 owrt 源码内置的开源 qca_ppe / qca_edma 驱动 + 高通 QCE 硬件 AES 加密引擎
	KCFG_FILE="./target/linux/qualcommax/ipq60xx/config-default"
	if [ -f "$KCFG_FILE" ]; then
		sed -i '/CONFIG_QCOM_EDMA/d; /CONFIG_QCOM_PPE/d; /CONFIG_QCOM_80211AX_PPE/d; /CONFIG_NET_DSA_TAG_QCA/d; /CONFIG_CRYPTO_DEV_QCE/d; /CONFIG_NLS_DEFAULT/d; /CONFIG_FAT_DEFAULT_CODEPAGE/d; /CONFIG_FAT_DEFAULT_IOCHARSET/d' "$KCFG_FILE"
		cat >> "$KCFG_FILE" <<'EOF'
CONFIG_QCOM_EDMA=y
CONFIG_QCOM_80211AX_PPE=y
CONFIG_NET_DSA_TAG_QCA=y
CONFIG_CRYPTO_DEV_QCE=y
CONFIG_CRYPTO_DEV_QCE_ENABLE_ALL=y
# CONFIG_CRYPTO_DEV_QCE_ENABLE_SKCIPHER is not set
# CONFIG_CRYPTO_DEV_QCE_ENABLE_SHA is not set
# CONFIG_CRYPTO_DEV_QCE_ENABLE_AEAD is not set
CONFIG_CRYPTO_DEV_QCE_SW_MAX_LEN=512
CONFIG_NLS_DEFAULT="iso8859-1"
CONFIG_FAT_DEFAULT_CODEPAGE=437
CONFIG_FAT_DEFAULT_IOCHARSET="iso8859-1"
CONFIG_CRYPTO_AES=y
CONFIG_CRYPTO_CBC=y
CONFIG_CRYPTO_CTR=y
CONFIG_CRYPTO_GCM=y
EOF
		echo "Enabled PPE/EDMA and QCE crypto in $KCFG_FILE"
	fi

	#导出本次编译的全部 kmod .apk 为 zip 放到 bin/targets/ 下，由 CI 原 Package Firmware 自动移入 upload/ 上传到 Release
	if [[ "${WRT_CONFIG}" == *"PPE"* ]]; then
	cat > /tmp/export_kmods_zip.py <<'PYEOF_ZIP'
import os, sys, zipfile
out = sys.argv[1]
paths = []
for root, _, files in os.walk("bin"):
    for f in sorted(files):
        if f.startswith("kmod-") and f.endswith(".apk"):
            paths.append(os.path.join(root, f))
seen = set()
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for p in paths:
        b = os.path.basename(p)
        if b in seen:
            continue
        seen.add(b)
        z.write(p, b)
PYEOF_ZIP
	python3 - "$WRT_CONFIG" "$WRT_DATE" <<'PYEOF_HOOK' || true
import sys
cfg, dt = sys.argv[1], sys.argv[2]
p = "Makefile"
s = open(p, encoding="utf-8").read()
s = "\n".join(l for l in s.splitlines() if "#kmods-zip-export" not in l) + "\n"
target = "\t$(_SINGLE)$(SUBMAKE) -r package/index json_overview_image_info checksum"
hook = "\t@-( python3 /tmp/export_kmods_zip.py \"./bin/targets/kmods-%s-%s.zip\" || true ) >/dev/null 2>&1 || true #kmods-zip-export" % (cfg, dt)
if target in s and "#kmods-zip-export" not in s:
    s = s.replace(target, target + "\n" + hook, 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)
    print("kmods zip export hook added to world target")
else:
    print("WARN: world target recipe line not found; zip hook not inserted")
PYEOF_HOOK
	fi

	#2. 首次启动默认开启硬卸载、设置默认主题 Bootstrap 与登录地址 192.168.100.1
	mkdir -p ./files/etc/uci-defaults
	cat > ./files/etc/uci-defaults/99-ppe-flowtable-offload <<'EOF'
#!/bin/sh
uci -q set firewall.@defaults[0].flow_offloading='1'
uci -q set firewall.@defaults[0].flow_offloading_hw='1'
uci -q commit firewall

if [ -d /www/luci-static/bootstrap ]; then
	uci -q set luci.main.mediaurlbase='/luci-static/bootstrap'
	uci -q commit luci
fi
uci -q delete network.lan.ipaddr
uci -q add_list network.lan.ipaddr='__WRT_IP__/24'
uci -q commit network
/etc/init.d/firewall restart >/dev/null 2>&1 || true
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-ppe-flowtable-offload
	sed -i "s/__WRT_IP__/$WRT_IP/g" ./files/etc/uci-defaults/99-ppe-flowtable-offload

	# 兜底：防止首启脚本或保留配置刷机后 LAN IP 缺少掩码退化为 /32 导致 DHCP 无子网可分
	cat > ./files/etc/uci-defaults/99-lan-cidr-guard <<'EOF'
#!/bin/sh
ips=$(uci -q get network.lan.ipaddr)
case "$ips" in
	*/*|*" "*) ;;
	"" )
		uci -q add_list network.lan.ipaddr='__WRT_IP__/24'
		uci -q commit network
		;;
	*:* ) ;;
	* )
		uci -q delete network.lan.ipaddr
		uci -q add_list network.lan.ipaddr="${ips}/24"
		uci -q commit network
		;;
esac
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-lan-cidr-guard
	sed -i "s/__WRT_IP__/$WRT_IP/g" ./files/etc/uci-defaults/99-lan-cidr-guard
	echo "PPE flowtable hardware offload and Bootstrap/IP defaults installed."

	#3. DAE Universe：作为独立第三方 @daeuniverse 标签源预置（独立 daeuniverse.list，不混入 distfeeds.list 默认源）
	#签名公钥随固件预置，避免首启下载失败导致 apk update 报签名错误
	mkdir -p ./files/etc/apk/keys
	if ! curl -fsSL --retry 3 https://openwrt.daeuniverse.org/public-key.pem -o ./files/etc/apk/keys/daeuniverse.pem || [ ! -s ./files/etc/apk/keys/daeuniverse.pem ]; then
		echo "ERROR: failed to fetch daeuniverse public key" >&2
		exit 1
	fi
	cat > ./files/etc/uci-defaults/99-daeuniverse-repo <<'EOF'
#!/bin/sh
# ImmortalWrt 按官方指南仅添加 packages 源；自编译内核已内置 BTF，无需也不加远程 kmods 源
. /etc/openwrt_release
REL_BASE=$(echo "$DISTRIB_RELEASE" | cut -d. -f1-2)
if ! echo "$REL_BASE" | grep -qE '^[0-9]+\.[0-9]+$'; then
	REL_BASE="25.12"
fi
FEED="https://openwrt.daeuniverse.org/${REL_BASE}"
mkdir -p /etc/apk/repositories.d
cat > /etc/apk/repositories.d/daeuniverse.list <<EOF_LIST
@daeuniverse $FEED/packages/$DISTRIB_ARCH/packages.adb
EOF_LIST
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-daeuniverse-repo

	# honk：首次开机联网后通过已预置的 daeuniverse 独立源自动安装（后台重试，不阻塞开机，装完不默认自启）
	cat > ./files/etc/uci-defaults/99-install-honk <<'EOF'
#!/bin/sh
if [ -f /etc/honk/.ci-installed ]; then
	exit 0
fi
(
	for i in $(seq 1 20); do
		if [ ! -s /etc/apk/repositories.d/daeuniverse.list ]; then
			/etc/uci-defaults/99-daeuniverse-repo 2>/dev/null || true
		fi
		if apk update && apk add honk@daeuniverse luci-app-honk@daeuniverse luci-i18n-daeuniverse-zh-cn@daeuniverse; then
			mkdir -p /etc/honk
			touch /etc/honk/.ci-installed
			echo "honk installed successfully from daeuniverse feed."
			break
		fi
		sleep 20
	done
) >>/tmp/honk-autoinstall.log 2>&1 &
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-install-honk
	echo "honk auto-install uci-defaults installed."

	#4. iStore 商店：从官方源码仓库拉取包目录放入 package/，随固件一起编译打包（非开机联网安装）
	rm -rf ./package-istore-tmp
	if git clone --depth=1 https://github.com/istoreos/istore.git ./package-istore-tmp; then
		for ip in taskd luci-lib-xterm luci-lib-taskd luci-app-store; do
			if [ -d "./package-istore-tmp/luci/$ip" ]; then
				rm -rf "./package/$ip"
				mv "./package-istore-tmp/luci/$ip" "./package/$ip"
			fi
		done
		for ip in taskd luci-lib-xterm luci-lib-taskd luci-app-store; do
			sed -i "/^CONFIG_PACKAGE_${ip}=/d" ./.config
			echo "CONFIG_PACKAGE_${ip}=y" >> ./.config
		done
		echo "iStore store source packages placed into package/ for build."
	fi
	rm -rf ./package-istore-tmp
	#4.5 diskman（sbwml/luci-app-diskman）仓库为嵌套子目录结构，扁平化为 package/luci-app-diskman/Makefile 确保正确选用该版本
	if [ -f ./package/luci-app-diskman/luci-app-diskman/Makefile ]; then
		mv ./package/luci-app-diskman/luci-app-diskman ./package/luci-app-diskman-flat
		rm -rf ./package/luci-app-diskman
		mv ./package/luci-app-diskman-flat ./package/luci-app-diskman
	fi
	rm -rf ./feeds/luci/applications/luci-app-diskman

	#5. Nikki 仓库为多子目录结构，扁平化移动到 package/ 一级目录确保被扫描识别
	if [ -d ./package/OpenWrt-nikki ]; then
		for np in nikki luci-app-nikki mihomo-meta; do
			if [ -d "./package/OpenWrt-nikki/$np" ]; then
				rm -rf "./package/$np"
				mv "./package/OpenWrt-nikki/$np" "./package/$np"
			fi
		done
		rm -rf ./feeds/luci/applications/luci-app-nikki
		echo "Nikki packages flattened into package/ successfully."
	fi
fi
# =========================================================
# ER1 / RE-CS-07 网络 sysctl 调优（仅针对本机型，保留系统 10-default.conf）
# BBR 已以 kmod-tcp-bbr=y 编进内核，kmod 包自带 12-tcp-bbr.conf 设为默认
# =========================================================
if [[ "${WRT_CONFIG}" == *"RE-CS-07"* ]]; then
	SYSCTL_DIR="./package/base-files/files/etc/sysctl.d"
	mkdir -p "$SYSCTL_DIR"
	cat << 'EOF_ER1_SYSCTL' > "$SYSCTL_DIR/99-network-tuning.conf"
# ER1 network sysctl tuning (built-in ROM, independent of 10-default.conf)
net.core.rmem_max=7500000
net.core.wmem_max=7500000
net.core.bpf_jit_enable=1
net.core.bpf_jit_kallsyms=1
net.ipv4.tcp_max_syn_backlog=8192
net.ipv4.tcp_fin_timeout=30
net.ipv4.tcp_keepalive_time=120
net.ipv4.tcp_syncookies=1
net.ipv4.tcp_timestamps=1
net.ipv4.tcp_sack=1
net.ipv4.tcp_dsack=1
net.ipv4.conf.default.arp_ignore=1
net.ipv4.conf.all.arp_ignore=1
vm.swappiness=5
EOF_ER1_SYSCTL
	chmod 644 "$SYSCTL_DIR/99-network-tuning.conf"
	grep -q "^net.core.rmem_max=7500000$" "$SYSCTL_DIR/99-network-tuning.conf" || { echo "ERROR: ER1 sysctl tuning file missing or invalid"; exit 1; }
fi
