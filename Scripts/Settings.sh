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

#Qualcomm 开源 PPE（qca_ppe）+ Linux 原生 nftables flowtable 硬件卸载：首次启动自动开启 flow_offloading_hw
if [[ "${WRT_CONFIG}" == *"PPE"* ]]; then
	mkdir -p ./files/etc/uci-defaults
	cat > ./files/etc/uci-defaults/99-ppe-flowtable-offload <<'EOF'
#!/bin/sh
# Enable Linux native flowtable offload and Qualcomm PPE hardware offload by default
uci -q set firewall.@defaults[0].flow_offloading='1'
uci -q set firewall.@defaults[0].flow_offloading_hw='1'
uci -q commit firewall
/etc/init.d/firewall restart >/dev/null 2>&1 || true
exit 0
EOF
	chmod +x ./files/etc/uci-defaults/99-ppe-flowtable-offload
	echo "PPE flowtable hardware offload uci-defaults installed."

	#Nikki 仓库为多子目录结构（OpenWrt-nikki/{nikki,luci-app-nikki,mihomo-meta}），
	#扁平化移动到 package/ 一级目录，确保 OpenWrt 包扫描稳定识别
	if [ -d ./package/OpenWrt-nikki ]; then
		for np in nikki luci-app-nikki mihomo-meta; do
			if [ -d "./package/OpenWrt-nikki/$np" ]; then
				rm -rf "./package/$np"
				mv "./package/OpenWrt-nikki/$np" "./package/$np"
			fi
		done
		echo "Nikki packages flattened into package/ successfully."
	fi
fi
