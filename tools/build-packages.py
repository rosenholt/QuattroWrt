#!/usr/bin/env python3
"""Repackage verified offline bundles as native OpenWrt IPK and APK v3 packages.

Run as root on a disposable Linux builder. APK requires the host apk from the pinned OpenWrt SDK and a
persistent signing key. Never includes OpenWrt system packages or private data.
"""
import argparse
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import tarfile
import tempfile

from importlib.machinery import SourceFileLoader

offline = SourceFileLoader("offline", str(pathlib.Path(__file__).with_name("build-offline.py"))).load_module()
ROOT = offline.ROOT
ARCHES = {
    "arm64": ("aarch64_cortex-a53", "aarch64-unknown-linux-musl"),
    "armv7": ("arm_cortex-a7_neon-vfpv4", "armv7-unknown-linux-musleabihf"),
    "x86_64": ("x86_64", "x86_64-unknown-linux-musl"),
}
DEPENDS = ["luci-base", "rpcd", "firewall4", "nftables", "ip-full",
           "kmod-nft-nat", "kmod-nft-tproxy", "kmod-tun", "curl", "ca-bundle", "socat"]


def unpack(archive, dest):
    with tarfile.open(archive) as tar:
        # Bundles are release inputs, but still reject traversal and links.
        for item in tar.getmembers():
            path = pathlib.PurePosixPath(item.name)
            if path.is_absolute() or ".." in path.parts or not (item.isfile() or item.isdir()):
                raise ValueError(f"Unsafe archive entry: {item.name}")
        tar.extractall(dest, filter="data")


def write(root, name, data, mode=0o644):
    dest = root / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(data)
    dest.chmod(mode)


def copy(root, name, source, mode=0o644):
    dest = root / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, dest)
    dest.chmod(mode)


def stage(bundle, root, target):
    root.chmod(0o755)
    metadata = json.loads((bundle / "BUILD.json").read_text())
    if metadata["commit"] != subprocess.check_output(
            ["git", "-c", f"safe.directory={ROOT}", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip():
        raise ValueError("Bundle must come from this source commit")
    if (bundle / "TARGET").read_text().strip() != target:
        raise ValueError("Wrong bundle target")
    for line in (bundle / "SHA256SUMS").read_text().splitlines():
        sha, name = line.split("  ", 1)
        path = pathlib.PurePosixPath(name)
        if path.is_absolute() or ".." in path.parts or offline.digest(bundle / name) != sha:
            raise ValueError(f"Invalid bundle checksum: {name}")
    if offline.digest(bundle / "core.tar.gz") != offline.CORES[target]:
        raise ValueError("Unpinned core")
    core = root.parent / "core"
    unpack(bundle / "core.tar.gz", core)
    binaries = list(core.rglob("meow"))
    if len(binaries) != 1:
        raise ValueError("Expected one meow binary")
    copy(root, "usr/bin/meow", binaries[0], 0o755)
    (root / "usr/bin/mihomo").symlink_to("/usr/bin/meow")
    for source in (ROOT / "clashwrt/files/usr/libexec/clashwrt").glob("*.sh"):
        copy(root, f"usr/libexec/clashwrt/{source.name}", source, 0o755)
    for name in ("etc/init.d/clashwrt", "etc/hotplug.d/net/30-clashwrt"):
        copy(root, name, ROOT / "clashwrt/files" / name,
             0o755 if "/init.d/" in name else 0o644)
    config = (ROOT / "clashwrt/files/etc/config/clashwrt").read_text()
    for key, value in {"enabled": "0", "mode": "tproxy", "tproxy_port": "7894",
                       "ui_store": "gz", "core_store": "flash"}.items():
        config, count = re.subn(rf"^[ \t]*(?:# )?option {key} '[^']*'",
                                f"\toption {key} '{value}'", config, flags=re.M)
        if not count:
            raise ValueError(f"Missing UCI default: {key}")
    write(root, "etc/config/clashwrt", config, 0o600)
    base = ROOT / "luci-app-clashwrt"
    for category, source in (
            ("view", base / "htdocs/luci-static/resources/view/clashwrt"),
            ("mod", base / "htdocs/luci-static/resources/clashwrt")):
        for script in source.glob("*.js"):
            copy(root, f"usr/share/clashwrt/ui/{category}/{script.name}", script)
    copy(root, "usr/share/clashwrt/ui/menu.json",
         base / "root/usr/share/luci/menu.d/luci-app-clashwrt.json")
    copy(root, "usr/share/rpcd/acl.d/luci-app-clashwrt.json",
         base / "root/usr/share/rpcd/acl.d/luci-app-clashwrt.json")
    for lmo in (base / "po").glob("*/*.lmo"):
        copy(root, f"usr/lib/lua/luci/i18n/{lmo.name}", lmo)
    installer = (ROOT / "install-clashwrt.sh").read_text()
    init = installer.split("cat > /etc/init.d/mihomo.clashwrt-new <<'EOF'\n", 1)[1].split("\nEOF", 1)[0]
    write(root, "etc/init.d/mihomo", init + "\n", 0o755)
    ui = (ROOT / "clashwrt/files/usr/libexec/clashwrt/uictl.sh").read_text()
    ui_sha = re.search(r"^QUATTROWRT_UI_SHA=([0-9a-f]{64})", ui, re.M)[1]
    if offline.digest(bundle / "zashboard.tar.gz") != ui_sha:
        raise ValueError("Unpinned dashboard")
    url = re.search(r'^QUATTROWRT_UI_URL="([^"]+)"', ui, re.M)[1]
    copy(root, "etc/clashwrt/store/ui.tar.gz", bundle / "zashboard.tar.gz")
    write(root, "etc/clashwrt/store/ui.note", f"{url} zashboard\n")
    for rule in (bundle / "rules").rglob("*"):
        if rule.is_file():
            copy(root, f"etc/mihomo/{rule.relative_to(bundle / 'rules').as_posix()}", rule)
    write(root, "etc/mihomo/.quattrowrt-pinned", "")
    copy(root, "usr/share/rosenmeow/BUILD.json", bundle / "BUILD.json")
    copy(root, "usr/share/rosenmeow/LICENSE", ROOT / "LICENSE")
    write(root, "usr/libexec/clashwrt/.install-info",
          f"repo=https://github.com/rosenholt/RosenMeow\nversion=0.2.0\ncommit={metadata['commit']}\n")
    # Do not let the signing step's restrictive umask turn /usr or /etc into
    # private directories in the installed filesystem.
    for path in root.rglob("*"):
        if path.is_dir() and not path.is_symlink():
            path.chmod(0o755)
    (root / "etc/mihomo").chmod(0o700)


def scripts():
    installer = (ROOT / "install.sh").read_text()
    # Reuse the fresh-install safety boundary BEFORE any payload is unpacked.
    pre = '#!/bin/sh\nset -eu\n'
    pre += installer[installer.index('die() {'):installer.index('fetch() {')]
    pre += installer[installer.index('[ "$(id -u)"'):installer.index('if [ -n "${ROSENMEOW_BUNDLE:-}"')]
    pre += '\nexit 0\n'
    post = (ROOT / "tools/package-postinst.sh").read_text()
    remove = """#!/bin/sh
[ -z "${IPKG_INSTROOT:-}" ] || exit 0
for svc in clashwrt mihomo; do
    /etc/init.d/$svc stop || exit 1
    /etc/init.d/$svc disable || exit 1
done
/usr/libexec/clashwrt/uistamp.sh clean
"""
    return {"preinst": pre, "postinst": post, "prerm": remove}


def tar_bytes(directory):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode="w:gz", format=tarfile.GNU_FORMAT) as tar:
        for path in sorted(directory.rglob("*")):
            info = tar.gettarinfo(str(path), arcname="./" + path.relative_to(directory).as_posix())
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            if path.is_file():
                with path.open("rb") as source:
                    tar.addfile(info, source)
            else:
                tar.addfile(info)
    return stream.getvalue()


def build(args):
    if os.geteuid() != 0:
        raise SystemExit("Run as root on a disposable Linux builder for correct APK ownership")
    args.out.mkdir(parents=True, exist_ok=True)
    public = args.out / "rosenmeow-packages.pem"
    subprocess.run(["openssl", "pkey", "-in", str(args.key), "-pubout", "-out", str(public)], check=True)
    if public.read_bytes() != (ROOT / "keys/rosenmeow-packages.pem").read_bytes():
        raise ValueError("Signing key does not match the committed RosenMeow public key")
    revision = subprocess.check_output(["git", "-c", f"safe.directory={ROOT}",
                                        "rev-list", "--count", "HEAD"], cwd=ROOT, text=True).strip()
    # Each source commit is a distinct package version; upgrades remain refused.
    for arch, (pkgarch, target) in ARCHES.items():
        with tempfile.TemporaryDirectory(prefix="rosenmeow-package-") as work:
            work = pathlib.Path(work)
            unpack(args.bundles / f"rosenmeow-{arch}.tar.gz", work)
            root, control = work / "root", work / "control"
            root.mkdir()
            control.mkdir()
            stage(work / "RosenMeow", root, target)
            hooks = scripts()
            for name, body in hooks.items():
                write(control, name, body, 0o755)
            write(control, "conffiles", "/etc/config/clashwrt\n")
            write(control, "control",
                  f"Package: rosenmeow\nVersion: 0.2.0-{revision}\nArchitecture: {pkgarch}\n"
                  "Maintainer: rosenholt\nSection: net\nPriority: optional\n"
                  "License: GPL-3.0-or-later\n"
                  "Conflicts: clashwrt, luci-app-clashwrt\n"
                  f"Depends: {', '.join(DEPENDS)}\n"
                  "Description: RosenMeow complete fresh-install application bundle\n")
            dest = args.out / f"rosenmeow-{pkgarch}.ipk"
            with tarfile.open(dest, "w:gz", format=tarfile.GNU_FORMAT) as tar:
                for name, data in (("debian-binary", b"2.0\n"),
                                   ("control.tar.gz", tar_bytes(control)),
                                   ("data.tar.gz", tar_bytes(root))):
                    info = tarfile.TarInfo("./" + name)
                    info.size = len(data)
                    info.mode = 0o644
                    tar.addfile(info, io.BytesIO(data))
            # APK owns the payload too; /etc is protected by apk by default.
            command = [str(args.apk), "mkpkg"]
            for field in ("name:rosenmeow", f"version:0.2.0-r{revision}", f"arch:{pkgarch}",
                          "description:RosenMeow complete fresh-install application bundle",
                          "license:GPL-3.0-or-later", "origin:rosenmeow",
                          "url:https://github.com/rosenholt/RosenMeow",
                          "maintainer:rosenholt",
                          "depends:" + " ".join(DEPENDS + ["!clashwrt", "!luci-app-clashwrt"])):
                command += ["--info", field]
            for event, hook in (("pre-install", "preinst"), ("pre-upgrade", "preinst"),
                                ("post-install", "postinst"), ("post-upgrade", "postinst"),
                                ("pre-deinstall", "prerm")):
                command += ["--script", f"{event}:{control / hook}"]
            command += ["--files", str(root), "--sign", str(args.key),
                        "--output", str(args.out / f"rosenmeow-{pkgarch}.apk")]
            subprocess.run(command, check=True, env=dict(os.environ, SOURCE_DATE_EPOCH="0"))
            print(f"Built native packages for {pkgarch}")
    files = sorted(p for p in args.out.iterdir() if p.name != "SHA256SUMS")
    (args.out / "SHA256SUMS").write_text("".join(f"{offline.digest(p)}  {p.name}\n" for p in files))
    for path in args.out.iterdir():
        path.chmod(0o644)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundles", type=pathlib.Path, default=ROOT / "dist/offline")
    parser.add_argument("--out", type=pathlib.Path, default=ROOT / "dist/offline")
    parser.add_argument("--apk", type=pathlib.Path, required=True)
    parser.add_argument("--key", type=pathlib.Path, required=True)
    build(parser.parse_args())
