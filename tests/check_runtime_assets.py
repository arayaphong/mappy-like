"""Exercise the pre-build gate and both preparation stages without game data."""
from hashlib import sha256
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import sys
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


def check_download(root):
    sys.path.insert(0, str(ROOT / "tools/lib"))
    import mame_binary
    mirror = root / "pool/main"
    mirror.mkdir(parents=True)
    (mirror / "test.deb").write_bytes(b"package")
    with patch.object(mame_binary, "MIRRORS", (root.as_uri() + "/",)):
        line = f"{sha256(b'package').hexdigest()} test.deb"
        assert mame_binary.fetch(root, line).read_bytes() == b"package"
        (mirror / "test.deb").write_bytes(b"corrupt")
        try:
            mame_binary.fetch(root, line)
        except ValueError as exc:
            assert "SHA-256 mismatch" in str(exc)
        else:
            raise AssertionError("accepted corrupt download")


def main():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        check_download(root)
        for name in ("Makefile", "third_party/mame.revision", "tools/lib/runtime_assets.py",
                     "tools/lib/mame_binary.py", "tools/mame/run", "tools/defold/sync-assets.py"):
            (root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / name, root / name)
        assets = root / "assets"
        masters = root / "tests/masters"
        masters.mkdir(parents=True)
        font = assets / "fonts/PatrickHand-Regular.ttf"
        font.parent.mkdir(parents=True)
        shutil.copyfile(ROOT / font.relative_to(root), font)
        pixel = b"rgba8 1x1\n" + bytes(4)
        (masters / "assets.sha256").write_text(
            f"{sha256(pixel).hexdigest()}  ui/test.png\n")
        (masters / "sounds.sha256").write_text(f"{sha256(b'test').hexdigest()}  audio/test.wav\n")

        binary = root / "local mame"
        env = dict(os.environ, MAME_BIN=str(binary))

        def run(*cmd, error=None):
            result = subprocess.run(cmd, cwd=root, env=env, capture_output=True, text=True)
            if error is None:
                assert result.returncode == 0, result.stderr
            else:
                assert result.returncode != 0 and error in result.stderr, result.stderr

        run("make", "check-assets", error="make rip-assets")
        run("make", "rip-assets", error="mappy.zip")
        (root / "mappy.zip").touch()
        run("make", "rip-assets", error="Invalid MAME_BIN")
        binary.write_text("#!/bin/sh\necho 0.288\n")
        binary.chmod(0o755)
        run("make", "rip-assets", error="Expected MAME 0.289")
        run("tools/mame/run", "-version", error="Expected MAME 0.289")
        binary.write_text("""#!/bin/sh
if [ "$1" = "-version" ]; then echo 0.289; exit 0; fi
test "$SDL_VIDEODRIVER" = dummy && test "$4" = "path with spaces"
""")
        env.pop("SDL_VIDEODRIVER", None)
        run("tools/mame/run", "mappy", "-video", "none", "path with spaces")
        stub = "import sys, pathlib\nout = pathlib.Path(sys.argv[sys.argv.index('--out-dir') + 1])\n"
        stub += "import os\nassert sys.argv[sys.argv.index('--mame') + 1] == os.environ['MAME_BIN']\n"
        (root / "tools/asset-rip.py").write_text(stub + """
from PIL import Image
(out / "ui").mkdir()
Image.new("RGBA", (1, 1)).save(out / "ui/test.png")
(out / "fonts").mkdir()
(out / "fonts/PatrickHand-Regular.ttf").write_bytes(b"ignore")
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
        font.write_bytes(b"broken")
        run("make", "check-assets", error="Restore assets/fonts/PatrickHand-Regular.ttf")
    print("ok: missing, partial and corrupt assets rejected, staged install preserves tracked font")


if __name__ == "__main__":
    main()
