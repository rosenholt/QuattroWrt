#!/usr/bin/env python3
"""Build complete application bundles from a clean, committed checkout.

Requires git, node, Python 3 and internet on the BUILD computer, not the router.
OpenWrt base packages/kernel modules are prerequisites, not portable app assets.
"""
import argparse
import hashlib
import json
import pathlib
import re
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
CORES = {
    "aarch64-unknown-linux-musl": "152e64814618ca2cb7b88b3954d20a6cfef6910026d75bf84361e2023e967198",
    "armv7-unknown-linux-musleabihf": "399db353543cc7a3d9d4cdad4a46c04e1ecf3abf5c8ad5eca908486f00a1ec4f",
    "x86_64-unknown-linux-musl": "6cafc2843493ae40b081546b918c11e568878a4e1511771fe6a5f828123409ed",
}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def download(url, dest, expected=None):
    if not url.startswith("https://"):
        raise ValueError("HTTPS required")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(url, timeout=180) as response:
        if not response.url.startswith("https://"):
            raise ValueError("Unsafe redirect")
        with dest.open("wb") as stream:
            shutil.copyfileobj(response, stream)
    if not dest.stat().st_size:
        raise ValueError(f"Empty download: {url}")
    if expected and digest(dest) != expected:
        raise ValueError(f"SHA-256 mismatch: {url}")
    return {"url": url, "sha256": digest(dest)}


def build(targets, out):
    if subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT).strip():
        raise SystemExit("Commit changes before building a release")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    providers = json.loads(subprocess.check_output(["node", "tools/bundle-rules.js"], cwd=ROOT))
    ui = (ROOT / "clashwrt/files/usr/libexec/clashwrt/uictl.sh").read_text()
    ui_url = re.search(r'^QUATTROWRT_UI_URL="([^"]+)"', ui, re.M)[1]
    ui_sha = re.search(r"^QUATTROWRT_UI_SHA=([0-9a-f]{64})", ui, re.M)[1]
    out.mkdir(parents=True, exist_ok=True)
    archives = []
    with tempfile.TemporaryDirectory(prefix="rosenmeow-build-") as work:
        shared = pathlib.Path(work) / "shared"
        shared.mkdir()
        subprocess.run(["git", "archive", "--format=tar.gz", "--prefix=QuattroWrt/",
                        "-o", str(shared / "source.tar.gz"), commit], cwd=ROOT, check=True)
        provenance = {"commit": commit, "components": {}}
        provenance["components"]["zashboard"] = download(ui_url, shared / "zashboard.tar.gz", ui_sha)
        for provider in providers:
            rel = pathlib.PurePosixPath(provider["path"])
            if rel.is_absolute() or ".." in rel.parts:
                raise ValueError("Unsafe rule path")
            provenance["components"][str(rel)] = download(provider["url"], shared / "rules" / rel)
        for target in targets:
            bundle = pathlib.Path(work) / target / "RosenMeow"
            shutil.copytree(shared, bundle)
            for name in ("install.sh", "install-offline.sh", "LICENSE"):
                shutil.copyfile(ROOT / name, bundle / name)
            (bundle / "TARGET").write_text(target + "\n")
            core_url = ("https://github.com/meow-rs/meow-rs/releases/download/"
                        f"Prerelease-Alpha/meow-alpha-52d9b14-{target}.tar.gz")
            metadata = dict(provenance, target=target)
            metadata["core"] = download(core_url, bundle / "core.tar.gz", CORES[target])
            (bundle / "BUILD.json").write_text(json.dumps(metadata, indent=2) + "\n")
            files = sorted(p for p in bundle.rglob("*") if p.is_file())
            (bundle / "SHA256SUMS").write_text("".join(
                f"{digest(p)}  {p.relative_to(bundle).as_posix()}\n" for p in files))
            arch = {"aarch64": "arm64", "armv7": "armv7", "x86_64": "x86_64"}[target.split("-")[0]]
            dest = out / f"rosenmeow-{arch}.tar.gz"
            with tarfile.open(dest, "w:gz") as archive:
                archive.add(bundle, arcname="RosenMeow")
            archives.append(dest)
            print(f"Built {dest.name} ({dest.stat().st_size // 1024} KiB), commit {commit}")
    shutil.copyfile(ROOT / "install.sh", out / "install.sh")
    archives.append(out / "install.sh")
    (out / "SHA256SUMS").write_text("".join(f"{digest(p)}  {p.name}\n" for p in archives))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", choices=CORES, action="append")
    parser.add_argument("--out", type=pathlib.Path, default=ROOT / "dist/offline")
    args = parser.parse_args()
    build(args.target or list(CORES), args.out.resolve())
