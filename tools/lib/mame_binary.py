"""Fetch the pinned Debian MAME runtime into an isolated, unprivileged cache."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
import sys
from pathlib import Path
import platform
import shutil
import subprocess
import tarfile
import tempfile
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[2]
LOCK = ROOT / "third_party/mame-linux-amd64.sha256"
MIRRORS = ("https://deb.debian.org/debian/",
           "https://snapshot.debian.org/archive/debian/20261224T120000Z/")
WRAPPER = """#!/bin/sh
set -eu
lib=$(dirname "$(realpath "$0")")/usr/lib
arch="$lib/x86_64-linux-gnu"
exec "$arch/ld-linux-x86-64.so.2" --library-path "$arch:$arch/pulseaudio" "$lib/mame/mame" "$@"
"""


def fetch(stage, entry):
    digest, path = entry.split()
    package = stage / Path(path).name
    for mirror in MIRRORS:
        try:
            with urlopen(mirror + "pool/main/" + path, timeout=90) as response, package.open("wb") as out:
                shutil.copyfileobj(response, out)
            break
        except OSError as exc:
            if mirror == MIRRORS[-1]:
                raise OSError(f"Cannot download {path}: {exc}") from exc
    checksum = hashlib.sha256()
    with package.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            checksum.update(chunk)
    if checksum.hexdigest() != digest:
        raise ValueError(f"SHA-256 mismatch for {path}")
    return package


def extract_deb(package, runtime):
    """Stream the data tarball from a verified Debian ar archive."""
    with package.open("rb") as source:
        length = package.stat().st_size
        if source.read(8) != b"!<arch>\n":
            raise ValueError(f"Invalid Debian package: {package.name}")
        while header := source.read(60):
            if len(header) != 60 or header[58:] != b"`\n" or not header[48:58].strip().isdigit():
                raise ValueError(f"Invalid ar header in {package.name}")
            name = header[:16].rstrip(b" /")
            size = int(header[48:58])
            if source.tell() + size > length:
                raise ValueError(f"Truncated ar member in {package.name}")
            if name == b"data.tar" or name.startswith(b"data.tar."):
                try:
                    with tarfile.open(fileobj=source, mode="r|*") as archive:
                        archive.extractall(runtime, filter="data")
                except tarfile.TarError as exc:
                    raise ValueError(f"Cannot extract {package.name}: {exc}") from exc
                return
            # ar members start on an even byte boundary.
            source.seek(size + size % 2, os.SEEK_CUR)
    raise ValueError(f"Missing data.tar in {package.name}")


def check_version(mame):
    # Host fontconfig warnings from this internal probe can obscure the asset report.
    probe = subprocess.run([mame, "-version"], capture_output=True, text=True)
    if probe.returncode or probe.stdout.split()[:1] != ["0.289"]:
        sys.stderr.write(probe.stderr)
        probe.check_returncode()
        raise ValueError("Expected MAME 0.289")


def install():
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise OSError("Automatic MAME download requires Linux x86_64. Set MAME_BIN to a local MAME 0.289 executable.")
    lock = LOCK.read_bytes()
    cache = ROOT / "build/mame-bin" / hashlib.sha256(lock).hexdigest()[:16]
    if (cache / "mappy").is_file():
        return cache / "mappy"
    dpkg_deb = shutil.which("dpkg-deb")
    if not dpkg_deb and not hasattr(tarfile, "data_filter"):
        raise OSError("Update Python for tarfile.data_filter, install dpkg-deb "
                      "or set MAME_BIN to a local MAME 0.289 executable.")
    print("Downloading MAME 0.289 and runtime libraries from Debian...", file=sys.stderr, flush=True)
    cache.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache.parent) as tmp:
        stage = Path(tmp)
        runtime = stage / "runtime"
        with ThreadPoolExecutor(max_workers=6) as pool:
            for package in pool.map(lambda line: fetch(stage, line), lock.decode().splitlines()):
                if dpkg_deb:
                    subprocess.run([dpkg_deb, "-x", package, runtime], check=True)
                else:
                    extract_deb(package, runtime)
                package.unlink()
        wrapper = runtime / "mappy"
        wrapper.write_text(WRAPPER)
        wrapper.chmod(0o755)
        check_version(wrapper)
        try:
            runtime.rename(cache)
        except OSError:
            # Another process may have finished installing the same lock.
            if not (cache / "mappy").is_file():
                raise
    return cache / "mappy"


def resolve():
    if os.environ.get("MAME_BIN"):
        mame = Path(os.environ["MAME_BIN"]).resolve()
        if mame == ROOT / "tools/mame/run":
            raise ValueError("MAME_BIN must point to the binary, not the launcher")
        if not mame.is_file() or not os.access(mame, os.X_OK):
            raise ValueError(f"Invalid MAME_BIN: {mame}")
    else:
        mame = install()
    check_version(mame)
    return mame


if __name__ == "__main__":
    try:
        print(resolve())
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        raise SystemExit(f"MAME setup failed: {exc}")
