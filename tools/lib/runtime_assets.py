"""Validate local game inputs before a build, or stage the existing local rip tools."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets"
NAMCO_LOGO = Path("ui/namco_logo.png")
FONT = ASSETS / "fonts/mappy.ttf"
FONT_SHA256 = "573adfb2e555a2b0a0fa33fb465fa6c180e70f832c5e4d7c3230264a5f54c116"
MASTERS = ROOT / "tests/masters"


class AssetError(Exception):
    pass


def recorded(filename):
    entries = {}
    for line in (MASTERS / filename).read_text().splitlines():
        if not line.strip() or line.startswith(("#", "mame ")):
            continue
        value, name = line.split()
        path = Path(name)
        if path.is_absolute() or ".." in path.parts or path in entries:
            raise AssetError(f"Invalid path in {filename}: {name}")
        entries[path] = value
    return entries


def digest(path):
    if path.suffix == ".png":
        from PIL import Image
        with Image.open(path) as image:
            header = f"rgba8 {image.width}x{image.height}\n".encode()
            return hashlib.sha256(header + image.convert("RGBA").tobytes()).hexdigest()
    return hashlib.sha256(path.read_bytes()).hexdigest()


def manifest():
    """Check Git inputs in place. Only the returned media can be staged or installed."""
    if not FONT.is_file() or digest(FONT) != FONT_SHA256:
        raise AssetError(f"Restore {FONT.relative_to(ROOT)} from Git")
    artwork = recorded("assets.sha256")
    if NAMCO_LOGO not in artwork:
        raise AssetError(f"Missing {NAMCO_LOGO} in assets.sha256")
    for path, value in artwork.items():
        if path.suffix == ".tsv":
            source = ASSETS / path
            if not source.is_file() or digest(source) != value:
                raise AssetError(f"Restore {source.relative_to(ROOT)} from Git")
    sounds = recorded("sounds.sha256")
    if len(sounds) != 21 or any(p.parent != Path("audio") or p.suffix != ".wav" for p in sounds):
        raise AssetError("Expected 21 audio WAV files in sounds.sha256")
    return {NAMCO_LOGO: artwork[NAMCO_LOGO], **sounds}


def reference_image(name):
    """Only test builds request an original sprite sheet."""
    path = ASSETS / name
    expected = recorded("assets.sha256").get(Path(name))
    if not expected or not path.is_file() or digest(path) != expected:
        raise AssetError(f"Missing or invalid test reference assets/{name} (see docs/setup.md)")
    return path


def check(directory=ASSETS):
    expected = manifest()
    missing = [p for p in expected if not (directory / p).is_file()]
    if missing:
        raise AssetError(f"Missing {len(missing)} asset(s), including {missing[0]}")
    for path, value in expected.items():
        if digest(directory / path) != value:
            raise AssetError(f"Checksum mismatch: {path}")
    return list(expected)


def prepare():
    if not (ROOT / "mappy.zip").is_file():
        raise AssetError("Missing local mappy.zip at the repository root (see docs/setup.md)")
    manifest()
    from mame_binary import resolve
    mame = resolve()
    # Both tools verify their output. Do not overwrite tracked fonts or TSV files.
    with tempfile.TemporaryDirectory(dir=ASSETS, prefix=".rip-") as temp:
        stage = Path(temp)
        for tool, options in (("asset-rip.py", ["--namco-only"]), ("sound-cut.py", ["--mame", mame])):
            subprocess.run([sys.executable, ROOT / "tools" / tool, "--out-dir", stage, *options],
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
