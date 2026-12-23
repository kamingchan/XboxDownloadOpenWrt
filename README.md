<div align="center">

<img src="docs/assets/banner.svg" alt="XboxDownloadOpenWrt" width="100%" />

<h3>OpenWrt 路由器上的 Xbox / Microsoft Store 下载加速插件</h3>
<p><strong>单静态 Rust 守护进程 · 全家零配置 · 不抢 80 端口 · 无人值守自动测速优选</strong></p>

<p>
  <a href="https://github.com/kamingchan/XboxDownloadOpenWrt/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/kamingchan/XboxDownloadOpenWrt/ci.yml?style=flat-square&label=CI" alt="CI" /></a>
  <a href="https://github.com/kamingchan/XboxDownloadOpenWrt/releases"><img src="https://img.shields.io/github/v/release/kamingchan/XboxDownloadOpenWrt?style=flat-square" alt="GitHub Release" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="License: GPL-3.0-or-later" /></a>
  <img src="https://img.shields.io/badge/OpenWrt-23.05%20%7C%2024.10%20%7C%2025.12-00B5E2?style=flat-square&logo=openwrt&logoColor=white" alt="OpenWrt 23.05 | 24.10 | 25.12" />
  <img src="https://img.shields.io/badge/daemon-Rust-orange?style=flat-square&logo=rust" alt="Rust" />
</p>
<p>
  <img src="https://img.shields.io/badge/UI-LuCI%20JS-2c3e50?style=flat-square" alt="LuCI" />
  <img src="https://img.shields.io/badge/binary-~2.2%20MB-0ea5e9?style=flat-square" alt="Binary ~2.2 MB" />
  <img src="https://img.shields.io/badge/RAM-~3%20MB-10b981?style=flat-square" alt="RAM ~3 MB" />
  <img src="https://img.shields.io/badge/speedtest-auto-8b5cf6?style=flat-square" alt="Auto Speedtest" />
  <img src="https://img.shields.io/badge/telemetry-zero-brightgreen?style=flat-square" alt="Zero Telemetry" />
</p>

<p>
  <a href="README.md"><strong>简体中文</strong></a> · <a href="README_EN.md">English</a>
  &nbsp;|&nbsp;
  <a href="#为什么选择-xboxdownloadopenwrt">核心优势</a> ·
  <a href="#路由器方案流派对比">方案对比</a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#工作原理">架构原理</a> ·
  <a href="#安装">快速安装</a> ·
  <a href="#给-ai-agent-的快速部署指南">AI Agent 部署</a> ·
  <a href="#隐私声明">隐私声明</a>
</p>

</div>

XboxDownloadOpenWrt 把 [XboxDownload](https://github.com/skydevil88/XboxDownload) 的域名规则、测速思路和 IP 数据库搬到 OpenWrt 路由器上，以一个独立的静态 Rust 守护进程 + LuCI 插件运行。Xbox Series X|S、Xbox One、Windows PC 上的 Xbox App、Microsoft Store 和 PC Game Pass 下载，只要使用路由器 DNS，就会被引导到实测更快的国内 CDN 节点；路由器原有的 dnsmasq、SmartDNS、AdGuardHome、fw4 防火墙和 uhttpd 管理页面保持原样。

## 为什么选择 XboxDownloadOpenWrt

1. **单二进制 Rust 守护进程**：aarch64 发布版约 2.2 MB 的静态 musl 二进制、常驻内存约 3 MB，内置 DNS、HTTP 302、并发测速、调度器与本地控制接口；TLS 使用纯 Rust `rustls`，零 `OpenSSL`、`curl`、`lighttpd`、`nginx`、`util-linux flock` 依赖。
2. **真正「装完忘掉」的无人值守自动测速优选**：定时同步上游 IP 库，执行并发 TCP 预筛 + HTTP Range 真实吞吐双阶段测速，当前节点与新候选同批对比；健康节点快至少 20% 才切换，失效或低于 5 MB/s 时提前替换，下载活跃自动延后，整组失败保留原节点。
3. **全家不限设备零配置 · 不抢 80 端口 · 不碰 53 端口 NAT**：通过 `dnsmasq` 精确域名委派片段工作（未选 IP 的分组绝不提前劫持，零误伤 Windows Update），LAN 内任意数量主机和 PC 接入即生效、无需登记设备 IP，天然兼容 SmartDNS / AdGuardHome / OpenClash / ShellCrash，并自动跟随现有上游 DNS（带全接口防环路校验）；停止即无痕复原。
4. **7 项端到端真实链路自检**：LuCI 一键覆盖本地守护进程 DNS、两类 HTTP 302 跳转、经 `dnsmasq:53` 的真实解析，以及经辅助 IP `:80` DNAT 的真实跳转。
5. **双模式兼顾省心与可控**：默认使用 `dnsmasq` 自动委派，也提供 `manual` 模式一键生成 SmartDNS / AdGuardHome / dnsmasq 精确规则供直接复制。
6. **零遥测与强工程化底座**：运行时路径硬编码防止 LuCI 配置提权，基于官方 OpenWrt SDK 静态发布 `aarch64` / `x86_64` / `armv7` / `mipsel` 四大架构，采用 `GPL-3.0-or-later` 开源许可。

## 目录

- [它是做什么的](#它是做什么的)
- [路由器方案流派对比](#路由器方案流派对比)
- [界面预览](#界面预览)
- [工作原理](#工作原理)
- [兼容性与架构](#兼容性与架构)
- [安装](#安装)
- [首次配置](#首次配置)
- [节点测速与日常使用](#节点测速与日常使用)
- [给 AI Agent 的快速部署指南](#给-ai-agent-的快速部署指南)
- [故障排查](#故障排查)
- [停用与卸载](#停用与卸载)
- [隐私声明](#隐私声明)
- [常见问题](#常见问题)
- [文档导航](#文档导航)
- [致谢与许可](#致谢与许可)

## 它是做什么的

Xbox 下载的默认 CDN 调度经常把国内用户分配到拥堵或境外节点。XboxDownloadOpenWrt 在路由器上做三件事：

1. **DNS 分流**：dnsmasq 只把 Xbox / Microsoft Store 下载相关的精确主机名转给本地守护进程，其他域名照旧走你现有的上游（SmartDNS、AdGuardHome、运营商 DNS 等）。
2. **HTTP 302 跳转**：把 `assets1.xboxlive.com` 等国际下载域名的 HTTP 请求原路径跳转到对应的 `.cn` 下载域名，路径和查询参数保持不变。
3. **CDN 选点**：对 CN1、CN2、Xbox App、Akamai 四组候选节点测速，把 `.cn` 下载域名解析到最快的节点。游戏文件由 CDN 直接传给主机或 PC，不经过路由器中转。

实际加速效果取决于运营商、地区线路和时段。

## 路由器方案流派对比

以下按常见实现流派做客观技术对比，便于根据网络环境选择：

| 对比维度 | 原版 XboxDownload（桌面端） | 脚本 + Lighttpd / 代理模板方案 | Shell + 多进程 / 按设备 53 NAT 方案 | **XboxDownloadOpenWrt（单静态 Rust 守护进程）** |
| :--- | :--- | :--- | :--- | :--- |
| 运行形态与依赖 | 常开电脑上的桌面程序 | 依赖 `lighttpd` / `nginx`、`curl`、脚本解释器等外部组件 | 多段 Shell 脚本组合外部 DNS / HTTP / 探测工具 | 单一静态 musl 二进制 `xboxdownloadd` + `rustls`，核心包仅依赖 `nftables`、`kmod-nft-nat`、`ca-bundle` |
| 内存 / 进程开销 | 桌面程序常驻运行 | 多个常驻服务进程叠加 | 常驻多进程 + 频繁派生子进程 | 约 2.2 MB 二进制、约 3 MB 常驻内存，单进程异步 I/O，空闲 CPU 接近零 |
| 适用设备数与配置成本 | 主机需将 DNS 指向该电脑 | 通常需手工维护规则或模板 | 常需逐台登记目标设备 IP / MAC | 全家任意数量主机 / PC 使用路由器 DNS 即自动生效，零客户端配置 |
| 80 端口与 53 端口侵入度 | 占用电脑 80 端口 | 易与 uhttpd 抢占 80 端口或需改写管理页端口 | 常使用按设备 53 端口 NAT 劫持，易与现有 DNS 栈冲突 | 不抢 80 端口（LAN `/32` 辅助 IP + 独立 nftables DNAT）、不碰 53 端口 NAT（精确 `dnsmasq` 委派片段）；停用即无痕移除 |
| CDN 测速与后台自动优选 | 桌面端手动测速 | 需自行定期跑脚本并重写配置 | 能力取决于脚本，常缺少滞回与活跃避让 | 内置两阶段并发测速 + 调度器：同批对比、快 ≥20% 才切、<5 MB/s 提前替换、下载活跃延后、失败保底 |
| Windows Update 与代理插件共存 | 取决于桌面端 DNS 规则 | 规则写宽或改模板易误伤系统更新，需手工协调代理 | 53 NAT 易绕过 SmartDNS / AdGuardHome / OpenClash | 未选 IP 分组绝不接管，Windows Update 保持原解析链；不改现有插件配置，默认自动跟随上游 DNS |
| IPv6 控制 | 视桌面端设置而定 | 需手工补写 AAAA 屏蔽规则 | 常需全局或手工维护 IPv6 过滤 | 按分组独立支持 `ipv4` / `ipv6` / `dual`，自动对非目标记录返回空 `NOERROR` 防绕过；附可选按 MAC 屏蔽 |
| 端到端自检 | 人工观察 | 人工 `nslookup` / `curl` | 通常仅检查进程是否存活 | LuCI 一键 7 项真实链路自检（含经 `dnsmasq:53` 与辅助 IP `:80` DNAT 实测）+ 内存命中日志 |

原版 [XboxDownload](https://github.com/skydevil88/XboxDownload) 功能覆盖更广（例如更多平台与桌面工具集），本项目专注于“路由器上免折腾的 Xbox / Microsoft Store 下载分流与自动选点”场景，感谢原版作者与维护者提供的规则与 IP 数据库。

### 技术细节展开

<details>
<summary><b>编译体积与无外部运行时依赖</b></summary>

- Release 构建启用 `opt-level = "z"`、LTO、`strip` 与 `panic = "abort"`，兼顾小闪存路由器。
- HTTPS 测速与 IP 库同步采用 `rustls` + 内置 WebPKI 根证书；`rpcd` 直接调用 `xboxdownloadd ctl` 访问 Unix 套接字，无需 `socat`、`python3` 或 `nc -U`。
- 文件锁通过轮询 `flock -n` 实现，兼容 OpenWrt 自带的 BusyBox `flock`，避免安装 `util-linux flock` 引发包冲突。

</details>

<details>
<summary><b>零侵入与精确域名边界</b></summary>

- 只匹配 12 个下载跳转域名（10 个核心 + 2 个旧版 `dlassets`）、4 个 SRV 回退域名，以及**已选定 IP（或启用 Akamai 备用）**的 CDN 分组 `.cn` 下载域名，绝不使用 `xboxlive.com` 类宽泛通配。
- 仅在独立的 `table inet xboxdownload` 中写入 DNAT 与可选按 MAC IPv6 屏蔽规则，不修改 `/etc/config/uhttpd`、fw4 主表、SmartDNS 或 AdGuardHome 配置。
- `dnsmasq` 片段增删改时才重启一次 `dnsmasq`，日常自动切换节点仅发送 `SIGHUP` 清缓存，不中断现有解析。

</details>

<details>
<summary><b>上游检测、多版本固件与升级持久化</b></summary>

- `upstream_dns` 默认留空：启动时优先取 `dnsmasq` 全局 `server=`（如本机非 53 端口的 SmartDNS），其次取 WAN 下发 DNS，都不可用时回退至 `223.5.5.5:53`；LuCI 预览自动检测结果并支持手动覆盖。
- 启动校验与推荐逻辑共用全接口防环路规则（含 IPv4 映射的 IPv6 地址规范化），拒绝指向监听器或任意路由器本机 53 端口的配置。
- 自动发现 OpenWrt 23.05（`/tmp/dnsmasq.d`）与 24.10 / 25.12（`/tmp/dnsmasq.<cfg>.d`）的 `conf-dir`，兼容多实例 `dnsmasq` 以及 FriendlyWrt、ImmortalWrt 等衍生固件。
- 自定义 IP 列表保存在 `/etc/xboxdownload/`，安装包已登记升级备份（`keep.d`），sysupgrade 后不丢失。

</details>

## 界面预览

> 以下截图均使用脱敏示例数据。

### 总览与 7 项端到端自检

集中展示服务状态、4 个 CDN 分组当前节点与速率、7 项端到端真实链路自检结果及最近命中日志。

<img src="docs/screenshots/overview.png" alt="XboxDownloadOpenWrt LuCI 总览页" width="100%" />

### 两阶段节点测速与一键应用

先并发 TCP 预筛，再对入选节点做 HTTP Range 真实下载测速，展示延迟、吞吐（MB/s）与 HTTP 206 状态，支持筛选、排序与一键应用。

<img src="docs/screenshots/speedtest.png" alt="XboxDownloadOpenWrt LuCI 节点测速页" width="100%" />

### 设置与自动上游 DNS 预览

支持空闲 LAN 地址推荐、自动检测上游 DNS（如本机 SmartDNS）、定时自动测速与滞回切换策略配置。

<img src="docs/screenshots/settings.png" alt="XboxDownloadOpenWrt LuCI 设置页" width="100%" />

### 移动端响应式视图

在手机浏览器中即可查看状态、发起测速与切换节点。

<p align="center">
  <img src="docs/screenshots/mobile.png" alt="XboxDownloadOpenWrt 移动端响应式视图" width="360" />
</p>

## 工作原理

```mermaid
flowchart TB
    client["Xbox / PC (使用路由器 DNS)"]

    subgraph dns_plane["DNS 精确分流与直连下载"]
        dnsmasq["dnsmasq :53 (自动片段 xboxdownload.conf)"]
        upstream["原有上游 (SmartDNS / AdGuardHome / ISP DNS)"]
        xbd_dns["xboxdownloadd DNS :5353"]
        cdn["测速选定的国内 CDN 节点"]
    end

    subgraph http_plane["HTTP 302 跳转 (不抢 uhttpd 80)"]
        alias["LAN /32 辅助 IP :80"]
        nft["独立 table inet xboxdownload (DNAT)"]
        xbd_http["xboxdownloadd HTTP :18080"]
    end

    subgraph auto_loop["后台无人值守调度闭环"]
        sync["定时同步 IP 库 (GitHub / jsDelivr / 自定义)"]
        test["两阶段测速 (TCP 预筛 + HTTP Range 吞吐)"]
        policy["滞回防抖 / 活跃延后 (快 >=20% 或 <5 MB/s 切换)"]
    end

    client -->|"DNS 查询"| dnsmasq
    dnsmasq -->|"普通域名与未配置分组"| upstream
    dnsmasq -->|"12 个跳转 + 4 个 SRV + 已选分组 .cn"| xbd_dns
    xbd_dns -.->|"A 返回辅助 IP / AAAA 与 SRV 返回空 NOERROR"| client

    client -->|"HTTP :80 (international host)"| alias
    alias --> nft
    nft --> xbd_http
    xbd_http -.->|"302 Location 指向 .cn 原路径"| client

    xbd_dns -.->|".cn 返回最优节点 IP"| client
    client -->|"直接下载游戏文件 (不经路由器中转)"| cdn

    sync --> test
    test --> policy
    policy -->|"原子更新并 SIGHUP dnsmasq"| xbd_dns
```

- 跳转域名的 `A` 记录返回辅助 IP，`AAAA` / `HTTPS` / `SVCB` 返回空的 `NOERROR`；指定的 4 个 SRV 回退域名返回空响应，防止下载中途回落到境外节点。
- 旧版 `dlassets` 请求跳转到 `dlassets.xboxlive.cn`；Xbox App 使用自己的下载域名，单独成组。
- 四个节点分组：CN1、CN2、Xbox App、Akamai（Akamai 默认关闭，可作为前三组的备用）。
- 可选“手动 DNS 模式”：不写 `dnsmasq` 片段，由 LuCI 生成 SmartDNS、AdGuardHome 或 dnsmasq 精确规则供复制。首次选定节点或更改参与分流的分组后需重新复制。
- 可选“按 MAC 屏蔽 IPv6”：仅在个别设备反复走缓存的 IPv6 路径时使用。

完整域名清单、UCI 字段、JSON 运行时配置和 ubus 接口见[架构与接口契约](docs/ARCHITECTURE.md)。

## 兼容性与架构

| 项目 | 要求 |
| :--- | :--- |
| 固件 | OpenWrt 23.05 / 24.10（`opkg` / `.ipk`）与 25.12（`apk` / `.apk`），以及基于它们的 FriendlyWrt、ImmortalWrt 等；需要 fw4（nftables）防火墙 |
| 依赖 | `nftables`（fw4 固件自带）、`kmod-nft-nat`、`ca-bundle`；LuCI 插件需要 `luci-base`（含 `ucode`） |
| 客户端 | 使用路由器下发的 DNS；设备或浏览器开启的 DoH / DoT 会绕过分流 |

发布页提供以下架构的核心包（`.ipk` / `.apk`）和静态二进制，LuCI 包与中文语言包为架构无关包（`_all.ipk` / `_all.apk`），所有设备通用：

| `uname -m` | 常见设备 | 发布包架构 | 静态二进制 |
| :--- | :--- | :--- | :--- |
| `aarch64` | Rockchip、MediaTek Filogic、Amlogic 等 ARM64 软路由 / 路由器 | `aarch64_generic` | `xboxdownloadd-aarch64-unknown-linux-musl` |
| `x86_64` | x86 软路由、虚拟机 | `x86_64` | `xboxdownloadd-x86_64-unknown-linux-musl` |
| `armv7l` | IPQ40xx 等 ARMv7 硬浮点路由器 | `arm_cortex-a7_neon-vfpv4` | `xboxdownloadd-armv7-unknown-linux-musleabihf` |
| `mips` (小端 MT7621) | MT7621 系列路由器 | `mipsel_24kc` | `xboxdownloadd-mipsel-unknown-linux-musl` |

用 `opkg print-architecture`（23.05 / 24.10）或 `apk --print-arch`（25.12）查看固件接受的包架构。若列表中没有对应的发布包架构（例如 ARM64 设备显示 `aarch64_cortex-a53`），说明 CPU 指令集相同但包标签不同：一键脚本 `install.sh` 会自动回退到静态二进制部署，也可改用下文的[手动部署静态二进制](#方式三手动部署静态二进制)，或按[开发指南](docs/DEVELOPMENT.md)用对应目标的 SDK 构建。大端 MIPS（如 ath79）暂无发布包。

## 安装

### 方式一：一键脚本自动安装（推荐）

在路由器 SSH 终端执行，脚本自动识别 `apk`（OpenWrt 25.12）或 `opkg`（OpenWrt 23.05 / 24.10）与架构标签，下载并校验 `SHA256SUMS` 后安装核心包、LuCI 界面和简体中文包；若架构标签或包格式在对应版本中无匹配项，则自动回退到静态二进制部署：

```sh
script=$(mktemp /tmp/xbd-install.XXXXXX) &&
curl -fsSL -o "$script" https://raw.githubusercontent.com/kamingchan/XboxDownloadOpenWrt/main/install.sh &&
sh "$script" && rm -f "$script"
```

<details>
<summary><b>常用选项（国内镜像、预演、仅核心、卸载）</b></summary>

```sh
# 仅预演（打印检测到的包管理器、架构、拟下载文件与动作，不写入系统）
sh "$script" --dry-run

# 使用 GitHub 下载代理前缀（示例，请替换为你信任的镜像）
sh "$script" --mirror https://gh-proxy.com/

# 指定版本 / 跳过中文包 / 仅安装核心守护进程（不装 LuCI）
sh "$script" --version v0.1.0 --no-zh
sh "$script" --no-luci

# 干净卸载（保留 /etc/config/xboxdownload 与 /etc/xboxdownload/）
sh "$script" --uninstall
```

若路由器未装 `curl`，可将上述 `curl -fsSL -o "$script"` 替换为 `uclient-fetch -O "$script"` 或 `wget -qO "$script"`。脚本不触碰 WAN、`/etc/config/network`、`/etc/config/uhttpd`、`fw4` 或现有 `kmod-*` / `kernel`。

</details>

### 方式二：手动安装 IPK / APK

1. 从 [Releases](https://github.com/kamingchan/XboxDownloadOpenWrt/releases) 页面下载同一版本的：
   - 核心包 `xboxdownload_<版本>_<包架构>.ipk`（或 `.apk`）
   - 界面包 `luci-app-xboxdownload_<版本>_all.ipk`（或 `.apk`）
   - 可选中文包 `luci-i18n-xboxdownload-zh-cn_<版本>_all.ipk`（或 `.apk`）

   用发布页的 `SHA256SUMS` 核对文件。
2. 上传到路由器 `/tmp`，在路由器 SSH 终端按固件包管理器执行（`<包架构>` 换成上表中的值）：

```sh
# OpenWrt 23.05 / 24.10 (opkg)
opkg update
opkg install /tmp/xboxdownload_*_<包架构>.ipk /tmp/luci-app-xboxdownload_*_all.ipk
opkg install /tmp/luci-i18n-xboxdownload-zh-cn_*_all.ipk   # 可选：中文界面
/etc/init.d/rpcd reload
```

```sh
# OpenWrt 25.12 (apk)
apk update
apk add --allow-untrusted /tmp/xboxdownload_*_<包架构>.apk /tmp/luci-app-xboxdownload_*_all.apk
apk add --allow-untrusted /tmp/luci-i18n-xboxdownload-zh-cn_*_all.apk   # 可选：中文界面
/etc/init.d/rpcd reload
```

### 方式三：手动部署静态二进制

适用于包架构标签不匹配或不想使用 opkg 的设备。在电脑上下载对应架构的 `xboxdownloadd-<目标三元组>`，并取得**同一标签**的源码（提供 `data/` 和 `openwrt/` 下的脚本），在仓库根目录执行：

```sh
router=root@192.168.1.1            # 换成你的路由器地址
bin=xboxdownloadd-aarch64-unknown-linux-musl   # 换成你的架构
ssh "$router" 'mkdir -p /tmp/xbd-install'
# 较新的 OpenSSH 需要 -O 以兼容 OpenWrt 的 Dropbear
scp -O -r "$bin" data openwrt/xboxdownload/files "$router:/tmp/xbd-install/"
```

然后在路由器上安装核心文件（保留已有配置，并把自定义 IP 目录加入升级备份）：

```sh
cd /tmp/xbd-install
bin=$(ls xboxdownloadd-*)
opkg update && opkg install kmod-nft-nat ca-bundle
command -v nft >/dev/null || opkg install nftables-json
mkdir -p /usr/bin /usr/libexec/xboxdownload /usr/share/xboxdownload/ip /etc/hotplug.d/iface /etc/xboxdownload
cp "$bin" /usr/bin/xboxdownloadd
cp files/xboxdownload.init /etc/init.d/xboxdownload
cp files/xboxdownload-apply-ip /usr/libexec/xboxdownload/apply-ip
cp files/95-xboxdownload.hotplug /etc/hotplug.d/iface/95-xboxdownload
chmod 755 /usr/bin/xboxdownloadd /etc/init.d/xboxdownload /usr/libexec/xboxdownload/apply-ip
chmod 644 /etc/hotplug.d/iface/95-xboxdownload
cp data/IP.*.txt /usr/share/xboxdownload/ip/
[ -f /etc/config/xboxdownload ] || cp files/xboxdownload.config /etc/config/xboxdownload
grep -qxF /etc/xboxdownload/ /etc/sysupgrade.conf || echo /etc/xboxdownload/ >> /etc/sysupgrade.conf
/etc/init.d/xboxdownload enable
```

已有 LuCI 的路由器可从电脑仓库根目录复制界面文件（英文界面；中文语言包需通过 SDK 构建或安装发布页的 IPK）：

```sh
scp -O -r openwrt/luci-app-xboxdownload/htdocs/* "$router:/www/"
scp -O -r openwrt/luci-app-xboxdownload/root/usr/* "$router:/usr/"
ssh "$router" 'chmod 755 /usr/libexec/rpcd/luci.xboxdownload && rm -f /tmp/luci-indexcache.* && /etc/init.d/rpcd reload'
```

自行编译 IPK 或交叉编译二进制，请参阅[开发指南](docs/DEVELOPMENT.md)。

## 首次配置

1. 重新登录 LuCI，打开 **服务 → Xbox 下载 → 设置**。
2. 保留默认的 **由 dnsmasq 自动分流** 和 **LAN 辅助 IP** 模式，核对 LAN 接口名称（通常是 `br-lan`），点击 **推荐 LAN 地址**。确认该地址不在 DHCP 地址池内、也没有分配给休眠中的设备。
3. **回退 DNS 服务器** 默认留空，自动跟随 dnsmasq 上游。需要固定上游时，从列表选择或填写 `IPv4:端口` / `[IPv6]:端口`。清除已保存的地址并应用即可恢复自动模式。
4. 勾选 **启用服务**，保存并应用。
5. 打开 **节点测速**，对 CN1、CN2、Xbox App 分组分别测速并 **一键应用** 最快节点（或等待定时自动测速）。
6. 回到 **总览**，点击 **一键端到端自检**，默认模式下 7 项应全部通过。
7. 在 Xbox 或 PC 上开始下载，在总览的命中日志中核对客户端 IP、Host、路径与跳转目标，并区分路由器自检产生的记录（来源为路由器自身）。

典型硬件和复杂拓扑（单网口软路由、SmartDNS 共存、主路由 + 旁路由、多 VLAN / IPv6 双栈）的配置要点见[部署案例](docs/CASES.md)。

## 节点测速与日常使用

**节点测速**先测 TCP 延迟，再对入选节点发起 HTTP Range 下载。速度以 MB/s 显示，延迟以 ms 显示，可按运营商、地区或备注筛选，按速度或延迟排序，一键应用结果。`speed_mbps`、`last_speed_mbps` 和 `min_speed_mbps` 三个字段均以 **MB/s（兆字节/秒）** 计。

**定时自动测速**默认开启：每 12 小时一次，优先本地时间凌晨 4 点；最近 15 分钟内有下载跳转时延后；健康节点要求新节点至少快 20% 才切换；当前节点失效或低于 5 MB/s 时提前替换；整组失败保留已选 IP。应用节点会同时更新运行态、持久化 UCI 并刷新 dnsmasq 缓存。并发数、候选数、分片大小、超时和 IP 库同步镜像（GitHub Raw、jsDelivr 或自定义地址）均可在设置页调整。

常用命令：

```sh
ubus call luci.xboxdownload status
ubus call luci.xboxdownload self_check
ubus call luci.xboxdownload logs '{"limit":10}'
logread -e xboxdownload
```

## 给 AI Agent 的快速部署指南

> 本节面向代替用户操作路由器的 AI 编程助手（Claude Code、Codex、OpenClaw 等）。所有命令在**路由器 SSH 终端**中执行，除非特别注明“在电脑上”。每一步都有可检查的预期结果；结果不符时停止并向用户报告，不要猜测或强行继续。

### 0. 操作边界

- 只修改 `/etc/config/xboxdownload`，以及安装包本身带来的文件。**不要**修改 `/etc/config/uhttpd`、`/etc/config/firewall`、`/etc/config/dhcp`、SmartDNS 或 AdGuardHome 配置。
- 辅助 IP 必须是 LAN 网段内、DHCP 地址池外、当前无人使用的地址；不确定时询问用户。
- 上游 DNS 不能指向路由器自身的 53 端口或守护进程端口（默认 5353），init 脚本会拒绝启动。

### 1. 环境预检

```sh
cat /etc/openwrt_release                     # DISTRIB_RELEASE 应为 23.05.x / 24.10.x / 25.12.x
uname -m                                     # aarch64 / x86_64 / armv7l / mips
apk --print-arch 2>/dev/null || opkg print-architecture   # 确认可接受的包架构
command -v nft fw4 ucode jsonfilter          # 四者都应存在（ucode 随 LuCI 提供）
ls /var/etc/dnsmasq.conf.*                   # 至少一个运行中的 dnsmasq 实例
ubus call network.interface.lan status | jsonfilter -e '@.l3_device' -e '@["ipv4-address"][0].address'
uci -q get dhcp.lan.start; uci -q get dhcp.lan.limit   # DHCP 地址池范围
df -h /overlay                               # 剩余空间应大于 4 MB
```

### 2. 架构映射

| `uname -m` | `apk --print-arch` / `opkg print-architecture` 含 | 选用 |
| :--- | :--- | :--- |
| `aarch64` | `aarch64_generic` | `xboxdownload_*_aarch64_generic.{ipk,apk}` |
| `aarch64` | 其他 `aarch64_*` | 静态二进制 `xboxdownloadd-aarch64-unknown-linux-musl` |
| `x86_64` | `x86_64` | `xboxdownload_*_x86_64.{ipk,apk}` |
| `armv7l` | `arm_cortex-a7_neon-vfpv4` | `xboxdownload_*_arm_cortex-a7_neon-vfpv4.{ipk,apk}` |
| `armv7l` | 其他 `arm_*` 硬浮点 | 静态二进制 `xboxdownloadd-armv7-unknown-linux-musleabihf` |
| `mips` | `mipsel_24kc` | `xboxdownload_*_mipsel_24kc.{ipk,apk}` |

LuCI 包和中文包始终使用 `_all.{ipk,apk}`。推荐使用 `install.sh --dry-run` 预检后再运行 `install.sh` 自动安装，完整步骤见[安装](#安装)。

### 3. 最小 UCI 配置

```sh
LAN_DEV=$(ubus call network.interface.lan status | jsonfilter -e '@.l3_device')
# 有 LuCI 插件时可让路由器推荐空闲地址；否则手动指定 DHCP 池外的空闲地址
ubus call luci.xboxdownload suggest_alias_ip "{\"lan_device\":\"$LAN_DEV\"}"

uci set xboxdownload.main.lan_device="$LAN_DEV"
uci set xboxdownload.main.alias_ip='192.168.1.253'      # 换成上一步确认的空闲地址
uci set xboxdownload.main.enabled='1'
uci commit xboxdownload
/etc/init.d/xboxdownload enable
/etc/init.d/xboxdownload restart
```

### 4. 选点

```sh
ubus call luci.xboxdownload speedtest_start '{"group":"xbox_cn1","auto_apply":true}'
ubus call luci.xboxdownload speedtest_status          # 重复执行直到 "running": false
# 依次对 xbox_cn2、xbox_app 执行；同一时间只能运行一个测速任务
ubus call luci.xboxdownload status                    # groups.*.selected_ipv4 应已填入
```

### 5. 验收

```sh
ubus call luci.xboxdownload self_check
```

预期 `"all_passed": true`，默认模式共 7 项：`dns_redirect_a`、`dns_redirect_aaaa`、`dns_srv_block`、`http_redirect`、`http_dlassets_redirect`、`dnsmasq_redirect_a`、`http_alias_redirect`。再执行：

```sh
nft list table inet xboxdownload                       # 存在 DNAT 规则
ip -4 addr show dev "$LAN_DEV" | grep "$(uci get xboxdownload.main.alias_ip)/32"
ls /tmp/dnsmasq*.d/xboxdownload.conf                   # 片段已写入
nslookup xvcf1.xboxlive.com 127.0.0.1                  # 返回辅助 IP
```

在 LAN 客户端上（可选，需用户配合）：`curl -sD - -o /dev/null http://xvcf1.xboxlive.com/Z/routing/extraextralarge.txt` 应返回 `302` 且 `Location` 指向 `http://assets1.xboxlive.cn/...`。

### 6. 回滚

```sh
/etc/init.d/xboxdownload stop          # 删除辅助 IP、nftables 表和 dnsmasq 片段
/etc/init.d/xboxdownload disable
uci set xboxdownload.main.enabled='0' && uci commit xboxdownload
# 完全卸载（可选；也可运行 sh install.sh --uninstall）
opkg remove luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload   # OpenWrt 23.05 / 24.10
apk del luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload       # OpenWrt 25.12
# 验证回滚
nft list table inet xboxdownload 2>&1 | grep -q 'No such file' && echo 'nft clean'
ls /tmp/dnsmasq*.d/xboxdownload.conf 2>/dev/null || echo 'dnsmasq clean'
```

### 7. 排障速查

| 现象 | 检查 |
| :--- | :--- |
| 服务无法启动 | `logread -e xboxdownload`：常见原因是 `alias_ip` 为空或无效、`upstream_dns` 形成环路、端口冲突 |
| `dnsmasq_redirect_a` 失败 | dnsmasq `conf-dir` 未识别，或 DNS 重绑定保护拦截了私网应答；检查 `/var/etc/dnsmasq.conf.*` 中的 `conf-dir=` |
| `http_alias_redirect` 失败 | 辅助 IP 被网络重载移除，或 nftables 表缺失；执行 `/etc/init.d/xboxdownload restart` |
| 自检通过但主机未命中 | 客户端未使用路由器 DNS，或开启了 DoH；用 `logs` 确认是否有该客户端的记录 |

## 故障排查

若自检通过但真实客户端没有命中，在同一 LAN 的电脑上执行 `nslookup xvcf1.xboxlive.com <路由器地址>`，然后用 `curl -sD - -o /dev/null http://xvcf1.xboxlive.com/Z/routing/extraextralarge.txt` 核对 302 和 Location。常见原因：

- 主机或 PC 使用了自定义 DNS、DoH / DoT，未经过路由器 dnsmasq。
- 上游的透明代理或旁路由接管了 DNS，详见[部署案例](docs/CASES.md)。
- 使用“自定义 HTTP 端口”模式时，需要自行保证目标 IPv4 的 TCP 80 流量能到达监听端口。

## 停用与卸载

- 临时停用：在 LuCI 取消 **启用服务** 并应用，或执行 `/etc/init.d/xboxdownload stop`。
- 一键卸载：运行 `sh install.sh --uninstall`（自动识别 `apk` / `opkg` 或静态二进制安装方式并清理缓存）。
- 手动卸载：`opkg remove luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload`（23.05 / 24.10）或 `apk del luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload`（25.12）。`/etc/config/xboxdownload` 与 `/etc/xboxdownload/` 中的自定义 IP 列表会保留，确认不再需要后可手动删除。

## 隐私声明

本项目**零遥测**：不收集、不上报测速结果、节点 IP、客户端信息或命中日志，所有日志只保存在路由器内存中。为实现功能，路由器会主动发起以下网络连接，全部可控：

| 连接 | 目的 | 如何关闭或替换 |
| :--- | :--- | :--- |
| GitHub Raw / jsDelivr 上的 `skydevil88/XboxDownload` IP 库 | 定时同步候选节点列表 | 设置页关闭 IP 库同步，或改用自定义镜像地址 |
| `xbox.skydevil.xyz` 包地址解析接口 | Xbox App 分组测速时获取真实下载包地址 | 为该分组填写自定义测速 URL；接口不可达时自动退回 TCP RTT 排序 |
| 候选 CDN 节点 | TCP 延迟和 HTTP Range 下载测速 | 关闭定时自动测速 |
| 回退上游 DNS（`upstream_dns`） | 解析受管域名中不需要改写的记录 | 默认跟随 dnsmasq 上游，其次是 WAN DNS，最后是 `223.5.5.5:53`。可填入信任的 DNS 固定上游 |

## 常见问题

<details>
<summary>会影响 Windows Update 或其他微软服务吗？</summary>

只接管精确的 Xbox / Microsoft Store 下载主机名。共享域名所在的 CDN 分组只有在你选定节点后才接管；未选节点时，这些请求照常走原有 DNS。

</details>

<details>
<summary>会占用路由器的 80 端口、影响 LuCI 登录吗？</summary>

不会。默认模式使用一个独立的 LAN `/32` 辅助 IP，只有发往该 IP 的 80 端口流量被 DNAT 到守护进程，路由器自身 LAN IP 的 80 端口仍由 uhttpd 提供。

</details>

<details>
<summary>已经在用 SmartDNS / AdGuardHome / OpenClash / ShellCrash，还能用吗？</summary>

可以。插件不修改它们的配置。dnsmasq 仍是 LAN 客户端的 DNS 入口时，用默认的自动分流；如果客户端直接使用 AdGuardHome 等其他 DNS，可切换到手动模式并复制生成的规则。关于 OpenClash / Mihomo 与 ShellCrash / sing-box 的 FakeIP 排除、零流量损耗直连以及封面/鉴权分流参考片段，见[部署案例（透明代理共存指引）](docs/CASES.md#透明代理共存规则参考openclash--mihomo--shellcrash--sing-box)。

</details>

<details>
<summary>支持 OpenWrt 25.12（apk 包管理器）吗？</summary>

支持。发布工作流已同时基于 OpenWrt 23.05 SDK 构建 `.ipk` 与基于 OpenWrt 25.12 SDK 构建 `.apk`（四大架构 + `all` LuCI 包）；`install.sh` 会自动识别 `apk` 并安装匹配包，若安装较早的未含 `.apk` 版本也会自动回退到静态二进制部署。

</details>

## 文档导航

| 文档 | 读者 | 内容 |
| :--- | :--- | :--- |
| [README.md](README.md) / [README_EN.md](README_EN.md) | 最终用户、用户的 AI Agent | 安装、配置、使用、排障 |
| [docs/CASES.md](docs/CASES.md) | 最终用户 | 脱敏的典型硬件与网络拓扑案例 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 开发者 | 域名规则、UCI / JSON / ubus 接口契约 |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | 开发者 | 构建、交叉编译、SDK 打包、测试与调试 |
| [CONTRIBUTING.md](CONTRIBUTING.md) | 贡献者 | Issue / PR 规范与检查清单 |
| [AGENTS.md](AGENTS.md) | 二次开发的 AI Agent 与开发者 | 仓库布局、架构不变量与验证命令 |

## 致谢与许可

- 域名规则、测速思路和 IP 数据库来自 [skydevil88/XboxDownload](https://github.com/skydevil88/XboxDownload)，感谢原作者与维护者。
- 本项目以 [GNU 通用公共许可证第 3 版或更新版本（GPL-3.0-or-later）](LICENSE) 发布。
- Xbox、Xbox Series X|S、Xbox One、Microsoft Store 和 PC Game Pass 是 Microsoft 的商标。本项目与 Microsoft 无关。
