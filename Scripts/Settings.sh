#!/bin/bash
. $(dirname "$(realpath "$0")")/function.sh
#移除luci-app-attendedsysupgrade
sed -i "/attendedsysupgrade/d" $(find ./feeds/luci/collections/ -type f -name "Makefile")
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
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME-config=y" >> ./.config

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

#Qualcomm 开源 PPE（qca_ppe/qca_edma）+ Linux 原生 flowtable 硬卸载 + SONiC Fullcone + honk 自动安装
if [[ "${WRT_CONFIG}" == *"PPE"* ]]; then
	#1. 开启 owrt 源码内置的开源 qca_ppe / qca_edma 驱动（含 qca_ppe_flow_offload.c 硬件流表卸载）
	KCFG_FILE="./target/linux/qualcommax/ipq60xx/config-default"
	if [ -f "$KCFG_FILE" ]; then
		sed -i '/CONFIG_QCOM_EDMA/d; /CONFIG_QCOM_PPE/d; /CONFIG_QCOM_80211AX_PPE/d' "$KCFG_FILE"
		cat >> "$KCFG_FILE" <<'EOF'
CONFIG_QCOM_EDMA=y
CONFIG_QCOM_80211AX_PPE=y
CONFIG_NET_DSA_TAG_QCA=y
EOF
		echo "Enabled CONFIG_QCOM_EDMA=y and CONFIG_QCOM_80211AX_PPE=y in $KCFG_FILE"
	fi

	#2. 首次启动默认开启软件流表卸载与 PPE 硬件卸载（Fullcone 由源码内 002-default-enable-fullcone 默认开启）
	mkdir -p ./files/etc/uci-defaults
	cat > ./files/etc/uci-defaults/99-ppe-flowtable-offload <<'EOF'
#!/bin/sh
uci -q set firewall.@defaults[0].flow_offloading='1'
uci -q set firewall.@defaults[0].flow_offloading_hw='1'
uci -q commit firewall
/etc/init.d/firewall restart >/dev/null 2>&1 || true
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-ppe-flowtable-offload
	echo "PPE flowtable hardware offload uci-defaults installed."

	#3. honk：首次开机联网后通过 daeuniverse 官方 apk 源自动安装（后台重试，不阻塞开机，装完不默认自启）
	#注：自编译源码 DISTRIB_RELEASE 为 SNAPSHOT 时，daeuniverse 无 /SNAPSHOT/ 目录，自动回退到官方提供的 25.12 用户态包源；
	#内核已通过 function.sh 开启内置 BTF（/sys/kernel/btf/vmlinux），apk 会自动使用 vmlinux-btf-builtin 满足依赖。
	cat > ./files/etc/uci-defaults/99-install-honk <<'EOF'
#!/bin/sh
if [ -f /etc/honk/.ci-installed ]; then
	exit 0
fi
(
	for i in $(seq 1 20); do
		. /etc/openwrt_release
		REL_BASE=$(echo "$DISTRIB_RELEASE" | cut -d. -f1-2)
		if ! echo "$REL_BASE" | grep -qE '^[0-9]+\.[0-9]+$'; then
			REL_BASE="25.12"
		fi
		FEED="https://openwrt.daeuniverse.org/${REL_BASE}"
		mkdir -p /etc/apk/keys /etc/apk/repositories.d
		if [ ! -s /etc/apk/keys/daeuniverse.pem ]; then
			wget -q -O /etc/apk/keys/daeuniverse.pem https://openwrt.daeuniverse.org/public-key.pem
		fi
		# packages 源 + kmods 源（kmods 目录不存在时自动省略，避免 apk update 因 404 失败）
		if wget -q -O /dev/null "$FEED/kmods/$DISTRIB_RELEASE/$DISTRIB_TARGET/packages.adb" 2>/dev/null; then
			cat > /etc/apk/repositories.d/daeuniverse.list <<EOF_LIST
@daeuniverse $FEED/packages/$DISTRIB_ARCH/packages.adb
@daeuniverse $FEED/kmods/$DISTRIB_RELEASE/$DISTRIB_TARGET/packages.adb
EOF_LIST
		else
			cat > /etc/apk/repositories.d/daeuniverse.list <<EOF_LIST
@daeuniverse $FEED/packages/$DISTRIB_ARCH/packages.adb
EOF_LIST
		fi
		if apk update && apk add honk@daeuniverse luci-app-honk@daeuniverse luci-i18n-daeuniverse-zh-cn@daeuniverse; then
			mkdir -p /etc/honk
			touch /etc/honk/.ci-installed
			echo "honk installed successfully from daeuniverse feed." >> /tmp/honk-autoinstall.log
			break
		fi
		sleep 20
	done
) >>/tmp/honk-autoinstall.log 2>&1 &
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-install-honk
	echo "honk auto-install uci-defaults installed."

	#4. Nikki 仓库为多子目录结构，扁平化移动到 package/ 一级目录确保被扫描识别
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
