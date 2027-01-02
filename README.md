# DaeWRT-CI

本仓库为 `davidtall/DaeWRT-CI` 的个人定制分支，保留原仓库各默认工作流，并新增京东云太乙 RE-CS-07 专用云编译。

## 京东云太乙 RE-CS-07 专用编译：QCA-6.18-RE-CS-07-PPE

- 工作流入口：Actions -> `QCA-6.18-RE-CS-07-PPE` -> `Run workflow`（默认手动触发，支持 `TEST` 仅生成配置测试）。
- 源码：`VIKINGYFY/immortalwrt` 分支 `owrt`（Linux 6.18），仅编译 `jdcloud_re-cs-07`，保留原厂 6144k 内核分区大小。
- 登录地址：`192.168.100.1`（首次启动脚本与工作流默认参数均已同步设置）。
- 默认主题：`luci-theme-proton2025`。
- 加速与 NAT：
  - 开源 Qualcomm PPE 硬件加速（内核开启 `CONFIG_QCOM_EDMA` 与 `CONFIG_QCOM_80211AX_PPE`），首启自动开启 `flow_offloading` 和 `flow_offloading_hw`。
  - SONiC Fullcone NAT（`fullconenat-sonic`，源码补丁默认开启），与硬卸载同时生效。
  - AES 硬解（高通 QCE 内核驱动 + `kmod-cryptodev` + `libopenssl-devcrypto`）。
- 插件：
  - **Nikki**、 **frpc**、Docker**
- 常用 kmod 依赖已预装齐全（TPROXY/Socket/NAT/队列调度/WireGuard/TUN/VETH/ifb/cake/USB 存储等）。
- APK 软件源：保留官方基础、LuCI、packages、routing、telephony Feed，禁用 PON 与 video Feed；DAE Universe 作为独立 `@daeuniverse` 标签第三方源添加，不混入系统默认源。
