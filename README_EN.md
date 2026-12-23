<div align="center">

<img src="docs/assets/banner.svg" alt="XboxDownloadOpenWrt" width="100%" />

<h3>Xbox &amp; Microsoft Store Download Acceleration on OpenWrt</h3>
<p><strong>Single Static Rust Daemon · Zero Client Setup · Port 80 Untouched · Set-and-Forget Auto Speedtest</strong></p>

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
  <a href="README.md">简体中文</a> · <a href="README_EN.md"><strong>English</strong></a>
  &nbsp;|&nbsp;
  <a href="#why-xboxdownloadopenwrt">Highlights</a> ·
  <a href="#comparison-of-router-approaches">Comparison</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#how-it-works">Architecture</a> ·
  <a href="#installation">Install</a> ·
  <a href="#quick-deployment-for-ai-agents">AI Agent Guide</a> ·
  <a href="#privacy">Privacy</a>
</p>

</div>

XboxDownloadOpenWrt brings the domain rules, speed-testing approach and IP databases of [XboxDownload](https://github.com/skydevil88/XboxDownload) to an OpenWrt router as a standalone static Rust daemon plus a LuCI app. Downloads from Xbox Series X|S, Xbox One, the Xbox App on Windows, Microsoft Store and PC Game Pass are steered to the fastest measured CDN node in mainland China whenever a device uses the router for DNS. Your existing dnsmasq, SmartDNS, AdGuardHome, fw4 firewall and uhttpd web interface stay untouched.

## Why XboxDownloadOpenWrt

1. **Single static Rust daemon**: about 2.2 MB static musl binary (aarch64 release) using about 3 MB resident RAM, bundling DNS, HTTP 302, concurrent speed tests, scheduler and control socket with pure-Rust `rustls` — zero `OpenSSL`, `curl`, `lighttpd`, `nginx` or `util-linux flock` dependencies.
2. **True set-and-forget automatic node selection**: scheduled upstream IP list sync, two-stage concurrent TCP pre-filter plus HTTP Range throughput test, and same-batch comparison of the current node against new candidates; switches only when ≥20% faster (or early if failed / below 5 MB/s), defers during active downloads, and keeps the current node if a run fails.
3. **Whole-home zero config · Port 80 free · No port-53 NAT**: an exact-hostname `dnsmasq` forwarding fragment (groups without a selected IP are never hijacked, so Windows Update stays untouched) serves every console and PC on the LAN with no device IP registration required, coexists cleanly with SmartDNS, AdGuardHome, OpenClash and ShellCrash, follows the existing upstream DNS with all-interface loop protection, and removes every trace on stop.
4. **7-step live-path end-to-end self-check**: one click in LuCI verifies daemon DNS, both HTTP 302 redirect types, real resolution through `dnsmasq:53` and real redirection through the alias IP `:80` DNAT.
5. **Dual mode for simplicity or full control**: automatic `dnsmasq` forwarding by default, plus a `manual` mode that generates exact copy-pasteable rules for SmartDNS, AdGuardHome or dnsmasq.
6. **Zero telemetry and hardened engineering**: hard-coded runtime paths prevent privilege escalation from LuCI, official OpenWrt SDK static releases cover `aarch64`, `x86_64`, `armv7` and `mipsel`, licensed under `GPL-3.0-or-later`.

## Contents

- [What it does](#what-it-does)
- [Comparison of router approaches](#comparison-of-router-approaches)
- [Screenshots](#screenshots)
- [How it works](#how-it-works)
- [Compatibility and architectures](#compatibility-and-architectures)
- [Installation](#installation)
- [First-time setup](#first-time-setup)
- [Speed tests and daily use](#speed-tests-and-daily-use)
- [Quick Deployment for AI Agents](#quick-deployment-for-ai-agents)
- [Troubleshooting](#troubleshooting)
- [Disable and uninstall](#disable-and-uninstall)
- [Privacy](#privacy)
- [FAQ](#faq)
- [Documentation map](#documentation-map)
- [Credits and license](#credits-and-license)

## What it does

The default Xbox CDN routing often sends users in mainland China to congested or overseas nodes. XboxDownloadOpenWrt does three things on the router:

1. **DNS forwarding**: dnsmasq forwards only the exact Xbox and Microsoft Store download hostnames to the local daemon. Everything else goes to your existing upstream (SmartDNS, AdGuardHome, ISP DNS and so on).
2. **HTTP 302 redirect**: HTTP requests for international download hosts such as `assets1.xboxlive.com` are redirected to the matching `.cn` download host, preserving the path and query string.
3. **CDN node selection**: candidate nodes in four groups (CN1, CN2, Xbox App, Akamai) are speed-tested and the `.cn` download hosts resolve to the fastest one. Game files flow directly from the CDN to the console or PC, not through the router.

Actual gains depend on your ISP, regional routing and time of day.

## Comparison of router approaches

An objective comparison by architectural style so you can pick what fits your network:

| Dimension | Original XboxDownload (Desktop) | Script + Lighttpd / Proxy Template | Shell + Multi-process / Per-device Port-53 NAT | **XboxDownloadOpenWrt (Single Static Rust Daemon)** |
| :--- | :--- | :--- | :--- | :--- |
| Runtime & dependencies | Desktop app on an always-on computer | Relies on `lighttpd` / `nginx`, `curl`, script runtimes, etc. | Multiple shell scripts wiring external DNS / HTTP / probe binaries | Single static musl binary `xboxdownloadd` + `rustls`; core package only depends on `nftables`, `kmod-nft-nat`, `ca-bundle` |
| Memory / process footprint | Resident desktop application | Multiple resident service daemons | Multiple processes plus frequent subshell spawns | ~2.2 MB binary, ~3 MB resident RAM, single async process, near-zero idle CPU |
| Device coverage & setup | Point each console's DNS at the computer | Usually requires maintaining rules or templates by hand | Often requires listing each target device IP / MAC | Every console and PC using the router DNS works automatically with zero client setup |
| Port 80 & port 53 intrusion | Occupies port 80 on the computer | Often conflicts with uhttpd on port 80 or moves the web UI | Per-device port-53 NAT hijacking can clash with existing DNS stacks | Port 80 stays free (LAN `/32` alias IP + dedicated nftables DNAT) and no port-53 NAT (exact `dnsmasq` fragment); removed cleanly on stop |
| Speed testing & auto-selection | Manual test in the desktop UI | Requires custom cron jobs and config rewrites | Depends on script; often lacks hysteresis or active-download deferral | Built-in two-stage test + scheduler: same-batch comparison, ≥20% switch threshold, early replace <5 MB/s, defers active downloads, keeps old IP on failure |
| Windows Update & proxy coexistence | Depends on desktop DNS rules | Broad rules or template edits can break OS updates and need manual proxy tuning | Port-53 NAT can bypass SmartDNS / AdGuardHome / OpenClash | Unconfigured groups are never hijacked so Windows Update keeps its resolver chain; existing plugins stay untouched and local upstreams are followed automatically |
| IPv6 handling | Depends on desktop settings | Manual AAAA blocking rules | Often requires global or manual IPv6 filtering | Per-group `ipv4` / `ipv6` / `dual` with empty `NOERROR` suppression for non-target records, plus optional per-MAC block |
| End-to-end verification | Manual observation | Manual `nslookup` / `curl` | Usually only checks if a process is running | One-click 7-step live-path self-check (including `dnsmasq:53` and alias IP `:80` DNAT) plus in-memory redirect log |

The original [XboxDownload](https://github.com/skydevil88/XboxDownload) offers a broader toolset (such as more platforms and desktop utilities). This project focuses strictly on low-friction, router-side download forwarding and automatic node selection for Xbox and Microsoft Store, and thanks the upstream authors and maintainers for the rules and IP databases.

### Technical details

<details>
<summary><b>Compact build and zero extra runtime dependencies</b></summary>

- Release builds enable `opt-level = "z"`, LTO, `strip` and `panic = "abort"` to fit small-flash routers comfortably.
- HTTPS speed tests and IP list sync use `rustls` with bundled WebPKI roots; `rpcd` invokes `xboxdownloadd ctl` directly over the Unix socket, avoiding `socat`, `python3` or `nc -U`.
- Locking polls `flock -n`, which stock BusyBox `flock` provides, avoiding package conflicts with `util-linux flock`.

</details>

<details>
<summary><b>Non-invasive integration and exact domain scope</b></summary>

- Matches only 12 download redirect hosts (10 core + 2 legacy `dlassets`), 4 SRV fallback hosts and the `.cn` download hosts of CDN groups that already have a selected IP (or enabled Akamai fallback) — never broad wildcards like `xboxlive.com`.
- All firewall rules (DNAT and optional per-MAC IPv6 block) live inside an isolated `table inet xboxdownload`, leaving `/etc/config/uhttpd`, the fw4 main table, SmartDNS and AdGuardHome untouched.
- `dnsmasq` restarts once only when the fragment is added, modified or removed; routine node switches send `SIGHUP` to flush cache without interrupting active queries.

</details>

<details>
<summary><b>Upstream detection, firmware portability and upgrades</b></summary>

- `upstream_dns` defaults to empty: startup prefers a global dnsmasq `server=` entry (such as local SmartDNS on a non-53 port), then a WAN DNS server, and finally `223.5.5.5:53`. LuCI previews the detected choice and accepts manual overrides.
- Both startup checks and suggestions enforce the same all-interface loop guard (canonicalizing IPv4-mapped IPv6 addresses), rejecting any endpoint pointing at the listener or any router address on port 53.
- Automatically discovers active `dnsmasq` `conf-dir` layouts on OpenWrt 23.05 (`/tmp/dnsmasq.d`) and 24.10 / 25.12 (`/tmp/dnsmasq.<cfg>.d`), including multi-instance setups and derivatives like FriendlyWrt and ImmortalWrt.
- Custom IP lists live in `/etc/xboxdownload/` and are registered in `keep.d` by the package so they survive sysupgrade.

</details>

## Screenshots

> Screenshots below use anonymized sample data.

### Overview and 7-step end-to-end self-check

Shows service status, current selected nodes and speeds for all 4 CDN groups, the 7-step live-path self-check and recent redirect logs.

<img src="docs/screenshots/overview.png" alt="XboxDownloadOpenWrt LuCI Overview page" width="100%" />

### Two-stage node speed test and one-click apply

Runs concurrent TCP pre-filtering followed by HTTP Range throughput tests, reporting latency, speed (MB/s) and HTTP 206 status with filtering, sorting and one-click apply.

<img src="docs/screenshots/speedtest.png" alt="XboxDownloadOpenWrt LuCI Node speed test page" width="100%" />

### Settings and automatic upstream DNS preview

Includes free LAN alias IP suggestion, automatic upstream DNS detection (e.g. local SmartDNS), scheduled speed-test intervals and hysteresis switching policy.

<img src="docs/screenshots/settings.png" alt="XboxDownloadOpenWrt LuCI Settings page" width="100%" />

### Mobile responsive view

Check status, run speed tests and switch nodes right from a phone browser.

<p align="center">
  <img src="docs/screenshots/mobile.png" alt="XboxDownloadOpenWrt mobile responsive view" width="360" />
</p>

## How it works

```mermaid
flowchart TB
    client["Xbox / PC (uses router DNS)"]

    subgraph dns_plane["Exact DNS forwarding & direct download"]
        dnsmasq["dnsmasq :53 (fragment xboxdownload.conf)"]
        upstream["Existing upstream (SmartDNS / AdGuardHome / ISP DNS)"]
        xbd_dns["xboxdownloadd DNS :5353"]
        cdn["Selected domestic CDN node"]
    end

    subgraph http_plane["HTTP 302 redirect (uhttpd keeps port 80)"]
        alias["LAN /32 alias IP :80"]
        nft["Isolated table inet xboxdownload (DNAT)"]
        xbd_http["xboxdownloadd HTTP :18080"]
    end

    subgraph auto_loop["Unattended background scheduling loop"]
        sync["Scheduled IP sync (GitHub / jsDelivr / custom)"]
        test["Two-stage test (TCP pre-filter + HTTP Range)"]
        policy["Hysteresis & deferral (switch >=20% or <5 MB/s)"]
    end

    client -->|"DNS query"| dnsmasq
    dnsmasq -->|"Ordinary domains & unconfigured groups"| upstream
    dnsmasq -->|"12 redirect + 4 SRV + selected .cn hosts"| xbd_dns
    xbd_dns -.->|"A = alias IP / AAAA & SRV = empty NOERROR"| client

    client -->|"HTTP :80 (international host)"| alias
    alias --> nft
    nft --> xbd_http
    xbd_http -.->|"302 Location to .cn (same path)"| client

    xbd_dns -.->|".cn = fastest measured node IP"| client
    client -->|"Direct game download (bypasses router)"| cdn

    sync --> test
    test --> policy
    policy -->|"Atomic apply + SIGHUP dnsmasq"| xbd_dns
```

- Redirect hosts answer `A` with the alias IP and empty `NOERROR` for `AAAA`, `HTTPS` and `SVCB`. The 4 designated SRV fallback hosts receive empty answers so downloads do not fall back to overseas nodes mid-way.
- Legacy `dlassets` requests are redirected to `dlassets.xboxlive.cn`. The Xbox App uses its own download hosts and has its own group.
- Four node groups: CN1, CN2, Xbox App and Akamai (Akamai is disabled by default and can serve as a fallback for the other three).
- Optional manual DNS mode: no `dnsmasq` fragment is written; LuCI generates exact SmartDNS, AdGuardHome or dnsmasq rules to copy. Copy them again after a group first gets a node or the set of forwarded groups changes.
- Optional per-MAC IPv6 block: use it only when a specific device keeps using cached IPv6 routes.

The full domain list, UCI options, runtime JSON and ubus API are documented in the [architecture & API contract](docs/ARCHITECTURE.md).

## Compatibility and architectures

| Item | Requirement |
| :--- | :--- |
| Firmware | OpenWrt 23.05 / 24.10 (`opkg` / `.ipk`) and 25.12 (`apk` / `.apk`), plus derivatives such as FriendlyWrt and ImmortalWrt; fw4 (nftables) firewall required |
| Dependencies | `nftables` (shipped with fw4 firmware), `kmod-nft-nat`, `ca-bundle`; the LuCI app needs `luci-base` (which provides `ucode`) |
| Clients | Must use the DNS server handed out by the router; DoH / DoT enabled on a device or browser bypasses forwarding |

Releases include core packages (`.ipk` / `.apk`) and static binaries for the architectures below. The LuCI app and Chinese language pack are architecture-independent (`_all.ipk` / `_all.apk`) and work everywhere.

| `uname -m` | Typical devices | Release package arch | Static binary |
| :--- | :--- | :--- | :--- |
| `aarch64` | Rockchip, MediaTek Filogic, Amlogic and other ARM64 routers | `aarch64_generic` | `xboxdownloadd-aarch64-unknown-linux-musl` |
| `x86_64` | x86 soft routers and virtual machines | `x86_64` | `xboxdownloadd-x86_64-unknown-linux-musl` |
| `armv7l` | IPQ40xx and other ARMv7 hard-float routers | `arm_cortex-a7_neon-vfpv4` | `xboxdownloadd-armv7-unknown-linux-musleabihf` |
| `mips` (little-endian MT7621) | MT7621 routers | `mipsel_24kc` | `xboxdownloadd-mipsel-unknown-linux-musl` |

Run `opkg print-architecture` (23.05 / 24.10) or `apk --print-arch` (25.12) to see which package architectures your firmware accepts. If the release architecture is missing (for example an ARM64 device that lists `aarch64_cortex-a53`), the CPU instruction set is the same but the package label differs: the one-line `install.sh` script automatically falls back to the static binary path, or you can use [manual static binary deployment](#option-3-deploy-the-static-binary-manually) below or build with the SDK for your target as described in the [development guide](docs/DEVELOPMENT.md). Big-endian MIPS (such as ath79) has no release package yet.

## Installation

### Option 1: One-line automatic installer (recommended)

Run this in the router's SSH session. The script detects `apk` (OpenWrt 25.12) or `opkg` (OpenWrt 23.05 / 24.10) and the package architecture, verifies `SHA256SUMS` before installing the core package, LuCI app and Simplified Chinese pack, and automatically falls back to the static binary when no matching package exists for a release or architecture label:

```sh
script=$(mktemp /tmp/xbd-install.XXXXXX) &&
curl -fsSL -o "$script" https://raw.githubusercontent.com/kamingchan/XboxDownloadOpenWrt/main/install.sh &&
sh "$script" && rm -f "$script"
```

<details>
<summary><b>Common options (mirror, dry-run, core-only, uninstall)</b></summary>

```sh
# Preview detected package manager, architecture, files and actions without writing
sh "$script" --dry-run

# Use a GitHub download proxy prefix (replace with a mirror you trust)
sh "$script" --mirror https://gh-proxy.com/

# Pin a version, skip the Chinese pack, or install core daemon only (no LuCI)
sh "$script" --version v0.1.0 --no-zh
sh "$script" --no-luci

# Clean uninstall (preserves /etc/config/xboxdownload and /etc/xboxdownload/)
sh "$script" --uninstall
```

If `curl` is not installed on the router, replace `curl -fsSL -o "$script"` with `uclient-fetch -O "$script"` or `wget -qO "$script"`. The script never touches WAN, `/etc/config/network`, `/etc/config/uhttpd`, `fw4`, `kernel`, or existing `kmod-*` packages.

</details>

### Option 2: Install IPK / APK packages manually

1. From the [Releases](https://github.com/kamingchan/XboxDownloadOpenWrt/releases) page, download matching versions of:
   - the core package `xboxdownload_<version>_<package-arch>.ipk` (or `.apk`)
   - the LuCI app `luci-app-xboxdownload_<version>_all.ipk` (or `.apk`)
   - optionally the Chinese language pack `luci-i18n-xboxdownload-zh-cn_<version>_all.ipk` (or `.apk`)

   Verify the files against the release `SHA256SUMS`.
2. Upload them to `/tmp` on the router and run the commands for your package manager in the router's SSH session (replace `<package-arch>` with the value from the table above):

```sh
# OpenWrt 23.05 / 24.10 (opkg)
opkg update
opkg install /tmp/xboxdownload_*_<package-arch>.ipk /tmp/luci-app-xboxdownload_*_all.ipk
opkg install /tmp/luci-i18n-xboxdownload-zh-cn_*_all.ipk   # optional: Chinese UI
/etc/init.d/rpcd reload
```

```sh
# OpenWrt 25.12 (apk)
apk update
apk add --allow-untrusted /tmp/xboxdownload_*_<package-arch>.apk /tmp/luci-app-xboxdownload_*_all.apk
apk add --allow-untrusted /tmp/luci-i18n-xboxdownload-zh-cn_*_all.apk   # optional: Chinese UI
/etc/init.d/rpcd reload
```

### Option 3: Deploy the static binary manually

Use this when the package architecture label does not match or you prefer not to use opkg. On your computer, download `xboxdownloadd-<target-triple>` for your architecture and check out the source at the **same tag** (it provides `data/` and the scripts under `openwrt/`). From the repository root:

```sh
router=root@192.168.1.1            # replace with your router address
bin=xboxdownloadd-aarch64-unknown-linux-musl   # replace with your architecture
ssh "$router" 'mkdir -p /tmp/xbd-install'
# Recent OpenSSH needs -O to talk to OpenWrt's Dropbear
scp -O -r "$bin" data openwrt/xboxdownload/files "$router:/tmp/xbd-install/"
```

Then install the core files on the router, keeping any existing configuration and adding the custom IP directory to upgrade backups:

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

On a router that already has LuCI, copy the interface from the repository root on your computer (English UI; the Chinese language pack comes from the SDK build or the release IPK):

```sh
scp -O -r openwrt/luci-app-xboxdownload/htdocs/* "$router:/www/"
scp -O -r openwrt/luci-app-xboxdownload/root/usr/* "$router:/usr/"
ssh "$router" 'chmod 755 /usr/libexec/rpcd/luci.xboxdownload && rm -f /tmp/luci-indexcache.* && /etc/init.d/rpcd reload'
```

To build IPKs or cross-compile the binary yourself, see the [development guide](docs/DEVELOPMENT.md).

## First-time setup

1. Log in to LuCI again and open **Services → Xbox Download → Settings**.
2. Keep the default **Automatic dnsmasq forwarding** and **LAN alias IP** modes, check the LAN interface name (usually `br-lan`) and click **Suggest LAN address**. Make sure the address is outside the DHCP pool and not assigned to a sleeping device.
3. Leave **Fallback DNS server** empty to follow the dnsmasq upstream automatically. To pin a resolver, choose one from the list or enter `IPv4:port` or `[IPv6]:port`. Clear a saved address and apply to restore automatic selection.
4. Tick **Enable service**, then save and apply.
5. Open **Node speed test**, test the CN1, CN2 and Xbox App groups and click **Apply** on the fastest node (or wait for the scheduled test).
6. Back on **Overview**, click **Run end-to-end check**. In the default mode all 7 checks should pass.
7. Start a download on the Xbox or PC and confirm the client IP, Host, path and redirect target in the Overview log; entries created by the router self-check come from the router itself, so tell them apart from real downloads.

For typical hardware and more complex topologies (single-port soft routers, coexisting SmartDNS, main router + side router, multiple VLANs or dual-stack IPv6), see the [deployment cases](docs/CASES.md).

## Speed tests and daily use

**Node speed test** measures TCP latency first, then runs HTTP Range downloads against the shortlisted nodes. Speed is shown in MB/s and latency in ms. Results can be filtered by ISP, region or note, sorted by speed or latency and applied with one click. The `speed_mbps`, `last_speed_mbps` and `min_speed_mbps` fields are all in **MB/s (megabytes per second)**.

**Scheduled speed tests** are enabled by default: every 12 hours, preferably at 04:00 local time; deferred if a download redirect happened in the last 15 minutes; a healthy node is replaced only by one at least 20% faster; a failed node or one below 5 MB/s is replaced early; a fully failed run keeps the selected IP. Applying a node updates the running state, persists UCI and flushes the dnsmasq cache. Concurrency, candidate count, range size, timeouts and the IP list sync mirror (GitHub Raw, jsDelivr or a custom URL) are adjustable on the Settings page.

Useful commands:

```sh
ubus call luci.xboxdownload status
ubus call luci.xboxdownload self_check
ubus call luci.xboxdownload logs '{"limit":10}'
logread -e xboxdownload
```

## Quick Deployment for AI Agents

> This section is for AI coding assistants (Claude Code, Codex, OpenClaw and others) operating a router on the user's behalf. Run every command in the **router's SSH session** unless marked "on the computer". Each step has a checkable expected result; if a result does not match, stop and report to the user instead of guessing or forcing ahead.

### 0. Boundaries

- Modify only `/etc/config/xboxdownload` and the files installed by the packages. **Do not** modify `/etc/config/uhttpd`, `/etc/config/firewall`, `/etc/config/dhcp`, or SmartDNS / AdGuardHome configuration.
- The alias IP must be inside the LAN subnet, outside the DHCP pool and currently unused. Ask the user when unsure.
- The upstream DNS must not point at the router's own port 53 or at the daemon port (5353 by default); the init script refuses to start otherwise.

### 1. Preflight checks

```sh
cat /etc/openwrt_release                     # DISTRIB_RELEASE should be 23.05.x, 24.10.x or 25.12.x
uname -m                                     # aarch64 / x86_64 / armv7l / mips
apk --print-arch 2>/dev/null || opkg print-architecture   # accepted package architectures
command -v nft fw4 ucode jsonfilter          # all four should exist (ucode comes with LuCI)
ls /var/etc/dnsmasq.conf.*                   # at least one running dnsmasq instance
ubus call network.interface.lan status | jsonfilter -e '@.l3_device' -e '@["ipv4-address"][0].address'
uci -q get dhcp.lan.start; uci -q get dhcp.lan.limit   # DHCP pool range
df -h /overlay                               # more than 4 MB free
```

### 2. Architecture mapping

| `uname -m` | `apk --print-arch` / `opkg print-architecture` contains | Use |
| :--- | :--- | :--- |
| `aarch64` | `aarch64_generic` | `xboxdownload_*_aarch64_generic.{ipk,apk}` |
| `aarch64` | another `aarch64_*` | static binary `xboxdownloadd-aarch64-unknown-linux-musl` |
| `x86_64` | `x86_64` | `xboxdownload_*_x86_64.{ipk,apk}` |
| `armv7l` | `arm_cortex-a7_neon-vfpv4` | `xboxdownload_*_arm_cortex-a7_neon-vfpv4.{ipk,apk}` |
| `armv7l` | another hard-float `arm_*` | static binary `xboxdownloadd-armv7-unknown-linux-musleabihf` |
| `mips` | `mipsel_24kc` | `xboxdownload_*_mipsel_24kc.{ipk,apk}` |

The LuCI app and the Chinese pack are always the `_all.{ipk,apk}` files. You can preview with `install.sh --dry-run` and install with `install.sh`; full steps are under [Installation](#installation).

### 3. Minimal UCI configuration

```sh
LAN_DEV=$(ubus call network.interface.lan status | jsonfilter -e '@.l3_device')
# With the LuCI app installed the router can suggest a free address; otherwise pick a free one outside the DHCP pool
ubus call luci.xboxdownload suggest_alias_ip "{\"lan_device\":\"$LAN_DEV\"}"

uci set xboxdownload.main.lan_device="$LAN_DEV"
uci set xboxdownload.main.alias_ip='192.168.1.253'      # replace with the confirmed free address
uci set xboxdownload.main.enabled='1'
uci commit xboxdownload
/etc/init.d/xboxdownload enable
/etc/init.d/xboxdownload restart
```

### 4. Select nodes

```sh
ubus call luci.xboxdownload speedtest_start '{"group":"xbox_cn1","auto_apply":true}'
ubus call luci.xboxdownload speedtest_status          # repeat until "running": false
# Repeat for xbox_cn2 and xbox_app; only one speed test can run at a time
ubus call luci.xboxdownload status                    # groups.*.selected_ipv4 should now be set
```

### 5. Acceptance

```sh
ubus call luci.xboxdownload self_check
```

Expect `"all_passed": true` with 7 checks in the default mode: `dns_redirect_a`, `dns_redirect_aaaa`, `dns_srv_block`, `http_redirect`, `http_dlassets_redirect`, `dnsmasq_redirect_a`, `http_alias_redirect`. Then run:

```sh
nft list table inet xboxdownload                       # DNAT rules exist
ip -4 addr show dev "$LAN_DEV" | grep "$(uci get xboxdownload.main.alias_ip)/32"
ls /tmp/dnsmasq*.d/xboxdownload.conf                   # fragment installed
nslookup xvcf1.xboxlive.com 127.0.0.1                  # answers with the alias IP
```

On a LAN client (optional, requires the user): `curl -sD - -o /dev/null http://xvcf1.xboxlive.com/Z/routing/extraextralarge.txt` should return `302` with `Location` pointing to `http://assets1.xboxlive.cn/...`.

### 6. Rollback

```sh
/etc/init.d/xboxdownload stop          # removes alias IP, nftables table and dnsmasq fragment
/etc/init.d/xboxdownload disable
uci set xboxdownload.main.enabled='0' && uci commit xboxdownload
# Full removal (optional; or run sh install.sh --uninstall)
opkg remove luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload   # OpenWrt 23.05 / 24.10
apk del luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload       # OpenWrt 25.12
# Verify the rollback
nft list table inet xboxdownload 2>&1 | grep -q 'No such file' && echo 'nft clean'
ls /tmp/dnsmasq*.d/xboxdownload.conf 2>/dev/null || echo 'dnsmasq clean'
```

### 7. Quick diagnosis

| Symptom | Check |
| :--- | :--- |
| Service does not start | `logread -e xboxdownload`: usually an empty or invalid `alias_ip`, a looping `upstream_dns` or a port conflict |
| `dnsmasq_redirect_a` fails | dnsmasq `conf-dir` was not found, or DNS rebind protection blocked the private answer; inspect `conf-dir=` in `/var/etc/dnsmasq.conf.*` |
| `http_alias_redirect` fails | A network reload removed the alias IP, or the nftables table is missing; run `/etc/init.d/xboxdownload restart` |
| Self-check passes but the console is not redirected | The client does not use the router DNS or has DoH enabled; check `logs` for entries from that client |

## Troubleshooting

If the self-check passes but real clients are not redirected, run `nslookup xvcf1.xboxlive.com <router address>` from a computer on the same LAN, then `curl -sD - -o /dev/null http://xvcf1.xboxlive.com/Z/routing/extraextralarge.txt` to confirm the 302 and its Location. Common causes:

- The console or PC uses custom DNS or DoH / DoT and bypasses the router's dnsmasq.
- A transparent proxy or side router upstream takes over DNS; see the [deployment cases](docs/CASES.md).
- In custom HTTP port mode, you must make sure TCP port 80 traffic to the target IPv4 address reaches the listener.

## Disable and uninstall

- Temporarily disable: untick **Enable service** in LuCI and apply, or run `/etc/init.d/xboxdownload stop`.
- One-line uninstall: run `sh install.sh --uninstall` (automatically handles `apk`, `opkg`, or manual static-binary installs and clears LuCI cache).
- Manual uninstall: `opkg remove luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload` (23.05 / 24.10) or `apk del luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload` (25.12). `/etc/config/xboxdownload` and custom IP lists in `/etc/xboxdownload/` are kept; delete them manually when no longer needed.

## Privacy

This project has **zero telemetry**: speed-test results, node IPs, client information and redirect logs are never collected or reported, and logs stay in router memory. To function, the router makes the following outbound connections, all of which you control:

| Connection | Purpose | How to disable or replace |
| :--- | :--- | :--- |
| `skydevil88/XboxDownload` IP lists on GitHub Raw / jsDelivr | Scheduled sync of candidate node lists | Disable IP list sync on the Settings page, or use a custom mirror URL |
| `xbox.skydevil.xyz` package URL resolver | Fetches a real package URL for Xbox App speed tests | Set a custom test URL for that group; falls back to TCP RTT ranking when unreachable |
| Candidate CDN nodes | TCP latency and HTTP Range download tests | Disable scheduled speed tests |
| Fallback upstream DNS (`upstream_dns`) | Resolves records of managed hosts that are not rewritten | Defaults to the dnsmasq upstream, then WAN DNS, then `223.5.5.5:53`. Enter a trusted resolver to pin it |

## FAQ

<details>
<summary>Does it affect Windows Update or other Microsoft services?</summary>

Only exact Xbox and Microsoft Store download hostnames are taken over. A CDN group whose hostnames are shared with other services is taken over only after you select a node for it; until then those requests use your existing DNS as usual.

</details>

<details>
<summary>Does it take port 80 or break the LuCI login?</summary>

No. The default mode uses a dedicated LAN `/32` alias IP, and only port 80 traffic to that address is DNATed to the daemon. Port 80 on the router's own LAN IP is still served by uhttpd.

</details>

<details>
<summary>I already use SmartDNS / AdGuardHome / OpenClash / ShellCrash. Will it still work?</summary>

Yes. Their configuration is never modified. When dnsmasq remains the DNS entry point for LAN clients, use the default automatic forwarding. If clients talk to AdGuardHome or another DNS directly, switch to manual mode and copy the generated rules. For OpenClash / Mihomo and ShellCrash / sing-box FakeIP exclusions, zero-proxy-traffic direct download rules and optional cover/auth snippets, see the [deployment cases (transparent proxy coexistence)](docs/CASES.md#case-3-main-router-plus-side-router-transparent-proxy--openclash--sing-box).

</details>

<details>
<summary>Is OpenWrt 25.12 (apk package manager) supported?</summary>

Yes. The release workflow builds both OpenWrt 23.05 `.ipk` and OpenWrt 25.12 `.apk` packages (for all four architectures plus `all` LuCI packages). `install.sh` automatically detects `apk` and installs matching `.apk` packages, falling back to static-binary deployment for earlier releases without `.apk` assets.

</details>

## Documentation map

| Document | Audience | Content |
| :--- | :--- | :--- |
| [README.md](README.md) / [README_EN.md](README_EN.md) | End users and their AI agents | Installation, setup, usage, troubleshooting |
| [docs/CASES.md](docs/CASES.md) | End users | Anonymized hardware and network topology cases |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Developers | Domain rules, UCI / JSON / ubus contracts |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Developers | Build, cross-compilation, SDK packaging, testing and debugging |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Contributors | Issue / PR guidelines and checklist |
| [AGENTS.md](AGENTS.md) | AI agents and developers extending the project | Repository layout, architecture invariants and verification commands |

## Credits and license

- Domain rules, the speed-testing approach and IP databases come from [skydevil88/XboxDownload](https://github.com/skydevil88/XboxDownload). Many thanks to its authors and maintainers.
- This project is released under the [GNU General Public License v3.0 or later (GPL-3.0-or-later)](LICENSE).
- Xbox, Xbox Series X|S, Xbox One, Microsoft Store and PC Game Pass are trademarks of Microsoft. This project is not affiliated with Microsoft.
