"""Validate local game inputs before a build, or stage the existing local rip tools."""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets"
MASTERS = ROOT / "tests/masters"


class AssetError(Exception):
    pass


def manifest():
    expected = {}
    for filename, suffix in (("assets.sha256", ".png"), ("sounds.sha256", ".wav")):
        entries = {}
        for line in (MASTERS / filename).read_text().splitlines():
            if not line.strip() or line.startswith(("#", "mame ")):
                continue
            digest, name = line.split()
            path = Path(name)
            if path.is_absolute() or ".." in path.parts or path in expected or path in entries:
                raise AssetError(f"Invalid path in {filename}: {name}")
            entries[path] = digest
        if not any(path.suffix == suffix for path in entries):
            raise AssetError(f"No {suffix} entries in {filename}")
        expected.update(entries)
    return expected


def digest(path):
    if path.suffix == ".png":
        from PIL import Image
        with Image.open(path) as image:
            header = f"rgba8 {image.width}x{image.height}\n".encode()
            return hashlib.sha256(header + image.convert("RGBA").tobytes()).hexdigest()
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check(directory=ASSETS):
    expected = manifest()
    missing = [p for p in expected if not (directory / p).is_file()]
    if missing:
        raise AssetError(f"Missing {len(missing)} asset(s), including {missing[0]}")
    for path, value in expected.items():
        if digest(directory / path) != value:
            raise AssetError(f"Checksum mismatch: {path}")
    return [p for p in expected if p.suffix in (".png", ".wav")]


def prepare():
    if not (ROOT / "mappy.zip").is_file():
        raise AssetError("Missing local mappy.zip at the repository root (see docs/setup.md)")
    from mame_binary import install
    if os.environ.get("MAME_BIN"):
        mame = Path(os.environ["MAME_BIN"]).resolve()
        if not mame.is_file() or not os.access(mame, os.X_OK):
            raise AssetError(f"Invalid MAME_BIN: {mame}")
    else:
        mame = install()
    version = subprocess.check_output([mame, "-version"], text=True).split()
    if not version or version[0] != "0.289":
        raise AssetError("Expected MAME 0.289")
    # Both tools verify their output. Do not overwrite tracked fonts or TSV files.
    manifest()
    with tempfile.TemporaryDirectory(dir=ASSETS, prefix=".rip-") as temp:
        stage = Path(temp)
        for tool in ("asset-rip.py", "sound-cut.py"):
            subprocess.run([sys.executable, ROOT / "tools" / tool, "--out-dir", stage, "--mame", mame],
                           cwd=ROOT, check=True)
        for path in check(stage):
            target = ASSETS / path
            target.parent.mkdir(parents=True, exist_ok=True)
            (stage / path).replace(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prepare", action="store_true")
    args = parser.parse_args()
    try:
        if args.prepare:
            prepare()
        print(f"Verified {len(check())} local image and audio assets")
    except (AssetError, ValueError, OSError, subprocess.CalledProcessError) as exc:
        print(f"assets: {exc}", file=sys.stderr)
        if not args.prepare:
            print("Run make rip-assets from the repository root (see docs/setup.md).", file=sys.stderr)
        sys.exit(1)
