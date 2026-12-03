#!/usr/bin/env python3
"""Inspect complete native payloads and verify APK signatures with OpenWrt apk."""
import argparse
import io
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
