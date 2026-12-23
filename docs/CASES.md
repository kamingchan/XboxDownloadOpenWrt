# 部署案例 / Deployment Cases

[简体中文](#案例-1arm64-单网口软路由) · [透明代理共存指引](#透明代理共存规则参考openclash--mihomo--shellcrash--sing-box) · [English summary](#english-summary) · [返回 README](../README.md) · [Back to README_EN](../README_EN.md)

本文收录典型硬件与网络拓扑下的配置要点，帮助用户和 AI Agent 判断应该在哪台设备上安装、选择哪种模式。示例网络使用通用私网或文档保留地址（如 `192.168.1.1/24`、`10.0.0.1/24`、`127.0.0.1:6053`、`192.168.1.253`），不对应任何真实网络，请替换为你自己的值。

通用前提：Xbox / PC 使用的 DNS 必须最终经过安装了本插件的那台路由器上的 dnsmasq（自动模式），或你手动导入规则的 DNS 服务（手动模式）。

## 案例 1：ARM64 单网口软路由

**设备**：NanoPi R5C 等 Rockchip ARM64 设备，运行 OpenWrt 或 FriendlyWrt 23.05+。部分固件把 LAN 直接配置在物理网口 `eth1` 上，没有 `br-lan` 网桥。

**拓扑**：

```text
光猫 / 上级路由 ── eth0 (WAN) [软路由] eth1 (LAN, 192.168.1.1/24) ── 交换机 ── Xbox / PC
```

**要点**：

1. 架构：`uname -m` 为 `aarch64`。`opkg print-architecture` 包含 `aarch64_generic` 时直接安装发布页的 IPK；若只列出 `aarch64_cortex-a53` 等其他标签，改用 README 中的“手动部署静态二进制”。
2. LAN 接口名以实际三层设备为准，不要假设是 `br-lan`：

   ```sh
   ubus call network.interface.lan status | jsonfilter -e '@.l3_device'   # 例如输出 eth1
   ```

3. 在 LuCI 设置页把 **LAN 接口** 改为 `eth1`，再点击 **推荐 LAN 地址**；或用命令行：

   ```sh
   uci set xboxdownload.main.lan_device='eth1'
   uci set xboxdownload.main.alias_ip='192.168.1.253'   # DHCP 池外的空闲地址
   uci set xboxdownload.main.enabled='1'
   uci commit xboxdownload
   /etc/init.d/xboxdownload restart
   ubus call luci.xboxdownload self_check
   ```

4. 网口重新协商或执行 `ifup lan` 后，热插拔脚本会把 `/32` 辅助 IP 恢复到 `eth1`；之后改为网桥（如新增 Wi-Fi 后变成 `br-lan`）时，需要同步修改 `lan_device` 并重启服务。

## 案例 2：OpenWrt + SmartDNS 共存

**拓扑**：dnsmasq 仍监听 53 端口并为 LAN 提供 DNS，SmartDNS 监听本机非 53 端口（例如 `127.0.0.1:6053`），dnsmasq 把普通查询转发给 SmartDNS。

```text
Xbox / PC ──► dnsmasq :53 ──普通域名──► SmartDNS 127.0.0.1:6053 ──► 上游
                     └──Xbox 下载域名──► xboxdownloadd 127.0.0.1:5353
```

**要点**：

1. 保持默认的 **由 dnsmasq 自动分流** 模式，不需要修改 SmartDNS 配置。
2. **回退 DNS 服务器**（`upstream_dns`）默认留空。在此拓扑下，启动时会从 dnsmasq 的全局 `server=` 读到 `127.0.0.1:6053`，受管域名中需要转发的查询也走 SmartDNS。如果没有可用的全局上游，则使用 WAN DNS，最后回退到 `223.5.5.5:53`。仅在需要固定其他上游时，才在 LuCI 选择或填写地址。
3. 检测结果会自动排除路由器自身 53 端口和守护进程的 5353 端口，避免 DNS 环路。手动填写时同样不要使用 `127.0.0.1:53` 或 `192.168.1.1:53`。
4. 如果 SmartDNS 直接占用了 53 端口、dnsmasq 不再是 LAN 的 DNS 入口，自动模式不会生效。此时把 DNS 集成切换为 **手动配置分流**，复制 LuCI 生成的 SmartDNS 规则导入 SmartDNS；首次选定节点或更改参与分流的分组后需重新复制。AdGuardHome 作为 LAN DNS 入口时同理，使用生成的 AdGuardHome 规则。

## 案例 3：主路由 + 旁路由（透明代理 / Clash / sing-box）

**拓扑**：主路由 `192.168.1.1` 负责拨号和 DHCP；旁路由 `192.168.1.2` 运行透明代理（如 OpenClash / Mihomo 或 ShellCrash / sing-box），部分设备把网关和 DNS 指向旁路由。单机同时运行 `dnsmasq` 与透明代理的拓扑同样适用本节规则。

```text
Xbox ──网关/DNS──► 旁路由 192.168.1.2 (dnsmasq + 代理) ──► 主路由 192.168.1.1 ──► 互联网
```

**要点**：

1. **装在 Xbox 实际使用的 DNS 所在设备上**。Xbox 的 DNS 指向旁路由时装在旁路由，指向主路由时装在主路由。可在主机网络设置中查看 DNS，或在路由器上用 `ubus call luci.xboxdownload logs` 确认请求来源。
2. 辅助 IP 必须与 Xbox 处于同一网段（例如 `192.168.1.253`），并且在**两台**路由器的 DHCP 地址池之外。
3. 代理需要让 dnsmasq 保持为第一跳 DNS。如果代理通过防火墙劫持了 53 端口，或启用了 FakeIP 而没有为受管域名放行，dnsmasq 片段会被绕过。请按下文「透明代理共存规则参考」排除受管域名，或改用不劫持 53 端口的 DNS 模式。
4. 下载流量应直连。在代理规则中精确放行受管下载域名（含 `*.xboxlive.cn`、`*.delivery.mp.microsoft.com`）与 LAN 辅助 IP 为 `DIRECT` / `direct`，避免几十到上百 GB 的游戏安装包经代理节点绕行。
5. 自检全部通过后，再从 Xbox 发起下载，按文末 3 步自检清单确认代理流量零增长且命中日志中出现该主机的 IP。

### 透明代理共存规则参考（OpenClash / Mihomo / ShellCrash / sing-box）

> **零侵入说明**：`XboxDownloadOpenWrt` **绝不会修改** OpenClash、Mihomo、ShellCrash、sing-box、SmartDNS 或 AdGuardHome 的配置文件。以下内容仅为供你按需复制到自身代理规则中的精选共存参考，目标是在透明代理开启时做到：**游戏下载大流量 0 字节走代理、不与 `dnsmasq` 精确委派冲突、游戏库封面与登录鉴权小流量不分裂**。

#### 三条共存铁律

1. **不劫持 53 端口，或将受管域名排除出 FakeIP**：本插件依赖 `dnsmasq` 作为 LAN 第一跳，通过 `xboxdownload.conf` 将精确域名转发至 `127.0.0.1:5353`。若透明代理用防火墙劫持了 53 端口，或对受管域名返回 FakeIP（`198.18.0.0/15`），`dnsmasq` 精确委派会被绕过，主机也无法连到 LAN 辅助 IP。
2. **下载本体与辅助 IP 必须直连（0 字节代理流量损耗）**：将 `*.xboxlive.cn`、全部 12 个跳转域名、4 个 SRV 域名、`*.delivery.mp.microsoft.com`（特别是 Windows 传递优化地理定位域 `*.do.dsp.mp.microsoft.com` 与下载域 `dl.delivery.mp.microsoft.com` / `tlu.dl.delivery.mp.microsoft.com` / `1d.tlu.dl.delivery.mp.microsoft.com`）以及 LAN 辅助 IP（例如 `192.168.1.253/32`）设为 `DIRECT` / `direct`，防止动辄几十到上百 GB 的游戏安装包灌进代理节点。
3. **拆开「下载大流量」与「封面 / 商店 / 登录鉴权小接口」（按需可选）**：常见踩坑是直接添加一条宽泛的 `DOMAIN-SUFFIX,xboxlive.com,DIRECT` 一刀切直连。部分网络下，主机媒体库封面（如 `images-eds-ssl.xboxlive.com`、`store-images.s-microsoft.com`）或认证 / 云存档小接口（如 `user.auth.xboxlive.com`、`xsts.auth.xboxlive.com`、`sisu.xboxlive.com`、`titlestorage.xboxlive.com`）与 `login.live.com` 出口不一致，可能导致封面加载缓慢、登录超时或云存档同步异常。**只精确放行下方的下载与 SRV 域名直连**，不要用宽泛 `xboxlive.com` 后缀规则覆盖前面的小接口规则，即可兼得「大流量直连满速、小接口按代理策略稳定访问」。

#### 受管精确域名核对清单（共 25 个）

以下域名与 [`daemon/src/rules.rs`](../daemon/src/rules.rs) 及 [`docs/ARCHITECTURE.md`](ARCHITECTURE.md#2-exact-xbox-domain-rules-v01-scope) 逐字一致：

| 分类 | 数量 | 域名 |
| :--- | :--- | :--- |
| CORE 跳转域名（`→ assets1.xboxlive.cn`） | 10 | `assets1.xboxlive.com`、`assets2.xboxlive.com`、`xvcf1.xboxlive.com`、`xvcf2.xboxlive.com`、`d1.xboxlive.com`、`d2.xboxlive.com`、`5.xb.delivery.microsoft.com`、`assets1.xboxlive.com.edgesuite.net`、`cl-glcb907925.gcdn.co`、`fg.microsoft.map.fastly.net` |
| LEGACY 跳转域名（`→ dlassets.xboxlive.cn`） | 2 | `dlassets.xboxlive.com`、`dlassets2.xboxlive.com` |
| SRV 屏蔽域名 | 4 | `assets-srvs.xboxlive.com`、`assets-srvs-net.trafficmanager.net`、`assets-srvs-apac.delivery.microsoft.com`、`assets-srvs-na.delivery.microsoft.com` |
| CDN 分组 `xbox_cn1` | 4 | `assets1.xboxlive.cn`、`assets2.xboxlive.cn`、`d1.xboxlive.cn`、`d2.xboxlive.cn` |
| CDN 分组 `xbox_cn2` | 2 | `dlassets.xboxlive.cn`、`dlassets2.xboxlive.cn` |
| CDN 分组 `xbox_app` | 3 | `dl.delivery.mp.microsoft.com`、`tlu.dl.delivery.mp.microsoft.com`、`1d.tlu.dl.delivery.mp.microsoft.com` |

> `akamai` 分组不单独委派域名，仅在启用 Akamai 回退时复用上述分组域名；`*.do.dsp.mp.microsoft.com` 与封面 / 鉴权小接口不属于本插件拦截范围，但在代理规则中需要按铁律 2 / 3 一并留意。

#### OpenClash / Mihomo (Clash) 最小规则片段

将以下条目合并到你的 Mihomo / OpenClash 配置文件（或自定义规则覆写）中；请把 `PROXY` 替换为你的实际策略组名，把 `192.168.1.253/32` 替换为你的 `alias_ip`。`fake-ip-filter` 中的 `+.` 前缀是 Mihomo 通配写法，可匹配域名本身及任意多级子域（覆盖 `1d.tlu.dl.delivery.mp.microsoft.com` 和 `*.do.dsp.mp.microsoft.com`）；若使用不支持 `+.` 的旧内核，请改为逐条列出上表域名或按内核语法匹配。

```yaml
# 合并至 OpenClash / Mihomo (Clash) 配置（XboxDownloadOpenWrt 不会自动写入）
dns:
  # FakeIP 模式下排除受管域名，避免返回 198.18.0.0/15
  fake-ip-filter:
    # CORE 跳转域名（10 个）
    - "assets1.xboxlive.com"
    - "assets2.xboxlive.com"
    - "xvcf1.xboxlive.com"
    - "xvcf2.xboxlive.com"
    - "d1.xboxlive.com"
    - "d2.xboxlive.com"
    - "5.xb.delivery.microsoft.com"
    - "assets1.xboxlive.com.edgesuite.net"
    - "cl-glcb907925.gcdn.co"
    - "fg.microsoft.map.fastly.net"
    # LEGACY 跳转域名（2 个）
    - "dlassets.xboxlive.com"
    - "dlassets2.xboxlive.com"
    # SRV 屏蔽域名（4 个）
    - "assets-srvs.xboxlive.com"
    - "assets-srvs-net.trafficmanager.net"
    - "assets-srvs-apac.delivery.microsoft.com"
    - "assets-srvs-na.delivery.microsoft.com"
    # CDN 分组与 Windows 传递优化域名
    - "+.xboxlive.cn"
    - "+.delivery.mp.microsoft.com"

rules:
  # 1. 可选：封面 / 商店 / 登录与云存档小接口（按需保留或调整策略组）
  #    切勿在下方添加宽泛的 DOMAIN-SUFFIX,xboxlive.com,DIRECT
  - DOMAIN,images-eds-ssl.xboxlive.com,PROXY
  - DOMAIN,store-images.s-microsoft.com,PROXY
  - DOMAIN,user.auth.xboxlive.com,PROXY
  - DOMAIN,xsts.auth.xboxlive.com,PROXY
  - DOMAIN,sisu.xboxlive.com,PROXY
  - DOMAIN,titlestorage.xboxlive.com,PROXY
  - DOMAIN,login.live.com,PROXY

  # 2. 必须直连：CORE 与 LEGACY 跳转域名（12 个）
  - DOMAIN,assets1.xboxlive.com,DIRECT
  - DOMAIN,assets2.xboxlive.com,DIRECT
  - DOMAIN,xvcf1.xboxlive.com,DIRECT
  - DOMAIN,xvcf2.xboxlive.com,DIRECT
  - DOMAIN,d1.xboxlive.com,DIRECT
  - DOMAIN,d2.xboxlive.com,DIRECT
  - DOMAIN,5.xb.delivery.microsoft.com,DIRECT
  - DOMAIN,assets1.xboxlive.com.edgesuite.net,DIRECT
  - DOMAIN,cl-glcb907925.gcdn.co,DIRECT
  - DOMAIN,fg.microsoft.map.fastly.net,DIRECT
  - DOMAIN,dlassets.xboxlive.com,DIRECT
  - DOMAIN,dlassets2.xboxlive.com,DIRECT

  # 3. 必须直连：SRV 屏蔽域名（4 个，避免回落海外节点）
  - DOMAIN,assets-srvs.xboxlive.com,DIRECT
  - DOMAIN,assets-srvs-net.trafficmanager.net,DIRECT
  - DOMAIN,assets-srvs-apac.delivery.microsoft.com,DIRECT
  - DOMAIN,assets-srvs-na.delivery.microsoft.com,DIRECT

  # 4. 必须直连：CDN 分组与 Windows 传递优化（含 *.do.dsp.mp.microsoft.com）
  - DOMAIN-SUFFIX,xboxlive.cn,DIRECT
  - DOMAIN-SUFFIX,delivery.mp.microsoft.com,DIRECT

  # 5. 必须直连：本插件 LAN 辅助 IP（替换为你的 alias_ip）
  - IP-CIDR,192.168.1.253/32,DIRECT,no-resolve
```

#### ShellCrash / sing-box 最小规则片段

将以下 `dns.rules` 与 `route.rules` 项合并到你的 sing-box 规则列表**顶部**（先于 FakeIP 规则与兜底规则生效）：

```json
{
  "dns": {
    "rules": [
      {
        "domain": [
          "assets1.xboxlive.com",
          "assets2.xboxlive.com",
          "xvcf1.xboxlive.com",
          "xvcf2.xboxlive.com",
          "d1.xboxlive.com",
          "d2.xboxlive.com",
          "5.xb.delivery.microsoft.com",
          "assets1.xboxlive.com.edgesuite.net",
          "cl-glcb907925.gcdn.co",
          "fg.microsoft.map.fastly.net",
          "dlassets.xboxlive.com",
          "dlassets2.xboxlive.com",
          "assets-srvs.xboxlive.com",
          "assets-srvs-net.trafficmanager.net",
          "assets-srvs-apac.delivery.microsoft.com",
          "assets-srvs-na.delivery.microsoft.com"
        ],
        "server": "local-dnsmasq"
      },
      {
        "domain_suffix": [
          "xboxlive.cn",
          "delivery.mp.microsoft.com"
        ],
        "server": "local-dnsmasq"
      }
    ]
  },
  "route": {
    "rules": [
      {
        "domain": [
          "images-eds-ssl.xboxlive.com",
          "store-images.s-microsoft.com",
          "user.auth.xboxlive.com",
          "xsts.auth.xboxlive.com",
          "sisu.xboxlive.com",
          "titlestorage.xboxlive.com",
          "login.live.com"
        ],
        "outbound": "proxy"
      },
      {
        "domain": [
          "assets1.xboxlive.com",
          "assets2.xboxlive.com",
          "xvcf1.xboxlive.com",
          "xvcf2.xboxlive.com",
          "d1.xboxlive.com",
          "d2.xboxlive.com",
          "5.xb.delivery.microsoft.com",
          "assets1.xboxlive.com.edgesuite.net",
          "cl-glcb907925.gcdn.co",
          "fg.microsoft.map.fastly.net",
          "dlassets.xboxlive.com",
          "dlassets2.xboxlive.com",
          "assets-srvs.xboxlive.com",
          "assets-srvs-net.trafficmanager.net",
          "assets-srvs-apac.delivery.microsoft.com",
          "assets-srvs-na.delivery.microsoft.com"
        ],
        "outbound": "direct"
      },
      {
        "domain_suffix": [
          "xboxlive.cn",
          "delivery.mp.microsoft.com"
        ],
        "outbound": "direct"
      },
      {
        "ip_cidr": [
          "192.168.1.253/32"
        ],
        "outbound": "direct"
      }
    ]
  }
}
```

- **防止 DNS 环路**：请把 `"local-dnsmasq"`、`"proxy"`、`"direct"` 替换为你的实际 `dns.servers` / `outbounds` 标签，把 `"192.168.1.253/32"` 替换为你的 `alias_ip`。
  - 仅当 sing-box **直接接收客户端 DNS** 且该 `dnsmasq` 不会把未命中域名再转回同一个 sing-box 时，才将 `local-dnsmasq` 指向本地 `dnsmasq :53`（此时 `dnsmasq` 负责把受管域名转给 `127.0.0.1:5353`）。
  - 如果 sing-box 是 **`dnsmasq` 的上游**（`Xbox → dnsmasq :53 → sing-box`），切勿将 `local-dnsmasq` 指回 `dnsmasq :53`；应改为指向你的直连上游 DNS 标签（例如 `direct-dns`），以免产生 DNS 环路。
- `route.rules` 中第一条（封面 / 商店 / 登录与云存档）为可选项，不需要时删除即可；切勿把宽泛的 `"domain_suffix": ["xboxlive.com"]` 指向 `direct`。

#### 共存验收自检清单（3 步）

1. **核心链路自检**：在安装本插件的路由器 / 旁路由上执行 `ubus call luci.xboxdownload self_check`，确认 **7/7 全部通过**。
2. **确认未命中 FakeIP**：在局域网电脑上执行 `nslookup assets1.xboxlive.com 192.168.1.2`（把 IP 替换为 Xbox 实际使用的路由器 / 旁路由地址），确认返回的是辅助 IP（如 `192.168.1.253`），而不是 `198.18.x.x` FakeIP。
3. **确认零代理流量且 302 命中**：在 Xbox / PC 发起游戏下载后，在代理面板（OpenClash / Mihomo 连接页或 ShellCrash / sing-box 日志）确认下载连接走 `DIRECT` / `direct`（代理节点流量零增长），同时执行 `ubus call luci.xboxdownload logs` 确认出现该主机的 IP 与 `302` 命中记录。

## 案例 4：多 VLAN 或 IPv6 双栈环境

### 多 VLAN

**拓扑**：主 LAN `192.168.1.0/24`（`br-lan`），游戏 / IoT VLAN `10.0.0.0/24`（例如 `br-lan.20`），各自有 dnsmasq 实例或共享一个实例。

**要点**：

1. 插件会把 dnsmasq 片段写入所有运行中实例的 `conf-dir`，因此各 VLAN 的 DNS 分流都会生效。
2. 辅助 IP 模式的 DNAT 只匹配 `lan_device` 指定的入接口。最简单的做法是把 `lan_device` 设为 Xbox 所在的 VLAN 接口，例如 Xbox 在 `10.0.0.0/24` 时：

   ```sh
   uci set xboxdownload.main.lan_device='br-lan.20'
   uci set xboxdownload.main.alias_ip='10.0.0.253'
   uci commit xboxdownload && /etc/init.d/xboxdownload restart
   ```

3. 若多个 VLAN 都有需要加速的设备，可以：把它们放在同一 VLAN；或改用 **自定义 HTTP 端口** 模式，自行保证各 VLAN 访问目标 IPv4 的 TCP 80 能到达监听端口（包括该 VLAN 防火墙区域对路由器的入站放行）。
4. 访客区域默认拒绝访问路由器入站，DNAT 后的 18080 端口同样会被拒绝；不要把 Xbox 放在受限的访客区域。

### IPv6 双栈

**要点**：

1. LAN 保持 IPv6 即可。默认 IPv4 分组会为受管域名返回空的 AAAA / HTTPS / SVCB，防止客户端通过 IPv6 绕过选定节点。
2. 客户端必须使用路由器作为 IPv6 DNS。若路由器以中继模式下发运营商的 IPv6 DNS，客户端可能直接查询运营商 DNS 而绕过分流。在 **网络 → 接口 → LAN → DHCP 服务器 → IPv6 设置** 中确认路由器通告的是自身地址。
3. 运营商 IPv6 质量较好时，可在节点测速中把分组设为 `ipv6` 或 `dual` 并分别测速；仅 IPv4 的客户端请使用 `ipv4` 或 `dual`。
4. 个别设备反复使用缓存的 IPv6 路径时，再把它的 MAC 填入 **按 MAC 屏蔽 IPv6**（例如 `aa:bb:cc:dd:ee:ff`），该策略只作用于列出的设备。

---

## English summary

Example networks use generic private or documentation addresses. Substitute addresses from your own network. In every topology, the DNS server used by the console must be the router's dnsmasq running this plugin (automatic mode) or a DNS service into which you imported the generated rules (manual mode).

### Case 1: ARM64 single-LAN-port soft router

Devices such as the NanoPi R5C and other Rockchip ARM64 boards on OpenWrt or FriendlyWrt 23.05+. Some firmware puts LAN directly on `eth1` without a `br-lan` bridge. Use the `aarch64_generic` IPK if `opkg print-architecture` lists it, otherwise deploy the static binary. Read the real LAN device with `ubus call network.interface.lan status | jsonfilter -e '@.l3_device'`, set `lan_device` to `eth1`, pick an alias such as `192.168.1.253` outside the DHCP pool, enable, restart and run `self_check`. If LAN later becomes a bridge, update `lan_device` and restart.

### Case 2: OpenWrt with SmartDNS

When dnsmasq still listens on port 53 and forwards to SmartDNS on a local non-53 port (for example `127.0.0.1:6053`), keep automatic dnsmasq forwarding and leave **Fallback DNS server** (`upstream_dns`) empty. At startup the service uses the global dnsmasq `server=` entry for SmartDNS. If no global upstream is usable, it tries WAN DNS and falls back to `223.5.5.5:53`. Choose or enter an address in LuCI only to pin an override. Loopback/router addresses on port 53 or on the daemon port are filtered out to prevent loops. If SmartDNS or AdGuardHome itself serves port 53 to LAN clients, switch to manual forwarding and import the generated rules, re-copying them after groups first get nodes or the forwarded groups change.

### Case 3: Main router plus side router (transparent proxy / OpenClash / sing-box)

Install the plugin on the device whose DNS the console actually uses (this also applies to a single router running both `dnsmasq` and a transparent proxy). Choose an alias IP in the console's subnet outside the DHCP pools of both routers. `XboxDownloadOpenWrt` **never modifies** OpenClash, Mihomo, ShellCrash, sing-box, SmartDNS or AdGuardHome configs; the coexistence rules above are reference snippets to copy into your own proxy configuration.

Three rules for coexistence:

1. **Do not hijack port 53, or exclude the managed hosts from FakeIP.** `dnsmasq` must remain the first DNS hop so `xboxdownload.conf` forwards exact hostnames to `127.0.0.1:5353`; returning FakeIP (`198.18.0.0/15`) or hijacking port 53 bypasses delegation.
2. **Route bulk downloads and the alias IP DIRECT (0 bytes over proxy).** Match all 12 redirect hostnames (10 CORE + 2 LEGACY), the 4 SRV hostnames, `*.xboxlive.cn` (`xbox_cn1`, `xbox_cn2`), `*.delivery.mp.microsoft.com` (`xbox_app` plus Windows Delivery Optimization geolocation `*.do.dsp.mp.microsoft.com`) and the LAN alias IP (for example `192.168.1.253/32`) as `DIRECT` / `direct`. The exact 25 managed hostnames match `daemon/src/rules.rs` and `docs/ARCHITECTURE.md` verbatim.
3. **Separate bulk downloads from cover, store and auth endpoints (optional).** Avoid a broad `DOMAIN-SUFFIX,xboxlive.com,DIRECT` rule, which overrides earlier rules and can split cover images (`images-eds-ssl.xboxlive.com`, `store-images.s-microsoft.com`) or auth/cloud-save APIs (`user.auth.xboxlive.com`, `xsts.auth.xboxlive.com`, `sisu.xboxlive.com`, `titlestorage.xboxlive.com`) onto a different egress than `login.live.com`. Keep only the exact download/SRV rules `DIRECT` so bulk traffic runs direct at full speed while small APIs follow your proxy policy.

Reference snippets are provided above for **OpenClash / Mihomo (Clash)** (YAML `dns.fake-ip-filter` using `+.` wildcards for multi-level subdomains plus layered `rules`) and **ShellCrash / sing-box** (JSON `dns.rules` placed ahead of any FakeIP rule plus layered `route.rules`). In sing-box, only point `local-dnsmasq` at `dnsmasq :53` when sing-box receives client DNS directly without forwarding back into itself; if sing-box sits upstream of `dnsmasq`, point `server` to a direct upstream DNS tag instead to avoid a DNS loop.

Three-step verification checklist:

1. Run `ubus call luci.xboxdownload self_check` and confirm all **7/7** checks pass.
2. From a LAN computer, run `nslookup assets1.xboxlive.com 192.168.1.2` (substituting the router/side-router IP the console uses) and confirm it returns the alias IP (e.g. `192.168.1.253`), not a `198.18.x.x` FakeIP.
3. Start a game download, confirm the proxy dashboard/logs show `DIRECT` / `direct` with zero proxy traffic growth, and check `ubus call luci.xboxdownload logs` for `302` entries from the console's IP.

### Case 4: Multiple VLANs or dual-stack IPv6

The dnsmasq fragment is installed into every running instance's `conf-dir`, but alias-mode DNAT matches only the `lan_device` ingress interface. Set `lan_device` and `alias_ip` to the console's VLAN (for example `br-lan.20` and `10.0.0.253`), keep consoles in one VLAN, or use custom HTTP port mode and make sure TCP 80 to the target reaches the listener from each zone. Restricted guest zones reject router input, including the DNATed port. For IPv6, keep LAN IPv6 enabled, make sure clients use the router as their IPv6 DNS rather than relayed ISP resolvers, test `ipv6` or `dual` groups if your IPv6 path is good, and use the per-MAC IPv6 block only for devices that keep using cached IPv6 routes.
