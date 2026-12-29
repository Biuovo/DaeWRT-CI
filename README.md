# OpenWRT-CI

## 新增：京东云太乙 RE-CS-07 开源 PPE + 原生 Flowtable 硬卸载专用编译

- 工作流名称：`QCA-6.18-RE-CS-07-PPE`（Actions 页面手动运行，支持仅输出配置测试 `TEST`）
- 源码：`https://github.com/openwrt/openwrt.git` 分支 `main`（官方内核 `KERNEL_PATCHVER:=6.18`）
- 设备：`jdcloud_re-cs-07`（IPQ6010 / 4×千兆 / 无WiFi），仅编译该设备，产物干净
- 硬件加速：官方已合并开源 `qca_ppe` / `qca_edma` 驱动（PR #24806，无 NSS 闭源固件、无 ECM），通过 nftables flowtable 硬件卸载
- 预置插件：Docker（docker / dockerd / luci-app-dockerman / docker-compose）、Nikki（nikki / mihomo-meta / luci-app-nikki，来自官方 OpenWrt-nikki 仓库）、frpc（frpc / luci-app-frpc）
- 默认开启：首次启动通过 `uci-defaults/99-ppe-flowtable-offload` 自动写入 `flow_offloading='1'` 与 `flow_offloading_hw='1'`
- 配置保护：`Config/IPQ60XX-RE-CS-07-PPE.standalone` 标记使其不拼接 `GENERAL.txt`（避免 ImmortalWrt 私有包及 `nft-fullcone` 冲突），并保持官方 `KERNEL_SIZE=6144k`（兼容未修改的原厂 GPT 分区表）
- 刷机后验证硬卸载是否生效：
  `sh
  uci get firewall.@defaults[0].flow_offloading_hw   # 应返回 1
  grep -c HW_OFFLOAD /proc/net/nf_conntrack          # 跑流量后计数应 > 0
  `
- 提示：Fullcone NAT 与 flowtable 卸载互斥，请勿在防火墙中同时开启 Fullcone NAT。原仓库默认的 VIKINGYFY 6.18 工作流未做任何删除，仍可正常使用。

---
云编译OpenWRT固件，开启内核eBPF，支持DAED 内核级透明代理

官方版：
https://github.com/immortalwrt/immortalwrt.git

高通版：
https://github.com/VIKINGYFY/immortalwrt.git

LiBWrt：
https://github.com/LiBwrt/openwrt-6.x

京东云亚瑟 AX1800 Pro DAED 需要更换分区表和uboot,具体使用方法详见恩山帖子:
https://www.right.com.cn/forum/thread-8402269-1-1.html

# 固件简要说明：

固件每天早上4点自动编译。

固件信息里的时间为编译开始的时间，方便核对上游源码提交时间。

MEDIATEK系列、QUALCOMMAX系列、ROCKCHIP系列、X86系列。

# 目录简要说明：

workflows——自定义CI配置

Scripts——自定义脚本

Config——自定义配置
