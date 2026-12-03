#!/bin/sh
# Native payload/hook rehearsal ONLY in a disposable, network-disabled container.
# Package database and real OpenWrt services are not simulated as real hardware.
set -eu
[ "$(id -u)" = 0 ] && [ "${CLASHWRT_SANDBOX:-}" = 1 ] || exit 0
T="$(cd "$(dirname "$0")" && pwd)"
. "$T/lib.sh"
mkdir -p /tmp/pkg/control /tmp/db /usr/share/rpcd /usr/share/luci/menu.d /www /etc/config /lib
tar xzf /src/dist/offline/rosenmeow-x86_64.ipk -C /tmp/pkg
tar xzf /tmp/pkg/control.tar.gz -C /tmp/pkg/control
export UCI_DB=/tmp/db
cp "$T/shim/uci" /usr/bin/uci
cp "$T/shim/functions.sh" /lib/functions.sh
chmod +x /usr/bin/uci
printf "DISTRIB_ARCH='x86_64'\n" > /etc/openwrt_release
for cmd in fw4 opkg; do
	rm -f "/usr/bin/$cmd"
	printf '#!/bin/sh\nexit 0\n' > "/usr/bin/$cmd"
	chmod +x "/usr/bin/$cmd"
done
for cmd in curl wget; do
	rm -f "/usr/bin/$cmd"
	printf '#!/bin/sh\necho network >> /tmp/network-attempts\nexit 99\n' > "/usr/bin/$cmd"
	chmod +x "/usr/bin/$cmd"
done
sh /tmp/pkg/control/preinst
touch /etc/config/clashwrt
if sh /tmp/pkg/control/preinst; then fail "accepted existing proxy"; else pass "fresh-only guard"; fi
rm /etc/config/clashwrt
tar xzf /tmp/pkg/data.tar.gz -C /
# Fake only rc.common service dispatch; record any unexpected start.
printf '#!/bin/sh\ncase "$2" in start|restart) echo "$*" >> /tmp/started;; esac\nexit 0\n' > /etc/rc.common
chmod +x /etc/rc.common
sh /tmp/pkg/control/postinst
# The test UCI shim has no parser for /etc/config; seed the shipped storage
# default (the real UCI reads it directly). The Python test checks that file.
uci set clashwrt.config.ui_store=gz
/usr/bin/meow --version | grep -q 52d9b14 && pass "real packaged core" || fail "core version"
[ -s /etc/mihomo/config.yaml ] && pass "private placeholder generated locally" || fail "config"
[ "$(uci -q get clashwrt.config.enabled)" = 0 ] && pass "interception off" || fail "enabled"
grep -q RosenMeow /usr/share/luci/menu.d/luci-app-clashwrt.json &&
	pass "branded menu published" || fail "menu missing"
/usr/libexec/clashwrt/uictl.sh prepare
[ -f /etc/mihomo/ui/index.html ] && pass "local dashboard prepares" || fail "dashboard"
[ ! -e /tmp/network-attempts ] && pass "no downloads" || fail "network attempted"
[ ! -e /tmp/started ] && pass "no service started" || fail "service started"
sh /tmp/pkg/control/prerm
finish
