"""D060: exercise staging, timing and reporting without a GPU or a wall-time threshold."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PROFILE = ROOT / "tools/defold/profile"
sys.path.insert(0, str(PROFILE))
import renderer_runs  # noqa: E402


def main():
    out = ROOT / "build/defold-profile"
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out, prefix="project.") as folder:
        project = Path(folder)
        subprocess.run(["bash", "-ec", '. tools/defold/env.sh; stage_defold_project "$PWD" "$1" 1',
                        "profile-test", folder], cwd=ROOT, check=True)
        for kind in ("b", "d"):
            for suffix in ("factory", "go", "model", "glb"):
                assert (project / "doors" / f"{kind}.{suffix}").is_file()
        assert not (project / "test").exists()
        renderer = project / "main/drawlist_renderer.lua"
        instrument = [sys.executable, PROFILE / "instrument.py", renderer]
        source = renderer.read_text()
        assert source == (ROOT / "defold/main/drawlist_renderer.lua").read_text()
        # Only the exact staged main/drawlist_renderer.lua is eligible.
        other = project / "drawlist_renderer.lua"
        other.write_text(source)
        bad = subprocess.run([*instrument[:2], other], capture_output=True, text=True)
        assert bad.returncode != 0 and "temporary profile project" in bad.stderr
        assert other.read_text() == source
        subprocess.run(instrument, check=True)
        for hz in (60, 120):
            text = subprocess.check_output(["luajit", "tests/defold_profile_check.lua", folder, str(hz)],
                                           cwd=ROOT, text=True)
            rows = renderer_runs.parse(text, hz, 1)
            assert all(row[3] > 0 for row in rows.values())  # timed door pass, even with no visible doors
            # 12 s at a 16.5 ms simulation step. At 60 Hz every update collects a new list.
            fresh = 720 if hz == 60 else 727
            assert all(row[0] - row[1] == fresh for row in rows.values())
        # Fail closed if a model hook disappears, without writing a half-timed renderer.
        changed = source.replace("draw_gosenzo", "draw_coin")
        renderer.write_text(changed)
        bad = subprocess.run(instrument, capture_output=True, text=True)
        assert bad.returncode != 0 and "expected one renderer anchor" in bad.stderr
        assert renderer.read_text() == changed
    print("ok: D060 stages both doors, validates 4 scenes at 60/120 Hz and rejects missing timers")


if __name__ == "__main__":
    main()
