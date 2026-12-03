#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# RosenMeow fresh installer. Subscription input belongs ONLY in local LuCI.
set -eu
umask 077
VERSION=0.2.0
# Online bootstrap downloads the newest published, tested bundle. The same
# script inside that bundle installs exclusively from local files.
BUILD=52d9b14
RELEASE="https://github.com/rosenholt/RosenMeow/releases/download/offline-latest"
die() { echo "RosenMeow: $*" >&2; exit 1; }
free_kb() { df -Pk "$1" | awk 'END {print $4}'; }
fetch() {
	if command -v curl >/dev/null 2>&1; then
		curl -fSL --proto '=https' --proto-redir '=https' --connect-timeout 20 --max-time 180 -o "$2" "$1"
	else
		wget -O "$2" "$1"
	fi
}
case "${1:-}" in ''|--check) ;; *) die "Usage: sh install.sh [--check]" ;; esac
[ "$(id -u)" = 0 ] || die "Run as root on OpenWrt."
[ -f /etc/openwrt_release ] || die "OpenWrt is required."
command -v fw4 >/dev/null 2>&1 || die "firewall4 (OpenWrt 22.03+) is required."
[ -d /www ] && [ -d /usr/share/rpcd ] || die "Install LuCI first."
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is required."
command -v opkg >/dev/null 2>&1 || command -v apk >/dev/null 2>&1 || die "opkg/apk is required."
case "$(uname -m)" in
	aarch64) TARGET=aarch64-unknown-linux-musl
		SHA=152e64814618ca2cb7b88b3954d20a6cfef6910026d75bf84361e2023e967198 ;;
	armv7l) grep -qw vfp /proc/cpuinfo || die "ARMv7 requires VFP."
		TARGET=armv7-unknown-linux-musleabihf
		SHA=399db353543cc7a3d9d4cdad4a46c04e1ecf3abf5c8ad5eca908486f00a1ec4f ;;
	x86_64) TARGET=x86_64-unknown-linux-musl
		SHA=6cafc2843493ae40b081546b918c11e568878a4e1511771fe6a5f828123409ed ;;
	*) die "Unsupported CPU: $(uname -m). Supported: ARM64, ARMv7/VFP, x86-64." ;;
esac
for p in /usr/bin/meow /usr/bin/mihomo /etc/mihomo /etc/config/clashwrt \
	/etc/init.d/mihomo /etc/init.d/clashwrt /etc/config/openclash \
	/etc/config/passwall /etc/config/passwall2 /etc/config/shadowsocks-libev \
	/etc/config/homeproxy /etc/config/nikki /etc/config/sing-box \
	/etc/config/ssrplus /etc/init.d/sing-box /etc/init.d/xray; do
	[ ! -e "$p" ] && [ ! -L "$p" ] || die "Existing proxy configuration: $p. Fresh installs only; nothing changed."
done
[ "$(free_kb /usr/bin)" -ge 28672 ] || die "Need 28 MiB free flash."
[ "$(awk '/MemTotal:/ {print $2}' /proc/meminfo)" -ge 196608 ] || die "Need at least 256 MB RAM for the packed dashboard."
[ "$(awk '/MemAvailable:/ {print $2}' /proc/meminfo)" -ge 65536 ] || die "Need 64 MiB available RAM."
[ "$(free_kb /tmp)" -ge 49152 ] || die "Need 48 MiB free /tmp."
if [ -n "${ROSENMEOW_BUNDLE:-}" ]; then
	BUNDLE="$(cd "$ROSENMEOW_BUNDLE" && pwd)"
	[ "$(cat "$BUNDLE/TARGET")" = "$TARGET" ] || die "Bundle CPU does not match $TARGET."
	(cd "$BUNDLE" && sha256sum -c SHA256SUMS) || die "Bundle SHA-256 mismatch."
	# All system dependencies must be present already. Kernel packages cannot
	# safely be shared across arbitrary OpenWrt versions and kernel ABIs.
	for cmd in nft curl socat sysupgrade; do
		command -v "$cmd" >/dev/null 2>&1 || die "Offline prerequisite missing: $cmd."
	done
	[ -f /etc/ssl/certs/ca-certificates.crt ] || die "Offline prerequisite missing: ca-bundle."
	ip rule show >/dev/null 2>&1 || die "Offline prerequisite missing: policy routing (ip-full)."
	[ -d /sys/module/nft_tproxy ] || grep -q '^nft_tproxy ' /proc/modules ||
		die "Offline prerequisite missing: loaded nft_tproxy (kmod-nft-tproxy)."
fi
echo "RosenMeow $VERSION: preflight OK ($TARGET)."
[ "${1:-}" != --check ] || exit 0
if [ -z "${ROSENMEOW_BUNDLE:-}" ]; then
	DOWNLOAD="$(mktemp -d /tmp/rosenmeow-download.XXXXXX)"
	trap 'rm -rf "$DOWNLOAD"' EXIT
	trap 'exit 1' HUP INT TERM
	case "$TARGET" in
		aarch64-*) ARCH=arm64 ;;
		armv7-*) ARCH=armv7 ;;
		x86_64-*) ARCH=x86_64 ;;
	esac
	ASSET="rosenmeow-$ARCH.tar.gz"
	fetch "$RELEASE/$ASSET" "$DOWNLOAD/$ASSET"
	fetch "$RELEASE/SHA256SUMS" "$DOWNLOAD/sums"
	EXPECTED="$(awk -v n="$ASSET" '$2 == n {print $1}' "$DOWNLOAD/sums")"
	[ "${#EXPECTED}" = 64 ] || die "Missing bundle checksum."
	echo "$EXPECTED  $DOWNLOAD/$ASSET" | sha256sum -c - || die "Bundle download SHA-256 mismatch."
	tar xzf "$DOWNLOAD/$ASSET" -C "$DOWNLOAD"
	ROSENMEOW_BUNDLE="$DOWNLOAD/RosenMeow" sh "$DOWNLOAD/RosenMeow/install.sh"
	exit $?
fi
WORK="$(mktemp -d /tmp/quattrowrt.XXXXXX)"
STARTED=0
SUCCESS=0
cleanup() {
	rc=$?
	trap - EXIT HUP INT TERM
	if [ "$STARTED" = 1 ] && [ "$SUCCESS" != 1 ]; then
		for svc in clashwrt mihomo; do
			[ ! -x "/etc/init.d/$svc" ] || {
				"/etc/init.d/$svc" disable >/dev/null 2>&1 || true
				"/etc/init.d/$svc" stop >/dev/null 2>&1 || true
			}
		done
		rm -f /usr/bin/mihomo /usr/bin/meow /usr/bin/meow.quattrowrt-new
		echo "Installation incomplete; interception disabled. Config backup: $BACKUP" >&2
	fi
	rm -rf "$WORK"
	exit "$rc"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
cp "$BUNDLE/core.tar.gz" "$WORK/core.tar.gz"
echo "$SHA  $WORK/core.tar.gz" | sha256sum -c - || die "Core SHA-256 mismatch."
mkdir "$WORK/core"
tar xzf "$WORK/core.tar.gz" -C "$WORK/core"
CORE="$(find "$WORK/core" -type f -name meow | head -n 1)"
[ -n "$CORE" ] || die "Core archive has no meow binary."
chmod 700 "$CORE"
"$CORE" --version | grep -q "$BUILD" || die "Unexpected core version."
mkdir "$WORK/probe"
printf 'mode: rule\nlog-level: warning\nrules:\n  - MATCH,DIRECT\n' > "$WORK/probe/config.yaml"
"$CORE" -t -d "$WORK/probe" || die "Core self-test failed."
cp "$BUNDLE/source.tar.gz" "$WORK/source.tar.gz"
mkdir "$WORK/source"
tar xzf "$WORK/source.tar.gz" -C "$WORK/source"
SOURCE="$WORK/source/QuattroWrt"
[ -f "$SOURCE/install-clashwrt.sh" ] || die "Invalid source bundle."
BACKUP="/root/quattrowrt-backup-$(date +%Y%m%d-%H%M%S)-$$.tar.gz"
command -v sysupgrade >/dev/null 2>&1 || die "sysupgrade is required for backup."
sysupgrade -b "$BACKUP" || die "Backup failed; nothing installed."
chmod 600 "$BACKUP"
STARTED=1
cp "$CORE" /usr/bin/meow.quattrowrt-new
chmod 755 /usr/bin/meow.quattrowrt-new
mv /usr/bin/meow.quattrowrt-new /usr/bin/meow
ln -s /usr/bin/meow /usr/bin/mihomo
ROSENMEOW_OFFLINE=1 QUATTROWRT_FRESH=1 SRC_FILE="$WORK/source.tar.gz" SKIP_CORE=1 \
	sh "$SOURCE/install-clashwrt.sh"
chmod 700 /etc/mihomo
chmod 600 /etc/mihomo/config.yaml /etc/config/clashwrt
touch /etc/mihomo/.quattrowrt-pinned
uci set clashwrt.config.ui_store=gz
uci commit clashwrt
ROSENMEOW_UI_ARCHIVE="$BUNDLE/zashboard.tar.gz" /usr/libexec/clashwrt/uictl.sh install zashboard
cp -R "$BUNDLE/rules/." /etc/mihomo/
uci set clashwrt.config.enabled=0
uci set clashwrt.config.mode=tproxy
uci set clashwrt.config.tproxy_port=7894
uci commit clashwrt
/etc/init.d/clashwrt stop
/etc/init.d/mihomo disable
/etc/init.d/mihomo stop
SUCCESS=1
echo "RosenMeow installed. Backup: $BACKUP"
echo "Open LuCI -> Services -> RosenMeow -> Мастер настройки. Enter YOUR subscription there."
