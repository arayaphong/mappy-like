"""Stage and check either runtime media or the independent reference images."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets"
GAME = ASSETS / "local/game"
REFERENCE = ASSETS / "local/reference"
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


def manifest(*, references=False):
    """Check Git inputs in place. Only the returned media can be staged or installed."""
    if references:
        return reference_manifest()
    if not FONT.is_file() or digest(FONT) != FONT_SHA256:
        raise AssetError(f"Restore {FONT.relative_to(ROOT)} from Git")
    artwork = recorded("assets.sha256")
    if NAMCO_LOGO not in artwork:
        raise AssetError(f"Missing {NAMCO_LOGO} in assets.sha256")
    sounds = recorded("sounds.sha256")
    if len(sounds) != 21 or any(p.parent != Path("audio") or p.suffix != ".wav" for p in sounds):
        raise AssetError("Expected 21 audio WAV files in sounds.sha256")
    return {NAMCO_LOGO: artwork[NAMCO_LOGO], **sounds}


def check_boot_data():
    """Test runners read the start-up sequence from disk. The game needs no TSVs."""
    path = Path("data/boot_sprite_test.tsv")
    source = ASSETS / path
    if not source.is_file() or digest(source) != recorded("assets.sha256").get(path):
        raise AssetError(f"Restore {source.relative_to(ROOT)} from Git")


def reference_manifest():
    """The 47 original images for comparisons, outside the normal build."""
    images = {p: value for p, value in recorded("assets.sha256").items()
              if p.suffix == ".png" and p != NAMCO_LOGO}
    if len(images) != 47 or any(p.parent.as_posix() not in ("house", "sprites", "ui") for p in images):
        raise AssetError("Expected 47 reference PNGs in assets.sha256")
    return images


def reference_image(name):
    """Only test builds request an original sprite sheet."""
    path = REFERENCE / name
    expected = recorded("assets.sha256").get(Path(name))
    try:
        if expected and digest(path) == expected:
            return path
    except OSError:
        pass
    raise AssetError(f"Missing or invalid test reference {path.relative_to(ROOT)}. Run make rip-reference-assets")


def check(directory=None, *, references=False):
    if directory is None:
        directory = REFERENCE if references else GAME
    expected = manifest(references=references)
    missing = [p for p in expected if not (directory / p).is_file()]
    if missing:
        raise AssetError(f"Missing {len(missing)} asset(s), including {missing[0]}")
    for path, value in expected.items():
        if digest(directory / path) != value:
            raise AssetError(f"Checksum mismatch: {path}")
    return list(expected)


def prepare(*, references=False):
    if not (ROOT / "mappy.zip").is_file():
        raise AssetError("Missing local mappy.zip at the repository root (see docs/setup.md)")
    manifest(references=references)
    from mame_binary import resolve
    mame = resolve()
    if references:
        commands = [("asset-rip.py", "--references-only", "--mame", mame)]
    else:
        commands = [("asset-rip.py", "--namco-only"), ("sound-cut.py", "--mame", mame)]
    # Verify the entire requested set before replacing any installed media.
    with tempfile.TemporaryDirectory(dir=ASSETS, prefix=".rip-") as temp:
        stage = Path(temp)
        for tool, *options in commands:
            subprocess.run([sys.executable, ROOT / "tools" / tool, "--out-dir", stage, *options],
                           cwd=ROOT, check=True)
        for path in check(stage, references=references):
            target = (REFERENCE if references else GAME) / path
            target.parent.mkdir(parents=True, exist_ok=True)
            (stage / path).replace(target)


def migrate():
    """Move only verified pre-D082 files. Check the entire plan before moving anything."""
    moves = []
    for directory, expected in ((GAME, manifest()), (REFERENCE, reference_manifest())):
        for name, checksum in expected.items():
            old, new = ASSETS / name, directory / name
            if not old.exists() or new.exists() or new.is_symlink():
                continue
            if old.is_symlink() or not old.is_file() or digest(old) != checksum:
                raise AssetError(f"Cannot migrate unverified file {old.relative_to(ROOT)}")
            moves.append((old, new))
    for old, new in moves:
        new.parent.mkdir(parents=True, exist_ok=True)
        old.rename(new)
    print(f"Moved {len(moves)} verified files to assets/local/ (existing files kept)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--prepare", action="store_true")
    action.add_argument("--migrate", action="store_true", help="move local assets from the pre-D082 layout")
    parser.add_argument("--references", action="store_true", help="select the reference PNGs only")
    args = parser.parse_args()
    if args.migrate and args.references:
        parser.error("--migrate already handles both asset sets")
    try:
        if args.migrate:
            migrate()
            sys.exit(0)
        if args.prepare:
            prepare(references=args.references)
        media = check(references=args.references)
        label = "reference PNGs" if args.references else "local image and audio assets"
        print(f"Verified {len(media)} {label}")
    except (AssetError, ValueError, OSError, subprocess.CalledProcessError) as exc:
        print(f"assets: {exc}", file=sys.stderr)
        if not args.prepare and not args.migrate:
            target = "rip-reference-assets" if args.references else "rip-assets"
            print(f"Run make {target} from the repository root (see docs/setup.md).", file=sys.stderr)
        sys.exit(1)
