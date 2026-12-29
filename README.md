# DaeWRT-CI

本仓库为 `davidtall/DaeWRT-CI` 的个人定制分支，保留原仓库各默认工作流，并新增京东云太乙 RE-CS-07 专用云编译。

## 京东云太乙 RE-CS-07 专用编译：QCA-6.18-RE-CS-07-PPE

- 工作流入口：Actions -> `QCA-6.18-RE-CS-07-PPE` -> `Run workflow`（默认手动触发，支持 `TEST` 仅生成配置测试）。
- 源码：`VIKINGYFY/immortalwrt` 分支 `owrt`（Linux 6.18），仅编译 `jdcloud_re-cs-07`，保留原厂 6144k 内核分区大小。
- 登录地址：`192.168.100.1`（首次启动脚本与工作流默认参数均已同步设置）。
- 默认主题：`luci-theme-proton2025`（编译期从 `ChesterGoodiny/luci-theme-proton2025` 拉取并替换 argon，首启默认主题目录 `/luci-static/proton2025`）。
- 加速与 NAT：
  - 开源 Qualcomm PPE 硬件加速（内核开启 `CONFIG_QCOM_EDMA` 与 `CONFIG_QCOM_80211AX_PPE`），首启自动开启 `flow_offloading` 和 `flow_offloading_hw`。
  - SONiC Fullcone NAT（`fullconenat-sonic`，源码补丁默认开启），与硬卸载同时生效。
  - AES 硬解（高通 QCE 内核驱动 + `kmod-cryptodev` + `libopenssl-devcrypto`）。
- 保留插件（仅这四个 + iStore 商店）：
  - **Nikki**：`nikki`、`luci-app-nikki`、`mihomo-meta`、`yq`
  - **frpc**：`frpc`、`luci-app-frpc`
  - **Docker**：`docker`、`dockerd`、`luci-app-dockerman`、`docker-compose`
  - **honk**：首启联网通过 daeuniverse 官方 apk 源自动安装 `honk`、`luci-app-honk`、`luci-i18n-daeuniverse-zh-cn`（默认不自启，日志 `/tmp/honk-autoinstall.log`）。
  - **iStore 商店**：首启联网自动执行 iStore 官方 apk 安装命令安装 `taskd`、`luci-lib-xterm`、`luci-lib-taskd`、`luci-app-store`（仅安装时指定 `--repository`，不污染全局源，日志 `/tmp/istore-autoinstall.log`）。
- 常用 kmod 依赖已预装齐全（TPROXY/Socket/NAT/队列调度/WireGuard/TUN/VETH/ifb/cake/USB 存储等）。其它应用可通过 iStore 商店按需在线安装。
