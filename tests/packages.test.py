#!/usr/bin/env python3
"""Inspect complete native payloads and verify APK signatures with OpenWrt apk."""
import argparse
import io
import os
import pathlib
import subprocess
import tarfile
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--apk", required=True)
args = parser.parse_args()
root = pathlib.Path(__file__).resolve().parents[1]
dist = root / "dist/offline"
with tempfile.TemporaryDirectory() as work:
    work = pathlib.Path(work)
    keys, empty = work / "keys", work / "empty"
    keys.mkdir()
    empty.mkdir()
    (keys / "rosenmeow-packages.pem").write_bytes((dist / "rosenmeow-packages.pem").read_bytes())
    for package in dist.glob("rosenmeow-*.apk"):
        subprocess.run([args.apk, "--keys-dir", str(keys), "verify", str(package)], check=True)
        assert subprocess.run([args.apk, "--keys-dir", str(empty), "verify", str(package)],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode != 0
    # Exercise a real APK database transaction in a throwaway root. Stub ONLY
    # system dependency providers; service hooks are tested in the container.
    # Unsigned fixture acceptance here does not replace the trust tests above.
    payload = work / "fixture"
    payload.mkdir()
    payload.chmod(0o755)
    fixture = work / "prerequisites.apk"
    dependencies = ["luci-base", "rpcd", "firewall4", "nftables", "ip-full",
                    "kmod-nft-nat", "kmod-nft-tproxy", "kmod-tun", "curl", "ca-bundle", "socat"]
    subprocess.run([args.apk, "mkpkg", "--info", "name:rosenmeow-test-prerequisites",
                    "--info", "version:1-r1", "--info", "arch:x86_64",
                    "--info", "description:Test-only dependency providers",
                    "--info", "license:GPL-3.0-or-later",
                    "--info", "provides:" + " ".join(p + "=1" for p in dependencies),
                    "--files", str(payload), "--output", str(fixture)], check=True)
    database = work / "database"
    subprocess.run(["sudo", args.apk, "--root", str(database), "--initdb",
                    "--no-network", "--no-scripts", "--keys-dir", str(keys),
                    "add", "--allow-untrusted", str(fixture),
                    str(dist / "rosenmeow-x86_64.apk")], check=True)
    assert (database / "usr/bin/meow").is_file()
    assert database.stat().st_mode & 0o777 == 0o755
    assert (database / "usr").stat().st_mode & 0o777 == 0o755
    assert (database / "etc").stat().st_mode & 0o777 == 0o755
    assert (database / "usr/bin/meow").stat().st_uid == 0
    assert (database / "usr/bin/meow").stat().st_gid == 0
    assert (database / "etc/config/clashwrt").is_file()
    subprocess.run(["sudo", args.apk, "--root", str(database), "--no-network",
                    "--no-scripts", "del", "rosenmeow"], check=True)
    assert not (database / "usr/bin/meow").exists()
    subprocess.run(["sudo", "chown", "-R", f"{os.getuid()}:{os.getgid()}",
                    str(database)], check=True)
    for package in dist.glob("*.ipk"):
        with tarfile.open(package) as outer:
            with tarfile.open(fileobj=io.BytesIO(outer.extractfile("./data.tar.gz").read())) as data:
                files = {m.name.removeprefix("./"): m for m in data.getmembers()}
                for name in ("usr/bin/meow", "etc/init.d/mihomo", "etc/config/clashwrt",
                             "etc/mihomo/.quattrowrt-pinned", "etc/clashwrt/store/ui.tar.gz",
                             "usr/share/clashwrt/ui/menu.json", "etc/mihomo/ru-bundle/rule.mrs"):
                    assert name in files, name
                assert files["usr/bin/meow"].mode == 0o755
                assert files["usr/bin/mihomo"].issym()
                assert files["usr/bin/mihomo"].linkname == "/usr/bin/meow"
                assert all(m.uid == 0 and m.gid == 0 for m in files.values())
                assert files["usr"].mode == 0o755
                assert files["etc"].mode == 0o755
                assert files["etc/mihomo"].mode == 0o700
                config = data.extractfile("./etc/config/clashwrt").read()
                assert b"option enabled '0'" in config
                assert b"\toption tproxy_port '7894'" in config
                assert b"option ui_store 'gz'" in config
                assert "etc/mihomo/config.yaml" not in files  # per-device secret, never public
            with tarfile.open(fileobj=io.BytesIO(outer.extractfile("./control.tar.gz").read())) as control:
                pre = control.extractfile("./preinst").read().decode()
                assert "Fresh installs only" in pre and "Existing proxy configuration" in pre
                assert "Need 28 MiB free flash" in pre
                for hook in ("preinst", "postinst", "prerm"):
                    path = work / hook
                    path.write_bytes(control.extractfile("./" + hook).read())
                    subprocess.run(["sh", "-n", str(path)], check=True)
print("ok - native payload ownership, defaults, hooks and APK trust rejection")
