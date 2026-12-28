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
        font = assets / "fonts/mappy.ttf"
        font.parent.mkdir(parents=True)
        shutil.copyfile(ROOT / font.relative_to(root), font)
        data = assets / "data/demo.tsv"
        data.parent.mkdir()
        data.write_bytes(b"tracked")
        pixel = b"rgba8 1x1\n" + bytes(4)
        (masters / "assets.sha256").write_text(
            f"{sha256(pixel).hexdigest()}  ui/namco_logo.png\n"
            f"{sha256(pixel).hexdigest()}  ui/mappy_logo.png\n"
            f"{sha256(data.read_bytes()).hexdigest()}  data/demo.tsv\n")
        (masters / "sounds.sha256").write_text("".join(
            f"{sha256(b'test').hexdigest()}  audio/test{i}.wav\n" for i in range(21)))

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
        (root / "tools/asset-rip.py").write_text(stub + """
from PIL import Image
assert "--namco-only" in sys.argv and "--mame" not in sys.argv
(out / "ui").mkdir()
Image.new("RGBA", (1, 1)).save(out / "ui/namco_logo.png")
(out / "fonts").mkdir()
(out / "fonts/mappy.ttf").write_bytes(b"ignore")
(out / "data").mkdir()
(out / "data/demo.tsv").write_bytes(b"ignore")
""")
        sound = root / "tools/sound-cut.py"
        sound.write_text("raise SystemExit(2)")
        run("make", "rip-assets", error="sound-cut.py")
        logo = assets / "ui/namco_logo.png"
        assert not logo.exists()
        assert not list(assets.glob(".rip-*"))
        sound.write_text(stub + """
import os
assert sys.argv[sys.argv.index("--mame") + 1] == os.environ["MAME_BIN"]
(out / "audio").mkdir()
for i in range(21):
    (out / f"audio/test{i}.wav").write_bytes(b"test")
""")
        stamp = (font.stat().st_mtime_ns, data.stat().st_mtime_ns)
        run("make", "rip-assets")
        assert (font.stat().st_mtime_ns, data.stat().st_mtime_ns) == stamp
        assert list(assets.rglob("*.png")) == [logo]
        assert len(list(assets.rglob("*.wav"))) == 21
        run("make", "check-assets")
        reference = assets / "ui/mappy_logo.png"
        reference.write_bytes(b"unrelated")
        run("make", "rip-assets")
        assert reference.read_bytes() == b"unrelated"
        original = logo.read_bytes()
        from PIL import Image
        Image.new("RGBA", (1, 1), "red").save(logo)
        run("make", "check-assets", error="Checksum mismatch: ui/namco_logo.png")
        logo.unlink()
        run("make", "check-assets", error="ui/namco_logo.png")
        run("make", "rip-assets")
        assert logo.read_bytes() == original
        (assets / "audio/test0.wav").write_bytes(b"broken")
        run("make", "check-assets", error="audio/test0.wav")
        (assets / "audio/test0.wav").unlink()
        run("python3", "tools/defold/sync-assets.py", error="audio/test0.wav")
        assert not (root / "defold/generated").exists()
        data.write_bytes(b"broken")
        run("make", "check-assets", error="Restore assets/data/demo.tsv")
        font.write_bytes(b"broken")
        run("make", "check-assets", error="Restore assets/fonts/mappy.ttf")
    print("ok: NAMCO + 21 sounds, missing or corrupt inputs rejected, font, TSV and references preserved")


if __name__ == "__main__":
    main()
