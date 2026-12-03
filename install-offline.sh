#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
HERE="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
ROSENMEOW_BUNDLE="$HERE" exec sh "$HERE/install.sh" "$@"
