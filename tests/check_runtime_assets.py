"""Exercise runtime and reference preparation independently without game data."""
from hashlib import sha256
from io import BytesIO
from pathlib import Path
import os
import runpy
import shutil
import subprocess
import tarfile
import tempfile
import sys
from unittest.mock import patch

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.lib import mame_binary  # noqa: E402

DEMO_FILES = ("demo_play_inputs.tsv", "demo_cat_decisions.tsv")


def check_demo_cleanup(root):
    # Bob bundles custom resources separately from its compiled resource graph.
    assert "/generated/data" not in (ROOT / "defold/game.project").read_text()
    cleanup = runpy.run_path(str(ROOT / "tools/defold/sync-assets.py"))["remove_old_demo_data"]
    out = root / "previous/generated"
    assert not cleanup(out)
    folders = [out / "data", out.parent / "build/default/generated/data",
               out.parent / "build/bundle-x86_64-linux/generated/data"]
    original = root / "reference/generated/data"
    for data in [*folders, original]:
        data.mkdir(parents=True)
        (data / "keep.txt").write_bytes(b"unrelated")
        for name in DEMO_FILES:
            (data / name).write_bytes(b"stale")
    (out.parent / "game.project").touch()
    (out.parent / "build/linked").symlink_to(original.parent.parent, target_is_directory=True)
    assert cleanup(out)
    for data in folders:
        assert list(data.iterdir()) == [data / "keep.txt"]
    assert all((original / name).is_file() for name in DEMO_FILES)
    assert not cleanup(out)
    print("ok: no bundled demo TSVs, stale copies removed without disturbing other files")


def check_download(root):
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


def check_portable_install(root):
    if not hasattr(tarfile, "data_filter"):
        print("skip: portable extraction needs Python with tarfile.data_filter")
        return

    def member(name, data):
        header = f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n"
        return header.encode() + data + (b"\n" if len(data) % 2 else b"")

    loader = root / "loader"
    loader.write_text("#!/bin/sh\necho 0.289\n")
    loader.chmod(0o755)
    payload = BytesIO()
    with tarfile.open(fileobj=payload, mode="w:xz") as archive:
        archive.add(loader, arcname="usr/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2")
    # An odd-sized control member needs a padding byte before the data header.
    package = (b"!<arch>\n" + member("debian-binary", b"2.0\n") + member("control.tar.gz", b"odd")
               + member("data.tar.xz", payload.getvalue()))
    mirror = root / "pool/main/test.deb"
    mirror.parent.mkdir(parents=True)
    mirror.write_bytes(package)
    lock = root / "runtime.sha256"
    lock.write_text(f"{sha256(package).hexdigest()} test.deb\n")
    with (
        patch.multiple(mame_binary, ROOT=root, LOCK=lock, MIRRORS=(root.as_uri() + "/",)),
        patch.object(shutil, "which", return_value=None),
    ):
        wrapper = mame_binary.install()
        assert subprocess.check_output([wrapper, "-version"], text=True).strip() == "0.289"
        mirror.unlink()
        assert mame_binary.install() == wrapper
    print("ok: verified Debian runtime installed without dpkg-deb and reused offline")


def check_references(root, run, stub, references):
    # Partial extraction must never create or update the full checksum list.
    missing = root / "absent.sha256"
    cli = (sys.executable, ROOT / "tools/asset-rip.py", "--references-only",
           "--digests", missing, "--rom-path", root, "--out-dir", root / "unused")
    run(*cli, error="Missing asset digests")
    run(*cli, "--update", error="--update")
    assert not missing.exists() and not (root / "unused").exists()

    assets = root / "assets"
    logo = assets / "local/game/ui/namco_logo.png"
    images = assets / "local/reference"
    reference = images / "ui/mappy_logo.png"
    previous = {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in assets.rglob("*") if p.is_file()}
    run("make", "check-reference-assets", error="make rip-reference-assets")
    run("python3", "tools/defold/sync-assets.py", "--boot-sprites", error="make rip-reference-assets")
    # A failed reference rip must never replace even the first installed file.
    (root / "tools/sound-cut.py").write_text("raise AssertionError('unexpected audio rip')")
    (root / "tools/asset-rip.py").write_text(stub + """
import os
from PIL import Image
assert "--references-only" in sys.argv and "--namco-only" not in sys.argv
assert sys.argv[sys.argv.index("--mame") + 1] == os.environ["MAME_BIN"]
for name in """ + repr(references) + """:
    path = out / name
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.new("RGBA", (1, 1)).save(path)
if pathlib.Path("fail").exists():
    Image.new("RGBA", (1, 1), "red").save(path)
""")
    (root / "fail").touch()
    run("make", "rip-reference-assets", error="Checksum mismatch")
    assert not list(assets.glob(".rip-*"))
    assert previous == {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in assets.rglob("*") if p.is_file()}
    (root / "fail").unlink()
    run("make", "rip-reference-assets")
    run("make", "check-reference-assets")
    assert {p.relative_to(images).as_posix() for p in images.rglob("*") if p.is_file()} == set(references)
    for path, state in previous.items():
        if path != reference:
            assert (path.read_bytes(), path.stat().st_mtime_ns) == state
    Image.new("RGBA", (1, 1), "red").save(reference)
    run("make", "check-reference-assets", error="Checksum mismatch: ui/mappy_logo.png")
    run("make", "check-assets")
    reference.unlink()
    run("make", "check-reference-assets", error="ui/mappy_logo.png")
    (images / "sprites/mappy.png").write_bytes(b"invalid PNG")
    run("python3", "tools/defold/sync-assets.py", "--boot-sprites", error="make rip-reference-assets")
    logo.unlink()
    run("make", "rip-reference-assets")
    assert not logo.exists()
    run("make", "check-reference-assets")
    run("make", "check-assets", error="ui/namco_logo.png")
    print("ok: 47 reference PNGs checked independently, failed batch leaves the installed set intact")


def check_migration(root, run):
    assets = root / "assets"
    game = assets / "local/game"
    refs = assets / "local/reference"
    # A mixed checkout can have only a few of the old files left.
    (assets / "ui").mkdir()
    (assets / "audio").mkdir()
    old_logo = assets / "ui/namco_logo.png"
    old_ref = assets / "ui/mappy_logo.png"
    (game / "ui/namco_logo.png").rename(old_logo)
    (refs / "ui/mappy_logo.png").rename(old_ref)
    original = old_ref.read_bytes()
    duplicate = assets / "audio/test0.wav"
    duplicate.write_bytes(b"do not overwrite the installed file")
    Image.new("RGBA", (1, 1), "blue").save(old_ref)
    run("make", "migrate-assets", error="Cannot migrate unverified file")
    assert old_logo.is_file() and old_ref.is_file()
    old_ref.write_bytes(original)
    run("make", "migrate-assets")
    run("make", "migrate-assets")
    assert not old_logo.exists() and not old_ref.exists()
    assert duplicate.read_bytes() == b"do not overwrite the installed file"
    run("make", "check-assets", "check-reference-assets")
    print("ok: verified legacy media moved offline without overwriting newer files")


def check_rebuild_script(fixture):
    # Reuse the real checker, Makefile and tiny media fixtures. No network or SDK needed.
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "fresh checkout"
        shutil.copytree(fixture, root)
        script = root / "rebuild-assets.sh"
        shutil.copy2(ROOT / script.name, script)
        shutil.copy(ROOT / "tools/defold/common.sh", root / "tools/defold")
        tools = root / "bin"
        tools.mkdir()
        (tools / "bob.jar").touch()
        for name, body in (("luajit", "exit 0"), ("node", "test -f installed"),
                           ("npm", 'test "$1" = ci && test ! -f installed && touch installed')):
            path = tools / name
            path.write_text("#!/bin/sh\n" + body + "\n")
            path.chmod(0o755)
        (root / "tools/defold/sync-assets.py").write_text(
            "from pathlib import Path\nassert Path('installed').exists()\nprint('synced')\n")
        env = dict(os.environ, DEFOLD_DIR=str(tools), MAME_BIN=str(root / "local mame"),
                   PATH=f"{tools}:{os.environ['PATH']}")

        def rebuild(*args, error=None):
            result = subprocess.run([script, *args], cwd=tmp, env=env, text=True, capture_output=True)
            if error:
                assert result.returncode and error in result.stderr and "synced" not in result.stdout, result
            else:
                assert result.returncode == 0 and "synced" in result.stdout, result

        zip_path = root / "mappy.zip"
        zip_path.unlink()
        rebuild(error="mappy.zip")
        assert not (root / "installed").exists()
        zip_path.touch()
        rebuild()
        sound = root / "assets/local/game/audio/test0.wav"
        sound.write_bytes(b"corrupt")
        rebuild()
        assert sound.read_bytes() == b"test"
        assert not (root / "assets/local/reference").exists()
        zip_path.unlink()
        rebuild()
        rebuild("--force-rip", error="mappy.zip")
        rebuild("--bad", error="Usage")
    print("ok: one-command asset preparation, repair and offline reuse")


def main():
    with tempfile.TemporaryDirectory(prefix="portable runtime ") as tmp:
        check_portable_install(Path(tmp))
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        check_download(root)
        check_demo_cleanup(root)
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
        data = assets / "data/boot_sprite_test.tsv"
        data.parent.mkdir()
        data.write_bytes(b"tracked")
        pixel = b"rgba8 1x1\n" + bytes(4)
        references = [line.split()[1] for line in (ROOT / "tests/masters/assets.sha256").read_text().splitlines()
                      if line.endswith(".png") and not line.endswith("ui/namco_logo.png")]
        assert len(references) == 47
        (masters / "assets.sha256").write_text(
            f"{sha256(pixel).hexdigest()}  ui/namco_logo.png\n"
            f"{sha256(data.read_bytes()).hexdigest()}  data/boot_sprite_test.tsv\n"
            + "".join(f"{sha256(b'old').hexdigest()}  data/{name}\n" for name in DEMO_FILES)
            + "".join(f"{sha256(pixel).hexdigest()}  {name}\n" for name in references))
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
            return result

        run("make", "check-assets", error="make rip-assets")
        run("make", "rip-assets", error="mappy.zip")
        run("make", "rip-reference-assets", error="mappy.zip")
        (root / "mappy.zip").touch()
        run("make", "rip-assets", error="Invalid MAME_BIN")
        binary.write_text("#!/bin/sh\necho 0.288\n")
        binary.chmod(0o755)
        run("make", "rip-assets", error="Expected MAME 0.289")
        run("tools/mame/run", "-version", error="Expected MAME 0.289")
        binary.write_text("#!/bin/sh\necho 'loader failed' >&2\nexit 1\n")
        run("make", "rip-assets", error="loader failed")
        binary.write_text("""#!/bin/sh
if [ "$1" = "-version" ]; then echo 'host warning' >&2; echo 0.289; exit 0; fi
test "$SDL_VIDEODRIVER" = dummy && test "$4" = "path with spaces"
""")
        env.pop("SDL_VIDEODRIVER", None)
        result = run("tools/mame/run", "mappy", "-video", "none", "path with spaces")
        assert "host warning" not in result.stderr
        stub = "import sys, pathlib\nout = pathlib.Path(sys.argv[sys.argv.index('--out-dir') + 1])\n"
        (root / "tools/asset-rip.py").write_text(stub + """
from PIL import Image
assert "--namco-only" in sys.argv and "--mame" not in sys.argv
(out / "ui").mkdir()
Image.new("RGBA", (1, 1)).save(out / "ui/namco_logo.png")
(out / "fonts").mkdir()
(out / "fonts/mappy.ttf").write_bytes(b"ignore")
(out / "data").mkdir()
(out / "data/boot_sprite_test.tsv").write_bytes(b"ignore")
""")
        sound = root / "tools/sound-cut.py"
        sound.write_text("raise SystemExit(2)")
        run("make", "rip-assets", error="sound-cut.py")
        game = assets / "local/game"
        logo = game / "ui/namco_logo.png"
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
        check_rebuild_script(root)
        run("make", "rip-assets")
        assert (font.stat().st_mtime_ns, data.stat().st_mtime_ns) == stamp
        assert list(data.parent.iterdir()) == [data]
        assert list(assets.rglob("*.png")) == [logo]
        assert len(list(assets.rglob("*.wav"))) == 21
        run("make", "check-assets")
        reference = assets / "local/reference/ui/mappy_logo.png"
        reference.parent.mkdir(parents=True)
        reference.write_bytes(b"unrelated")
        run("make", "rip-assets")
        assert reference.read_bytes() == b"unrelated"
        original = logo.read_bytes()
        Image.new("RGBA", (1, 1), "red").save(logo)
        run("make", "check-assets", error="Checksum mismatch: ui/namco_logo.png")
        logo.unlink()
        run("make", "check-assets", error="ui/namco_logo.png")
        run("make", "rip-assets")
        assert logo.read_bytes() == original
        check_references(root, run, stub, references)
        logo.write_bytes(original)
        (root / "mappy.zip").unlink()
        binary.unlink()
        check_migration(root, run)
        # Neither old demo inputs nor boot data are needed to run the game.
        data.write_bytes(b"broken")
        run("make", "check-assets")
        run("python3", "tools/defold/sync-assets.py", "--boot-sprites",
            error="Restore assets/data/boot_sprite_test.tsv")
        data.unlink()
        run("make", "check-assets")
        (game / "audio/test0.wav").write_bytes(b"broken")
        run("make", "check-assets", error="audio/test0.wav")
        (game / "audio/test0.wav").unlink()
        run("python3", "tools/defold/sync-assets.py", error="audio/test0.wav")
        assert not (root / "defold/generated").exists()
        font.write_bytes(b"broken")
        run("make", "check-assets", error="Restore assets/fonts/mappy.ttf")
        run("make", "check-reference-assets")
    print("ok: NAMCO + 21 sounds, missing or corrupt inputs rejected, font, TSV and references preserved")


if __name__ == "__main__":
    main()
