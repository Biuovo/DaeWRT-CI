# OpenWRT-CI

## 新增：京东云太乙 RE-CS-07 开源 PPE + 硬卸载 + Fullcone 专用编译

- 工作流名称：`QCA-6.18-RE-CS-07-PPE`（Actions 页面手动运行，支持仅输出配置测试 TEST）
- 源码：`VIKINGYFY/immortalwrt` 分支 `owrt`（Linux 6.18，仓库现成的 IPQ60xx 6.18 源码树）
- 设备：仅编译 `jdcloud_re-cs-07`（IPQ6010 无 WiFi），保留原厂默认 6144k 内核分区大小（兼容未改 GPT 的原机）
- 开源硬件卸载：开启内核 `CONFIG_QCOM_EDMA=y` 与 `CONFIG_QCOM_80211AX_PPE=y`（内置 `qca_ppe_flow_offload` 驱动），首次启动自动开启防火墙 `flow_offloading` 与 `flow_offloading_hw`
- Fullcone NAT：启用源码内置 SONiC Fullcone（`fullconenat-sonic` + `luci-app-fullconenat-sonic`），内核 NAT 层 fullcone 与 PPE 硬卸载同时开启；不选旧包 `kmod-nft-fullcone`（该包名与此源码的 fullconenat-sonic 互斥）
- 预装软件包：Docker（`docker`/`dockerd`/`luci-app-dockerman`/`docker-compose`）、Nikki（`nikki`/`luci-app-nikki`/`mihomo-meta`/`yq`）、frpc（`frpc`/`luci-app-frpc`），以及 honk 运行所需的全部 kmod 依赖（`kmod-veth`、`kmod-sched-bpf` 等，静态编入固件避免内核 vermagic 不匹配）
- honk（daeuniverse eBPF 透明代理 + doona 面板）：
  - 首次开机联网后由 `/etc/uci-defaults/99-install-honk` 自动导入 daeuniverse 公钥并安装 `honk`、`luci-app-honk`、`luci-i18n-daeuniverse-zh-cn`（后台最多重试 20 次，每次间隔 20 秒，日志在 `/tmp/honk-autoinstall.log`）。
  - 自编译 `SNAPSHOT` 会自动回退使用 `https://openwrt.daeuniverse.org/25.12` 用户态包源；kmods 源目录存在时才写入，内核已由构建脚本开启 BTF，apk 自动用 `vmlinux-btf-builtin` 满足依赖。
  - honk 安装后默认关闭自启（`enabled=0`），不与 Nikki 抢流量。需用时在 LuCI「服务 → honk」配置并启动，或浏览器访问 `http://192.168.10.1:9527/`（必须用 IP 打开 doona 面板）。
  - 注意：honk / dae / Nikki 都是透明代理，同一时间只应启用其中一个接管全局流量。
