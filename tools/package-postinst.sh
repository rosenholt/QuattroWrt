#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
[ -z "${IPKG_INSTROOT:-}" ] || exit 0
# Never activate interception as a side effect of package installation.
/etc/init.d/clashwrt disable
/etc/init.d/mihomo disable
/usr/bin/meow --version | grep -q 52d9b14
mkdir -p /etc/mihomo
chmod 700 /etc/mihomo
if [ ! -f /etc/mihomo/config.yaml ]; then
	secret="$(head -c 32 /dev/urandom | hexdump -v -e '1/1 "%02x"')"
	umask 077
	cat > /etc/mihomo/config.yaml <<EOF
mode: rule
log-level: warning
allow-lan: false
external-controller: 0.0.0.0:9090
secret: '$secret'
external-ui: /etc/mihomo/ui
rules:
  - MATCH,DIRECT
EOF
fi
/usr/bin/meow -t -d /etc/mihomo
chmod 600 /etc/config/clashwrt /etc/mihomo/config.yaml
uci set clashwrt.config.enabled=0
uci commit clashwrt
/usr/libexec/clashwrt/uistamp.sh apply
/etc/init.d/clashwrt enable
# No core/service start, DNS replacement, rule download or network restart.
echo "RosenMeow installed. Open LuCI -> Services -> RosenMeow -> Setup wizard."
