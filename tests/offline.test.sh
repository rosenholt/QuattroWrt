#!/bin/sh
# Real x86 bundle install, but fake OpenWrt services. Run ONLY inside a disposable
# root container with --network none. This is not a router dataplane rehearsal.
set -eu
T="$(cd "$(dirname "$0")" && pwd)"
[ "$(id -u)" = 0 ] && [ "${CLASHWRT_SANDBOX:-}" = 1 ] || {
	echo "skipped: offline install requires a disposable root sandbox"
	exit 0
}
[ -n "${ROSENMEOW_TEST_BUNDLE:-}" ] || { echo "skipped: no built bundle"; exit 0; }
. "$T/lib.sh"
mkdir -p /tmp/offline /tmp/db /usr/libexec /usr/share/rpcd /www /etc/config /etc/init.d /lib /etc/ssl/certs
tar xzf "$ROSENMEOW_TEST_BUNDLE" -C /tmp/offline
B=/tmp/offline/RosenMeow
export UCI_DB=/tmp/db
cp "$T/shim/uci" /usr/bin/uci
cp "$T/shim/functions.sh" /lib/functions.sh
printf "DISTRIB_ARCH='x86_64'\n" > /etc/openwrt_release
: > /etc/ssl/certs/ca-certificates.crt
printf '#!/bin/sh\nexit 0\n' > /etc/rc.common
for cmd in fw4 nft socat ip; do
	rm -f "/usr/bin/$cmd"
	printf '#!/bin/sh\nexit 0\n' > "/usr/bin/$cmd"
	chmod +x "/usr/bin/$cmd"
done
for cmd in curl wget apk opkg; do
	# Alpine tools can be links to the running BusyBox executable. Unlink
	# only this command before replacing it, never truncate its shared target.
	rm -f "/usr/bin/$cmd"
	printf '#!/bin/sh\necho "%s $*" >> /tmp/network-attempts\nexit 99\n' "$cmd" > "/usr/bin/$cmd"
	chmod +x "/usr/bin/$cmd"
done
cat > /usr/bin/sysupgrade <<'EOF'
#!/bin/sh
tar czf "$2" /etc/config
EOF
# The container kernel is not an OpenWrt kernel. Simulate only the prerequisite
# probe; this does NOT validate TPROXY itself.
rm -f /usr/bin/grep
cat > /usr/bin/grep <<'EOF'
#!/bin/sh
case "$*" in *"^nft_tproxy "*" /proc/modules") exit 0 ;; esac
exec /bin/grep "$@"
EOF
chmod +x /usr/bin/uci /usr/bin/sysupgrade /usr/bin/grep /etc/rc.common

cp "$B/TARGET" /tmp/original-target
echo wrong-cpu > "$B/TARGET"
if sh "$B/install-offline.sh" --check >/tmp/wrong.log 2>&1; then
	fail "wrong architecture accepted"
else
	pass "wrong architecture refused"
fi
cp /tmp/original-target "$B/TARGET"

echo tampered >> "$B/BUILD.json"
if sh "$B/install-offline.sh" --check >/tmp/tamper.log 2>&1; then
	fail "tampered payload accepted"
else
	pass "tampered payload refused"
fi
# Restore from the original trusted test fixture.
tar xzf "$ROSENMEOW_TEST_BUNDLE" -C /tmp/offline

mv /usr/bin/socat /usr/bin/socat.saved
if sh "$B/install-offline.sh" --check >/tmp/dependency.log 2>&1; then
	fail "missing prerequisite accepted"
else
	pass "missing prerequisite refused without downloads"
fi
mv /usr/bin/socat.saved /usr/bin/socat
[ ! -e /usr/bin/meow ] && pass "preflight failures made no installation" || fail "preflight wrote core"

sh "$B/install-offline.sh" --check
sh "$B/install-offline.sh"
[ -x /usr/bin/meow ] && pass "real core installed" || fail "core missing"
/usr/bin/meow --version | /bin/grep -q 52d9b14 && pass "pinned core version" || fail "wrong core"
[ -f /etc/clashwrt/store/ui.tar.gz ] && [ -f /etc/mihomo/ui/index.html ] &&
	pass "Zashboard installed locally and retained for reboot" || fail "dashboard missing"
[ -f /etc/mihomo/ru-bundle/rule.mrs ] && [ -f /etc/mihomo/geo/geoip/ru.mrs ] &&
	pass "initial public rules installed" || fail "rules missing"
/bin/grep -q RosenMeow /usr/share/clashwrt/ui/menu.json &&
	pass "current branded LuCI installed" || fail "old UI installed"
[ "$(uci -q get clashwrt.config.enabled)" = 0 ] &&
	pass "interception remains disabled" || fail "interception enabled"
[ ! -e /tmp/network-attempts ] && pass "no downloader or package manager invoked" ||
	fail "network command invoked: $(cat /tmp/network-attempts)"
if sh "$B/install-offline.sh" --check >/tmp/repeat.log 2>&1; then
	fail "repeat fresh installation accepted"
else
	pass "existing installation refused"
fi
finish
