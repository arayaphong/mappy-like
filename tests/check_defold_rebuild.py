"""Check rebuild.sh routing without a toolchain, Android server or real release folders."""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    with tempfile.TemporaryDirectory(prefix="rebuild test ") as directory:
        project = Path(directory)
        script = project / "rebuild.sh"
        shutil.copy2(ROOT / script.name, script)
        bundle = project / "tools/defold/bundle.sh"
        bundle.parent.mkdir(parents=True)
        # A real bundler failure must reach the caller, including in menu mode.
        bundle.write_text('#!/bin/bash\nprintf "%s\\n" "$@" > args.txt\nexit 17\n')
        bundle.chmod(0o700)
        recorded = project / "args.txt"

        def check(args, expected=None, *, menu="", status=2):
            result = subprocess.run([script, *args], cwd=bundle.parent, input=menu,
                                    text=True, capture_output=True, timeout=5)
            assert result.returncode == (17 if expected else status), (args, menu, result)
            if expected:
                assert recorded.read_text().splitlines() == ["--rebuild", *expected], (args, menu)
                recorded.unlink()
            else:
                assert not recorded.exists(), (args, menu)

        platforms = ["arm64-android", "x86_64-linux", "wasm-web"]
        for number, name in enumerate(("android", "linux", "web", "all"), 1):
            selected = platforms if name == "all" else [platforms[number - 1]]
            check([name], selected)
            check([], selected, menu=f"{number}\n")
        check(["--help"], status=0)
        check([], menu="0\n")
        for args in ([], [""], ["bad"], ["../web"], ["web", "linux"]):
            check(args)
        # Each CLI must reject obsolete flags before loading the SDK, even
        # after a valid platform. No tooling or source assets are in the copy.
        tools = bundle.parent
        for name in ("build.sh", "bundle.sh", "profile/build.sh"):
            (tools / name).parent.mkdir(exist_ok=True)
            shutil.copy2(ROOT / "tools/defold" / name, tools / name)
        (tools / "env.sh").write_text("exit 17\n")
        for flag in ("--1x", "--2x", "--4x"):
            check([flag])
            check(["web", flag])
            check([flag, "linux"])
            for command in ([tools / "build.sh", flag],
                            [tools / "bundle.sh", "--rebuild", "wasm-web", flag],
                            [tools / "profile/build.sh", flag, "linux"]):
                result = subprocess.run(command, text=True, capture_output=True, timeout=5)
                assert result.returncode == 2, (command, result)
    print("ok: rebuild targets, menu, rejected scale flags, invalid inputs and exit status")


if __name__ == "__main__":
    main()
