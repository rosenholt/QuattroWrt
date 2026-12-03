#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run from a clean, tested checkout; upload these files with gh release create.
set -eu
cd "$(dirname "$0")/.."
[ -z "$(git status --porcelain)" ] || { echo "Commit changes first" >&2; exit 1; }
mkdir -p dist
VERSION=$(sed -n 's/^VERSION=//p' install.sh)
[ -n "$VERSION" ] || { echo "Missing installer version" >&2; exit 1; }
git archive --format=tar.gz --prefix=QuattroWrt/ -o "dist/quattrowrt-v$VERSION.tar.gz" HEAD
cp install.sh dist/install.sh
(cd dist && sha256sum "quattrowrt-v$VERSION.tar.gz" install.sh > SHA256SUMS)
