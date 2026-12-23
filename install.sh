#!/bin/sh
# One-click installer and uninstaller for XboxDownloadOpenWrt (POSIX sh / BusyBox ash).
set -eu

REPO='kamingchan/XboxDownloadOpenWrt'
GITHUB_BASE='https://github.com'
API_BASE='https://api.github.com'

VERSION=''
MIRROR=''
MODE='auto'
NO_LUCI=0
NO_ZH=0
DRY_RUN=0
UNINSTALL=0
SKIP_VERIFY=0

WORK_DIR=''
DOWNLOADER=''
PKG_MGR=''
PKG_EXT=''
PKG_ARCHS=''
ARCH_MATCHED=''
UNAME_ARCH=''
RUST_TARGET=''
EFFECTIVE_MODE=''
FALLBACK_REASON=''

CORE_FILE=''
CORE_SUM=''
LUCI_FILE=''
LUCI_SUM=''
ZH_FILE=''
ZH_SUM=''

CORE_REMOVED=0
LUCI_REMOVED=0
ZH_REMOVED=0

log() {
	printf '%s\n' "$*"
}

warn() {
	printf 'WARN: %s\n' "$*" >&2
}

die() {
	printf 'ERROR: %s\n' "$*" >&2
	exit 1
}

cleanup() {
	if [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ]; then
		rm -rf "$WORK_DIR"
	fi
}

usage() {
	cat <<'EOF'
Usage: install.sh [OPTIONS]

Install or uninstall XboxDownloadOpenWrt on OpenWrt routers.

Options:
  --version <tag>        Release tag to install (e.g. v0.1.0); defaults to latest
  --mirror <prefix>      GitHub download proxy prefix (e.g. https://gh-proxy.com/)
  --mode <auto|pkg|binary>
                         Install mode (default: auto; falls back to static binary
                         when no matching .apk/.ipk exists for this device)
  --no-luci              Install core package/daemon only (skip LuCI UI)
  --no-zh                Skip Simplified Chinese language pack
  --skip-verify          Skip SHA256 verification (required only if sha256sum is missing)
  --dry-run              Show detected environment, files, and actions without writing
  --uninstall            Stop, disable, and remove XboxDownloadOpenWrt
                         (preserves /etc/config/xboxdownload and /etc/xboxdownload/)
  -h, --help             Show this help message and exit
EOF
}

valid_version_tag() {
	case "$1" in
		''|.*|*'..'*|*[!A-Za-z0-9._+-]*) return 1 ;;
		*) return 0 ;;
	esac
}

normalize_mirror() {
	local raw
	raw="$1"
	case "$raw" in
		'')
			MIRROR=''
			;;
		*[[:space:]]*)
			die "Invalid --mirror URL (must not contain whitespace): $raw"
			;;
		http://*|https://*)
			while [ "${raw%/}" != "$raw" ]; do
				raw="${raw%/}"
			done
			case "$raw" in
				http://?*|https://?*) MIRROR="${raw}/" ;;
				*) die "Invalid --mirror URL (missing host): $1" ;;
			esac
			;;
		*)
			die "Invalid --mirror URL (must start with http:// or https://): $raw"
			;;
	esac
}

parse_args() {
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--version)
				[ "$#" -ge 2 ] || die 'Missing value for --version'
				VERSION="$2"
				valid_version_tag "$VERSION" || die "Invalid version tag: $VERSION"
				shift 2
				;;
			--version=*)
				VERSION="${1#--version=}"
				valid_version_tag "$VERSION" || die "Invalid version tag: $VERSION"
				shift
				;;
			--mirror)
				[ "$#" -ge 2 ] || die 'Missing value for --mirror'
				normalize_mirror "$2"
				shift 2
				;;
			--mirror=*)
				normalize_mirror "${1#--mirror=}"
				shift
				;;
			--mode)
				[ "$#" -ge 2 ] || die 'Missing value for --mode'
				MODE="$2"
				shift 2
				;;
			--mode=*)
				MODE="${1#--mode=}"
				shift
				;;
			--no-luci)
				NO_LUCI=1
				NO_ZH=1
				shift
				;;
			--no-zh)
				NO_ZH=1
				shift
				;;
			--skip-verify)
				SKIP_VERIFY=1
				shift
				;;
			--dry-run)
				DRY_RUN=1
				shift
				;;
			--uninstall)
				UNINSTALL=1
				shift
				;;
			-h|--help)
				usage
				exit 0
				;;
			*)
				die "Unknown option: $1 (try --help)"
				;;
		esac
	done

	case "$MODE" in
		auto|pkg|binary) ;;
		*) die "Invalid --mode value: $MODE (expected auto, pkg, or binary)" ;;
	esac
}

init_work_dir() {
	if command -v mktemp >/dev/null 2>&1; then
		WORK_DIR=$(mktemp -d /tmp/xbd-install.XXXXXX)
	else
		WORK_DIR="/tmp/xbd-install.$$"
		(umask 077 && mkdir "$WORK_DIR") || die "Failed to create temporary directory: $WORK_DIR"
	fi
}

detect_downloader() {
	if command -v curl >/dev/null 2>&1; then
		DOWNLOADER='curl'
	elif command -v uclient-fetch >/dev/null 2>&1; then
		DOWNLOADER='uclient-fetch'
	elif command -v wget >/dev/null 2>&1; then
		DOWNLOADER='wget'
	else
		die 'No downloader found (need curl, uclient-fetch, or wget)'
	fi
}

fetch_url() {
	local url dest timeout
	url="$1"
	dest="$2"
	timeout="${3:-180}"
	case "$DOWNLOADER" in
		curl)
			curl -fsSL --connect-timeout 15 --max-time "$timeout" -o "$dest" "$url"
			;;
		uclient-fetch)
			uclient-fetch -q -T "$timeout" -O "$dest" "$url"
			;;
		wget)
			wget -q -T "$timeout" -O "$dest" "$url"
			;;
	esac
}

detect_pkg_mgr() {
	if command -v apk >/dev/null 2>&1; then
		PKG_MGR='apk'
		PKG_EXT='apk'
	elif command -v opkg >/dev/null 2>&1; then
		PKG_MGR='opkg'
		PKG_EXT='ipk'
	else
		PKG_MGR=''
		PKG_EXT=''
	fi
}

detect_pkg_archs() {
	PKG_ARCHS=''
	case "$PKG_MGR" in
		apk)
			PKG_ARCHS=$(apk --print-arch 2>/dev/null | awk 'NF >= 1 { print $1 }' || true)
			;;
		opkg)
			PKG_ARCHS=$(opkg print-architecture 2>/dev/null | awk '
				$1 == "arch" && $2 != "all" && $2 != "noarch" {
					prio = ($3 ~ /^[0-9]+$/) ? $3 : 0
					print prio " " $2
				}
			' | sort -rn | awk '{ print $2 }' || true)
			;;
	esac
}

detect_mips_endian() {
	local rel ei
	if [ -f /etc/openwrt_release ]; then
		rel=$(sed -n 's/^DISTRIB_ARCH=//p' /etc/openwrt_release 2>/dev/null | tr -d "'\"" | awk 'NR == 1 { print }' || true)
		case "$rel" in
			mipsel*|mips64el*) printf '%s\n' 'little'; return 0 ;;
			mips_*) printf '%s\n' 'big'; return 0 ;;
		esac
	fi
	case "$PKG_ARCHS" in
		*mipsel*) printf '%s\n' 'little'; return 0 ;;
	esac
	if command -v hexdump >/dev/null 2>&1 && [ -r /bin/sh ]; then
		ei=$(hexdump -s 5 -n 1 -e '1/1 "%02x"' /bin/sh 2>/dev/null || true)
		case "$ei" in
			01) printf '%s\n' 'little'; return 0 ;;
			02) printf '%s\n' 'big'; return 0 ;;
		esac
	elif command -v od >/dev/null 2>&1 && [ -r /bin/sh ]; then
		ei=$(od -An -tx1 -j5 -N1 /bin/sh 2>/dev/null | tr -d ' \t\n' || true)
		case "$ei" in
			01) printf '%s\n' 'little'; return 0 ;;
			02) printf '%s\n' 'big'; return 0 ;;
		esac
	fi
	printf '%s\n' 'unknown'
}

detect_rust_target() {
	local endian
	UNAME_ARCH=$(uname -m 2>/dev/null || true)
	case "$UNAME_ARCH" in
		aarch64|arm64)
			RUST_TARGET='aarch64-unknown-linux-musl'
			;;
		x86_64|amd64)
			RUST_TARGET='x86_64-unknown-linux-musl'
			;;
		armv7l|armv7|armv7hl|armv7a)
			RUST_TARGET='armv7-unknown-linux-musleabihf'
			;;
		mipsel)
			RUST_TARGET='mipsel-unknown-linux-musl'
			;;
		mips)
			endian=$(detect_mips_endian)
			if [ "$endian" = 'little' ]; then
				RUST_TARGET='mipsel-unknown-linux-musl'
			else
				RUST_TARGET=''
			fi
			;;
		*)
			RUST_TARGET=''
			;;
	esac
}

github_url() {
	printf '%s%s/%s/%s\n' "$MIRROR" "$GITHUB_BASE" "$REPO" "$1"
}

resolve_latest_version() {
	local latest_url hdr_file api_file html_file tag
	latest_url=$(github_url 'releases/latest')
	hdr_file="${WORK_DIR}/latest.headers"
	api_file="${WORK_DIR}/latest.json"
	html_file="${WORK_DIR}/latest.html"
	tag=''

	if [ "$DOWNLOADER" = 'curl' ]; then
		if curl -sS -D "$hdr_file" -o /dev/null --connect-timeout 15 --max-time 30 "$latest_url" 2>/dev/null; then
			tag=$(awk '
				{ sub(/\r$/, "") }
				tolower($0) ~ /^location:/ {
					loc = $0
					sub(/^[^:]*:[ \t]*/, "", loc)
					idx = index(loc, "/releases/tag/")
					if (idx > 0) {
						t = substr(loc, idx + 14)
						sub("[/?# \t].*$", "", t)
					}
				}
				END { if (t != "") print t }
			' "$hdr_file")
		fi
	fi

	if ! valid_version_tag "$tag" && [ -n "$MIRROR" ]; then
		tag=''
		if fetch_url "$latest_url" "$html_file" 30 2>/dev/null; then
			tag=$(awk -v needle="/${REPO}/releases/tag/" '
				{
					idx = index($0, needle)
					if (idx > 0) {
						s = substr($0, idx + length(needle))
						if (match(s, /^[A-Za-z0-9._+-]+/)) {
							print substr(s, 1, RLENGTH)
							exit
						}
					}
				}
			' "$html_file")
		fi
	fi

	if ! valid_version_tag "$tag"; then
		tag=''
		if fetch_url "${API_BASE}/repos/${REPO}/releases/latest" "$api_file" 30 2>/dev/null; then
			if command -v jsonfilter >/dev/null 2>&1; then
				tag=$(jsonfilter -i "$api_file" -e '@.tag_name' 2>/dev/null || true)
			fi
			if ! valid_version_tag "$tag"; then
				tag=$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$api_file" | awk 'NR == 1 { print }')
			fi
		fi
	fi

	if ! valid_version_tag "$tag"; then
		die 'Failed to resolve latest release tag; specify --version <tag> (and --mirror <prefix> if needed)'
	fi
	VERSION="$tag"
}

lookup_asset() {
	local sums_file kind arch ext
	sums_file="$1"
	kind="$2"
	arch="$3"
	ext="$4"
	awk -v kind="$kind" -v arch="$arch" -v ext="$ext" '
		{
			sub(/\r$/, "")
			if (NF < 2) next
			sum = tolower($1)
			name = $2
			sub(/^\*/, "", name)
			sub(/^\.\//, "", name)
			if (length(sum) != 64 || sum !~ /^[0-9a-f]+$/) next
			if (name !~ /^[A-Za-z0-9._+-]+$/ || name ~ /^\./) next
			matched = 0
			if (kind == "core") {
				prefix = "xboxdownload_"
				suffix = "_" arch "." ext
				if (index(name, prefix) == 1 && length(name) > length(prefix) + length(suffix)) {
					tail = substr(name, length(name) - length(suffix) + 1)
					mid = substr(name, length(prefix) + 1, length(name) - length(prefix) - length(suffix))
					if (tail == suffix && index(mid, "_") == 0) matched = 1
				}
			} else if (kind == "luci") {
				prefix = "luci-app-xboxdownload_"
				suffix = "_all." ext
				if (index(name, prefix) == 1 && length(name) > length(prefix) + length(suffix)) {
					tail = substr(name, length(name) - length(suffix) + 1)
					mid = substr(name, length(prefix) + 1, length(name) - length(prefix) - length(suffix))
					if (tail == suffix && index(mid, "_") == 0) matched = 1
				}
			} else if (kind == "zh") {
				prefix = "luci-i18n-xboxdownload-zh-cn_"
				suffix = "_all." ext
				if (index(name, prefix) == 1 && length(name) > length(prefix) + length(suffix)) {
					tail = substr(name, length(name) - length(suffix) + 1)
					mid = substr(name, length(prefix) + 1, length(name) - length(prefix) - length(suffix))
					if (tail == suffix && index(mid, "_") == 0) matched = 1
				}
			} else if (kind == "binary") {
				if (name == "xboxdownloadd-" arch) matched = 1
			}
			if (matched) {
				count++
				if (count == 1) {
					out_name = name
					out_sum = sum
				}
			}
		}
		END {
			if (count == 1) {
				print out_name " " out_sum
			} else if (count > 1) {
				print "AMBIGUOUS"
				exit 2
			} else {
				exit 1
			}
		}
	' "$sums_file"
}

check_verify_tool() {
	if [ "$SKIP_VERIFY" -eq 1 ]; then
		warn 'SHA256 verification disabled via --skip-verify'
		return 0
	fi
	if ! command -v sha256sum >/dev/null 2>&1; then
		if [ "$DRY_RUN" -eq 1 ]; then
			warn 'sha256sum not found; actual installation will require sha256sum or --skip-verify'
			return 0
		fi
		die 'sha256sum is not installed; install it or pass --skip-verify to bypass checksum verification'
	fi
}

verify_file_sha256() {
	local file expected sum_line actual
	file="$1"
	expected="$2"
	if [ "$SKIP_VERIFY" -eq 1 ]; then
		warn "Skipping SHA256 verification for $file"
		return 0
	fi
	sum_line=$(sha256sum "$file")
	actual=$(printf '%s\n' "$sum_line" | awk '{ print tolower($1) }')
	if [ "$actual" != "$expected" ]; then
		die "SHA256 mismatch for $(basename "$file"): expected $expected, got $actual"
	fi
	log "Verified SHA256: $(basename "$file")"
}

resolve_pkg_assets() {
	local sums_file arch entry rc
	sums_file="$1"
	CORE_FILE=''
	CORE_SUM=''
	LUCI_FILE=''
	LUCI_SUM=''
	ZH_FILE=''
	ZH_SUM=''
	ARCH_MATCHED=''

	[ -n "$PKG_MGR" ] || return 1
	[ -n "$PKG_ARCHS" ] || return 1

	while IFS= read -r arch; do
		[ -n "$arch" ] || continue
		rc=0
		entry=$(lookup_asset "$sums_file" core "$arch" "$PKG_EXT") || rc=$?
		if [ "$rc" -eq 2 ]; then
			die "Multiple matching xboxdownload .${PKG_EXT} entries for architecture $arch in SHA256SUMS"
		fi
		if [ "$rc" -eq 0 ] && [ -n "$entry" ]; then
			ARCH_MATCHED="$arch"
			CORE_FILE="${entry%% *}"
			CORE_SUM="${entry#* }"
			break
		fi
	done <<EOF
$PKG_ARCHS
EOF

	[ -n "$CORE_FILE" ] || return 1

	if [ "$NO_LUCI" -eq 0 ]; then
		rc=0
		entry=$(lookup_asset "$sums_file" luci all "$PKG_EXT") || rc=$?
		if [ "$rc" -eq 2 ]; then
			die "Multiple matching luci-app-xboxdownload .${PKG_EXT} entries in SHA256SUMS"
		fi
		if [ "$rc" -ne 0 ] || [ -z "$entry" ]; then
			die "Core package $CORE_FILE found, but luci-app-xboxdownload .${PKG_EXT} is missing from SHA256SUMS (pass --no-luci to install core only)"
		fi
		LUCI_FILE="${entry%% *}"
		LUCI_SUM="${entry#* }"

		if [ "$NO_ZH" -eq 0 ]; then
			rc=0
			entry=$(lookup_asset "$sums_file" zh all "$PKG_EXT") || rc=$?
			if [ "$rc" -eq 2 ]; then
				die "Multiple matching luci-i18n-xboxdownload-zh-cn .${PKG_EXT} entries in SHA256SUMS"
			fi
			if [ "$rc" -eq 0 ] && [ -n "$entry" ]; then
				ZH_FILE="${entry%% *}"
				ZH_SUM="${entry#* }"
			else
				warn "Chinese language pack (.${PKG_EXT}) not found in SHA256SUMS; continuing without it"
			fi
		fi
	fi

	return 0
}

resolve_binary_asset() {
	local sums_file entry rc
	sums_file="$1"
	CORE_FILE=''
	CORE_SUM=''
	LUCI_FILE=''
	LUCI_SUM=''
	ZH_FILE=''
	ZH_SUM=''

	if [ -z "$RUST_TARGET" ]; then
		die "Unsupported CPU architecture ($UNAME_ARCH) for static binary release"
	fi
	rc=0
	entry=$(lookup_asset "$sums_file" binary "$RUST_TARGET" '') || rc=$?
	if [ "$rc" -eq 2 ]; then
		die "Multiple matching xboxdownloadd-$RUST_TARGET entries in SHA256SUMS"
	fi
	if [ "$rc" -ne 0 ] || [ -z "$entry" ]; then
		die "Static binary xboxdownloadd-$RUST_TARGET not found in $VERSION SHA256SUMS"
	fi
	CORE_FILE="${entry%% *}"
	CORE_SUM="${entry#* }"
}

select_install_plan() {
	local sums_file
	sums_file="$1"
	EFFECTIVE_MODE=''
	FALLBACK_REASON=''

	if [ "$MODE" = 'binary' ]; then
		EFFECTIVE_MODE='binary'
		resolve_binary_asset "$sums_file"
		return 0
	fi

	if resolve_pkg_assets "$sums_file"; then
		EFFECTIVE_MODE='pkg'
		return 0
	fi

	if [ -z "$PKG_MGR" ]; then
		FALLBACK_REASON='no apk/opkg package manager detected'
	elif [ -z "$PKG_ARCHS" ]; then
		FALLBACK_REASON="${PKG_MGR} returned no usable package architecture"
	else
		FALLBACK_REASON="no .${PKG_EXT} release package matching ${PKG_MGR} architecture(s): $(printf '%s\n' "$PKG_ARCHS" | awk 'NF { out = (out == "" ? $0 : out " " $0) } END { print out }')"
	fi

	if [ "$MODE" = 'pkg' ]; then
		die "Package installation unavailable (${FALLBACK_REASON}). Use --mode auto or --mode binary."
	fi

	warn "Falling back to static binary mode: ${FALLBACK_REASON}"
	EFFECTIVE_MODE='binary'
	resolve_binary_asset "$sums_file"
}

is_pkg_installed() {
	local pkg
	pkg="$1"
	case "$PKG_MGR" in
		apk)
			apk info -e "$pkg" >/dev/null 2>&1
			;;
		opkg)
			opkg status "$pkg" 2>/dev/null | grep -q '^Status:.* installed'
			;;
		*)
			return 1
			;;
	esac
}

list_missing_deps() {
	local missing
	missing=''
	if ! command -v nft >/dev/null 2>&1; then
		missing='nftables-json'
	fi
	if [ -n "$PKG_MGR" ]; then
		if ! is_pkg_installed kmod-nft-nat; then
			missing="${missing:+$missing }kmod-nft-nat"
		fi
		if ! is_pkg_installed ca-bundle; then
			missing="${missing:+$missing }ca-bundle"
		fi
		if [ "$EFFECTIVE_MODE" = 'pkg' ] && [ "$NO_LUCI" -eq 0 ] && ! is_pkg_installed luci-base; then
			missing="${missing:+$missing }luci-base"
		fi
	fi
	printf '%s\n' "$missing"
}

install_missing_deps() {
	local missing dep missing_lines
	missing="$1"
	[ -n "$missing" ] || return 0
	if [ -z "$PKG_MGR" ]; then
		warn "Missing prerequisites ($missing); install them manually because no apk/opkg was found"
		return 0
	fi
	log "Missing prerequisites detected: $missing"
	log 'Only installing missing dependencies; kernel and existing kmod-* packages will not be upgraded.'
	missing_lines=$(printf '%s\n' "$missing" | tr ' ' '\n')
	set --
	while IFS= read -r dep; do
		[ -n "$dep" ] || continue
		set -- "$@" "$dep"
	done <<EOF
$missing_lines
EOF
	case "$PKG_MGR" in
		apk)
			apk update || warn 'apk update failed; attempting installation from cached index'
			apk add "$@"
			;;
		opkg)
			opkg update || warn 'opkg update failed; attempting installation from cached index'
			opkg install "$@"
			;;
	esac
}

print_plan() {
	local pkg_arch_line
	pkg_arch_line=$(printf '%s\n' "$PKG_ARCHS" | awk 'NF { out = (out == "" ? $0 : out " " $0) } END { print out }')
	log "Version:          $VERSION"
	log "Package manager:  ${PKG_MGR:-none}"
	log "Package arch(s):  ${pkg_arch_line:-none}"
	log "CPU (uname -m):   ${UNAME_ARCH:-unknown}"
	log "Rust target:      ${RUST_TARGET:-unsupported}"
	log "Requested mode:   $MODE"
	log "Selected mode:    $EFFECTIVE_MODE${ARCH_MATCHED:+ ($PKG_MGR / $ARCH_MATCHED)}"
	if [ -n "$FALLBACK_REASON" ]; then
		log "Fallback reason:  $FALLBACK_REASON"
	fi
	log "Mirror prefix:    ${MIRROR:-none}"
	log "Downloader:       $DOWNLOADER"
	log 'Files to download:'
	log "  - $(github_url "releases/download/${VERSION}/SHA256SUMS")"
	log "  - $(github_url "releases/download/${VERSION}/${CORE_FILE}") [sha256: $CORE_SUM]"
	if [ "$EFFECTIVE_MODE" = 'pkg' ]; then
		if [ -n "$LUCI_FILE" ]; then
			log "  - $(github_url "releases/download/${VERSION}/${LUCI_FILE}") [sha256: $LUCI_SUM]"
		fi
		if [ -n "$ZH_FILE" ]; then
			log "  - $(github_url "releases/download/${VERSION}/${ZH_FILE}") [sha256: $ZH_SUM]"
		fi
		log 'Planned actions:'
		if [ "$PKG_MGR" = 'apk' ]; then
			log '  - Install missing dependencies (if any), then run: apk add --allow-untrusted <downloaded .apk files>'
		else
			log '  - Install missing dependencies (if any), then run: opkg install <downloaded .ipk files>'
		fi
	else
		if [ "$NO_LUCI" -eq 0 ]; then
			log "  - $(github_url "archive/refs/tags/${VERSION}.tar.gz") (companion scripts, IP lists, and LuCI UI)"
		else
			log "  - $(github_url "archive/refs/tags/${VERSION}.tar.gz") (companion scripts and IP lists, core only)"
		fi
		log 'Planned actions:'
		log '  - Install missing prerequisites (kmod-nft-nat / ca-bundle / nftables-json) only if absent'
		log '  - Install /usr/bin/xboxdownloadd, init/apply-ip/hotplug scripts, IP lists, and /lib/upgrade/keep.d/xboxdownload'
		log '  - Preserve existing /etc/config/xboxdownload and /etc/xboxdownload/'
		if [ "$NO_LUCI" -eq 0 ]; then
			log '  - Install LuCI UI files under /www/ and /usr/ (English UI; zh-cn pack requires .ipk/.apk or SDK build)'
		fi
	fi
	log '  - Clear /tmp/luci-indexcache*, reload rpcd, enable xboxdownload service'
}

post_install() {
	local cache
	for cache in /tmp/luci-indexcache*; do
		if [ -f "$cache" ]; then
			rm -f "$cache"
		fi
	done
	if [ -x /etc/init.d/rpcd ]; then
		/etc/init.d/rpcd reload || /etc/init.d/rpcd restart || warn 'Failed to reload rpcd'
	fi
	if [ -x /etc/init.d/xboxdownload ]; then
		/etc/init.d/xboxdownload enable || warn 'Failed to enable xboxdownload service'
	fi
	log ''
	log 'Installation complete.'
	if [ "$NO_LUCI" -eq 0 ]; then
		log 'Next steps:'
		log '  1. Re-login to LuCI and open: Services -> Xbox Download (服务 -> Xbox 下载)'
		log '  2. Choose a free LAN alias IP, enable the service, and run speed tests.'
		log '  3. Verify end-to-end health: ubus call luci.xboxdownload self_check'
	else
		log 'Next steps:'
		log '  1. Configure /etc/config/xboxdownload (lan_device, alias_ip, enabled=1).'
		log '  2. Start the service: /etc/init.d/xboxdownload start'
	fi
}

install_packages() {
	local missing core_path luci_path zh_path
	core_path="${WORK_DIR}/${CORE_FILE}"
	log "Downloading $CORE_FILE..."
	fetch_url "$(github_url "releases/download/${VERSION}/${CORE_FILE}")" "$core_path" 180 \
		|| die "Failed to download $CORE_FILE"
	verify_file_sha256 "$core_path" "$CORE_SUM"

	luci_path=''
	if [ -n "$LUCI_FILE" ]; then
		luci_path="${WORK_DIR}/${LUCI_FILE}"
		log "Downloading $LUCI_FILE..."
		fetch_url "$(github_url "releases/download/${VERSION}/${LUCI_FILE}")" "$luci_path" 180 \
			|| die "Failed to download $LUCI_FILE"
		verify_file_sha256 "$luci_path" "$LUCI_SUM"
	fi

	zh_path=''
	if [ -n "$ZH_FILE" ]; then
		zh_path="${WORK_DIR}/${ZH_FILE}"
		log "Downloading $ZH_FILE..."
		fetch_url "$(github_url "releases/download/${VERSION}/${ZH_FILE}")" "$zh_path" 180 \
			|| die "Failed to download $ZH_FILE"
		verify_file_sha256 "$zh_path" "$ZH_SUM"
	fi

	missing=$(list_missing_deps)
	if [ -n "$missing" ]; then
		log "Missing dependencies to be fetched from feeds: $missing"
		log 'Only missing dependencies will be installed; kernel and existing kmod-* packages will not be upgraded.'
		if [ "$PKG_MGR" = 'apk' ]; then
			apk update || warn 'apk update failed; attempting local installation'
		else
			opkg update || warn 'opkg update failed; attempting local installation'
		fi
	fi

	set -- "$core_path"
	if [ -n "$luci_path" ]; then
		set -- "$@" "$luci_path"
	fi
	if [ -n "$zh_path" ]; then
		set -- "$@" "$zh_path"
	fi

	if [ "$PKG_MGR" = 'apk' ]; then
		log 'Installing .apk package(s) with apk add --allow-untrusted...'
		apk add --allow-untrusted "$@"
	else
		log 'Installing .ipk package(s) with opkg install...'
		opkg install "$@"
	fi

	post_install
}

install_binary() {
	local bin_path archive_path src_root missing ip_file f
	command -v tar >/dev/null 2>&1 || die 'tar is required to unpack companion files for binary installation'

	bin_path="${WORK_DIR}/${CORE_FILE}"
	log "Downloading $CORE_FILE..."
	fetch_url "$(github_url "releases/download/${VERSION}/${CORE_FILE}")" "$bin_path" 180 \
		|| die "Failed to download $CORE_FILE"
	verify_file_sha256 "$bin_path" "$CORE_SUM"

	archive_path="${WORK_DIR}/source-${VERSION}.tar.gz"
	log "Downloading companion source archive for tag $VERSION..."
	fetch_url "$(github_url "archive/refs/tags/${VERSION}.tar.gz")" "$archive_path" 180 \
		|| die "Failed to download source archive for tag $VERSION"
	log "Note: companion scripts and data are extracted from GitHub tag archive $VERSION (binary passed SHA256 verification)."

	mkdir -p "${WORK_DIR}/src"
	tar -xzf "$archive_path" -C "${WORK_DIR}/src"

	src_root=''
	for f in "${WORK_DIR}/src"/*; do
		if [ -f "${f}/openwrt/xboxdownload/files/xboxdownload.init" ]; then
			src_root="$f"
			break
		fi
	done
	[ -n "$src_root" ] || die "Could not locate openwrt/xboxdownload/files/xboxdownload.init inside tag archive $VERSION"

	missing=$(list_missing_deps)
	install_missing_deps "$missing"

	mkdir -p /usr/bin /usr/libexec/xboxdownload /usr/share/xboxdownload/ip \
		/etc/hotplug.d/iface /etc/xboxdownload /etc/init.d /etc/config /lib/upgrade/keep.d

	cp "$bin_path" /usr/bin/xboxdownloadd.new
	chmod 755 /usr/bin/xboxdownloadd.new
	mv -f /usr/bin/xboxdownloadd.new /usr/bin/xboxdownloadd

	cp "${src_root}/openwrt/xboxdownload/files/xboxdownload.init" /etc/init.d/xboxdownload
	chmod 755 /etc/init.d/xboxdownload

	cp "${src_root}/openwrt/xboxdownload/files/xboxdownload-apply-ip" /usr/libexec/xboxdownload/apply-ip
	chmod 755 /usr/libexec/xboxdownload/apply-ip

	cp "${src_root}/openwrt/xboxdownload/files/95-xboxdownload.hotplug" /etc/hotplug.d/iface/95-xboxdownload
	chmod 644 /etc/hotplug.d/iface/95-xboxdownload

	for ip_file in IP.XboxCn1.txt IP.XboxCn2.txt IP.XboxApp.txt IP.Akamai.txt IP.AkamaiV2.txt; do
		[ -f "${src_root}/data/${ip_file}" ] || die "Missing data/${ip_file} in tag archive $VERSION"
		cp "${src_root}/data/${ip_file}" "/usr/share/xboxdownload/ip/${ip_file}"
		chmod 644 "/usr/share/xboxdownload/ip/${ip_file}"
	done

	if [ ! -f /etc/config/xboxdownload ]; then
		cp "${src_root}/openwrt/xboxdownload/files/xboxdownload.config" /etc/config/xboxdownload
		chmod 600 /etc/config/xboxdownload
	else
		log 'Preserving existing /etc/config/xboxdownload'
	fi

	printf '%s\n' '/etc/xboxdownload/' > /lib/upgrade/keep.d/xboxdownload
	chmod 644 /lib/upgrade/keep.d/xboxdownload

	if [ "$NO_LUCI" -eq 0 ]; then
		[ -d "${src_root}/openwrt/luci-app-xboxdownload/htdocs" ] || die "Missing LuCI htdocs in tag archive $VERSION"
		[ -d "${src_root}/openwrt/luci-app-xboxdownload/root/usr" ] || die "Missing LuCI root/usr in tag archive $VERSION"
		mkdir -p /www /usr
		cp -R "${src_root}/openwrt/luci-app-xboxdownload/htdocs"/* /www/
		cp -R "${src_root}/openwrt/luci-app-xboxdownload/root/usr"/* /usr/
		chmod 755 /usr/libexec/rpcd/luci.xboxdownload
		if [ -f /www/luci-static/resources/xboxdownload.js ]; then
			chmod 644 /www/luci-static/resources/xboxdownload.js
		fi
		if [ -f /www/luci-static/resources/xboxdownload.css ]; then
			chmod 644 /www/luci-static/resources/xboxdownload.css
		fi
		for f in /www/luci-static/resources/view/xboxdownload/*.js; do
			if [ -f "$f" ]; then
				chmod 644 "$f"
			fi
		done
		if [ -f /usr/share/luci/menu.d/luci-app-xboxdownload.json ]; then
			chmod 644 /usr/share/luci/menu.d/luci-app-xboxdownload.json
		fi
		if [ -f /usr/share/rpcd/acl.d/luci-app-xboxdownload.json ]; then
			chmod 644 /usr/share/rpcd/acl.d/luci-app-xboxdownload.json
		fi
		if [ "$NO_ZH" -eq 0 ]; then
			warn 'Static binary mode installs the English LuCI UI; Simplified Chinese requires .ipk/.apk packages or an SDK build.'
		fi
	fi

	post_install
}

remove_installed_packages() {
	local pkg
	[ -n "$PKG_MGR" ] || return 0
	set --
	for pkg in luci-i18n-xboxdownload-zh-cn luci-app-xboxdownload xboxdownload; do
		if is_pkg_installed "$pkg"; then
			set -- "$@" "$pkg"
		fi
	done
	if [ "$#" -eq 0 ]; then
		return 0
	fi
	if [ "$DRY_RUN" -eq 1 ]; then
		if [ "$PKG_MGR" = 'apk' ]; then
			log "Would run: apk del $*"
		else
			log "Would run: opkg remove $*"
		fi
		return 0
	fi
	case "$PKG_MGR" in
		apk)
			log "Removing package(s) via apk: $*"
			apk del "$@"
			;;
		opkg)
			log "Removing package(s) via opkg: $*"
			opkg remove "$@"
			;;
	esac
	if is_pkg_installed xboxdownload; then
		CORE_REMOVED=0
	else
		CORE_REMOVED=1
	fi
	if is_pkg_installed luci-app-xboxdownload; then
		LUCI_REMOVED=0
	else
		LUCI_REMOVED=1
	fi
	if is_pkg_installed luci-i18n-xboxdownload-zh-cn; then
		ZH_REMOVED=0
	else
		ZH_REMOVED=1
	fi
	if [ "$CORE_REMOVED" -eq 0 ] || [ "$LUCI_REMOVED" -eq 0 ] || [ "$ZH_REMOVED" -eq 0 ]; then
		warn 'One or more packages remain installed; skipping manual deletion of package-owned files.'
	fi
}

do_uninstall() {
	local cache path
	detect_pkg_mgr

	if [ "$DRY_RUN" -eq 1 ]; then
		log 'Uninstall dry-run:'
		log "  - Package manager: ${PKG_MGR:-none}"
		if [ -x /etc/init.d/xboxdownload ]; then
			log '  - Would stop and disable /etc/init.d/xboxdownload'
		fi
		remove_installed_packages
		log '  - Would remove any remaining manual core/LuCI files (when not owned by an installed package)'
		log '  - Would clear /tmp/luci-indexcache* and reload rpcd'
		log '  - Would preserve /etc/config/xboxdownload and /etc/xboxdownload/'
		return 0
	fi

	if [ -x /etc/init.d/xboxdownload ]; then
		log 'Stopping and disabling xboxdownload service...'
		/etc/init.d/xboxdownload stop || warn 'Service stop returned non-zero'
		/etc/init.d/xboxdownload disable || warn 'Service disable returned non-zero'
	fi

	CORE_REMOVED=1
	LUCI_REMOVED=1
	ZH_REMOVED=1
	remove_installed_packages

	if [ "$CORE_REMOVED" -eq 1 ]; then
		for path in \
			/usr/bin/xboxdownloadd \
			/etc/init.d/xboxdownload \
			/usr/libexec/xboxdownload/apply-ip \
			/etc/hotplug.d/iface/95-xboxdownload \
			/lib/upgrade/keep.d/xboxdownload
		do
			if [ -e "$path" ] || [ -L "$path" ]; then
				rm -f "$path"
			fi
		done
		if [ -d /usr/share/xboxdownload ]; then
			rm -rf /usr/share/xboxdownload
		fi
		if [ -d /usr/libexec/xboxdownload ]; then
			rmdir /usr/libexec/xboxdownload 2>/dev/null || true
		fi
	fi

	if [ "$LUCI_REMOVED" -eq 1 ]; then
		for path in \
			/www/luci-static/resources/xboxdownload.js \
			/www/luci-static/resources/xboxdownload.css \
			/usr/libexec/rpcd/luci.xboxdownload \
			/usr/share/luci/menu.d/luci-app-xboxdownload.json \
			/usr/share/rpcd/acl.d/luci-app-xboxdownload.json
		do
			if [ -e "$path" ] || [ -L "$path" ]; then
				rm -f "$path"
			fi
		done
		if [ -d /www/luci-static/resources/view/xboxdownload ]; then
			rm -rf /www/luci-static/resources/view/xboxdownload
		fi
	fi

	for cache in /tmp/luci-indexcache*; do
		if [ -f "$cache" ]; then
			rm -f "$cache"
		fi
	done

	if [ -x /etc/init.d/rpcd ]; then
		/etc/init.d/rpcd reload || /etc/init.d/rpcd restart || warn 'Failed to reload rpcd'
	fi

	log ''
	log 'Uninstall complete.'
	log 'Preserved user files (remove manually if no longer needed):'
	log '  - /etc/config/xboxdownload'
	log '  - /etc/xboxdownload/'
}

main() {
	local sums_file
	parse_args "$@"

	if [ "$UNINSTALL" -eq 1 ]; then
		do_uninstall
		return 0
	fi

	trap cleanup EXIT
	trap 'exit 129' HUP
	trap 'exit 130' INT
	trap 'exit 143' TERM

	detect_downloader
	detect_pkg_mgr
	detect_pkg_archs
	detect_rust_target
	check_verify_tool
	init_work_dir

	if [ -z "$VERSION" ]; then
		log 'Resolving latest release tag...'
		resolve_latest_version
	fi

	sums_file="${WORK_DIR}/SHA256SUMS"
	log "Fetching SHA256SUMS for $VERSION..."
	fetch_url "$(github_url "releases/download/${VERSION}/SHA256SUMS")" "$sums_file" 30 \
		|| die "Failed to download SHA256SUMS for $VERSION"

	select_install_plan "$sums_file"

	if [ "$DRY_RUN" -eq 1 ]; then
		print_plan
		return 0
	fi

	if [ "$EFFECTIVE_MODE" = 'pkg' ]; then
		install_packages
	else
		install_binary
	fi
}

main "$@"
