我#!/bin/bash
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

#Qualcomm 开源 PPE + 硬卸载 + SONiC Fullcone + Proton2025 主题 + AES 硬解 + honk/iStore 自动安装
if [[ "${WRT_CONFIG}" == *"PPE"* ]]; then
	#0. 拉取 luci-theme-proton2025 主题并替换掉默认 argon（包名 luci-theme-proton2025，静态目录 /luci-static/proton2025）
	if [ ! -d ./package/luci-theme-proton2025/.git ] && [ ! -f ./package/luci-theme-proton2025/Makefile ]; then
		git clone --depth=1 https://github.com/ChesterGoodiny/luci-theme-proton2025.git ./package/luci-theme-proton2025
	fi
	if [ -f ./package/luci-theme-proton2025/Makefile ]; then
		#将 feeds/luci 中已被替换成 luci-theme-argon 的集合依赖改为 proton2025，避免 argon 因依赖被拉进固件
		sed -i "s/luci-theme-argon/luci-theme-proton2025/g" $(find ./feeds/luci/collections/ -type f -name "Makefile" 2>/dev/null)
		#清理通用段写入的 argon 相关配置并写入 proton2025
		sed -i '/CONFIG_PACKAGE_luci-theme-argon/d; /CONFIG_PACKAGE_luci-app-argon-config/d' ./.config
		sed -i '/CONFIG_PACKAGE_luci-theme-proton2025/d' ./.config
		echo "CONFIG_PACKAGE_luci-theme-proton2025=y" >> ./.config
		echo "Switched theme to luci-theme-proton2025."
	fi

	#版本号标识：将默认 SNAPSHOT 改为 ImmortalWrt 正式版号 25.12.2（仅改版本号显示，不改源码分支）
	sed -i '/^CONFIG_VERSION_NUMBER=/d; /^CONFIG_VERSION_CODE=/d' ./.config
	echo 'CONFIG_VERSION_NUMBER="25.12.2"' >> ./.config
	echo 'CONFIG_VERSION_CODE="25.12.2"' >> ./.config
	if [ -f ./include/version.mk ]; then
		sed -i 's/VERSION_NUMBER:=\$(if \$(VERSION_NUMBER),\$(VERSION_NUMBER),SNAPSHOT)/VERSION_NUMBER:=\$(if \$(VERSION_NUMBER),\$(VERSION_NUMBER),25.12.2)/g' ./include/version.mk
		sed -i 's/VERSION_CODE:=\$(if \$(VERSION_CODE),\$(VERSION_CODE),\$(REVISION))/VERSION_CODE:=\$(if \$(VERSION_CODE),\$(VERSION_CODE),25.12.2)/g' ./include/version.mk
	fi

	#1. 开启 owrt 源码内置的开源 qca_ppe / qca_edma 驱动 + 高通 QCE 硬件 AES 加密引擎
	KCFG_FILE="./target/linux/qualcommax/ipq60xx/config-default"
	if [ -f "$KCFG_FILE" ]; then
		sed -i '/CONFIG_QCOM_EDMA/d; /CONFIG_QCOM_PPE/d; /CONFIG_QCOM_80211AX_PPE/d; /CONFIG_NET_DSA_TAG_QCA/d; /CONFIG_CRYPTO_DEV_QCE/d' "$KCFG_FILE"
		cat >> "$KCFG_FILE" <<'EOF'
CONFIG_QCOM_EDMA=y
CONFIG_QCOM_80211AX_PPE=y
CONFIG_NET_DSA_TAG_QCA=y
CONFIG_CRYPTO_DEV_QCE=y
CONFIG_CRYPTO_AES=y
CONFIG_CRYPTO_CBC=y
CONFIG_CRYPTO_CTR=y
CONFIG_CRYPTO_GCM=y
EOF
		echo "Enabled PPE/EDMA and QCE crypto in $KCFG_FILE"
	fi

	#2. 首次启动默认开启硬卸载、设置主题 Proton2025 与登录地址 192.168.100.1
	mkdir -p ./files/etc/uci-defaults
	cat > ./files/etc/uci-defaults/99-ppe-flowtable-offload <<'EOF'
#!/bin/sh
uci -q set firewall.@defaults[0].flow_offloading='1'
uci -q set firewall.@defaults[0].flow_offloading_hw='1'
uci -q commit firewall

if [ -d /www/luci-static/proton2025 ]; then
	uci -q set luci.main.mediaurlbase='/luci-static/proton2025'
	uci -q commit luci
fi
uci -q set network.lan.ipaddr='192.168.100.1'
uci -q commit network
/etc/init.d/firewall restart >/dev/null 2>&1 || true
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-ppe-flowtable-offload
	echo "PPE flowtable hardware offload and Proton2025/IP defaults installed."

	#3. honk：首次开机联网后通过 daeuniverse 官方 apk 源自动安装（后台重试，不阻塞开机，装完不默认自启）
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

	#4. iStore 商店：首次开机联网后按官方命令在线安装（仅安装时指定仓库 URL，避免全局源覆盖系统软件包）
	cat > ./files/etc/uci-defaults/99-install-istore <<'EOF'
#!/bin/sh
if [ -f /etc/.istore-ci-installed ]; then
	exit 0
fi
(
	for i in $(seq 1 20); do
		mkdir -p /etc/apk/keys
		if [ ! -s /etc/apk/keys/istore.pem ]; then
			curl -fsSL https://istore.istoreos.com/repo-apk/istore-apk.pem -o /etc/apk/keys/istore.pem || \
			wget -q -O /etc/apk/keys/istore.pem https://istore.istoreos.com/repo-apk/istore-apk.pem
		fi
		if apk add \
			--repository https://istore.istoreos.com/repo-apk/all/store/packages.adb \
			--repository https://istore.istoreos.com/repo-apk/all/nas_luci/packages.adb \
			taskd luci-lib-xterm luci-lib-taskd luci-app-store; then
			touch /etc/.istore-ci-installed
			echo "iStore installed successfully."
			break
		fi
		sleep 20
	done
) >>/tmp/istore-autoinstall.log 2>&1 &
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-install-istore
	echo "iStore auto-install uci-defaults installed."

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
