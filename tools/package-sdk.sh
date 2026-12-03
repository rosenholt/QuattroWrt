#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Host tool only: no firmware is flashed and no target code is compiled.
set -eu
dest="$1"
mkdir -p "$dest"
url=https://downloads.openwrt.org/releases/25.12.6/targets/x86/64
file=openwrt-sdk-25.12.6-x86-64_gcc-14.3.0_musl.Linux-x86_64.tar.zst
curl -fSL --retry 3 "$url/$file" -o "$dest/sdk.tar.zst"
echo "1864152619092e781fa36a401960c8e9ae42d6a364c44ee5f0b197ca5f3c0fcc  $dest/sdk.tar.zst" | sha256sum -c -
tar --zstd -xf "$dest/sdk.tar.zst" -C "$dest"
find "$dest" -path '*/staging_dir/host/bin/apk' -type f | head -n 1
