#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Build full offline application bundles from a clean, tested checkout.
set -eu
cd "$(dirname "$0")/.."
[ -z "$(git status --porcelain)" ] || { echo "Commit changes first" >&2; exit 1; }
exec python3 tools/build-offline.py "$@"
