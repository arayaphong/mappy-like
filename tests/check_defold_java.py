"""Check the Java 25 lookup with stand-in java commands. Needs only bash (BASH_BIN selects another)."""
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASH = os.environ.get("BASH_BIN") or shutil.which("bash")
PICKED = 'Picked up JAVA_TOOL_OPTIONS: -Dnote=" version "25.0"\nPicked up _JAVA_OPTIONS: -Xmx1g\n'
VERSIONS = (
    ('openjdk version "25" 2025-09-16\n', True),
    ('openjdk version "25.0.5.1" 2026-11-17\r\n', True),
    ('java version "25.0.1" 2025-10-21 LTS\n', True),
    ('openjdk version "21.0.25" 2025-10-21\n', False),
    ('openjdk version "250.1"\n', False),
    ('java version "1.8.0_25"\n', False),
    ("", False),
)


def fake_java(path, output, status=0):
    path.parent.mkdir(parents=True)
    path.write_text(f"#!{BASH}\nprintf '%s' {shlex.quote(output)} >&2\nexit {status}\n")
    path.chmod(0o755)
    return path


def bash(command, *args, **env):
    clean = {k: v for k, v in os.environ.items() if k not in ("DEFOLD_JAVA", "JAVA_HOME")}
    return subprocess.run([BASH, "-c", f'set -euo pipefail; source "$0"; {command}',
                           ROOT / "tools/defold/common.sh", *args],
                          env={**clean, **env}, text=True, capture_output=True, timeout=30)


def main():
    with tempfile.TemporaryDirectory(prefix="java test ") as directory:
        base = Path(directory)
        for i, (version, expected) in enumerate(VERSIONS):
            for prefix in ("", PICKED):
                java = fake_java(base / f"v{i}{bool(prefix)}/bin/java", prefix + version)
                result = bash('is_java25 "$1"', java)
                assert (result.returncode == 0) == expected, (prefix + version, result)
        good = [fake_java(base / f"{name} 25/bin/java", PICKED + VERSIONS[1][0]) for name in ("a", "b", "c")]
        old = fake_java(base / "old/bin/java", VERSIONS[3][0])
        broken = fake_java(base / "broken/bin/java", VERSIONS[0][0], status=1)
        assert bash('is_java25 "$1"', broken).returncode != 0

        def found(expected, defold, path, home):
            # No other tool is on PATH, so this also proves the lookup needs none.
            result = bash("find_java25", DEFOLD_JAVA=str(defold), PATH=str(path.parent),
                          JAVA_HOME=str(home.parent.parent))
            assert (result.returncode, result.stdout, result.stderr) == (0, f"{expected}\n", ""), result

        found(good[0], *good)
        found("java", "java", *good[1:])  # a bare command name, resolved through PATH
        found(good[1], old, *good[1:])
        found(good[1], base / "missing", *good[1:])
        found(good[2], broken, old, good[2])
    print("ok: Java 25 lookup by version, JVM option notices and search order")


if __name__ == "__main__":
    main()
