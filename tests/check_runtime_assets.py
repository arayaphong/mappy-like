"""Exercise the pre-build gate and both preparation stages without game data."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for name in ("Makefile", "third_party/mame.revision", "tools/lib/runtime_assets.py",
                     "tools/defold/sync-assets.py"):
            (root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, root / name)
        assets = root / "assets"
        masters = root / "tests/masters"
        masters.mkdir(parents=True)
        font = assets / "fonts/test.ttf"
        font.parent.mkdir(parents=True)
        font.write_bytes(b"keep")
        pixel = b"rgba8 1x1\n" + bytes(4)
        (masters / "assets.sha256").write_text(
            f"{sha256(b'keep').hexdigest()}  fonts/test.ttf\n"
            f"{sha256(pixel).hexdigest()}  ui/test.png\n")
        (masters / "sounds.sha256").write_text(f"{sha256(b'test').hexdigest()}  audio/test.wav\n")

        def run(*cmd, error=None):
            result = subprocess.run(cmd, cwd=root, capture_output=True, text=True)
            if error is None:
                assert result.returncode == 0, result.stderr
            else:
                assert result.returncode != 0 and error in result.stderr, result.stderr

        run("make", "check-assets", error="make rip-assets")
        run("make", "rip-assets", error="mappy.zip")
        (root / "mappy.zip").touch()
        run("make", "rip-assets", error="make mame")
        (root / "third_party/mame").mkdir()
        (root / "third_party/mame/mappy").touch()
        stub = "import sys, pathlib\nout = pathlib.Path(sys.argv[sys.argv.index('--out-dir') + 1])\n"
        (root / "tools/asset-rip.py").write_text(stub + """
from PIL import Image
(out / "ui").mkdir()
Image.new("RGBA", (1, 1)).save(out / "ui/test.png")
(out / "fonts").mkdir()
(out / "fonts/test.ttf").write_bytes(b"keep")
""")
        sound = root / "tools/sound-cut.py"
        sound.write_text("raise SystemExit(2)")
        run("make", "rip-assets", error="sound-cut.py")
        assert not (assets / "ui/test.png").exists()
        assert not list(assets.glob(".rip-*"))
        sound.write_text(stub + """
(out / "audio").mkdir()
(out / "audio/test.wav").write_bytes(b"test")
""")
        stamp = font.stat().st_mtime_ns
        run("make", "rip-assets")
        assert font.stat().st_mtime_ns == stamp
        run("make", "check-assets")
        (assets / "audio/test.wav").write_bytes(b"broken")
        run("make", "check-assets", error="audio/test.wav")
        (assets / "audio/test.wav").unlink()
        run("python3", "tools/defold/sync-assets.py", error="audio/test.wav")
        assert not (root / "defold/generated").exists()
    print("ok: missing, partial and corrupt assets rejected, staged install preserves tracked font")


if __name__ == "__main__":
    main()
